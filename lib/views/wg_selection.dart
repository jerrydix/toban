import 'package:chores/data/backend.dart';
import 'package:chores/data/browser.dart';
import 'package:chores/data/session.dart';
import 'package:flutter/material.dart';
import 'package:chores/l10n/app_localizations.dart';
import '../data/wg_repository.dart';
import '../utils/busy.dart';
import '../widgets/adaptive.dart';
import 'package:week_of_year/date_week_extensions.dart';

/// Default roles & chores seeded into a new WG when "use template" is checked.
List<Map<String, dynamic>> buildTemplateRolesConfig(AppLocalizations loc) {
  Map<String, dynamic> task(String name, IconData icon) => {
        "name": name,
        "codePoint": icon.codePoint,
        "fontFamily": icon.fontFamily,
      };
  Map<String, dynamic> role(
          String name, IconData icon, List<Map<String, dynamic>> tasks) =>
      {
        "name": name,
        "iconCodePoint": icon.codePoint,
        "iconFontFamily": icon.fontFamily,
        "tasks": tasks,
      };

  return [
    role(loc.garbage, Icons.delete, [
      task(loc.g100plastic, Icons.recycling),
      task(loc.g101residual, Icons.delete_outline),
      task(loc.g102organic, Icons.compost),
      task(loc.g103paper, Icons.newspaper),
      task(loc.g104glass, Icons.wine_bar),
      task(loc.g105bottles, Icons.local_drink),
    ]),
    role(loc.bathroom, Icons.bathtub, [
      task(loc.b206mirrors, Icons.cleaning_services),
      task(loc.b207sink, Icons.wash),
      task(loc.b208bath, Icons.bathtub),
      task(loc.b209toilet, Icons.wc),
      task(loc.b210dust, Icons.cleaning_services),
      task(loc.b211carpet, Icons.layers),
      task(loc.b212towel, Icons.dry_cleaning),
      task(loc.b213b_waste, Icons.delete_outline),
    ]),
    role(loc.kitchen, Icons.countertops, [
      task(loc.b314surfaces, Icons.cleaning_services),
      task(loc.b315stove, Icons.microwave),
      task(loc.b316fridge, Icons.kitchen),
      task(loc.b317cloths, Icons.local_laundry_service),
    ]),
    role(loc.vacuum, Icons.cleaning_services, [
      task(loc.b418v_kitchen, Icons.countertops),
      task(loc.b419v_bath, Icons.bathtub),
      task(loc.b420v_living, Icons.weekend),
      task(loc.b421v_stairs, Icons.stairs),
      task(loc.b422v_corridor, Icons.meeting_room),
      task(loc.b423wipe, Icons.water_drop),
    ]),
  ];
}

/// For somebody who does not live anywhere yet: join a WG with a code, or create
/// one.
class WGSelection extends StatefulWidget {
  const WGSelection({super.key});

  @override
  State<StatefulWidget> createState() => _WGSelectionState();
}

