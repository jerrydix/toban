
import 'package:chores/data/session.dart';
import 'package:chores/widgets/load_failed.dart';
import 'package:chores/widgets/wg_list_tile.dart';
import 'package:flutter/material.dart';
import 'package:chores/l10n/app_localizations.dart';
import '../data/wg_repository.dart';
import '../utils/busy.dart';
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

class WGSelection extends StatefulWidget {
  const WGSelection({super.key});

  @override
  State<StatefulWidget> createState() => _WGSelectionState();
}

class _WGSelectionState extends State<WGSelection> {

  Map<String, int> entries = {};
  bool useWgTemplate = false;
  final _wgNameController = TextEditingController();
  // Held here, not created in build(): a new stream per rebuild would drop
  // the list back to the loading spinner each time.
  final _wgs = WgRepository.watchAll();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _wgNameController.dispose();
    super.dispose();
  }

  Future openLogoutDialog() => showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            AppLocalizations.of(context)!.logout_t,
            style: const TextStyle(fontSize: 20),
          ),
          actions: [
            TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: Text(AppLocalizations.of(context)!.cancel)),
            TextButton(
                onPressed: () {
                  // As in settings: unwind to Wrapper, which shows the login
                  // page once the session is gone.
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  Session.signOut();
                },
                child: Text(AppLocalizations.of(context)!.confirm)),
          ],
        );
      });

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

                    final String? wgID;
                    try {
                      wgID = await runWithSpinner(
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
                    if (wgID == null) {
                      showError(loc.wg_exists);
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
      return StreamBuilder<List<WgEntry>>(
        stream: _wgs,
        builder: (BuildContext context, AsyncSnapshot<List<WgEntry>> snapshot) {
          return Scaffold(
            appBar: AppBar(
              title: Text(AppLocalizations.of(context)!.select_wg),
              actions: <Widget>[
                Container(
                  padding: const EdgeInsets.only(right: 10),
                  child: ElevatedButton(onPressed: () {
                    openLogoutDialog();
                  }, child: Text(AppLocalizations.of(context)!.logout)),
                ),
              ],
            ),
            body: switch (snapshot.data) {
              // No button: the list appears once there is a connection.
              _ when snapshot.hasError => LoadFailed(error: snapshot.error),
              null => const Center(child: CircularProgressIndicator()),
              final wgs => ListView.separated(
                  itemCount: wgs.length,
                  itemBuilder: (BuildContext context, int index) {
                    final wg = wgs[index];
                    return WGListTile(
                      key: ValueKey(wg.id),
                      id: wg.id,
                      name: wg.name,
                      count: wg.count,
                      maxMembers: wg.maxMembers,
                    );
                  },
                  separatorBuilder: (BuildContext context, int index) =>
                      const Divider(
                    indent: 10,
                    endIndent: 10,
                  ),
                ),
            },
            floatingActionButton: FloatingActionButton(
              onPressed: () {
                openNewWGDialog();
              },
              child: const Icon(Icons.add),
            ),
          );
        },
      );
    }
  }
