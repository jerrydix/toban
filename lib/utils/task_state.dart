/// role → chore → done.
typedef TaskTicks = Map<String, Map<String, bool>>;

/// Reads the `ticks` field of a WG plan, tolerating malformed entries.
TaskTicks parseTaskTicks(Object? raw) => {
      if (raw is Map)
        for (final role in raw.entries)
          if (role.value is Map)
            role.key as String: {
              for (final task in (role.value as Map).entries)
                task.key as String: task.value == true,
            },
    };

/// Arranges [ticks] in the order the household set up in its roles.
///
/// The assigners work by role position, so the order has to be the same on
/// every device. That of the ticks is not reliable.
///
/// The config also decides which roles exist: a leftover entry in the ticks
/// must not turn into a role somebody gets assigned. WGs that have ticks but no
/// roles, which old versions of the app could leave behind, fall back to
/// alphabetical order.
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
