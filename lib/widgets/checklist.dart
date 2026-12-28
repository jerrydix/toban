import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'adaptive.dart';

typedef ChecklistItem = ({String name, IconData icon, bool done});

class ChecklistPage extends StatefulWidget {
  final String title;
  final List<String> roles;
  final List<ChecklistItem> items;

  /// Whether anybody has chores; without any, nobody has "the week off".
  final bool householdHasChores;

  const ChecklistPage({super.key, required this.title, required this.roles, required this.items, required this.householdHasChores});

  @override
  State<ChecklistPage> createState() => _ChecklistState();
}

class _ChecklistState extends State<ChecklistPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(context, title: createRolesText()),
      body: widget.items.isEmpty
          ? _buildNoChores(context)
          : ListView(children: createListTiles(widget.items)),
    );
  }

  Widget _buildNoChores(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final (IconData icon, String headline, String text) =
        switch ((widget.householdHasChores, widget.roles.isEmpty)) {
      (false, _) => (
          Icons.assignment_outlined,
          loc.no_tasks_yet,
          loc.add_tasks_hint
        ),
      (true, true) => (
          Icons.weekend,
          loc.week_off(widget.title),
          loc.week_off_desc
        ),
      (true, false) => (
          Icons.assignment_outlined,
          loc.no_chores_for_role,
          loc.add_tasks_hint
        ),
    };

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            CircleAvatar(
              radius: 56,
              backgroundColor: theme.colorScheme.secondaryContainer,
              foregroundColor: theme.colorScheme.onSecondaryContainer,
              child: Icon(icon, size: 56),
            ),
            const SizedBox(height: 24),
            Text(headline,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  List<Widget> createListTiles(List<ChecklistItem> items) => [
        for (final item in items)
          ListTile(
            leading: Icon(item.icon),
            title: Text(item.name),
            trailing: Icon(item.done
                ? Icons.check_box_rounded
                : Icons.check_box_outline_blank_rounded),
          ),
      ];

  Text createRolesText() {
    if (widget.roles.isEmpty) return Text(widget.title);
    return Text("${widget.title} (${widget.roles.join(", ")})");
  }
}
