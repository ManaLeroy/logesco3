import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OptionsClasseScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const OptionsClasseScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<OptionsClasseScreen> createState() => _OptionsClasseScreenState();
}

class _OptionsClasseScreenState extends State<OptionsClasseScreen> {
  List<Map<String, dynamic>> classes = [];
  List<Map<String, dynamic>> etablissements = [];
  Map<String, List<Map<String, dynamic>>> groupes = {};
  Map<String, String> choix = {};
  String? etablissementId;
  String? anneeId;
  bool loading = true;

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
      classes = List<Map<String, dynamic>>.from(await client
          .from('classes').select('id, nom, niveau').eq('etablissement_id', etablissementId!).order('nom'));
      final matieres = await client
          .from('matieres').select('id, nom, groupe_option')
          .eq('etablissement_id', etablissementId!)
          .not('groupe_option', 'is', null)
          .order('nom');
      groupes = {};
      for (final m in matieres) {
        final g = '${m['groupe_option']}'.trim();
        if (g.isNotEmpty) groupes.putIfAbsent(g, () => []).add(Map<String, dynamic>.from(m));
      }
      choix = {};
      if (anneeId != null && classes.isNotEmpty) {
        final rows = await client.from('classe_options').select()
            .eq('annee_id', anneeId!)
            .inFilter('classe_id', classes.map((c) => c['id']).toList());
        for (final r in rows) {
          choix['${r['classe_id']}|${r['groupe_option']}'] = r['matiere_id'];
        }
      }
    }
    if (!mounted) return;
    setState(() => loading = false);
  }

  Future<void> _choisir(Map<String, dynamic> classe, String groupe, String? matiereId) async {
    if (anneeId == null) return;
    final client = Supabase.instance.client;
    try {
      if (matiereId == null) {
        await client.from('classe_options').delete()
            .eq('classe_id', classe['id']).eq('groupe_option', groupe).eq('annee_id', anneeId!);
        choix.remove('${classe['id']}|$groupe');
      } else {
        await client.from('classe_options').upsert(
          {'classe_id': classe['id'], 'groupe_option': groupe, 'matiere_id': matiereId, 'annee_id': anneeId},
          onConflict: 'classe_id,groupe_option,annee_id',
        );
        choix['${classe['id']}|$groupe'] = matiereId;
      }
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${classe['nom']} : choix enregistré')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Options par classe')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  if (widget.superviseur)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: DropdownButtonFormField<String>(
                        initialValue: etablissementId,
                        decoration: const InputDecoration(labelText: 'Établissement', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                        items: [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                        onChanged: (v) async {
                          setState(() { etablissementId = v; loading = true; });
                          await _load();
                        },
                      ),
                    ),
                  Expanded(
                    child: groupes.isEmpty
                        ? const Center(child: Text("Aucun groupe d'option : mets un groupe, par exemple Langue Vivante 2, sur les matières concernées"))
                        : ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              for (final c in classes)
                                Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${c['nom']}  (${c['niveau']})',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                      const SizedBox(height: 8),
                                      for (final g in groupes.keys)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 8),
                                          child: DropdownButtonFormField<String?>(
                                            initialValue: choix['${c['id']}|$g'],
                                            decoration: InputDecoration(labelText: g, border: const OutlineInputBorder()),
                                            items: [
                                              const DropdownMenuItem<String?>(value: null, child: Text('— Aucune —')),
                                              for (final m in groupes[g]!)
                                                DropdownMenuItem<String?>(value: m['id'] as String, child: Text(m['nom'])),
                                            ],
                                            onChanged: (v) => _choisir(c, g, v),
                                          ),
                                        ),
                                    ]),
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
