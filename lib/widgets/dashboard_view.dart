import 'package:chores/member_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/task_state.dart';
import '../views/invite_dialog.dart';
import '../widgets/secondary_card.dart';

import 'navigation_bar.dart' as nav_bar;

class DashboardView extends StatefulWidget {
  final Map<String, Map<String, bool>> tasks;
  final Map<String, Map<String, IconData?>> taskIcons;
  final List<String> primaryRoles;
  final String username;
  final List<List<String>> otherRoles;
  final List<String> otherNames;
  final List<String> otherUids;
  final bool active;
  final bool livesAlone;

  const DashboardView({
    super.key,
    required this.tasks,
    required this.taskIcons,
    required this.primaryRoles,
    required this.otherRoles,
    required this.otherNames,
    required this.otherUids,
    required this.username,
    required this.active,
    required this.livesAlone,
  });

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  late Map<String, Map<String, bool>> tasks;
  late Map<String, Map<String, IconData?>> taskIcons;
  late List<String> primaryRoles;
  late List<List<String>> otherRoles;
  late List<String> otherNames;
  late String username;
  late bool active;
  List<EdgeInsets> otherEdgeInsets = [];
  List<double> otherWidths = [];
  final ValueNotifier<bool> _allTasksDone = ValueNotifier<bool>(false);
  final ScrollController _primaryScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(DashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromWidget();
  }

  void _syncFromWidget() {
    tasks = widget.tasks;
    taskIcons = widget.taskIcons;
    primaryRoles = widget.primaryRoles;
    otherRoles = widget.otherRoles;
    otherNames = widget.otherNames;
    username = widget.username;
    active = widget.active;
    _syncAllTasksDone();
  }

