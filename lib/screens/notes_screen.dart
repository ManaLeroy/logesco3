import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotesScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const NotesScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  List<Map<String, dynamic>> etablissements = [];
  List<Map<String, dynamic>> classes = [];
  List<Map<String, dynamic>> matieres = [];
  List<Map<String, dynamic>> eleves = [];
  Map<String, TextEditingController> champs = {};
  String? etablissementId;
  String? classeId;
  String? matiereId;
  String? anneeId;
  String competenceLibelle = '';
  int trimestre = 1;
  bool loading = true;
  bool enregistrement = false;

  String libelleMatiere(Map<String, dynamic> m) {
    if (m['parent_id'] == null) return m['nom'];
    for (final p in matieres) {
      if (p['id'] == m['parent_id']) return '${p['nom']} > ${m['nom']}';
    }
    return m['nom'];
  }

  List<Map<String, dynamic>> get matieresTriees {
    final resultat = <Map<String, dynamic>>[];
    for (final p in matieres.where((m) => m['parent_id'] == null)) {
      resultat.add(p);
      resultat.addAll(matieres.where((m) => m['parent_id'] == p['id']));
    }
    return resultat;
  }

  Map<String, dynamic>? get classeChoisie {
    for (final c in classes) {
      if (c['id'] == classeId) return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in champs.values) {
      c.dispose();
    }
    super.dispose();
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
      matieres = List<Map<String, dynamic>>.from(await client
          .from('matieres').select('id, nom, parent_id')
          .eq('etablissement_id', etablissementId!).order('nom'));
      if (classeId == null || !classes.any((c) => c['id'] == classeId)) {
        classeId = classes.isNotEmpty ? classes.first['id'] : null;
      }
      if (matiereId == null || !matieres.any((m) => m['id'] == matiereId)) {
        matiereId = matieresTriees.isNotEmpty ? matieresTriees.first['id'] : null;
      }
      await _loadElevesEtNotes();
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _loadElevesEtNotes() async {
    eleves = [];
    competenceLibelle = '';
    if (classeId == null || anneeId == null) return;
    final client = Supabase.instance.client;
    final inscriptions = await client.from('inscriptions')
        .select('eleve_id, eleves(id, nom, prenom, matricule)')
        .eq('classe_id', classeId!)
        .eq('annee_id', anneeId!);
    eleves = [
      for (final i in inscriptions)
        if (i['eleves'] != null) Map<String, dynamic>.from(i['eleves']),
    ]..sort((a, b) => '${a['nom']} ${a['prenom'] ?? ''}'
        .toLowerCase()
        .compareTo('${b['nom']} ${b['prenom'] ?? ''}'.toLowerCase()));

    final niveau = classeChoisie?['niveau'];
    if (matiereId != null && niveau != null) {
      final competence = await client.from('competences')
          .select('libelle')
          .eq('matiere_id', matiereId!)
          .eq('niveau', niveau)
          .eq('trimestre', trimestre)
          .maybeSingle();
      competenceLibelle = competence?['libelle'] ?? '';
    }

    final anciennes = <String, String>{};
    if (matiereId != null && eleves.isNotEmpty) {
      final notes = await client.from('notes')
          .select('eleve_id, evaluation, valeur, code')
          .eq('classe_id', classeId!)
          .eq('matiere_id', matiereId!)
          .eq('trimestre', trimestre)
          .eq('annee_id', anneeId!);
      for (final n in notes) {
        anciennes['${n['eleve_id']}_${n['evaluation']}'] = n['code'] ??
            (n['valeur'] as num).toStringAsFixed(2).replaceAll('.', ',');
      }
    }
    for (final c in champs.values) {
      c.dispose();
    }
    champs = {
      for (final e in eleves)
        for (final ev in [1, 2])
          '${e['id']}_$ev': TextEditingController(text: anciennes['${e['id']}_$ev'] ?? ''),
    };
  }

  Future<void> _recharger() async {
    setState(() => loading = true);
    await _loadElevesEtNotes();
    if (mounted) setState(() => loading = false);
  }

  Future<void> _enregistrer() async {
    if (classeId == null || matiereId == null || anneeId == null) return;
    final lignes = <Map<String, dynamic>>[];
    final aSupprimer = <Map<String, dynamic>>[];
    for (final e in eleves) {
      final nom = '${e['nom']} ${e['prenom'] ?? ''}'.trim();
      for (final ev in [1, 2]) {
        final texte = champs['${e['id']}_$ev']!.text.trim().toUpperCase();
        if (texte.isEmpty) {
          aSupprimer.add({'eleve_id': e['id'], 'evaluation': ev});
        } else if (texte == 'A' || texte == 'J') {
          lignes.add({
            'eleve_id': e['id'],
            'classe_id': classeId,
            'matiere_id': matiereId,
            'trimestre': trimestre,
            'evaluation': ev,
            'annee_id': anneeId,
            'valeur': null,
            'code': texte,
          });
        } else {
          final valeur = double.tryParse(texte.replaceAll(',', '.'));
          if (valeur == null || valeur < 0 || valeur > 20) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('Note invalide pour $nom, évaluation $ev : $texte (0 à 20, A ou J)'),
              backgroundColor: Colors.red,
            ));
            return;
          }
          lignes.add({
            'eleve_id': e['id'],
            'classe_id': classeId,
            'matiere_id': matiereId,
            'trimestre': trimestre,
            'evaluation': ev,
            'annee_id': anneeId,
            'valeur': double.parse(valeur.toStringAsFixed(2)),
            'code': null,
          });
        }
      }
    }
    setState(() => enregistrement = true);
    try {
      final client = Supabase.instance.client;
      if (lignes.isNotEmpty) {
        await client.from('notes').upsert(
          lignes,
          onConflict: 'eleve_id,classe_id,matiere_id,trimestre,evaluation,annee_id',
        );
      }
      for (final ev in [1, 2]) {
        final ids = [
          for (final s in aSupprimer)
            if (s['evaluation'] == ev) s['eleve_id'],
        ];
        if (ids.isNotEmpty) {
          await client.from('notes').delete()
              .eq('classe_id', classeId!)
              .eq('matiere_id', matiereId!)
              .eq('trimestre', trimestre)
              .eq('evaluation', ev)
              .eq('annee_id', anneeId!)
              .inFilter('eleve_id', ids);
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${lignes.length} note(s) enregistrée(s)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
    if (mounted) setState(() => enregistrement = false);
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

  Widget _champNote(Map<String, dynamic> eleve, int evaluation, int rang) {
    return FocusTraversalOrder(
      order: NumericFocusOrder((evaluation - 1) * 10000.0 + rang),
      child: TextField(
        controller: champs['${eleve['id']}_$evaluation'],
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,AaJj]')),
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          border: OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Saisie des notes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: enregistrement ? null : _enregistrer,
        icon: const Icon(Icons.save),
        label: Text(enregistrement ? 'Enregistrement...' : 'Enregistrer les notes'),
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
                              setState(() { etablissementId = v; classeId = null; matiereId = null; loading = true; });
                              await _load();
                            }),
                        const SizedBox(height: 12),
                      ],
                      Row(children: [
                        Expanded(
                          flex: 2,
                          child: _menu<String>('Classe', classeId,
                              [for (final c in classes) DropdownMenuItem(value: c['id'] as String, child: Text('${c['nom']} (${c['niveau']})'))],
                              (v) { setState(() => classeId = v); _recharger(); }),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: _menu<int>('Trimestre', trimestre,
                            [for (final t in [1, 2, 3]) DropdownMenuItem(value: t, child: Text('Trimestre $t'))],
                            (v) { setState(() => trimestre = v ?? 1); _recharger(); })),
                      ]),
                      const SizedBox(height: 12),
                      _menu<String>('Matière ou sous-matière', matiereId,
                          [for (final m in matieresTriees) DropdownMenuItem(value: m['id'] as String, child: Text(libelleMatiere(m)))],
                          (v) { setState(() => matiereId = v); _recharger(); }),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F2FD),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          competenceLibelle.isEmpty
                              ? 'Compétence : non définie pour ce niveau, ce trimestre et cette matière'
                              : 'Compétence : $competenceLibelle',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: eleves.isEmpty
                        ? const Center(child: Text('Aucun élève inscrit dans cette classe pour cette année'))
                        : FocusTraversalGroup(
                            policy: OrderedTraversalPolicy(),
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF1565C0),
                                        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                                      ),
                                      child: const Row(children: [
                                        SizedBox(width: 36, child: Text('N°', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                        Expanded(child: Text('Élève', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                        SizedBox(width: 86, child: Text('Éval. 1', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                        SizedBox(width: 8),
                                        SizedBox(width: 86, child: Text('Éval. 2', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                      ]),
                                    ),
                                    for (var i = 0; i < eleves.length; i++)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
                                          border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                                        ),
                                        child: Row(children: [
                                          SizedBox(width: 36, child: Text('${i + 1}')),
                                          Expanded(child: Text('${eleves[i]['nom']} ${eleves[i]['prenom'] ?? ''}'.trim())),
                                          SizedBox(width: 86, child: _champNote(eleves[i], 1, i)),
                                          const SizedBox(width: 8),
                                          SizedBox(width: 86, child: _champNote(eleves[i], 2, i)),
                                        ]),
                                      ),
                                  ]),
                                ),
                              ],
                            ),
                          ),
                  ),
                ]),
              ),
            ),
    );
  }
}
