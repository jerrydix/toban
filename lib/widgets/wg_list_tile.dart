import 'package:flutter/material.dart';

import '../data/wg_repository.dart';
import '../l10n/app_localizations.dart';
import 'ring.dart';

class WGListTile extends StatefulWidget {
  final String name;
  final int count;
  final int maxMembers;
  final String id;

  const WGListTile(
      {super.key,
      required this.name,
      required this.count,
      required this.maxMembers,
      required this.id});

  @override
  State<StatefulWidget> createState() => _WGListTileState();
}

class _WGListTileState extends State<WGListTile> {
  bool _joining = false;

  Future<void> _join() async {
    if (_joining) return;

    setState(() => _joining = true);
    // null: the join itself failed, e.g. without a connection.
    JoinResult? result;
    try {
      result = await WgRepository.join(widget.id);
    } catch (e) {
      debugPrint('Joining WG failed: $e');
    }
    if (!mounted) return;
    setState(() => _joining = false);

    if (result != JoinResult.joined) {
      final loc = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          switch (result) {
            JoinResult.full => loc.wg_full,
            JoinResult.missing => loc.wg_gone,
            _ => loc.something_wrong,
          },
        ),
        duration: const Duration(seconds: 2),
      ));
      return;
    }

    // Nothing to navigate: Wrapper follows the session, which now has a WG, and
    // replaces WGSelection with NavBar.
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(
        widget.name,
        style: const TextStyle(fontSize: 20),
      ),
      enableFeedback: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Ring(
            value: widget.count,
            max: widget.maxMembers,
            size: 35,
            strokeWidth: 3,
            color: Theme.of(context).colorScheme.primary,
            // Not red: that is the colour of the ones with room left.
            fullColor: Theme.of(context).colorScheme.outline,
            backColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
          const SizedBox(
            width: 15,
          ),
          ElevatedButton(
            // The capacity check that matters happens on the server; this only
            // keeps a full WG from looking tappable.
            onPressed:
                _joining || widget.count >= widget.maxMembers ? null : _join,
            child: _joining
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right_rounded),
          )
        ],
      ),
    );
  }
}
