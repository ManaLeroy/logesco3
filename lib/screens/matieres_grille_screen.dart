import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class MatieresGrilleScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  const MatieresGrilleScreen({super.key, required this.superviseur, required this.etablissementNom});
  @override
  State<MatieresGrilleScreen> createState() => _MatieresGrilleScreenState();
}

class _MatieresGrilleScreenState extends State<MatieresGrilleScreen> {
  List<Map<String, dynamic>> matieres = [];
  List<Map<String, dynamic>> etablissements = [];
  List<String> niveaux = [];
  String? etablissementId;
  String? niveau;
  bool loading = true;
  bool saving = false;
  final Set<String> cochees = {};
  final Map<String, TextEditingController> coefs = {};

  List<Map<String, dynamic>> get parentes => matieres.where((m) => m['parent_id'] == null).toList();
  List<Map<String, dynamic>> enfants(String id) => matieres.where((m) => m['parent_id'] == id).toList();
  String fmt(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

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
      matieres = List<Map<String, dynamic>>.from(
          await client.from('matieres').select().eq('etablissement_id', etablissementId!).order('nom'));
      final classes = await client.from('classes').select('niveau').eq('etablissement_id', etablissementId!);
      niveaux = {for (final c in classes) '${c['niveau']}'}.toList()..sort();
      if (niveau == null || !niveaux.contains(niveau)) {
        niveau = niveaux.isNotEmpty ? niveaux.first : null;
      }
      await _loadGrille();
    }
    if (!mounted) return;
    setState(() => loading = false);
  }

  Future<void> _loadGrille() async {
    cochees.clear();
    coefs.clear();
    if (etablissementId == null || niveau == null) return;
    final rows = await Supabase.instance.client
        .from('classe_matieres')
        .select()
        .eq('etablissement_id', etablissementId!)
        .eq('niveau', niveau!);
    for (final r in rows) {
      cochees.add(r['matiere_id']);
      coefs[r['matiere_id']] = TextEditingController(text: fmt(r['coefficient'] as num));
    }
  }

  TextEditingController _coef(String id) => coefs.putIfAbsent(id, () => TextEditingController(text: '1'));

  num _totalParent(Map<String, dynamic> p) {
    num total = 0;
    for (final s in enfants(p['id'])) {
      if (cochees.contains(s['id'])) {
        total += num.tryParse(_coef(s['id']).text.replaceAll(',', '.')) ?? 0;
      }
    }
    return total;
  }

  Future<void> _enregistrer() async {
    if (etablissementId == null || niveau == null) return;
    setState(() => saving = true);
    final client = Supabase.instance.client;
    try {
      await client.from('classe_matieres').delete().eq('etablissement_id', etablissementId!).eq('niveau', niveau!);
      final lignes = [
        for (final id in cochees)
          {
            'etablissement_id': etablissementId,
            'niveau': niveau,
            'matiere_id': id,
            'coefficient': num.tryParse(_coef(id).text.replaceAll(',', '.')) ?? 1,
          }
      ];
      if (lignes.isNotEmpty) await client.from('classe_matieres').insert(lignes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Grille du niveau $niveau enregistrée : ${lignes.length} matière(s)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red));
    }
    if (mounted) setState(() => saving = false);
  }

  Widget _ligne(Map<String, dynamic> m, {bool sous = false}) {
    final coche = cochees.contains(m['id']);
    return Padding(
      padding: EdgeInsets.only(left: sous ? 40 : 0),
      child: Row(children: [
        Checkbox(
          value: coche,
          onChanged: (v) => setState(() {
            if (v == true) { cochees.add(m['id']); } else { cochees.remove(m['id']); }
          }),
        ),
        Expanded(child: Text(m['nom'], style: TextStyle(fontWeight: sous ? FontWeight.normal : FontWeight.bold))),
        SizedBox(
          width: 90,
          child: TextField(
            controller: _coef(m['id']),
            enabled: coche,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Coef.', border: OutlineInputBorder(), isDense: true),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Matières')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: saving ? null : _enregistrer,
        icon: const Icon(Icons.save),
        label: Text(saving ? 'Enregistrement...' : 'Enregistrer la grille'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Row(children: [
                      if (widget.superviseur)
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: etablissementId,
                            decoration: const InputDecoration(labelText: 'Établissement', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                            items: [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                            onChanged: (v) async {
                              setState(() { etablissementId = v; niveau = null; loading = true; });
                              await _load();
                            },
                          ),
                        ),
                      if (widget.superviseur) const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: niveau,
                          decoration: const InputDecoration(labelText: 'Niveau', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                          items: [for (final n in niveaux) DropdownMenuItem(value: n, child: Text(n))],
                          onChanged: (v) async {
                            setState(() { niveau = v; loading = true; });
                            await _loadGrille();
                            if (mounted) setState(() => loading = false);
                          },
                        ),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: parentes.isEmpty
                        ? const Center(child: Text("Aucune matière : crée d'abord les matières"))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                            children: [
                              for (final p in parentes)
                                Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      if (enfants(p['id']).isEmpty)
                                        _ligne(p)
                                      else ...[
                                        Row(children: [
                                          const SizedBox(width: 48),
                                          Expanded(child: Text(p['nom'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                                          Text('Coef. total : ${fmt(_totalParent(p))}',
                                              style: const TextStyle(fontWeight: FontWeight.bold, color: _blue)),
                                        ]),
                                        for (final s in enfants(p['id'])) _ligne(s, sous: true),
                                      ],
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
