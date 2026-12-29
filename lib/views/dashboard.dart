import 'dart:async';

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
  late final StreamSubscription<void> _following;

  @override
  void initState() {
    super.initState();
    // For all pages: this one is there for as long as the user lives in the WG.
    _following = _manager.follow();
  }

  @override
  void dispose() {
    _following.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _manager,
      builder: (context, child) {
        // Nothing has been loaded yet. Later on the DashboardView stays while
        // something is loading.
        if (_manager.memberCount == -1) {
          final error = _manager.loadError;
          return error == null
              ? const Center(child: CircularProgressIndicator())
              : LoadFailed(error: error, onRetry: _manager.retry);
        }
        return DashboardView(
          tasks: _manager.tasks,
          taskIcons: _manager.taskIcons,
          primaryRoles: _manager.primaryRoles,
          otherRoles: _manager.otherRoles,
          otherNames: _manager.members,
          otherUids: _manager.memberUids,
          username: _manager.username,
          active: _manager.active,
          livesAlone: _manager.livesAlone,
        );
      },
    );
  }
}
