/// role → chore → done.
typedef TaskTicks = Map<String, Map<String, bool>>;

/// Reads the `tasks` field of a WG document, tolerating malformed entries.
TaskTicks parseTaskTicks(Object? raw) => {
      if (raw is Map)
        for (final role in raw.entries)
          if (role.value is Map)
            role.key as String: {
              for (final task in (role.value as Map).entries)
                task.key as String: task.value == true,
            },
    };

/// Arranges [ticks] in the order the household set up in `rolesConfig`.
///
/// Firestore maps have no defined key order — Android, iOS and web each hand
/// the same document back differently. The assigners work by role position, so
/// taking the order from the map gave housemates on different platforms
/// different rotas (and ignored the order chosen in the settings).
///
/// The config also decides which roles exist: a leftover entry in `tasks`
/// must not turn into a role somebody gets assigned. WGs from before
/// `rolesConfig` existed fall back to alphabetical order.
TaskTicks orderTicksByConfig(Object? rolesConfig, TaskTicks ticks) {
  if (rolesConfig is! List || rolesConfig.isEmpty) {
    return {
      for (final role in ticks.keys.toList()..sort())
        role: {
          for (final task in ticks[role]!.keys.toList()..sort())
            task: ticks[role]![task]!,
        },
    };
  }
  final ordered = <String, Map<String, bool>>{};
  for (final role in rolesConfig.whereType<Map>()) {
    final name = role['name'];
    if (name is! String) continue;
    final tasks = role['tasks'];
    ordered[name] = {
      if (tasks is List)
        for (final task in tasks.whereType<Map>())
          if (task['name'] is String)
            task['name'] as String: ticks[name]?[task['name']] ?? false,
    };
  }
  return ordered;
}
