import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:week_of_year/date_week_extensions.dart';
import 'data/user_repository.dart';
import 'utils/chore_assigner.dart';
import 'utils/task_state.dart';

/// Thrown when the WG a user still points at no longer exists.
class WgMissingException implements Exception {
  final String wgID;
  const WgMissingException(this.wgID);
  @override
  String toString() => 'WG $wgID no longer exists';
}

class MemberManager with ChangeNotifier {
  static final MemberManager _instance = MemberManager._internal();
  static MemberManager get instance => _instance;

  var db = FirebaseFirestore.instance;
  User? user = FirebaseAuth.instance.currentUser;
  String? userID;
  String currentWgID = "-1";
  int wgCW = -1;
  int memberCount = -1;
  String wgName = "-1";
  String username = "-1";
  int primaryIndex = -1;
  // role → task → done, in the order set up in rolesConfig
  TaskTicks tasks = {};
  // role → task → icon (loaded from rolesConfig)
  Map<String, Map<String, IconData?>> taskIcons = {};
  // role → role icon (loaded from rolesConfig)
  Map<String, IconData?> roleIcons = {};
  List<String> primaryRoles = [];
  List<List<String>> otherRoles = [];
  // Display names of the other active members, and their uids at the same
  // indices. Assignment is keyed by uid (names are not unique), the names are
  // only for display.
  List<String> members = [];
  List<String> memberUids = [];
  Future<void> dataFuture = Future(() => null);
  bool active = true;
  int noRepeatWindow = 1;
  AssignmentAlgorithm algorithm = AssignmentAlgorithm.rotating;

  // Bumped by every reset, so a fetch that was still running when the user
  // signed out or left can tell that its result is no longer wanted.
  int _epoch = 0;

  MemberManager._internal();

  /// Drops every cached field so the next fetch starts clean.
  ///
  /// Must run on sign-out: this is a singleton, and without it the next
  /// account to sign in on the device keeps [currentWgID] from the previous
  /// one and loads that user's WG instead of its own.
  void reset() {
    _epoch++;
    user = null;
    userID = null;
    currentWgID = "-1";
    wgCW = -1;
    memberCount = -1;
    wgName = "-1";
    username = "-1";
    primaryIndex = -1;
    tasks = {};
    taskIcons = {};
    roleIcons = {};
    primaryRoles = [];
    otherRoles = [];
    members = [];
    memberUids = [];
    dataFuture = Future(() => null);
    active = true;
    noRepeatWindow = 1;
    algorithm = AssignmentAlgorithm.rotating;
    notifyListeners();
  }

  /// Follows the WG that `users/{uid}` points at, dropping everything cached
  /// from the previous one. Without this, leaving or switching WG on another
  /// device would leave this one loading the old household.
  void useWg(String? wgID) {
    final next = wgID ?? "-1";
    if (next == currentWgID) return;
    if (currentWgID != "-1" || memberCount != -1) reset();
    currentWgID = next;
  }

  /// Re-fetches everything and tells every open screen about it.
  ///
  /// Errors stay available through [dataFuture] for the first load; later on
  /// the screens keep showing the data they already have.
  Future<void> reload() async {
    final fetch = fetchWGData();
    dataFuture = fetch;
    try {
      await fetch;
    } catch (e) {
      debugPrint("Refreshing the WG failed: $e");
    }
    notifyListeners();
  }

