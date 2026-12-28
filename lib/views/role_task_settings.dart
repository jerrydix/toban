import 'dart:async';
import 'dart:convert';

import 'package:chores/utils/icon_picker.dart';
import 'package:flutter_expandable_fab/flutter_expandable_fab.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:chores/member_manager.dart';

import '../data/wg_repository.dart';
import '../l10n/app_localizations.dart';
import '../utils/chore_icons.dart';
import '../widgets/adaptive.dart';
import '../widgets/load_failed.dart';

class TaskItem {
  final String id;
  IconData? iconData;
  String label;

  /// The name this chore has on the server. Differs from [label] between a
  /// rename and the save, which is how the save finds the chore's tick.
  String savedLabel;

  TaskItem(this.label, this.iconData)
      : id = const Uuid().v4(),
        savedLabel = label;
}

class TaskList {
  final String id;
  String title;
  IconData? iconData;
  final List<TaskItem> items;
  bool isExpanded;

  /// The name this role has on the server, see [TaskItem.savedLabel].
  String savedTitle;

  TaskList({
    required this.title,
    this.iconData,
    List<TaskItem>? items,
    this.isExpanded = true,
  })  : id = const Uuid().v4(),
        savedTitle = title,
        items = items ?? [];
}

/// [lists] the way the server takes them. The names from the last save come
/// along, so that whatever was renamed since keeps its tick.
List<Map<String, dynamic>> rolesToSave(List<TaskList> lists) => [
      for (final role in lists)
        {
          "name": role.title,
          "was": role.savedTitle,
          "iconCodePoint": role.iconData?.codePoint,
          "iconFontFamily": role.iconData?.fontFamily,
          "tasks": [
            for (final task in role.items)
              {
                "name": task.label,
                "was": task.savedLabel,
                "codePoint": task.iconData?.codePoint,
                "fontFamily": task.iconData?.fontFamily,
              },
          ],
        },
    ];

/// The other way round: [roles] as the server sends them.
List<TaskList> rolesToEdit(List<dynamic> roles) => [
      for (final role in roles)
        TaskList(
          title: role["name"] as String,
          iconData: storedIcon(role["iconCodePoint"] as int?),
          items: [
            for (final task in role["tasks"] as List? ?? const [])
              TaskItem(task["name"] as String,
                  storedIcon(task["codePoint"] as int?)),
          ],
        ),
    ];

class RoleTaskSettings extends StatefulWidget {
  const RoleTaskSettings({super.key});

  @override
  State<RoleTaskSettings> createState() => _RoleTaskSettingsState();
}

class _RoleTaskSettingsState extends State<RoleTaskSettings> {
  final List<TaskList> lists = [];
  bool _loading = true;
  Object? _loadError;

  /// The WG that [lists] belongs to.
  String _wgID = "-1";
  Timer? _saveDebounce;
  // Saves run one after another: each one starts from the names the previous
  // one stored.
  Future<void> _saving = Future.value();

  // How many edits were made, and how many of them are on the server.
  int _edits = 0;
  int _savedEdits = 0;

  // Kept because the last save can finish after this page is gone.
  ScaffoldMessengerState? _messenger;
  String _notSaved = "";

  @override
  void initState() {
    super.initState();
    MemberManager.instance.addListener(_onManagerChanged);
    _load();
  }

