import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfClasseScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const ProfClasseScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<ProfClasseScreen> createState() => _ProfClasseScreenState();
}

class _ProfClasseScreenState extends State<ProfClasseScreen> {
  List<Map<String, dynamic>> classes = [];
  List<Map<String, dynamic>> enseignants = [];
  List<Map<String, dynamic>> etablissements = [];
  Map<String, List<String>> profsParClasse = {};
  Map<String, String> principalParClasse = {};
  String? etablissementId;
  String? anneeId;
  bool loading = true;

  String nomEns(String id) {
    for (final e in enseignants) {
      if (e['id'] == id) return '${e['nom']} ${e['prenom'] ?? ''}'.trim();
    }
    return '';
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
      classes = List<Map<String, dynamic>>.from(await client
          .from('classes').select('id, nom, niveau').eq('etablissement_id', etablissementId!).order('nom'));
      enseignants = List<Map<String, dynamic>>.from(await client
          .from('enseignants').select('id, nom, prenom').eq('etablissement_id', etablissementId!).order('nom'));
      profsParClasse = {};
      principalParClasse = {};
      if (anneeId != null && classes.isNotEmpty) {
        final ids = classes.map((c) => c['id']).toList();
        final affectations = await client.from('prof_matiere')
            .select('classe_id, enseignant_id').eq('annee_id', anneeId!).inFilter('classe_id', ids);
        for (final a in affectations) {
          final liste = profsParClasse.putIfAbsent(a['classe_id'], () => []);
          if (!liste.contains(a['enseignant_id'])) liste.add(a['enseignant_id']);
        }
        final principaux = await client.from('prof_classe')
            .select().eq('annee_id', anneeId!).inFilter('classe_id', ids);
        for (final p in principaux) {
          principalParClasse[p['classe_id']] = p['enseignant_id'];
        }
      }
    }
    if (!mounted) return;
    setState(() => loading = false);
  }

  Future<void> _choisir(Map<String, dynamic> classe, String? enseignantId) async {
    if (anneeId == null) return;
    final client = Supabase.instance.client;
    try {
      if (enseignantId == null) {
        await client.from('prof_classe').delete()
            .eq('classe_id', classe['id']).eq('annee_id', anneeId!);
        principalParClasse.remove(classe['id']);
      } else {
        await client.from('prof_classe').upsert(
          {'classe_id': classe['id'], 'enseignant_id': enseignantId, 'annee_id': anneeId},
          onConflict: 'classe_id,annee_id',
        );
        principalParClasse[classe['id']] = enseignantId;
      }
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${classe['nom']} : professeur principal enregistré')),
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
      appBar: AppBar(title: const Text('Professeur principal')),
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
                    child: ListView(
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
                                if ((profsParClasse[c['id']] ?? []).isEmpty)
                                  const Text("Aucun professeur affecté à cette classe. Fais d'abord les affectations dans Paramètre → Professeurs.")
                                else
                                  DropdownButtonFormField<String?>(
                                    initialValue: principalParClasse[c['id']],
                                    decoration: const InputDecoration(labelText: 'Professeur principal', border: OutlineInputBorder()),
                                    items: [
                                      const DropdownMenuItem<String?>(value: null, child: Text('— Aucun —')),
                                      for (final id in profsParClasse[c['id']]!)
                                        DropdownMenuItem<String?>(value: id, child: Text(nomEns(id))),
                                    ],
                                    onChanged: (v) => _choisir(c, v),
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
