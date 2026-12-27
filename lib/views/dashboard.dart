import 'package:chores/widgets/dashboard_view.dart';
import 'package:chores/widgets/load_failed.dart';
import 'package:flutter/material.dart';
import 'package:chores/member_manager.dart';

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final MemberManager _manager = MemberManager.instance;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _load();
    // Phones keep the app in memory for days. Without this it reopens on a
    // Monday still showing last week's roles and ticks.
    _lifecycle = AppLifecycleListener(onResume: _manager.reload);
  }

  // With braces: setState refuses a function that returns a future.
  void _load() {
    _manager.dataFuture = _manager.load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _manager,
      builder: (context, child) {
        return FutureBuilder<void>(
          future: _manager.dataFuture,
          builder: (context, snapshot) {
            // Only block on the very first load (memberCount is -1 until the
            // first fetch completes). On later refreshes keep the existing
            // DashboardView mounted instead of flashing a spinner — swapping
            // it out disposes it, and its dispose used to write stale data.
            final firstLoad = _manager.memberCount == -1;
            if (snapshot.connectionState == ConnectionState.waiting &&
                firstLoad) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && firstLoad) {
              return LoadFailed(
                  error: snapshot.error, onRetry: () => setState(_load));
            }
            return DashboardView(
              tasks: _manager.tasks,
              taskIcons: _manager.taskIcons,
              primaryRoles: _manager.primaryRoles,
              otherRoles: _manager.otherRoles,
              otherNames: _manager.members,
              username: _manager.username,
              active: _manager.active,
            );
          },
        );
      },
    );
  }
}