class _WGSelectionState extends State<WGSelection> {
  bool useWgTemplate = false;
  final _wgNameController = TextEditingController();
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    final invite = openedInvite;
    if (invite == null) return;
    openedInvite = null;
    _code.text = readableCode(invite);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _join();
    });
  }

  @override
  void dispose() {
    _wgNameController.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final loc = AppLocalizations.of(context)!;
    final showError = messageTo(context);
    try {
      final code = inviteCodeIn(await scanInvite(pb.buildURL('/')));
      if (code == null || !mounted) return;
      _code.text = readableCode(code);
      await _join();
    } on SignInCancelled {
      return;
    } catch (e) {
      debugPrint('Scanning an invite failed: $e');
      showError(loc.something_wrong);
    }
  }

  /// Says where the code leads, and moves in if the user wants that. Wrapper
  /// follows the session, which then has a WG, and replaces this page.
  Future<void> _join() async {
    final code = inviteCodeIn(_code.text);
    if (code == null) return;
    final loc = AppLocalizations.of(context)!;
    final showError = messageTo(context);
    FocusScope.of(context).unfocus();
    try {
      final name =
          await runWithSpinner(context, () => WgRepository.lookUp(code));
      if (!mounted) return;
      if (!await confirm(context, title: loc.join_t(name), action: loc.join)) {
        return;
      }
      if (!mounted) return;
      await runWithSpinner(context, () => WgRepository.join(code));
    } on InviteRefusal catch (refusal) {
      showError(switch (refusal) {
        InviteRefusal.full => loc.wg_full,
        InviteRefusal.missing => loc.invite_invalid,
      });
    } catch (e) {
      debugPrint('Joining the WG failed: $e');
      showError(isUnreachable(e) ? loc.no_connection : loc.something_wrong);
    }
  }

  Future<void> _logout() async {
    final loc = AppLocalizations.of(context)!;
    if (!await confirm(context, title: loc.logout_t) || !mounted) return;
    // As in settings: unwind to Wrapper, which shows the login page once the
    // session is gone.
    Navigator.of(context).popUntil((route) => route.isFirst);
    Session.signOut();
  }

  Future openNewWGDialog() {
    return showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: Text(
              AppLocalizations.of(context)!.new_wg,
              style: const TextStyle(fontSize: 20),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _wgNameController,
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.wg_name,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                StatefulBuilder(
                  builder: (context, setState) {
                    return CheckboxListTile(
                      title: Text(AppLocalizations.of(context)!.wg_use_template),
                      //contentPadding: const EdgeInsets.all(5),
                      checkboxShape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      value: useWgTemplate,
                      onChanged: (var value) {
                        setState(() {
                          useWgTemplate = value!;
                        });
                      },
                    );
                  }
                )
              ],

            ),
            actions: [
              TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: Text(AppLocalizations.of(context)!.cancel)),
              TextButton(
                  onPressed: () async {
                    final loc = AppLocalizations.of(context)!;
                    final wgName = _wgNameController.text.trim();
                    if (wgName.isEmpty) return;

                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    void showError(String message) =>
                        messenger.showSnackBar(SnackBar(
                          content: Text(message),
                          duration: const Duration(seconds: 2),
                        ));

                    try {
                      await runWithSpinner(
                          context,
                          () => WgRepository.create(
                                name: wgName,
                                week: DateTime.now().weekOfYear,
                                roles: useWgTemplate
                                    ? buildTemplateRolesConfig(loc)
                                    : const [],
                              ));
                    } catch (e) {
                      debugPrint('Creating the WG failed: $e');
                      showError(loc.something_wrong);
                      return;
                    }

                    // Close this dialog and stop there: Wrapper sees the new WG
                    // in the session and routes to NavBar itself.
                    navigator.popUntil((route) => route.isFirst);
                  },
                  child: Text(AppLocalizations.of(context)!.confirm)),
            ],
          );
        });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    const wide = Size(double.infinity, 45);
    return Scaffold(
      appBar: pageBar(
        context,
        title: Text(loc.join_wg),
        actions: [
          BarButton.text(label: loc.logout, onPressed: _logout, raised: true),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            padding: const EdgeInsets.all(15),
            child: Column(
              children: [
                Icon(Icons.home_outlined, size: 56, color: colors.primary),
                const SizedBox(height: 16),
                Text(loc.join_hint, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                TextField(
                  controller: _code,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, letterSpacing: 2),
                  onSubmitted: (_) => _join(),
                  decoration: InputDecoration(
                    labelText: loc.invite_code,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                MainButton(label: loc.join, onPressed: _join),
                if (canScan) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _scan,
                    style: OutlinedButton.styleFrom(minimumSize: wide),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(loc.scan_qr),
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Divider(),
                ),
                OutlinedButton.icon(
                  onPressed: openNewWGDialog,
                  style: OutlinedButton.styleFrom(minimumSize: wide),
                  icon: const Icon(Icons.add),
                  label: Text(loc.new_wg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