  void _onManagerChanged() => setState(_takeOver);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    _notSaved = AppLocalizations.of(context)!.not_saved;
    // A dialog may have closed.
    _takeOver();
  }

  /// Shows what a housemate has changed in the meantime. Not while something is
  /// unsaved or being edited in a dialog, as that would be lost.
  void _takeOver() {
    final manager = MemberManager.instance;
    final isOnTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (_loading ||
        _loadError != null ||
        !isOnTop ||
        _savedEdits != _edits ||
        manager.currentWgID != _wgID ||
        manager.memberCount == -1) {
      return;
    }
    final now = rolesToEdit(manager.roles);
    if (jsonEncode(rolesToSave(now)) == jsonEncode(rolesToSave(lists))) return;
    final folded = {
      for (final role in lists)
        if (!role.isExpanded) role.title
    };
    for (final role in now) {
      role.isExpanded = !folded.contains(role.title);
    }
    lists
      ..clear()
      ..addAll(now);
  }

  Future<void> _load() async {
    final wgID = _wgID = MemberManager.instance.currentWgID;
    if (wgID == "-1") {
      setState(() => _loading = false);
      return;
    }

    final WgData? data;
    try {
      data = await WgRepository.fetch(wgID);
      if (data == null) throw WgMissingException(wgID);
    } catch (e) {
      debugPrint('Loading roles failed: $e');
      if (!mounted) return;
      // Not an empty list: adding a role to that would overwrite the real
      // setup with just the new one.
      setState(() {
        _loading = false;
        _loadError = e;
      });
      return;
    }
    if (!mounted) return;

    final loaded = rolesToEdit(data.roles);
    setState(() {
      lists
        ..clear()
        ..addAll(loaded);
      _loading = false;
    });
  }

  /// Schedules a save.
  ///
  /// Every edit — including each step of a drag-reorder — used to write the
  /// whole role setup and then re-fetch the WG. Coalescing bursts into one
  /// write keeps a reorder from firing a round-trip per drop.
  void _scheduleSave() {
    _edits++;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), () {
      _saveDebounce = null;
      _queueWrite();
    });
  }

  @override
  void dispose() {
    MemberManager.instance.removeListener(_onManagerChanged);
    // Leaving the screen must not drop an edit that is still pending.
    if (_saveDebounce?.isActive ?? false) {
      _saveDebounce!.cancel();
      _queueWrite();
    }
    super.dispose();
  }

  void _queueWrite() => _saving = _saving.then((_) => _save());

  Future<void> _save() async {
    final manager = MemberManager.instance;
    // The user may have moved on another device. These roles would then replace
    // those of the new WG.
    if (_wgID == "-1" || manager.currentWgID != _wgID) return;

    final edits = _edits;
    final roles = rolesToSave(lists);
    // What this save stores, noted now because the user can go on renaming
    // while it is under way.
    final savedNames = [
      for (final role in lists)
        (
          role: role,
          title: role.title,
          tasks: [for (final task in role.items) (task: task, label: task.label)],
        ),
    ];

    try {
      await WgRepository.saveRoles(roles);
      for (final saved in savedNames) {
        saved.role.savedTitle = saved.title;
        for (final item in saved.tasks) {
          item.task.savedLabel = item.label;
        }
      }

      // Re-fetch so all manager fields (taskIcons, roleIcons, primaryRoles,
      // etc.) are consistent before listeners rebuild their UI.
      await manager.reload();
      _savedEdits = edits;
    } catch (e) {
      // The edits stay on this page, and the next save includes them.
      debugPrint('Saving roles failed: $e');
      _messenger?.showSnackBar(SnackBar(content: Text(_notSaved)));
    }
  }

  void _onRoleReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      lists.insert(newIndex, lists.removeAt(oldIndex));
    });
    _scheduleSave();
  }

  void _onTaskReorder(int listIndex, int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      lists[listIndex].items.insert(
            newIndex,
            lists[listIndex].items.removeAt(oldIndex),
          );
    });
    _scheduleSave();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    if (_loading || _loadError != null) {
      return Scaffold(
        appBar: pageBar(context, title: Text(loc.role_task_settings)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : LoadFailed(
                error: _loadError,
                onRetry: () {
                  setState(() {
                    _loading = true;
                    _loadError = null;
                  });
                  _load();
                },
              ),
      );
    }
    return Scaffold(
      appBar: pageBar(context, title: Text(loc.role_task_settings)),
      body: lists.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.assignment_outlined,
                      size: 64,
                      color: Theme.of(context).colorScheme.outlineVariant),
                  const SizedBox(height: 16),
                  Text(loc.no_roles_yet,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(loc.add_roles_hint,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.outline)),
                ],
              ),
            )
          : ReorderableListView.builder(
        onReorder: _onRoleReorder,
        buildDefaultDragHandles: false,
        padding: EdgeInsets.fromLTRB(16, 8, 16, roomForButton(context)),
        itemCount: lists.length,
        itemBuilder: (context, roleIndex) {
          final list = lists[roleIndex];
          return _RoleCard(
            key: ValueKey(list.id),
            list: list,
            roleIndex: roleIndex,
            onTaskReorder: (o, n) => _onTaskReorder(roleIndex, o, n),
            onTaskDelete: (i) {
              setState(() => list.items.removeAt(i));
              _scheduleSave();
            },
            onTaskEdit: (i) => _editChore(roleIndex, i),
            onRoleDelete: () => _confirmDeleteRole(roleIndex),
            onRoleEdit: () => _editRole(roleIndex),
            onAddChore: () => _openChoreDialogForList(roleIndex),
            onToggleExpand: () =>
                setState(() => list.isExpanded = !list.isExpanded),
            onIconTap: () => _pickRoleIcon(roleIndex),
          );
        },
      ),
      floatingActionButtonLocation: ExpandableFab.location,
      // The button only appears once the roles are there. It spans the whole
      // page, so the usual zoom would make it fly across.
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButton: ExpandableFab(
        distance: 70,
        type: ExpandableFabType.up,
        childrenAnimation: ExpandableFabAnimation.none,
        overlayStyle: ExpandableFabOverlayStyle(
          color: Theme.of(context)
              .colorScheme
              .onInverseSurface
              .withValues(alpha: 0.4),
        ),
        children: [
          Row(children: [
            Text(loc.add_role),
            const SizedBox(width: 20),
            FloatingActionButton.small(
              heroTag: 'fab_add_role',
              onPressed: _openRoleDialog,
              child: const Icon(Icons.person_add_alt_1),
            ),
          ]),
          Row(children: [
            Text(loc.add_chore),
            const SizedBox(width: 20),
            FloatingActionButton.small(
              heroTag: 'fab_add_chore',
              onPressed: _openChoreDialog,
              child: const Icon(Icons.add_task),
            ),
          ]),
        ],
      ),
    );
  }

  bool _roleExists(String name, {int? exceptIndex}) {
    for (int i = 0; i < lists.length; i++) {
      if (i == exceptIndex) continue;
      if (lists[i].title == name) return true;
    }
    return false;
  }

  bool _choreExists(int listIndex, String name, {int? exceptTaskIndex}) {
    final items = lists[listIndex].items;
    for (int i = 0; i < items.length; i++) {
      if (i == exceptTaskIndex) continue;
      if (items[i].label == name) return true;
    }
    return false;
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
    ));
  }

  Future<void> _confirmDeleteRole(int roleIndex) async {
    final loc = AppLocalizations.of(context)!;
    final role = lists[roleIndex];
    final confirmed = await confirm(
      context,
      title: loc.delete_role_t(role.title),
      message: role.items.isNotEmpty
          ? loc.delete_role_desc
          : loc.delete_role_empty,
      action: loc.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() => lists.removeAt(roleIndex));
    _scheduleSave();
  }

  Future<void> _openRoleDialog() async {
    final loc = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    IconData? pickedIcon;

    void submit(BuildContext ctx) {
      final name = controller.text.trim();
      if (name.isEmpty) return;
      if (_roleExists(name)) {
        _showSnack(loc.role_exists);
        return;
      }
      setState(() => lists.add(TaskList(title: name, iconData: pickedIcon)));
      _scheduleSave();
      Navigator.of(ctx).pop();
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(loc.add_role),
          content: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  decoration: InputDecoration(hintText: loc.role_name),
                  onChanged: (_) => setDialog(() {}),
                  onSubmitted: (_) => submit(ctx),
                ),
              ),
              IconButton(
                icon: Icon(pickedIcon ?? Icons.image_outlined),
                onPressed: () async {
                  final picked = await showMaterialIconPicker(
                    ctx,
                    title: loc.pick_role_icon,
                  );
                  if (picked != null) setDialog(() => pickedIcon = picked);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(loc.cancel),
            ),
            TextButton(
              onPressed: controller.text.trim().isNotEmpty
                  ? () => submit(ctx)
                  : null,
              child: Text(loc.add),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickRoleIcon(int listIndex) async {
    final picked = await showMaterialIconPicker(
      context,
      title: AppLocalizations.of(context)!.pick_role_icon,
    );
    if (picked != null && mounted) {
      setState(() => lists[listIndex].iconData = picked);
      _scheduleSave();
    }
  }

  Future<void> _editRole(int roleIndex) async {
    final loc = AppLocalizations.of(context)!;
    final role = lists[roleIndex];
    final controller = TextEditingController(text: role.title);
    IconData? pickedIcon = role.iconData;

    void submit(BuildContext ctx) {
      final name = controller.text.trim();
      if (name.isEmpty) return;
      if (_roleExists(name, exceptIndex: roleIndex)) {
        _showSnack(loc.role_exists);
        return;
      }
      setState(() {
        role.title = name;
        role.iconData = pickedIcon;
      });
      _scheduleSave();
      Navigator.of(ctx).pop();
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(loc.edit_role),
          content: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(hintText: loc.role_name),
                  onChanged: (_) => setDialog(() {}),
                  onSubmitted: (_) => submit(ctx),
                ),
              ),
              IconButton(
                icon: Icon(pickedIcon ?? Icons.image_outlined),
                onPressed: () async {
                  final picked = await showMaterialIconPicker(
                    ctx,
                    title: loc.pick_role_icon,
                  );
                  if (picked != null) setDialog(() => pickedIcon = picked);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(loc.cancel),
            ),
            TextButton(
              onPressed:
                  controller.text.trim().isNotEmpty ? () => submit(ctx) : null,
              child: Text(loc.save),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editChore(int roleIndex, int taskIndex) async {
    final loc = AppLocalizations.of(context)!;
    final task = lists[roleIndex].items[taskIndex];
    final controller = TextEditingController(text: task.label);
    IconData? pickedIcon = task.iconData;

    void submit(BuildContext ctx) {
      final name = controller.text.trim();
      if (name.isEmpty) return;
      if (_choreExists(roleIndex, name, exceptTaskIndex: taskIndex)) {
        _showSnack(loc.chore_exists);
        return;
      }
      setState(() {
        task.label = name;
        task.iconData = pickedIcon ?? Icons.task;
      });
      _scheduleSave();
      Navigator.of(ctx).pop();
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(loc.edit_chore),
          content: _ChoreInputRow(
            controller: controller,
            iconData: pickedIcon,
            autofocus: true,
            onChanged: (_) => setDialog(() {}),
            onIconPicked: (d) => setDialog(() => pickedIcon = d),
            onSubmitted: (_) => submit(ctx),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(loc.cancel),
            ),
            TextButton(
              onPressed:
                  controller.text.trim().isNotEmpty ? () => submit(ctx) : null,
              child: Text(loc.save),
            ),
          ],
        ),
      ),
    );
  }

  void _addChore(BuildContext ctx, int listIndex, String name,
      IconData? pickedIcon, AppLocalizations loc) {
    if (_choreExists(listIndex, name)) {
      _showSnack(loc.chore_exists);
      return;
    }
    setState(() {
      lists[listIndex].items.add(TaskItem(name, pickedIcon ?? Icons.task));
      lists[listIndex].isExpanded = true;
    });
    _scheduleSave();
    Navigator.of(ctx).pop();
  }

  Future<void> _openChoreDialog() async {
    final loc = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    int? selectedRoleIndex;
    IconData? pickedIcon;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(loc.add_chore),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                decoration: InputDecoration(labelText: loc.select_role),
                initialValue: selectedRoleIndex,
                items: [
                  for (int i = 0; i < lists.length; i++)
                    DropdownMenuItem(value: i, child: Text(lists[i].title)),
                ],
                onChanged: (v) => setDialog(() => selectedRoleIndex = v),
              ),
              const SizedBox(height: 20),
              _ChoreInputRow(
                controller: controller,
                iconData: pickedIcon,
                onChanged: (_) => setDialog(() {}),
                onIconPicked: (d) => setDialog(() => pickedIcon = d),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(loc.cancel),
            ),
            TextButton(
              onPressed:
                  controller.text.trim().isNotEmpty && selectedRoleIndex != null
                      ? () => _addChore(ctx, selectedRoleIndex!,
                          controller.text.trim(), pickedIcon, loc)
                      : null,
              child: Text(loc.add),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openChoreDialogForList(int listIndex) async {
    final loc = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    IconData? pickedIcon;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(loc.add_chore_to(lists[listIndex].title)),
          content: _ChoreInputRow(
            controller: controller,
            iconData: pickedIcon,
            onChanged: (_) => setDialog(() {}),
            onIconPicked: (d) => setDialog(() => pickedIcon = d),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(loc.cancel),
            ),
            TextButton(
              onPressed: controller.text.trim().isNotEmpty
                  ? () => _addChore(ctx, listIndex, controller.text.trim(),
                      pickedIcon, loc)
                  : null,
              child: Text(loc.add),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Role card ────────────────────────────────────────────────────────────────

class _RoleCard extends StatelessWidget {
  final TaskList list;
  final int roleIndex;
  final void Function(int oldIdx, int newIdx) onTaskReorder;
  final void Function(int taskIdx) onTaskDelete;
  final void Function(int taskIdx) onTaskEdit;
  final VoidCallback onRoleDelete;
  final VoidCallback onRoleEdit;
  final VoidCallback onAddChore;
  final VoidCallback onToggleExpand;
  final VoidCallback onIconTap;

  const _RoleCard({
    super.key,
    required this.list,
    required this.roleIndex,
    required this.onTaskReorder,
    required this.onTaskDelete,
    required this.onTaskEdit,
    required this.onRoleDelete,
    required this.onRoleEdit,
    required this.onAddChore,
    required this.onToggleExpand,
    required this.onIconTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          ListTile(
            leading: IconButton(
              constraints: const BoxConstraints(),
              //padding: const EdgeInsets.all(8),
              icon: AnimatedRotation(
                turns: list.isExpanded ? 0.0 : 0.5,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.expand_less),
              ),
              onPressed: onToggleExpand,
            ),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: onIconTap,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      list.iconData ?? Icons.add_reaction_outlined,
                      size: 22,
                      color: list.iconData != null
                          ? null
                          : Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: onRoleEdit,
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      list.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(8),
                  icon: const Icon(Icons.add),
                  tooltip: AppLocalizations.of(context)!.add_chore,
                  onPressed: onAddChore,
                ),
                IconButton(
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(8),
                  icon: const Icon(Icons.delete_outline),
                  tooltip: AppLocalizations.of(context)!.delete_role,
                  onPressed: onRoleDelete,
                ),
                // 40×40 matches icon(24) + padding(8) on each side — aligns
                // horizontally with the inner task drag handles.
                ReorderableDragStartListener(
                  index: roleIndex,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.drag_indicator),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            child: list.isExpanded
                ? _TaskList(
                    key: ValueKey('tasks_${list.id}'),
                    items: list.items,
                    onReorder: onTaskReorder,
                    onDelete: onTaskDelete,
                    onEdit: onTaskEdit,
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

// ─── Task list ────────────────────────────────────────────────────────────────

class _TaskList extends StatelessWidget {
  final List<TaskItem> items;
  final void Function(int oldIdx, int newIdx) onReorder;
  final void Function(int idx) onDelete;
  final void Function(int idx) onEdit;

  const _TaskList({
    super.key,
    required this.items,
    required this.onReorder,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          AppLocalizations.of(context)!.no_chores_for_role,
          style: TextStyle(color: Theme.of(context).disabledColor),
        ),
      );
    }

    return ReorderableListView.builder(
      shrinkWrap: true,
      // Outer Scaffold handles scrolling.
      physics: const NeverScrollableScrollPhysics(),
      // Suppress the default handle — our explicit ReorderableDragStartListener
      // is the only drag zone, avoiding the double-burger.
      buildDefaultDragHandles: false,
      onReorder: onReorder,
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return Dismissible(
          // Key doubles as the ReorderableListView item key.
          key: ValueKey(item.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) => onDelete(i),
          child: ListTile(
            onTap: () => onEdit(i),
            leading: item.iconData != null
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(item.iconData),
                  )
                : null,
            title: Text(item.label),
            trailing: ReorderableDragStartListener(
              index: i,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── Shared chore-input row ───────────────────────────────────────────────────

class _ChoreInputRow extends StatelessWidget {
  final TextEditingController controller;
  final IconData? iconData;
  final ValueChanged<String> onChanged;
  final ValueChanged<IconData> onIconPicked;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  const _ChoreInputRow({
    required this.controller,
    required this.iconData,
    required this.onChanged,
    required this.onIconPicked,
    this.onSubmitted,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            decoration: InputDecoration(
                hintText: AppLocalizations.of(context)!.chore_name),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
        IconButton(
          icon: Icon(iconData ?? Icons.image),
          onPressed: () async {
            final picked = await showMaterialIconPicker(
              context,
              title: AppLocalizations.of(context)!.pick_icon,
            );
            // null means the picker was closed; keep the icon as it was.
            if (picked != null) onIconPicked(picked);
          },
        ),
      ],
    );
  }
}
