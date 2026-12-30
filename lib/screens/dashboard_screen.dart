import 'package:flutter/material.dart';

class DashboardScreen extends StatelessWidget {
  final String modeLabel;
  final String anneeScolaire;
  final String etablissement;
  const DashboardScreen({super.key, required this.modeLabel, required this.anneeScolaire, required this.etablissement});

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.apartment, 'Établissements'),
      (Icons.meeting_room, 'Classes'),
      (Icons.groups, 'Élèves'),
      (Icons.menu_book, 'Matières'),
      (Icons.edit_note, 'Saisie des notes'),
      (Icons.description, 'Bulletins'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('LoGeSco 3.0'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings, size: 36),
                title: Text(modeLabel),
                subtitle: Text('$etablissement\nAnnée scolaire $anneeScolaire'),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: [
                  for (final (icon, label) in items)
                    Card(
                      child: InkWell(
                        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$label : bientôt disponible')),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(icon, size: 44, color: const Color(0xFF1565C0)),
                            const SizedBox(height: 10),
                            Text(label, textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
