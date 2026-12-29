import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:week_of_year/date_week_extensions.dart';
import 'data/session.dart';
import 'data/wg_repository.dart';
import 'utils/chore_assigner.dart';
import 'utils/chore_icons.dart';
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

  String? userID;
  String currentWgID = "-1";
  int wgCW = -1;
  int memberCount = -1;
  String wgName = "-1";
  String username = "-1";
  int primaryIndex = -1;
  // The roles as the server sent them.
  List<dynamic> roles = [];
  // role → task → done, in the order of the roles
  TaskTicks tasks = {};
  // role → task → icon (loaded from the roles)
  Map<String, Map<String, IconData?>> taskIcons = {};
  // role → role icon (loaded from the roles)
  Map<String, IconData?> roleIcons = {};
  List<String> primaryRoles = [];
  List<List<String>> otherRoles = [];
  // Display names of the other active members, and their uids at the same
  // indices. Assignment is keyed by uid (names are not unique), the names are
  // only for display.
  List<String> members = [];
  List<String> memberUids = [];
  // Unlike the names above, this also counts housemates who are away.
  bool livesAlone = false;
  // Why there is nothing to show yet, if loading has failed.
  Object? loadError;
  bool active = true;
  int noRepeatWindow = 1;
  AssignmentAlgorithm algorithm = AssignmentAlgorithm.rotating;

  // Bumped by every reset, so a fetch that was still running when the user
  // signed out or left can tell that its result is no longer wanted.
  int _epoch = 0;

  // How many times loading has begun, and which of them is on the screen. A
  // slow one must not replace what a later one has brought.
  int _loads = 0;
  int _shownLoad = 0;

  // The week the server was last asked to start. Once is enough: if its answer
  // is another week, this device's clock is the one that is wrong.
  int _startedWeek = -1;

  // Needed to change the settings of the WG and of the own membership.
  String? _planId;
  String? _memberId;

  // The ticks as the server last reported them. [tasks] runs ahead of these
  // while a change is on its way.
  TaskTicks _savedTicks = {};

  // Finishes with the last tick that is on its way. Ticks are sent one after
  // the other: ticking and unticking quickly could otherwise arrive in the
  // wrong order.
  Future<void> _saving = Future.value();

  MemberManager._internal();

  /// Drops every cached field so the next fetch starts clean.
  ///
  /// Must run on sign-out: this is a singleton, and without it the next
  /// account to sign in on the device keeps [currentWgID] from the previous
  /// one and loads that user's WG instead of its own.
  void reset() {
    _epoch++;
    userID = null;
    currentWgID = "-1";
    wgCW = -1;
    memberCount = -1;
    wgName = "-1";
    username = "-1";
    primaryIndex = -1;
    roles = [];
    tasks = {};
    taskIcons = {};
    roleIcons = {};
    primaryRoles = [];
    otherRoles = [];
    members = [];
    memberUids = [];
    livesAlone = false;
    loadError = null;
    active = true;
    noRepeatWindow = 1;
    algorithm = AssignmentAlgorithm.rotating;
    _planId = null;
    _memberId = null;
    _savedTicks = {};
    _startedWeek = -1;
    notifyListeners();
  }

  /// Follows the WG that the user's account points at, dropping everything
  /// cached from the previous one. Without this, leaving or switching WG on another
  /// device would leave this one loading the old household.
  void useWg(String? wgID) {
    final next = wgID ?? "-1";
    if (next == currentWgID) return;
    if (currentWgID != "-1" || memberCount != -1) reset();
    currentWgID = next;
  }

  /// Loads the WG and keeps it up to date with what housemates change, until the
  /// subscription is cancelled.
  StreamSubscription<void> follow() =>
      WgRepository.watchOwn(reload).listen((_) {});

  /// Loads everything again and tells every open screen about it.
  ///
  /// The first time, they show what this device saw last until the server has
  /// answered, or [loadError] if there is nothing to show. Later on they keep
  /// what they have if it does not answer.
  Future<void> reload() async {
    if (memberCount == -1) await _showRemembered();
    final epoch = _epoch;
    Object? error;
    try {
      await fetchWGData();
    } catch (e) {
      debugPrint("Refreshing the WG failed: $e");
      error = e;
    }
    if (epoch == _epoch) loadError = error;
    notifyListeners();
  }

  /// Tries the first load again. The screens show that they are loading.
  void retry() {
    loadError = null;
    notifyListeners();
    reload();
  }

  Future<void> _showRemembered() async {
    final account = Session.current;
    final wgID = account?.wgId;
    if (account == null || wgID == null) return;
    final epoch = _epoch;
    final known = await WgRepository.remembered(account.id, wgID);
    if (known == null || epoch != _epoch || memberCount != -1) return;
    userID = account.id;
    currentWgID = wgID;
    _show(known, _ticksFor(known, DateTime.now().weekOfYear));
    notifyListeners();
  }

  Future<void> fetchWGData() async {
    final account = Session.current;
    if (account == null) {
      reset();
      return;
    }
    final uid = account.id;
    // Belt and braces alongside reset() on sign-out: if the signed-in account
    // changed under us, never reuse the previous user's cached WG.
    if (userID != null && userID != uid) reset();
    userID = uid;
    if (currentWgID == "-1") {
      if (account.wgId == null) {
        // No WG yet (or the user just left one) — nothing to load.
        memberCount = -1;
        return;
      }
      currentWgID = account.wgId!;
    }
    final wgID = currentWgID;
    final epoch = _epoch;
    final load = ++_loads;
    bool isOutdated() => epoch != _epoch || load < _shownLoad;

    WgData? data;
    var online = true;
    try {
      // What was loaded while a tick was on its way may or may not include it.
      // Showing that would make the tick jump back for a moment.
      Future<void> saving;
      do {
        saving = _saving;
        await saving;
        data = await WgRepository.fetch(wgID);
        if (isOutdated()) return;
      } while (!identical(saving, _saving));
    } catch (e) {
      if (isOutdated()) return;
      data = await WgRepository.remembered(uid, wgID);
      if (isOutdated()) return;
      if (data == null) rethrow;
      debugPrint("Showing the WG as last seen: $e");
      online = false;
    }
    if (data == null) {
      // The WG is gone, or the user left it on another device. Finding out
      // where they live now makes Wrapper show the right page.
      await WgRepository.forget();
      await Session.refresh();
      throw WgMissingException(wgID);
    }

    // Every member's app notices a new week on its own. The server clears the
    // ticks for the first one and leaves them alone for the others.
    final currentWeek = DateTime.now().weekOfYear;
    var ticks =
        _startedWeek == currentWeek ? data.ticks : _ticksFor(data, currentWeek);
    if (online && data.week != currentWeek && _startedWeek != currentWeek) {
      try {
        ticks = await WgRepository.startWeek(currentWeek);
        if (epoch == _epoch) _startedWeek = currentWeek;
      } catch (e) {
        debugPrint("Week rollover failed: $e");
      }
      if (isOutdated()) return;
    }
    _shownLoad = load;
    _show(data, ticks);
  }

  /// The ticks in [data], or none if they are from another week.
  static TaskTicks _ticksFor(WgData data, int week) =>
      data.week == week ? data.ticks : const {};

  void _show(WgData data, TaskTicks ticks) {
    _planId = data.planId;
    roles = data.roles;
    wgCW = DateTime.now().weekOfYear;
    wgName = data.name;
    noRepeatWindow = (data.plan["noRepeatWindow"] as num?)?.toInt() ?? 1;
    algorithm =
        AssignmentAlgorithm.fromString(data.plan["algorithm"] as String?);

    // Load role/task definitions and icon data from the roles
    final Map<String, Map<String, IconData?>> iconMaps = {};
    final Map<String, IconData?> roleIconMap = {};
    for (final roleEntry in data.roles) {
      final roleName = roleEntry["name"] as String;
      roleIconMap[roleName] = storedIcon(roleEntry["iconCodePoint"] as int?);
      iconMaps[roleName] = {
        for (final taskEntry in roleEntry["tasks"] as List? ?? const [])
          taskEntry["name"] as String:
              storedIcon(taskEntry["codePoint"] as int?),
      };
    }
    taskIcons = iconMaps;
    roleIcons = roleIconMap;

    _savedTicks = ticks;
    tasks = orderTicksByConfig(data.roles, ticks);

    members = [];
    memberUids = [];
    livesAlone = data.members.length == 1;
    int j = 0;
    primaryIndex = -1;

    for (final member in data.members) {
      final currentID = member["user"] as String;
      final currentName = member["name"] as String? ?? currentID;

      if (currentID == userID) {
        _memberId = member["id"] as String;
        username = currentName;
        active = member["active"] as bool? ?? true;
        if (active) {
          primaryIndex = j;
        }
        continue;
      }
      if (member["active"] as bool? ?? false) {
        members.add(currentName);
        memberUids.add(currentID);
        j++;
      }
    }
    memberCount = active ? members.length + 1 : members.length;

    // Assign roles via ChoreAssigner
    _recomputeAssignments(wgCW);
  }

  /// Ticks or unticks chores: at once on this screen, then on the server.
  ///
  /// Returns whether that worked. If not, the ticks are back to what they were.
  Future<bool> setTicks(TaskTicks changes) async {
    for (final role in changes.entries) {
      for (final task in role.value.entries) {
        if (tasks[role.key]?.containsKey(task.key) ?? false) {
          tasks[role.key]![task.key] = task.value;
        }
      }
    }

    final epoch = _epoch;
    var saved = true;
    final saving = _saving.then((_) async {
      // Left the WG or signed out before it was this one's turn.
      if (epoch != _epoch) return;
      try {
        final ticks = await WgRepository.setTicks(changes);
        if (epoch == _epoch) _savedTicks = ticks;
      } catch (e) {
        debugPrint("Saving ticks failed: $e");
        saved = false;
      }
    });
    _saving = saving;
    await saving;

    // Not while another one is on its way: it would jump back until then.
    if (epoch == _epoch && identical(saving, _saving)) {
      for (final role in tasks.entries) {
        role.value.updateAll(
            (task, _) => _savedTicks[role.key]?[task] ?? false);
      }
      notifyListeners();
    }
    return saved;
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

  /// Throws when it cannot be saved, and then changes nothing.
  Future<void> updateAlgorithm(AssignmentAlgorithm value) async {
    final epoch = _epoch;
    await WgRepository.setAlgorithm(_planId!, value.name);
    if (epoch != _epoch) return;
    algorithm = value;
    _recomputeAssignments(DateTime.now().weekOfYear);
    notifyListeners();
  }

  /// Throws when it cannot be saved, and then changes nothing.
  Future<void> updateActive(bool value) async {
    await WgRepository.setActive(_memberId!, value);
    // Re-fetch so memberCount, primaryIndex and role assignments reflect
    // the new availability instead of staying stale until a manual refresh.
    await reload();
  }
}