  Future<void> fetchWGData() async {
    user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    if (uid == null) {
      reset();
      return;
    }
    // Belt and braces alongside reset() on sign-out: if the signed-in account
    // changed under us, never reuse the previous user's cached WG.
    if (userID != null && userID != uid) {
      reset();
      user = FirebaseAuth.instance.currentUser;
    }
    userID = uid;
    final epoch = _epoch;

    if (currentWgID == "-1") {
      final fetchedID = await UserRepository.fetchWgId(uid);
      if (epoch != _epoch) return;
      if (fetchedID == null) {
        // No WG yet (or the user just left one) — nothing to load.
        memberCount = -1;
        return;
      }
      currentWgID = fetchedID;
    }
    final wgID = currentWgID;

    // Fetch WG doc and members subcollection in parallel
    final wgFuture = db.collection("wgs").doc(wgID).get();
    final membersFuture = db
        .collection("wgs")
        .doc(wgID)
        .collection("members")
        .orderBy("memberID")
        .get();
    // Awaited further down. Until then a failure has no listener and would be
    // reported as an unhandled exception on top of the one thrown there.
    membersFuture.ignore();

    final wgDoc = await wgFuture;
    if (epoch != _epoch) return;
    final wgData = wgDoc.data();
    if (wgData == null) {
      // The WG was deleted (e.g. the last other member left). Detach the user
      // from it rather than null-crashing on every later read.
      reset();
      await UserRepository.clearWgId(uid);
      throw WgMissingException(wgID);
    }
    wgCW = (wgData["cw"] as num?)?.toInt() ?? -1;
    wgName = wgData["name"] as String;
    noRepeatWindow = (wgData["noRepeatWindow"] as int?) ?? 1;
    algorithm =
        AssignmentAlgorithm.fromString(wgData["algorithmType"] as String?);

    // Load role/task definitions and icon data from rolesConfig
    final Map<String, Map<String, IconData?>> iconMaps = {};
    final Map<String, IconData?> roleIconMap = {};
    final rawConfig = wgData["rolesConfig"];
    if (rawConfig is List) {
      for (final roleEntry in rawConfig) {
        final roleName = roleEntry["name"] as String;
        final roleIconCodePoint = roleEntry["iconCodePoint"] as int?;
        final roleIconFontFamily = roleEntry["iconFontFamily"] as String?;
        roleIconMap[roleName] = roleIconCodePoint != null
            ? IconData(roleIconCodePoint,
                fontFamily: roleIconFontFamily ?? 'MaterialIcons')
            : null;
        iconMaps[roleName] = {};
        final rawTasks = roleEntry["tasks"] as List?;
        if (rawTasks != null) {
          for (final taskEntry in rawTasks) {
            final taskName = taskEntry["name"] as String;
            final codePoint = taskEntry["codePoint"] as int?;
            final fontFamily = taskEntry["fontFamily"] as String?;
            iconMaps[roleName]![taskName] = codePoint != null
                ? IconData(codePoint, fontFamily: fontFamily ?? 'MaterialIcons')
                : null;
          }
        }
      }
    }
    taskIcons = iconMaps;
    roleIcons = roleIconMap;

    TaskTicks ticks = parseTaskTicks(wgData["tasks"]);

    // Reset task completion if a new week has started. Every member's app
    // reaches this independently, so the check and the write have to happen
    // in one transaction or the first client back online can clobber ticks
    // another member already made in the new week.
    final currentWeek = DateTime.now().weekOfYear;
    if (wgCW != currentWeek) {
      ticks = await _resetTasksForNewWeek(wgID, currentWeek, ticks);
      if (epoch != _epoch) return;
      wgCW = currentWeek;
    }

    // Await the members fetch that was started in parallel with the WG doc fetch
    final membersSnapshot = await membersFuture;
    if (epoch != _epoch) return;

    tasks = orderTicksByConfig(rawConfig, ticks);

    members = [];
    memberUids = [];
    int j = 0;
    primaryIndex = -1;

    for (final doc in membersSnapshot.docs) {
      final data = doc.data();
      final currentID = (data["uid"] as String?) ?? doc.id;
      final currentName = data["username"] as String? ?? currentID;

      if (currentID == userID) {
        username = currentName;
        active = data["active"] as bool? ?? true;
        if (active) {
          primaryIndex = j;
        }
        continue;
      }
      if (data["active"] as bool? ?? false) {
        members.add(currentName);
        memberUids.add(currentID);
        j++;
      }
    }
    memberCount = active ? members.length + 1 : members.length;

    // Assign roles via ChoreAssigner
    _recomputeAssignments(currentWeek);
  }

  /// Clears every task tick and stamps the new week, atomically.
  ///
  /// Returns the task map that ended up in Firestore — which may be another
  /// client's reset rather than ours if they got there first.
  Future<TaskTicks> _resetTasksForNewWeek(
    String wgID,
    int currentWeek,
    TaskTicks fallback,
  ) async {
    final ref = db.collection("wgs").doc(wgID);
    try {
      return await db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data();
        if (data == null) return fallback;
        final current = parseTaskTicks(data["tasks"]);
        // Another member already rolled the week over; keep their state.
        if (data["cw"] == currentWeek) return current;
        final cleared = {
          for (final role in current.entries)
            role.key: {for (final task in role.value.keys) task: false},
        };
        tx.update(ref, {"cw": currentWeek, "tasks": cleared});
        return cleared;
      });
    } on FirebaseException catch (e) {
      debugPrint("Week rollover failed: ${e.message}");
      return fallback;
    }
  }

  /// Uids of everyone sharing the work, in member-slot order.
  ///
  /// The assigners go by position, so every screen on every member's device
  /// has to use this same order. Keyed by uid because two housemates can share
  /// a display name, and name keys would collapse them into one entry —
  /// handing both the same roles and skewing the fairness counter.
  List<String> get assigneeUids => [
        ...memberUids.take(max(primaryIndex, 0)),
        if (active && primaryIndex >= 0 && userID != null) userID!,
        ...memberUids.skip(max(primaryIndex, 0)),
      ];

  /// A fresh assigner for the current household. Assigners keep state between
  /// weeks, so callers get their own instead of sharing one.
  RoleAssigner buildAssigner() => RoleAssigner.create(
        algorithm,
        assigneeUids,
        tasks.keys.toList(),
        noRepeatWindow: noRepeatWindow,
      );

  void _recomputeAssignments(int week) {
    primaryRoles = [];
    // Always keep otherRoles parallel to members (empty lists when no tasks)
    otherRoles = List.generate(members.length, (_) => <String>[]);

    if (tasks.isNotEmpty && memberCount > 0 && userID != null) {
      final assignments = buildAssigner().assignRoles(week);

      primaryRoles = active ? (assignments[userID] ?? []) : [];
      otherRoles =
          memberUids.map((uid) => assignments[uid] ?? <String>[]).toList();
    }
  }

  Future<void> updateAlgorithm(AssignmentAlgorithm value) async {
    algorithm = value;
    _recomputeAssignments(DateTime.now().weekOfYear);
    notifyListeners();
    await db.collection("wgs").doc(currentWgID).update({
      "algorithmType": value.toFirestoreString(),
    });
  }

  Future<void> updateActive(bool value) async {
    active = value;
    notifyListeners();
    await db
        .collection("wgs")
        .doc(currentWgID)
        .collection("members")
        .doc(userID)
        .update({"active": value});
    // Re-fetch so memberCount, primaryIndex and role assignments reflect
    // the new availability instead of staying stale until a manual refresh.
    await reload();
  }
}
