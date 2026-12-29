import 'dart:math';

enum AssignmentAlgorithm {
  rotating,
  fixed,
  random;

  static AssignmentAlgorithm fromString(String? value) {
    switch (value) {
      case 'fixed':
        return fixed;
      case 'random':
        return random;
      default:
        return rotating;
    }
  }

}

/// Abstract base for all role-assignment strategies.
abstract class RoleAssigner {
  final List<String> members;
  final List<String> roles;

  RoleAssigner(this.members, this.roles);

  /// Returns a map of member → assigned roles for the given ISO week [cw].
  Map<String, List<String>> assignRoles(int cw);

  static RoleAssigner create(
    AssignmentAlgorithm algorithm,
    List<String> members,
    List<String> roles, {
    int noRepeatWindow = 1,
  }) {
    switch (algorithm) {
      case AssignmentAlgorithm.rotating:
        return RotatingAssigner(members, roles, noRepeatWindow);
      case AssignmentAlgorithm.fixed:
        return FixedAssigner(members, roles);
      case AssignmentAlgorithm.random:
        return RandomAssigner(members, roles);
    }
  }

  /// Shared helper: builds an empty result map for all members.
  Map<String, List<String>> _emptyResult() =>
      {for (var m in members) m: []};
}

/// Rotates assignments each week based on the week number offset.
///
/// Nobody gets a second role while somebody else has none. Apart from that,
/// nobody gets a role again within the no-repeat window, unless there is no
/// other way, and over the year everybody gets as many roles as the others,
/// and each role as often.
///
/// The iPhone app has to come to the same result, see
/// iphone/Kit/Sources/TobanKit/Rota.swift.
///
/// The assignment for a given week is deterministic: internally the weeks
/// are always simulated in order starting from week 1, so a single call
/// for week N returns the same result as N sequential calls (this keeps
/// the dashboard and the overview table consistent).
class RotatingAssigner extends RoleAssigner {
  final int noRepeatWindow;
  final Map<String, int> _totalChores = {};

  /// Role → member → how often they have had it.
  final Map<String, Map<String, int>> _timesHad = {};
  final List<Map<String, String>> _history = [];
  int _nextWeek = 1;

  RotatingAssigner(super.members, super.roles, this.noRepeatWindow) {
    _reset();
  }

  void _reset() {
    for (var m in members) {
      _totalChores[m] = 0;
    }
    for (var role in roles) {
      _timesHad[role] = {for (var m in members) m: 0};
    }
    _history.clear();
    _nextWeek = 1;
  }

  @override
  Map<String, List<String>> assignRoles(int cw) {
    if (members.isEmpty || roles.isEmpty) return _emptyResult();
    if (cw < 1) cw = 1;

    // Going backwards (or re-requesting a week) requires replaying from
    // the start so the accumulated history stays deterministic.
    if (cw < _nextWeek) _reset();

    var roleAssignments = <String, String>{};
    while (_nextWeek <= cw) {
      roleAssignments = _assignWeek(_nextWeek);
      _nextWeek++;
    }

    return {
      for (var member in members)
        member: roleAssignments.entries
            .where((e) => e.value == member)
            .map((e) => e.key)
            .toList(),
    };
  }

  Map<String, String> _assignWeek(int week) {
    final Map<String, String> roleAssignments = {};
    final int m = members.length;
    final int offset = week % m;
    final thisWeek = {for (var mem in members) mem: 0};

    for (int i = 0; i < roles.length; i++) {
      final role = roles[i];
      final timesHad = _timesHad[role]!;

      // Whoever has the fewest roles this week is next.
      final fewest = thisWeek.values.reduce(min);
      final free = members.where((mem) => thisWeek[mem] == fewest).toList();
      // Of those only members outside the no-repeat window are eligible; fall
      // back to all of them if the window excludes everyone.
      final eligible =
          free.where((mem) => !_hadRoleRecently(mem, role)).toList();
      final pool = eligible.isEmpty ? free : eligible;

      // Fewest roles so far, then this role the least often, then the rotation.
      final rotationCandidate = members[(i + offset) % m];
      String best =
          pool.contains(rotationCandidate) ? rotationCandidate : pool.first;
      for (var member in pool) {
        final difference = _totalChores[member]! - _totalChores[best]!;
        if (difference < 0 ||
            difference == 0 && timesHad[member]! < timesHad[best]!) {
          best = member;
        }
      }

      roleAssignments[role] = best;
      thisWeek[best] = thisWeek[best]! + 1;
      _totalChores[best] = _totalChores[best]! + 1;
      timesHad[best] = timesHad[best]! + 1;
    }

    _history.add(Map.from(roleAssignments));
    if (_history.length > noRepeatWindow) _history.removeAt(0);
    return roleAssignments;
  }

  bool _hadRoleRecently(String member, String role) =>
      _history.any((past) => past[role] == member);
}

/// Always assigns the same roles to the same members every week.
/// Roles are distributed in order: role[i] → member[i % memberCount].
class FixedAssigner extends RoleAssigner {
  FixedAssigner(super.members, super.roles);

  @override
  Map<String, List<String>> assignRoles(int cw) {
    if (members.isEmpty || roles.isEmpty) return _emptyResult();

    final m = members.length;
    final result = _emptyResult();
    for (int i = 0; i < roles.length; i++) {
      result[members[i % m]]!.add(roles[i]);
    }
    return result;
  }
}

/// Reproducibly shuffles members using the week number as RNG seed,
/// then assigns roles in order. Same week always gives the same result,
/// and the distribution is fair over many weeks.
class RandomAssigner extends RoleAssigner {
  RandomAssigner(super.members, super.roles);

  @override
  Map<String, List<String>> assignRoles(int cw) {
    if (members.isEmpty || roles.isEmpty) return _emptyResult();

    final shuffled = List.of(members)..shuffle(Random(cw));
    final m = shuffled.length;
    final result = _emptyResult();
    for (int i = 0; i < roles.length; i++) {
      result[shuffled[i % m]]!.add(roles[i]);
    }
    return result;
  }
}
