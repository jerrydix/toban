import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/task_state.dart';
import 'user_repository.dart';

/// Default cap on members per WG. Stored per-WG as `maxMembers` so it can be
/// raised later without another release; WGs created before that field
/// existed fall back to this value.
const int kDefaultMaxWgMembers = 4;

enum JoinResult { joined, full, missing }

/// All WG mutations. Anything touching more than one document is kept in a
/// transaction.
///
/// Joining and leaving both touch the WG doc, its `members` subcollection and
/// the user doc at once. Done as loose sequential writes these interleave
/// badly: two people joining at the same moment used to be handed the same
/// member slot, and a failed step could leave `count` disagreeing with the
/// real membership.
class WgRepository {
  WgRepository._();

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _wg(String wgID) =>
      _db.collection('wgs').doc(wgID);

  static DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  /// Creates a WG with [uid] as its first member and returns its id, or null
  /// when the name is already taken.
  static Future<String?> create({
    required String name,
    required String uid,
    required String username,
    required int week,
    required List<Map<String, dynamic>> rolesConfig,
  }) async {
    final taken = await _db
        .collection('wgs')
        .where('name', isEqualTo: name)
        .limit(1)
        .get();
    if (taken.docs.isNotEmpty) return null;

    final wgRef = _db.collection('wgs').doc();
    await _db.runTransaction((tx) async {
      tx.set(wgRef, {
        'name': name,
        'count': 1,
        // Member slots live on the WG doc so joins can allocate one inside a
        // transaction (see [join]).
        'memberIDs': [0],
        'maxMembers': kDefaultMaxWgMembers,
        'cw': week,
        'tasks': orderTicksByConfig(rolesConfig, const {}),
        'rolesConfig': rolesConfig,
        'algorithmType': 'rotating',
        'noRepeatWindow': 1,
      });
      // Keyed by uid so leaving the WG (which deletes members/<uid>) also
      // works for the creator.
      tx.set(wgRef.collection('members').doc(uid), {
        'uid': uid,
        'username': username,
        'active': true,
        'memberID': 0,
      });
      tx.set(_user(uid), {'wg': wgRef.id}, SetOptions(merge: true));
    });
    return wgRef.id;
  }

  /// Adds [uid] to [wgID], allocating the lowest free member slot.
  ///
  /// Only reads what an outsider is allowed to: the WG doc and their own
  /// member doc. Listing `members` is reserved for people already in it, so a
  /// join that starts there is always refused by the security rules.
  static Future<JoinResult> join({
    required String wgID,
    required String uid,
    required String username,
  }) {
    final wgRef = _wg(wgID);
    final memberRef = wgRef.collection('members').doc(uid);

    return _db.runTransaction<JoinResult>((tx) async {
      final data = (await tx.get(wgRef)).data();
      if (data == null) return JoinResult.missing;

      if ((await tx.get(memberRef)).exists) {
        // Still a member, only the pointer to the WG was lost. Keep the slot
        // they already hold instead of claiming a second one.
        tx.set(_user(uid), {'wg': wgID}, SetOptions(merge: true));
        return JoinResult.joined;
      }

      final maxMembers =
          (data['maxMembers'] as num?)?.toInt() ?? kDefaultMaxWgMembers;
      final slots = _slotsOf(data);
      if (slots.length >= maxMembers) return JoinResult.full;

      int slot = 0;
      while (slots.contains(slot)) {
        slot++;
      }

      tx.set(memberRef, {
        'uid': uid,
        'memberID': slot,
        'username': username,
        'active': true,
      });
      tx.update(wgRef, {
        'memberIDs': [...slots, slot],
        // Derive count from the slot list rather than blind-incrementing, so
        // it cannot drift away from the real membership.
        'count': slots.length + 1,
      });
      // set/merge, not update: this also works when the profile document is
      // missing because an earlier sign-up was interrupted.
      tx.set(_user(uid), {'wg': wgID}, SetOptions(merge: true));
      return JoinResult.joined;
    });
  }

  /// The slots taken in a WG. WGs from before `memberIDs` existed only know
  /// how many members they have, so those count as holding the lowest slots.
  static List<int> _slotsOf(Map<String, dynamic> data) {
    final raw = data['memberIDs'];
    if (raw is List) return [for (final id in raw.whereType<num>()) id.toInt()];
    return List.generate((data['count'] as num?)?.toInt() ?? 0, (i) => i);
  }

  /// Removes [uid] from [wgID], deleting the WG when nobody is left.
  ///
  /// Clearing the user's own `wg` field is part of the same transaction: when
  /// it was a separate write, failing in between left an account pointing at
  /// a WG it could neither read nor leave.
  static Future<void> leave({
    required String wgID,
    required String uid,
  }) {
    final wgRef = _wg(wgID);
    final memberRef = wgRef.collection('members').doc(uid);

    return _db.runTransaction((tx) async {
      final wg = await tx.get(wgRef);
      final me = await tx.get(memberRef);

      if (wg.exists && me.exists) {
        // A transaction cannot run queries, so this read is a plain one. It is
        // still safe: every join and leave also writes the WG doc read above,
        // so one happening meanwhile makes this transaction start over.
        // Forced to the server because a cached list that is missing somebody
        // would delete the WG from under them.
        final members = await wgRef
            .collection('members')
            .get(const GetOptions(source: Source.server));
        final remaining = members.docs.where((d) => d.id != uid).toList();

        tx.delete(memberRef);
        if (remaining.isEmpty) {
          tx.delete(wgRef);
        } else {
          tx.update(wgRef, {
            'memberIDs': [
              for (final doc in remaining)
                if (doc.data()['memberID'] case final num id) id.toInt(),
            ],
            'count': remaining.length,
          });
        }
      }

      tx.set(
        _user(uid),
        {'wg': UserRepository.noWgSentinel},
        SetOptions(merge: true),
      );
    });
  }

  /// Saves just the given ticks.
  ///
  /// Each chore is its own field path: writing the whole `tasks` map back
  /// would undo whatever housemates ticked since this device last loaded it.
  static Future<void> setTicks(String wgID, TaskTicks changes) async {
    final update = <Object, Object?>{
      for (final role in changes.entries)
        for (final task in role.value.entries)
          FieldPath(['tasks', role.key, task.key]): task.value,
    };
    if (update.isEmpty) return;
    await _wg(wgID).update(update);
  }

  /// Saves the role setup. [mergeTicks] receives the ticks currently on the
  /// server and returns the ones to store alongside the new roles.
  static Future<void> saveRoles({
    required String wgID,
    required List<Map<String, dynamic>> rolesConfig,
    required TaskTicks Function(TaskTicks current) mergeTicks,
  }) {
    final wgRef = _wg(wgID);
    return _db.runTransaction((tx) async {
      final data = (await tx.get(wgRef)).data();
      if (data == null) return;
      tx.update(wgRef, {
        'rolesConfig': rolesConfig,
        'tasks': mergeTicks(parseTaskTicks(data['tasks'])),
      });
    });
  }
}
