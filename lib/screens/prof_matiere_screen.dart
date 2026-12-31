import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfMatiereScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const ProfMatiereScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<ProfMatiereScreen> createState() => _ProfMatiereScreenState();
}

class _ProfMatiereScreenState extends State<ProfMatiereScreen> {
  List<Map<String, dynamic>> enseignants = [];
  List<Map<String, dynamic>> classes = [];
  List<Map<String, dynamic>> matieres = [];
  List<Map<String, dynamic>> grille = [];
  List<Map<String, dynamic>> options = [];
  List<Map<String, dynamic>> affectations = [];
  List<Map<String, dynamic>> etablissements = [];
  String? etablissementId;
  String? enseignantId;
  String? anneeId;
  bool loading = true;

  String nomEns(Map<String, dynamic> e) => '${e['nom']} ${e['prenom'] ?? ''}'.trim();
  Map<String, dynamic>? parId(List<Map<String, dynamic>> l, String? id) {
    for (final x in l) {
      if (x['id'] == id) return x;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = Supabase.instance.client;
    final e = await client.from('etablissements').select('id, nom').order('nom');
    etablissements = List<Map<String, dynamic>>.from(e);
    if (etablissementId == null) {
      for (final x in etablissements) {
        if (x['nom'] == widget.etablissementNom) etablissementId = x['id'];
      }
      etablissementId ??= etablissements.isNotEmpty ? etablissements.first['id'] : null;
    }
    final annee = await client.from('annees_scolaires').select('id').eq('libelle', widget.anneeScolaire).maybeSingle();
    anneeId = annee?['id'];
    if (etablissementId != null) {
      enseignants = List<Map<String, dynamic>>.from(await client
          .from('enseignants').select('id, nom, prenom').eq('etablissement_id', etablissementId!).order('nom'));
      classes = List<Map<String, dynamic>>.from(await client
          .from('classes').select('id, nom, niveau').eq('etablissement_id', etablissementId!).order('nom'));
      matieres = List<Map<String, dynamic>>.from(await client
          .from('matieres').select('id, nom, parent_id, groupe_option').eq('etablissement_id', etablissementId!).order('nom'));
      grille = List<Map<String, dynamic>>.from(await client
          .from('classe_matieres').select('niveau, matiere_id').eq('etablissement_id', etablissementId!));
      options = anneeId == null
          ? []
          : List<Map<String, dynamic>>.from(await client
              .from('classe_options').select().eq('annee_id', anneeId!)
              .inFilter('classe_id', classes.map((c) => c['id']).toList()));
      if (enseignantId == null || parId(enseignants, enseignantId) == null) {
        enseignantId = enseignants.isNotEmpty ? enseignants.first['id'] : null;
      }
      await _loadAffectations();
    }
    if (!mounted) return;
    setState(() => loading = false);
  }

  Future<void> _loadAffectations() async {
    if (enseignantId == null || anneeId == null) {
      affectations = [];
      return;
    }
    affectations = List<Map<String, dynamic>>.from(await Supabase.instance.client
        .from('prof_matiere').select()
        .eq('enseignant_id', enseignantId!)
        .eq('annee_id', anneeId!));
  }

  List<Map<String, dynamic>> matieresDeLaClasse(Map<String, dynamic> classe) {
    final idsGrille = {
      for (final g in grille)
        if (g['niveau'] == classe['niveau']) g['matiere_id'] as String
    };
    final choixOptions = {
      for (final o in options)
        if (o['classe_id'] == classe['id']) o['matiere_id'] as String
    };
    final resultat = <String, Map<String, dynamic>>{};
    for (final m in matieres) {
      if (!idsGrille.contains(m['id'])) continue;
      final groupe = '${m['groupe_option'] ?? ''}'.trim();
      if (groupe.isNotEmpty && !choixOptions.contains(m['id'])) continue;
      final parent = parId(matieres, m['parent_id']);
      final cible = parent ?? m;
      resultat[cible['id']] = cible;
    }
    return resultat.values.toList()..sort((a, b) => '${a['nom']}'.compareTo('${b['nom']}'));
  }

  Future<void> _ajouter() async {
    if (enseignantId == null || anneeId == null || classes.isEmpty) return;
    String? classeId = classes.first['id'];
    String? matiereId;
    final heures = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final classe = parId(classes, classeId)!;
          final choix = matieresDeLaClasse(classe);
          if (matiereId == null || parId(choix, matiereId) == null) {
            matiereId = choix.isNotEmpty ? choix.first['id'] : null;
          }
          return AlertDialog(
            title: const Text('Nouvelle affectation'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: classeId,
                decoration: const InputDecoration(labelText: 'Classe', border: OutlineInputBorder()),
                items: [for (final c in classes) DropdownMenuItem(value: c['id'] as String, child: Text('${c['nom']} (${c['niveau']})'))],
                onChanged: (v) => setLocal(() { classeId = v; matiereId = null; }),
              ),
              const SizedBox(height: 12),
              if (choix.isEmpty)
                const Text("Aucune matière dans la grille de ce niveau. Remplis d'abord Paramètre → Matières.")
              else
                DropdownButtonFormField<String>(
                  initialValue: matiereId,
                  decoration: const InputDecoration(labelText: 'Matière', border: OutlineInputBorder()),
                  items: [for (final m in choix) DropdownMenuItem(value: m['id'] as String, child: Text(m['nom']))],
                  onChanged: (v) => setLocal(() => matiereId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: heures,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Heures par semaine', border: OutlineInputBorder()),
              ),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
            ],
          );
        },
      ),
    );
    if (ok != true || classeId == null || matiereId == null) return;
    try {
      await Supabase.instance.client.from('prof_matiere').insert({
        'enseignant_id': enseignantId,
        'matiere_id': matiereId,
        'classe_id': classeId,
        'annee_id': anneeId,
        'heures_semaine': num.tryParse(heures.text.replaceAll(',', '.')),
      });
      await _loadAffectations();
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _supprimer(Map<String, dynamic> a) async {
    await Supabase.instance.client.from('prof_matiere').delete().eq('id', a['id']);
    await _loadAffectations();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Professeurs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouter,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle affectation'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(children: [
                      if (widget.superviseur) ...[
                        DropdownButtonFormField<String>(
                          initialValue: etablissementId,
                          decoration: const InputDecoration(labelText: 'Établissement', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                          items: [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                          onChanged: (v) async {
                            setState(() { etablissementId = v; enseignantId = null; loading = true; });
                            await _load();
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      DropdownButtonFormField<String>(
                        initialValue: enseignantId,
                        decoration: const InputDecoration(labelText: 'Professeur', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                        items: [for (final e in enseignants) DropdownMenuItem(value: e['id'] as String, child: Text(nomEns(e)))],
                        onChanged: (v) async {
                          setState(() { enseignantId = v; loading = true; });
                          await _loadAffectations();
                          if (mounted) setState(() => loading = false);
                        },
                      ),
                    ]),
                  ),
                  Expanded(
                    child: affectations.isEmpty
                        ? const Center(child: Text('Aucune affectation pour ce professeur'))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                            children: [
                              for (final a in affectations)
                                Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                                  child: ListTile(
                                    leading: const CircleAvatar(backgroundColor: Color(0xFF1565C0), child: Icon(Icons.school, color: Colors.white)),
                                    title: Text('${parId(matieres, a['matiere_id'])?['nom'] ?? ''} — ${parId(classes, a['classe_id'])?['nom'] ?? ''}',
                                        style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: a['heures_semaine'] == null ? null : Text('${a['heures_semaine']} h / semaine'),
                                    trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _supprimer(a)),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ]),
              ),
            ),
    );
  }
}
