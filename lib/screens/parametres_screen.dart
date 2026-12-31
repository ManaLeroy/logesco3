
import 'package:flutter/material.dart';
import 'utilisateurs_screen.dart';
import 'matieres_grille_screen.dart';
import 'enseignants_screen.dart';
import 'options_classe_screen.dart';
import 'prof_matiere_screen.dart';
import 'prof_classe_screen.dart';

class ParametresScreen extends StatelessWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const ParametresScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});

  @override
  Widget build(BuildContext context) {
    void ouvrir(Widget ecran) => Navigator.push(context, MaterialPageRoute(builder: (_) => ecran));
    final rubriques = <(IconData, String, String, VoidCallback?)>[
      (Icons.manage_accounts, 'Utilisateurs', 'Comptes et rôles',
          () => ouvrir(UtilisateursScreen(superviseur: superviseur))),
      (Icons.menu_book, 'Matières', 'Matières et coefficients de chaque niveau',
          () => ouvrir(MatieresGrilleScreen(superviseur: superviseur, etablissementNom: etablissementNom))),
      (Icons.translate, 'Options par classe', 'Langue choisie par chaque classe',
          () => ouvrir(OptionsClasseScreen(superviseur: superviseur, etablissementNom: etablissementNom, anneeScolaire: anneeScolaire))),
      (Icons.star, 'Professeur principal', 'Un par classe, parmi les enseignants de la classe',
          () => ouvrir(ProfClasseScreen(superviseur: superviseur, etablissementNom: etablissementNom, anneeScolaire: anneeScolaire))),
      (Icons.person, 'Professeurs', 'Affectations : classes et matières de chaque professeur',
          () => ouvrir(ProfMatiereScreen(superviseur: superviseur, etablissementNom: etablissementNom, anneeScolaire: anneeScolaire))),
    ];
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Paramètre')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final (icon, titre, sousTitre, action) in rubriques)
                Card(
                  elevation: 0,
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: const Color(0xFF1565C0), child: Icon(icon, color: Colors.white)),
                    title: Text(titre, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(sousTitre),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: action ?? () => ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$titre : bientôt disponible'))),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
