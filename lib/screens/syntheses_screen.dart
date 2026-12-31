import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SynthesesScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const SynthesesScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<SynthesesScreen> createState() => _SynthesesScreenState();
}

class _SynthesesScreenState extends State<SynthesesScreen> {
  List<Map<String, dynamic>> etablissements = [];
  List<Map<String, dynamic>> classes = [];
  List<Map<String, dynamic>> resultats = [];
  String? etablissementId;
  String? classeId;
  String? anneeId;
  int trimestre = 1;
  bool loading = true;

  String fmt(double? v) => v == null ? '-' : v.toStringAsFixed(2).replaceAll('.', ',');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = Supabase.instance.client;
    etablissements = List<Map<String, dynamic>>.from(
        await client.from('etablissements').select('id, nom').order('nom'));
    if (etablissementId == null) {
      for (final x in etablissements) {
        if (x['nom'] == widget.etablissementNom) etablissementId = x['id'];
      }
      etablissementId ??= etablissements.isNotEmpty ? etablissements.first['id'] : null;
    }
    final annee = await client.from('annees_scolaires')
        .select('id').eq('libelle', widget.anneeScolaire).maybeSingle();
    anneeId = annee?['id'];
    if (etablissementId != null) {
      classes = List<Map<String, dynamic>>.from(await client
          .from('classes').select('id, nom, niveau')
          .eq('etablissement_id', etablissementId!).order('nom'));
      if (classeId == null || !classes.any((c) => c['id'] == classeId)) {
        classeId = classes.isNotEmpty ? classes.first['id'] : null;
      }
      await _calculer();
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _calculer() async {
    resultats = [];
    if (classeId == null || anneeId == null || etablissementId == null) return;
    final client = Supabase.instance.client;
    final classe = classes.firstWhere((c) => c['id'] == classeId);
    final inscriptions = await client.from('inscriptions')
        .select('eleve_id, eleves(id, nom, prenom)')
        .eq('classe_id', classeId!).eq('annee_id', anneeId!);
    final eleves = [
      for (final i in inscriptions)
        if (i['eleves'] != null) Map<String, dynamic>.from(i['eleves']),
    ];
    final grille = await client.from('classe_matieres')
        .select('matiere_id, coefficient, matieres(id, nom, parent_id)')
        .eq('etablissement_id', etablissementId!)
        .eq('niveau', classe['niveau']);
    final matieres = <String, Map<String, dynamic>>{};
    for (final g in grille) {
      final m = g['matieres'];
      if (m != null) {
        matieres[m['id']] = {
          'nom': m['nom'],
          'parent_id': m['parent_id'],
          'coefficient': (g['coefficient'] as num).toDouble(),
        };
      }
    }
    final parentsAvecEnfants = {
      for (final m in matieres.values)
        if (m['parent_id'] != null) m['parent_id'],
    };
    final notes = await client.from('notes')
        .select('eleve_id, matiere_id, evaluation, valeur, code')
        .eq('classe_id', classeId!)
        .eq('trimestre', trimestre)
        .eq('annee_id', anneeId!);
    final sommes = <String, List<double>>{};
    for (final n in notes) {
      if (n['valeur'] != null) {
        sommes.putIfAbsent('${n['matiere_id']}_${n['evaluation']}', () => [])
            .add((n['valeur'] as num).toDouble());
      }
    }
    double? moyenneClasse(String matiereId, int evaluation) {
      final v = sommes['${matiereId}_$evaluation'];
      if (v == null || v.isEmpty) return null;
      return v.reduce((a, b) => a + b) / v.length;
    }
    final parEleve = <String, Map<String, List<double>>>{};
    for (final n in notes) {
      double? valeur;
      if (n['code'] == 'A') {
        valeur = 0;
      } else if (n['code'] == 'J') {
        valeur = moyenneClasse(n['matiere_id'], n['evaluation']);
      } else if (n['valeur'] != null) {
        valeur = (n['valeur'] as num).toDouble();
      }
      if (valeur != null) {
        parEleve.putIfAbsent(n['eleve_id'], () => {})
            .putIfAbsent(n['matiere_id'], () => [])
            .add(valeur);
      }
    }
    for (final e in eleves) {
      final detail = <Map<String, dynamic>>[];
      double total = 0;
      double totalCoef = 0;
      final notesEleve = parEleve[e['id']] ?? {};
      final ids = matieres.keys.where((id) =>
          !parentsAvecEnfants.contains(id) && notesEleve.containsKey(id)).toList()
        ..sort((a, b) => '${matieres[a]!['nom']}'.compareTo('${matieres[b]!['nom']}'));
      for (final id in ids) {
        final valeurs = notesEleve[id]!;
        final moyenne = valeurs.reduce((a, b) => a + b) / valeurs.length;
        final coef = matieres[id]!['coefficient'] as double;
        detail.add({'nom': matieres[id]!['nom'], 'coefficient': coef, 'moyenne': moyenne});
        total += moyenne * coef;
        totalCoef += coef;
      }
      resultats.add({
        'nom': '${e['nom']} ${e['prenom'] ?? ''}'.trim(),
        'moyenne': totalCoef == 0 ? null : total / totalCoef,
        'detail': detail,
      });
    }
    resultats.sort((a, b) {
      final ma = a['moyenne'] as double?;
      final mb = b['moyenne'] as double?;
      if (ma == null && mb == null) return '${a['nom']}'.compareTo('${b['nom']}');
      if (ma == null) return 1;
      if (mb == null) return -1;
      return mb.compareTo(ma);
    });
    var rang = 0;
    double? precedente;
    for (var i = 0; i < resultats.length; i++) {
      final m = resultats[i]['moyenne'] as double?;
      if (m == null) {
        resultats[i]['rang'] = null;
      } else {
        if (precedente == null || (m - precedente).abs() > 0.0001) rang = i + 1;
        precedente = m;
        resultats[i]['rang'] = rang;
      }
    }
  }

  Future<void> _recharger() async {
    setState(() => loading = true);
    await _calculer();
    if (mounted) setState(() => loading = false);
  }

  void _bientot(String nom) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$nom : bientôt disponible')),
    );
  }

  void _statistiques() {
    final moyennes = [
      for (final r in resultats)
        if (r['moyenne'] != null) r['moyenne'] as double,
    ];
    final moyenneClasse = moyennes.isEmpty
        ? null
        : moyennes.reduce((a, b) => a + b) / moyennes.length;
    final plusForte = moyennes.isEmpty ? null : moyennes.reduce((a, b) => a > b ? a : b);
    final plusFaible = moyennes.isEmpty ? null : moyennes.reduce((a, b) => a < b ? a : b);
    final admis = moyennes.where((m) => m >= 10).length;
    final taux = moyennes.isEmpty ? null : admis * 100 / moyennes.length;
    Widget ligne(String label, String valeur) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(label)),
            Text(valeur, style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        );
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Statistiques'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ligne('Effectif', '${resultats.length}'),
            ligne('Élèves notés', '${moyennes.length}'),
            ligne('Moyenne de la classe', fmt(moyenneClasse)),
            ligne('Plus forte moyenne', fmt(plusForte)),
            ligne('Plus faible moyenne', fmt(plusFaible)),
            ligne('Moyenne ≥ 10', '$admis'),
            ligne('Taux de réussite', taux == null ? '-' : '${fmt(taux)} %'),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
      ),
    );
  }

  void _detail(Map<String, dynamic> r) {
    final detail = List<Map<String, dynamic>>.from(r['detail']);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(r['nom']),
        content: SizedBox(
          width: 420,
          child: detail.isEmpty
              ? const Text('Aucune note pour ce trimestre')
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final d in detail)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text(d['nom'])),
                        SizedBox(width: 70, child: Text('Coef ${fmt(d['coefficient'])}', textAlign: TextAlign.right)),
                        SizedBox(width: 70, child: Text(fmt(d['moyenne']), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  const Divider(),
                  Row(children: [
                    const Expanded(child: Text('Moyenne générale', style: TextStyle(fontWeight: FontWeight.bold))),
                    SizedBox(width: 70, child: Text(fmt(r['moyenne']), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold))),
                  ]),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
      ),
    );
  }

  Widget _menu<T>(String label, T? valeur, List<DropdownMenuItem<T>> items, ValueChanged<T?> onChanged) {
    return DropdownButtonFormField<T>(
      initialValue: valeur,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, filled: true, fillColor: Colors.white, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), border: const OutlineInputBorder()),
      items: items,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Synthèses')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(children: [
                      if (widget.superviseur) ...[
                        _menu<String>('Établissement', etablissementId,
                            [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                            (v) async {
                              setState(() { etablissementId = v; classeId = null; loading = true; });
                              await _load();
                            }),
                        const SizedBox(height: 8),
                      ],
                      Row(children: [
                        Expanded(child: _menu<String>('Classe', classeId,
                            [for (final c in classes) DropdownMenuItem(value: c['id'] as String, child: Text(c['nom']))],
                            (v) { setState(() => classeId = v); _recharger(); })),
                        const SizedBox(width: 12),
                        Expanded(child: _menu<int>('Trimestre', trimestre,
                            [for (final t in [1, 2, 3]) DropdownMenuItem(value: t, child: Text('Trimestre $t'))],
                            (v) { setState(() => trimestre = v ?? 1); _recharger(); })),
                      ]),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (icone, label) in [
                            (Icons.groups, 'Conseil'),
                            (Icons.description, 'Bulletins'),
                            (Icons.fact_check, 'Procès verbal'),
                            (Icons.star, 'Fiche Prof P.'),
                            (Icons.bar_chart, 'Statistiques'),
                          ])
                            ElevatedButton.icon(
                              onPressed: () => label == 'Statistiques'
                                  ? _statistiques()
                                  : _bientot(label),
                              icon: Icon(icone, size: 18),
                              label: Text(label),
                            ),
                        ],
                      ),
                    ]),
                  ),
                  Expanded(
                    child: resultats.isEmpty
                        ? const Center(child: Text('Aucun élève inscrit dans cette classe pour cette année'))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Column(children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF1565C0),
                                      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                                    ),
                                    child: const Row(children: [
                                      SizedBox(width: 44, child: Text('Rang', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                      Expanded(child: Text('Élève', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                      SizedBox(width: 80, child: Text('Moyenne', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                    ]),
                                  ),
                                  for (var i = 0; i < resultats.length; i++)
                                    InkWell(
                                      onTap: () => _detail(resultats[i]),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
                                          border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                                        ),
                                        child: Row(children: [
                                          SizedBox(width: 44, child: Text(resultats[i]['rang']?.toString() ?? '-')),
                                          Expanded(child: Text(resultats[i]['nom'])),
                                          SizedBox(width: 80, child: Text(fmt(resultats[i]['moyenne']), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                                        ]),
                                      ),
                                    ),
                                ]),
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

  void _bientot(String nom) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$nom : bientôt disponible')),
    );
  }

  void _statistiques() {
    final moyennes = [
      for (final r in resultats)
        if (r['moyenne'] != null) r['moyenne'] as double,
    ];
    final moyenneClasse = moyennes.isEmpty
        ? null
        : moyennes.reduce((a, b) => a + b) / moyennes.length;
    final plusForte = moyennes.isEmpty ? null : moyennes.reduce((a, b) => a > b ? a : b);
    final plusFaible = moyennes.isEmpty ? null : moyennes.reduce((a, b) => a < b ? a : b);
    final admis = moyennes.where((m) => m >= 10).length;
    final taux = moyennes.isEmpty ? null : admis * 100 / moyennes.length;
    Widget ligne(String label, String valeur) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(label)),
            Text(valeur, style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        );
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Statistiques'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ligne('Effectif', '${resultats.length}'),
            ligne('Élèves notés', '${moyennes.length}'),
            ligne('Moyenne de la classe', fmt(moyenneClasse)),
            ligne('Plus forte moyenne', fmt(plusForte)),
            ligne('Plus faible moyenne', fmt(plusFaible)),
            ligne('Moyenne ≥ 10', '$admis'),
            ligne('Taux de réussite', taux == null ? '-' : '${fmt(taux)} %'),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
      ),
    );
  }

  void _detail(Map<String, dynamic> r) {
    final detail = List<Map<String, dynamic>>.from(r['detail']);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(r['nom']),
        content: SizedBox(
          width: 420,
          child: detail.isEmpty
              ? const Text('Aucune note pour ce trimestre')
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final d in detail)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text(d['nom'])),
                        SizedBox(width: 70, child: Text('Coef ${fmt(d['coefficient'])}', textAlign: TextAlign.right)),
                        SizedBox(width: 70, child: Text(fmt(d['moyenne']), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  const Divider(),
                  Row(children: [
                    const Expanded(child: Text('Moyenne générale', style: TextStyle(fontWeight: FontWeight.bold))),
                    SizedBox(width: 70, child: Text(fmt(r['moyenne']), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold))),
                  ]),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
      ),
    );
  }

  Widget _menu<T>(String label, T? valeur, List<DropdownMenuItem<T>> items, ValueChanged<T?> onChanged) {
    return DropdownButtonFormField<T>(
      initialValue: valeur,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, filled: true, fillColor: Colors.white, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), border: const OutlineInputBorder()),
      items: items,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Synthèses')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(children: [
                      if (widget.superviseur) ...[
                        _menu<String>('Établissement', etablissementId,
                            [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                            (v) async {
                              setState(() { etablissementId = v; classeId = null; loading = true; });
                              await _load();
                            }),
                        const SizedBox(height: 8),
                      ],
                      Row(children: [
                        Expanded(child: _menu<String>('Classe', classeId,
                            [for (final c in classes) DropdownMenuItem(value: c['id'] as String, child: Text(c['nom']))],
                            (v) { setState(() => classeId = v); _recharger(); })),
                        const SizedBox(width: 12),
                        Expanded(child: _menu<int>('Trimestre', trimestre,
                            [for (final t in [1, 2, 3]) DropdownMenuItem(value: t, child: Text('Trimestre $t'))],
                            (v) { setState(() => trimestre = v ?? 1); _recharger(); })),
                      ]),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (icone, label) in [
                            (Icons.groups, 'Conseil'),
                            (Icons.description, 'Bulletins'),
                            (Icons.fact_check, 'Procès verbal'),
                            (Icons.star, 'Fiche Prof P.'),
                            (Icons.bar_chart, 'Statistiques'),
                          ])
                            ElevatedButton.icon(
                              onPressed: () => label == 'Statistiques'
                                  ? _statistiques()
                                  : _bientot(label),
                              icon: Icon(icone, size: 18),
                              label: Text(label),
                            ),
                        ],
                      ),
                    ]),
                  ),
                  Expanded(
                    child: resultats.isEmpty
                        ? const Center(child: Text('Aucun élève inscrit dans cette classe pour cette année'))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Column(children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF1565C0),
                                      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                                    ),
                                    child: const Row(children: [
                                      SizedBox(width: 44, child: Text('Rang', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                      Expanded(child: Text('Élève', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                      SizedBox(width: 80, child: Text('Moyenne', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                    ]),
                                  ),
                                  for (var i = 0; i < resultats.length; i++)
                                    InkWell(
                                      onTap: () => _detail(resultats[i]),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
                                          border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                                        ),
                                        child: Row(children: [
                                          SizedBox(width: 44, child: Text(resultats[i]['rang']?.toString() ?? '-')),
                                          Expanded(child: Text(resultats[i]['nom'])),
                                          SizedBox(width: 80, child: Text(fmt(resultats[i]['moyenne']), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                                        ]),
                                      ),
                                    ),
                                ]),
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
