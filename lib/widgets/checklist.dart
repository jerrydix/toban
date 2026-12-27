import 'package:flutter/material.dart';

typedef ChecklistItem = ({String name, IconData icon, bool done});

class ChecklistPage extends StatefulWidget {
  final String title;
  final List<String> roles;
  final List<ChecklistItem> items;

  const ChecklistPage({super.key, required this.title, required this.roles, required this.items});

  @override
  State<ChecklistPage> createState() => _ChecklistState();
}

class _ChecklistState extends State<ChecklistPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: createRolesText(),
      ),
      body: ListView(
        children: createListTiles(widget.items)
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