  @override
  Widget build(BuildContext context) {
    // The measured body height is authoritative on every platform, and it
    // already accounts for the app bar, whichever navigation the window size
    // calls for, and the system insets under edge-to-edge. The old web branch
    // guessed at the same number by subtracting a fixed chrome height, which
    // over-subtracts once a navigation rail replaces the bottom bar.
    double actualHeight = nav_bar.NavBarMetrics.heightOf(context);
    double primaryHeightMultiplier =
        otherRoles.isNotEmpty ? (8 / 10) : 1;
    // In place of the housemates, for as long as there are none.
    const inviteHeight = 48.0;

    _computeSecondaryLayout();
    final secondaryData = _buildSecondaryCardData();

    Widget primaryWidget;
    final primaryTasks = _createPrimaryTasks();

    Widget primaryActiveWidget = primaryTasks.isEmpty
        ? Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.task_alt,
                    size: 56,
                    color: Theme.of(context).colorScheme.outlineVariant),
                const SizedBox(height: 16),
                // With more members than roles somebody has a week off; that
                // is not the same as a household without any chores.
                Text(
                  tasks.isEmpty
                      ? AppLocalizations.of(context)!.no_tasks_yet
                      : AppLocalizations.of(context)!.noPrimaryRoles2,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (tasks.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context)!.add_tasks_hint,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.outline),
                  ),
                ],
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.only(top: 10, left: 10, right: 10),
            child: Scrollbar(
              radius: const Radius.circular(16),
              thickness: 3,
              controller: _primaryScrollController,
              child: SingleChildScrollView(
                controller: _primaryScrollController,
                child: Column(children: primaryTasks),
              ),
            ),
          );

    Widget primaryInactiveWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(AppLocalizations.of(context)!.noPrimaryRoles),
        Text(AppLocalizations.of(context)!.noPrimaryRoles2),
      ],
    );

    primaryWidget =
        active ? primaryActiveWidget : primaryInactiveWidget;

    return RefreshIndicator(
      onRefresh: MemberManager.instance.reload,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Center(
          child: Column(
            children: <Widget>[
              Card(
                margin: const EdgeInsets.all(10),
                elevation: 0,
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: SizedBox(
                  width: clampDouble(
                      MediaQuery.of(context).size.width, 0, 500),
                  height: (actualHeight - 20) * primaryHeightMultiplier -
                      (widget.livesAlone ? inviteHeight + 10 : 0),
                  child: Column(
                    children: [
                      Expanded(child: primaryWidget),
                      Divider(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.2),
                        indent: 15,
                        endIndent: 15,
                        height: 20,
                      ),
                      ValueListenableBuilder(
                        valueListenable: _allTasksDone,
                        builder: (context, value, child) => Padding(
                          padding: const EdgeInsets.only(
                              left: 10, right: 10, bottom: 10),
                          child: CheckboxListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            checkboxShape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6)),
                            title: Text(
                                AppLocalizations.of(context)!.finAllTasks),
                            onChanged: primaryTasks.isEmpty
                                ? null
                                : (value) {
                                    if (value == null) return;
                                    _allTasksDone.value = value;
                                    final TaskTicks changes = {
                                      for (final role in primaryRoles)
                                        role: {
                                          for (final task
                                              in tasks[role]?.keys ??
                                                  const <String>[])
                                            task: value,
                                        },
                                    };
                                    _saveTicks(changes);
                                    setState(() {});
                                  },
                            secondary: const Icon(Icons.done_all),
                            value: value,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.livesAlone)
                Container(
                  width: clampDouble(
                      MediaQuery.of(context).size.width - 20, 0, 500),
                  height: inviteHeight,
                  margin: const EdgeInsets.only(bottom: 10),
                  child: FilledButton.tonalIcon(
                    onPressed: () => showInvite(context),
                    icon: const Icon(Icons.person_add),
                    label: Text(AppLocalizations.of(context)!.invite),
                  ),
                ),
              SecondaryCard(data: secondaryData),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _createPrimaryTasks() {
    final List<Widget> widgets = [];

    for (final role in primaryRoles) {
      final taskMap = tasks[role];
      if (taskMap == null || taskMap.isEmpty) continue;

      widgets.add(Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(role,
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ));

      for (final taskName in taskMap.keys) {
        final icon = taskIcons[role]?[taskName];

        widgets.add(StatefulBuilder(
          builder: (context, setItem) {
            final done = tasks[role]![taskName] ?? false;
            return CheckboxListTile(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              checkboxShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
              secondary: icon != null ? Icon(icon) : null,
              title: Text(
                taskName,
                style: TextStyle(
                  decoration: done
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                ),
              ),
              value: done,
              onChanged: (value) {
                if (value == null) return;
                _saveTicks({
                  role: {taskName: value}
                });
                setItem(() {});
                _syncAllTasksDone();
              },
            );
          },
        ));
      }
    }

    return widgets;
  }

  void _computeSecondaryLayout() {
    otherEdgeInsets = [];
    otherWidths = [];

    final count = otherRoles.length;
    if (count == 0) return;

    final sw = MediaQuery.of(context).size.width;

    if (count == 1) {
      otherEdgeInsets.add(const EdgeInsets.only(left: 10, right: 10, bottom: 10));
      otherWidths.add(clampDouble(sw - 20, 0, 500));
    } else if (count == 2) {
      otherEdgeInsets.add(const EdgeInsets.only(left: 10, right: 5, bottom: 10));
      otherEdgeInsets.add(const EdgeInsets.only(left: 5, right: 10, bottom: 10));
      for (int i = 0; i < 2; i++) {
        otherWidths.add(clampDouble(sw / 2 - 15, 0, 245));
      }
    } else if (count == 3) {
      otherEdgeInsets.add(const EdgeInsets.only(left: 10, right: 5, bottom: 10));
      otherEdgeInsets.add(const EdgeInsets.only(left: 5, right: 5, bottom: 10));
      otherEdgeInsets.add(const EdgeInsets.only(left: 5, right: 10, bottom: 10));
      for (int i = 0; i < 3; i++) {
        otherWidths.add(clampDouble(sw / 3 - (13 + 1 / 3), 0, 161));
      }
    } else {
      // 4+ users: fixed-width cards, SecondaryCard will scroll horizontally
      for (int i = 0; i < count; i++) {
        otherEdgeInsets.add(EdgeInsets.only(
          left: i == 0 ? 10 : 5,
          right: i == count - 1 ? 10 : 5,
          bottom: 10,
        ));
        otherWidths.add(160.0);
      }
    }
  }

  SecondaryCardData _buildSecondaryCardData() {
    return SecondaryCardData(
      roles: otherRoles,
      // A list, not a map by name: two of a person's roles can contain a
      // chore with the same name, and both have to show up.
      items: [
        for (final roles in otherRoles)
          [
            for (final role in roles)
              for (final task in (tasks[role] ?? const {}).entries)
                (
                  name: task.key,
                  icon: taskIcons[role]?[task.key] ?? Icons.task_alt,
                  done: task.value,
                ),
          ],
      ],
      householdHasChores: tasks.isNotEmpty,
      edgeInsets: otherEdgeInsets,
      widths: otherWidths,
      titles: otherNames,
      ids: widget.otherUids,
    );
  }

  void _syncAllTasksDone() {
    final ticks = [
      for (final role in primaryRoles) ...?tasks[role]?.values,
    ];
    _allTasksDone.value = ticks.isNotEmpty && ticks.every((done) => done);
  }

  @override
  void dispose() {
    // NOTE: deliberately no saving here. Every checkbox
    // toggle already persists immediately, so a dispose-time write is
    // redundant — and because this view is transiently disposed whenever
    // MemberManager refreshes, that write would clobber a newer save (e.g.
    // the last chore added in settings) with this view's stale task map.
    _allTasksDone.dispose();
    _primaryScrollController.dispose();
    super.dispose();
  }

  /// [tasks] already has the changes when this returns, and loses them again if
  /// they cannot be saved.
  Future<void> _saveTicks(TaskTicks changes) async {
    // The user may be on another page by the time it fails.
    final messenger = ScaffoldMessenger.of(context);
    final loc = AppLocalizations.of(context)!;
    if (await MemberManager.instance.setTicks(changes)) return;
    messenger
      ..hideCurrentSnackBar() // one is enough for several failed ticks
      ..showSnackBar(SnackBar(content: Text(loc.not_saved)));
  }
}
