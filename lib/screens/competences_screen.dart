import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CompetencesScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  const CompetencesScreen({super.key, required this.superviseur, required this.etablissementNom});
  @override
  State<CompetencesScreen> createState() => _CompetencesScreenState();
}

class _CompetencesScreenState extends State<CompetencesScreen> {
  List<Map<String, dynamic>> matieres = [];
  List<Map<String, dynamic>> competences = [];
  List<Map<String, dynamic>> etablissements = [];
  List<String> niveaux = [];
  String? etablissementId;
  String? niveau;
  String? matiereId;
  int trimestre = 1;
  bool loading = true;

  String libelleMatiere(Map<String, dynamic> m) {
    if (m['parent_id'] == null) return m['nom'];
    for (final p in matieres) {
      if (p['id'] == m['parent_id']) return '${p['nom']} > ${m['nom']}';
    }
    return m['nom'];
  }

  List<Map<String, dynamic>> get matieresTriees {
    final parentes = matieres.where((m) => m['parent_id'] == null).toList();
    final resultat = <Map<String, dynamic>>[];
    for (final p in parentes) {
      resultat.add(p);
      resultat.addAll(matieres.where((m) => m['parent_id'] == p['id']));
    }
    return resultat;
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
    if (etablissementId != null) {
      matieres = List<Map<String, dynamic>>.from(await client
          .from('matieres').select('id, nom, parent_id').eq('etablissement_id', etablissementId!).order('nom'));
      final classes = await client.from('classes').select('niveau').eq('etablissement_id', etablissementId!);
      niveaux = {for (final c in classes) '${c['niveau']}'}.toList()..sort();
      if (niveau == null || !niveaux.contains(niveau)) {
        niveau = niveaux.isNotEmpty ? niveaux.first : null;
      }
      if (matiereId == null || !matieres.any((m) => m['id'] == matiereId)) {
        matiereId = matieresTriees.isNotEmpty ? matieresTriees.first['id'] : null;
      }
      await _loadCompetences();
    }
    if (!mounted) return;
    setState(() => loading = false);
  }

  Future<void> _loadCompetences() async {
    if (matiereId == null || niveau == null) {
      competences = [];
      return;
    }
    competences = List<Map<String, dynamic>>.from(await Supabase.instance.client
        .from('competences').select()
        .eq('matiere_id', matiereId!)
        .eq('niveau', niveau!)
        .eq('trimestre', trimestre)
        .order('ordre')
        .order('created_at'));
  }

  Future<void> _recharger() async {
    setState(() => loading = true);
    await _loadCompetences();
    if (mounted) setState(() => loading = false);
  }

  Future<void> _formulaire([Map<String, dynamic>? competence]) async {
    if (matiereId == null || niveau == null) return;
    final libelle = TextEditingController(text: competence?['libelle'] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(competence == null ? 'Nouvelle compétence' : 'Modifier la compétence'),
        content: TextField(
          controller: libelle,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Compétence',
            hintText: 'Ex : Rédiger un texte narratif',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true || libelle.text.trim().isEmpty) return;
    final client = Supabase.instance.client;
    try {
      if (competence == null) {
        await client.from('competences').insert({
          'matiere_id': matiereId,
          'niveau': niveau,
          'trimestre': trimestre,
          'libelle': libelle.text.trim(),
          'ordre': competences.length + 1,
        });
      } else {
        await client.from('competences').update({'libelle': libelle.text.trim()}).eq('id', competence['id']);
      }
      _recharger();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _supprimer(Map<String, dynamic> competence) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la compétence ?'),
        content: Text(competence['libelle']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await Supabase.instance.client.from('competences').delete().eq('id', competence['id']);
    _recharger();
  }

  Widget _menu<T>(String label, T? valeur, List<DropdownMenuItem<T>> items, ValueChanged<T?> onChanged) {
    return DropdownButtonFormField<T>(
      initialValue: valeur,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, filled: true, fillColor: Colors.white, border: const OutlineInputBorder()),
      items: items,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Compétences')),
      floatingActionButton: competences.isEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _formulaire(),
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle compétence'),
            )
          : FloatingActionButton.extended(
              onPressed: () => _formulaire(competences.first),
              icon: const Icon(Icons.edit),
              label: const Text('Modifier la compétence'),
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
                        _menu<String>('Établissement', etablissementId,
                            [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                            (v) async {
                              setState(() { etablissementId = v; niveau = null; matiereId = null; loading = true; });
                              await _load();
                            }),
                        const SizedBox(height: 12),
                      ],
                      Row(children: [
                        Expanded(child: _menu<String>('Niveau', niveau,
                            [for (final n in niveaux) DropdownMenuItem(value: n, child: Text(n))],
                            (v) { setState(() => niveau = v); _recharger(); })),
                        const SizedBox(width: 12),
                        Expanded(child: _menu<int>('Trimestre', trimestre,
                            [for (final t in [1, 2, 3]) DropdownMenuItem(value: t, child: Text('Trimestre $t'))],
                            (v) { setState(() => trimestre = v ?? 1); _recharger(); })),
                      ]),
                      const SizedBox(height: 12),
                      _menu<String>('Matière ou sous-matière', matiereId,
                          [for (final m in matieresTriees) DropdownMenuItem(value: m['id'] as String, child: Text(libelleMatiere(m)))],
                          (v) { setState(() => matiereId = v); _recharger(); }),
                    ]),
                  ),
                  Expanded(
                    child: competences.isEmpty
                        ? const Center(child: Text('Aucune compétence pour ce niveau, ce trimestre et cette matière.\nUne seule compétence est autorisée par combinaison.'))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                            children: [
                              for (var i = 0; i < competences.length; i++)
                                Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: const Color(0xFF1565C0),
                                      child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    ),
                                    title: Text(competences[i]['libelle']),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                                      onPressed: () => _supprimer(competences[i]),
                                    ),
                                    onTap: () => _formulaire(competences[i]),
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
