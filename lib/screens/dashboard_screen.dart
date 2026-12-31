import 'package:flutter/material.dart';
import 'etablissements_screen.dart';
import 'utilisateurs_screen.dart';
import 'classes_screen.dart';
import 'eleves_screen.dart';
import 'matieres_screen.dart';
import 'enseignants_screen.dart';
import 'parametres_screen.dart';
import 'competences_screen.dart';
import 'notes_screen.dart';
import 'syntheses_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardScreen extends StatelessWidget {
  final String modeLabel;
  final String anneeScolaire;
  final String etablissement;
  final String utilisateur;
  const DashboardScreen({super.key, required this.modeLabel, required this.anneeScolaire, required this.etablissement, required this.utilisateur});

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.apartment, 'Établissements'),
      (Icons.meeting_room, 'Classes'),
      (Icons.groups, 'Élèves'),
      (Icons.menu_book, 'Matières'), (Icons.workspace_premium, 'Compétences'),
      (Icons.edit_note, 'Saisie des notes'),
      (Icons.description, 'Synthèses'),
      (Icons.person, 'Enseignants'),
      (Icons.gavel, 'Discipline'),
      (Icons.schedule, 'Emploi du temps'),
      (Icons.manage_accounts, 'Paramètre'), (Icons.bar_chart, 'Statistiques'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(etablissement, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async { await Supabase.instance.client.auth.signOut(); if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst); },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(anneeScolaire, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Text(utilisateur, style: const TextStyle(fontSize: 14, color: Colors.grey)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780, maxHeight: 540),
                  child: LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth > 1000 ? 3 : (c.maxWidth > 600 ? 3 : 2);
                  final rows = (items.length / cols).ceil();
                  const spacing = 12.0;
                  final w = (c.maxWidth - spacing * (cols - 1)) / cols;
                  final h = (c.maxHeight - spacing * (rows - 1)) / rows;
                  return GridView.count(
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: cols,
                    mainAxisSpacing: spacing,
                    crossAxisSpacing: spacing,
                    childAspectRatio: w / h,
                    children: [
                      for (final (icon, label) in items)
                        Card(
                          child: InkWell(
                            onTap: () {
                              if (label == 'Établissements') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => EtablissementsScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement)));
                              } else if (label == 'Classes') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => ClassesScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement)));
                              } else if (label == 'Élèves') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => ElevesScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement, anneeScolaire: anneeScolaire)));
                              } else if (label == 'Saisie des notes') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => NotesScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement, anneeScolaire: anneeScolaire)));
                              } else if (label == 'Synthèses') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => SynthesesScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement, anneeScolaire: anneeScolaire)));
                              } else if (label == 'Compétences') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => CompetencesScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement)));
                              } else if (label == 'Matières') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => MatieresScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement)));
                              } else if (label == 'Enseignants') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => EnseignantsScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement)));
                              } else if (label == 'Paramètre') {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => ParametresScreen(superviseur: modeLabel == 'Superviseur', etablissementNom: etablissement, anneeScolaire: anneeScolaire)));
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$label : bientôt disponible')),
                                );
                              }
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(icon, size: 44, color: const Color(0xFF1565C0)),
                                const SizedBox(height: 2),
                                Text(label, textAlign: TextAlign.center),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
