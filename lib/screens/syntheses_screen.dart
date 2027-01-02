import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';
import '../services/bulletin_pdf.dart';
import '../services/proces_verbal_pdf.dart';
import '../services/statistiques_pdf.dart';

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
        .select('eleve_id, redoublant, eleves(id, nom, prenom, matricule, sexe, date_naissance, lieu_naissance, nom_pere, nom_tuteur, contact_parent, photo_url)')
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


  String _groupeDe(String nom) {
    final n = nom.toLowerCase();
    bool contient(List<String> mots) => mots.any(n.contains);
    if (contient(['fran', 'angl', 'allemand', 'espagnol', 'arabe', 'langue',
        'litterature', 'littérature', 'correction', 'expression', 'texte'])) {
      return 'Langues et litterature';
    }
    if (contient(['hist', 'geo', 'géo', 'ecm', 'philo', 'civique'])) {
      return 'Sciences humaines';
    }
    if (contient(['math', 'info', 'pct', 'physique', 'chimie', 'svt',
        'biologie', 'science'])) {
      return 'Sciences';
    }
    return 'Autres matieres';
  }

  Future<void> _bulletins() async {
    if (classeId == null || anneeId == null || etablissementId == null) return;
    setState(() => loading = true);
    try {
      final client = Supabase.instance.client;
      final classe = classes.firstWhere((c) => c['id'] == classeId);
      final etab = await client.from('etablissements').select()
          .eq('id', etablissementId!).single();
      List<int>? logoBytes;
      if (etab['logo_url'] != null) {
        try {
          final r = await http.get(Uri.parse(etab['logo_url']));
          if (r.statusCode == 200) logoBytes = r.bodyBytes;
        } catch (_) {}
      }
      final inscriptions = await client.from('inscriptions')
          .select('eleve_id, eleves(id, nom, prenom)')
          .eq('classe_id', classeId!).eq('annee_id', anneeId!);
      final eleves = [
        for (final i in inscriptions)
          if (i['eleves'] != null)
            {...Map<String, dynamic>.from(i['eleves']), 'redoublant': i['redoublant']},
      ]..sort((a, b) => '${a['nom']} ${a['prenom']}'
          .compareTo('${b['nom']} ${b['prenom']}'));
      var titulaire = '';
      final principal = await client.from('prof_classe')
          .select('enseignants(nom, prenom)')
          .eq('classe_id', classeId!).eq('annee_id', anneeId!).maybeSingle();
      if (principal?['enseignants'] != null) {
        final ens = principal!['enseignants'];
        titulaire = '${ens['nom']} ${ens['prenom'] ?? ''}'.trim();
      }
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
      final profs = <String, String>{};
      final affectations = await client.from('prof_matiere')
          .select('matiere_id, enseignants(nom, prenom)')
          .eq('classe_id', classeId!).eq('annee_id', anneeId!);
      for (final a in affectations) {
        final ens = a['enseignants'];
        if (ens != null) {
          profs[a['matiere_id']] =
              '${ens['nom']} ${ens['prenom'] ?? ''}'.trim();
        }
      }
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
      // eleve -> matiere -> [note1, note2]
      final parEleve = <String, Map<String, List<double?>>>{};
      final textesEleve = <String, Map<String, List<String?>>>{};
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
          final parMatiere = parEleve.putIfAbsent(n['eleve_id'], () => {});
          final paire = parMatiere.putIfAbsent(
              n['matiere_id'], () => [null, null]);
          final idx = (n['evaluation'] as num).toInt() - 1;
          if (idx >= 0 && idx < 2) {
            paire[idx] = valeur;
            if (n['code'] == 'A' || n['code'] == 'J') {
              textesEleve.putIfAbsent(n['eleve_id'], () => {})
                  .putIfAbsent(n['matiere_id'], () => [null, null])[idx] =
                  n['code'];
            }
          }
        }
      }
      // Min - Max : intervalle des moyennes de la classe par matiere
      final moyennesParMatiere = <String, List<double>>{};
      parEleve.forEach((_, parMatiere) {
        parMatiere.forEach((matiereId, paire) {
          final presentes = paire.whereType<double>().toList();
          if (presentes.isNotEmpty) {
            moyennesParMatiere.putIfAbsent(matiereId, () => [])
                .add(presentes.reduce((a, b) => a + b) / presentes.length);
          }
        });
      });
      const ordreGroupes = [
        'Langues et litterature', 'Sciences humaines',
        'Sciences', 'Autres matieres',
      ];
      final elevesBulletin = <EleveBulletin>[];
      for (final e in eleves) {
        final notesEleve = parEleve[e['id']] ?? {};
        final parGroupe = <String, List<LigneBulletin>>{};
        final ids = matieres.keys
            .where((id) => !parentsAvecEnfants.contains(id) &&
                notesEleve.containsKey(id))
            .toList()
          ..sort((a, b) => '${matieres[a]!['nom']}'
              .compareTo('${matieres[b]!['nom']}'));
        for (final id in ids) {
          final m = matieres[id]!;
          final parent = m['parent_id'] == null
              ? null : matieres[m['parent_id']];
          final groupe = _groupeDe('${parent?['nom'] ?? m['nom']}');
          final paire = notesEleve[id]!;
          final moyennes = moyennesParMatiere[id] ?? [0.0];
          parGroupe.putIfAbsent(groupe, () => []).add(LigneBulletin(
            '${m['nom']}',
            profs[id] ?? profs[m['parent_id']] ?? '',
            paire[0], paire[1],
            m['coefficient'] as double,
            moyennes.reduce((a, b) => a < b ? a : b),
            moyennes.reduce((a, b) => a > b ? a : b),
            texte1: textesEleve[e['id']]?[id]?[0],
            texte2: textesEleve[e['id']]?[id]?[1],
          ));
        }
        Uint8List? photoBytes;
        if (e['photo_url'] != null) {
          try {
            final r = await http.get(Uri.parse(e['photo_url']));
            if (r.statusCode == 200) photoBytes = r.bodyBytes;
          } catch (_) {}
        }
        String dateFr(dynamic v) {
          final t = '${v ?? ''}';
          final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(t);
          return m == null ? t : '${m.group(3)}/${m.group(2)}/${m.group(1)}';
        }
        elevesBulletin.add(EleveBulletin(
          '${e['nom']} ${e['prenom'] ?? ''}'.trim(),
          [
            for (final g in ordreGroupes)
              if (parGroupe[g] != null) GroupeBulletin(g, parGroupe[g]!),
          ],
          matricule: '${e['matricule'] ?? ''}',
          sexe: '${e['sexe'] ?? ''}'.startsWith('F') ? 'F' : 'M',
          naissance: '${dateFr(e['date_naissance'])} ${e['lieu_naissance'] ?? ''}'.trim(),
          parent: ('${e['nom_tuteur'] ?? ''}'.isNotEmpty
              ? '${e['nom_tuteur']}' : '${e['nom_pere'] ?? ''}'),
          contact: '${e['contact_parent'] ?? ''}',
          redoublant: e['redoublant'] == true,
          photoBytes: photoBytes,
        ));
      }
      await Printing.layoutPdf(
        onLayout: (_) => buildBulletinsPdf(
          etab: Map<String, dynamic>.from(etab),
          anneeScolaire: widget.anneeScolaire,
          logoBytes: logoBytes == null ? null : Uint8List.fromList(logoBytes),
          classe: '${classe['nom']}',
          effectif: eleves.length,
          trimestre: 'Trimestre $trimestre',
          eleves: elevesBulletin,
          titulaire: titulaire,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur bulletins : $e'),
                backgroundColor: Colors.red));
      }
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _procesVerbal() async {
    if (classeId == null || anneeId == null || etablissementId == null) return;
    setState(() => loading = true);
    try {
      final client = Supabase.instance.client;
      final classe = classes.firstWhere((c) => c['id'] == classeId);
      final etab = await client.from('etablissements').select()
          .eq('id', etablissementId!).single();
      List<int>? logoBytes;
      if (etab['logo_url'] != null) {
        try {
          final r = await http.get(Uri.parse(etab['logo_url']));
          if (r.statusCode == 200) logoBytes = r.bodyBytes;
        } catch (_) {}
      }
      final inscriptions = await client.from('inscriptions')
          .select('eleves(sexe)')
          .eq('classe_id', classeId!).eq('annee_id', anneeId!);
      var filles = 0;
      for (final i in inscriptions) {
        final s = '${i['eleves']?['sexe'] ?? ''}';
        if (s.startsWith('F')) filles++;
      }
      await Printing.layoutPdf(
        onLayout: (_) => buildProcesVerbalPdf(
          etab: Map<String, dynamic>.from(etab),
          anneeScolaire: widget.anneeScolaire,
          logoBytes: logoBytes == null ? null : Uint8List.fromList(logoBytes),
          classe: '${classe['nom']}',
          effectif: resultats.length,
          garcons: resultats.length - filles,
          filles: filles,
          trimestre: 'Trimestre $trimestre',
          eleves: resultats,
        ),
        name: 'proces_verbal_${classe['nom']}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur proc\u00e8s verbal : $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
  void _bientot(String nom) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$nom : bientôt disponible')),
    );
  }


  Future<void> _statistiques() async {
    if (anneeId == null || etablissementId == null) return;
    setState(() => loading = true);
    try {
      final client = Supabase.instance.client;
      final etab = await client.from('etablissements').select()
          .eq('id', etablissementId!).single();
      List<int>? logoBytes;
      if (etab['logo_url'] != null) {
        try {
          final r = await http.get(Uri.parse(etab['logo_url']));
          if (r.statusCode == 200) logoBytes = r.bodyBytes;
        } catch (_) {}
      }
      int ordre(String niveau) {
        final n = niveau.toLowerCase();
        if (n.startsWith('6')) return 0;
        if (n.startsWith('5')) return 1;
        if (n.startsWith('4')) return 2;
        if (n.startsWith('3')) return 3;
        if (n.startsWith('2')) return 4;
        if (n.startsWith('1') || n.startsWith('p')) return 5;
        return 6;
      }
      final triees = [...classes]
        ..sort((a, b) {
          final o = ordre('${a['niveau']}').compareTo(ordre('${b['niveau']}'));
          return o != 0 ? o : '${a['nom']}'.compareTo('${b['nom']}');
        });
      // entrees par classe : liste de [fille, moyenne?]
      final parClasse = <String, List<List<dynamic>>>{};
      for (final classe in triees) {
        final inscriptions = await client.from('inscriptions')
            .select('eleve_id, eleves(id, sexe)')
            .eq('classe_id', classe['id']).eq('annee_id', anneeId!);
        final eleves = [
          for (final i in inscriptions)
            if (i['eleves'] != null) Map<String, dynamic>.from(i['eleves']),
        ];
        final grille = await client.from('classe_matieres')
            .select('matiere_id, coefficient, matieres(id, parent_id)')
            .eq('etablissement_id', etablissementId!)
            .eq('niveau', classe['niveau']);
        final coefs = <String, double>{};
        final parents = <dynamic>{};
        for (final g in grille) {
          final m = g['matieres'];
          if (m != null) {
            coefs[m['id']] = (g['coefficient'] as num).toDouble();
            if (m['parent_id'] != null) parents.add(m['parent_id']);
          }
        }
        final notes = await client.from('notes')
            .select('eleve_id, matiere_id, evaluation, valeur, code')
            .eq('classe_id', classe['id'])
            .eq('trimestre', trimestre)
            .eq('annee_id', anneeId!);
        final sommes = <String, List<double>>{};
        for (final n in notes) {
          if (n['valeur'] != null) {
            sommes.putIfAbsent('${n['matiere_id']}_${n['evaluation']}', () => [])
                .add((n['valeur'] as num).toDouble());
          }
        }
        double? moyClasse(String mid, int ev) {
          final v = sommes['${mid}_$ev'];
          return (v == null || v.isEmpty) ? null : v.reduce((a, b) => a + b) / v.length;
        }
        final parEleve = <String, Map<String, List<double>>>{};
        for (final n in notes) {
          double? valeur;
          if (n['code'] == 'A') {
            valeur = 0;
          } else if (n['code'] == 'J') {
            valeur = moyClasse(n['matiere_id'], n['evaluation']);
          } else if (n['valeur'] != null) {
            valeur = (n['valeur'] as num).toDouble();
          }
          if (valeur != null) {
            parEleve.putIfAbsent(n['eleve_id'], () => {})
                .putIfAbsent(n['matiere_id'], () => []).add(valeur);
          }
        }
        final entrees = <List<dynamic>>[];
        for (final e in eleves) {
          double total = 0, totalCoef = 0;
          final notesEleve = parEleve[e['id']] ?? {};
          for (final id in notesEleve.keys) {
            if (parents.contains(id) || !coefs.containsKey(id)) continue;
            final v = notesEleve[id]!;
            total += (v.reduce((a, b) => a + b) / v.length) * coefs[id]!;
            totalCoef += coefs[id]!;
          }
          entrees.add(['${e['sexe'] ?? ''}'.startsWith('F'),
              totalCoef == 0 ? null : total / totalCoef]);
        }
        parClasse[classe['id']] = entrees;
      }
      Map<String, dynamic> ligneStats(String nom, List<List<dynamic>> e, bool total) {
        List<double> moys(bool? fille) => [
          for (final x in e)
            if (x[1] != null && (fille == null || x[0] == fille)) x[1] as double];
        int nb(bool? fille, bool Function(List<dynamic>) test) =>
            e.where((x) => (fille == null || x[0] == fille) && test(x)).length;
        double? pc(bool? fille) {
          final m = moys(fille);
          return m.isEmpty ? null : m.where((v) => v >= 10).length * 100 / m.length;
        }
        double? extr(bool? fille, bool max) {
          final m = moys(fille);
          return m.isEmpty ? null : m.reduce((a, b) => max ? (a > b ? a : b) : (a < b ? a : b));
        }
        final toutes = moys(null);
        return {
          'classe': nom, 'total': total,
          'insG': nb(false, (_) => true), 'insF': nb(true, (_) => true), 'insT': e.length,
          'evaG': nb(false, (x) => x[1] != null), 'evaF': nb(true, (x) => x[1] != null),
          'evaT': nb(null, (x) => x[1] != null),
          'supG': nb(false, (x) => x[1] != null && x[1] >= 10),
          'supF': nb(true, (x) => x[1] != null && x[1] >= 10),
          'supT': nb(null, (x) => x[1] != null && x[1] >= 10),
          'pcG': pc(false), 'pcF': pc(true), 'pcT': pc(null),
          'thG': nb(false, (x) => x[1] != null && x[1] >= 14),
          'thF': nb(true, (x) => x[1] != null && x[1] >= 14),
          'thT': nb(null, (x) => x[1] != null && x[1] >= 14),
          'moyGen': toutes.isEmpty ? null : toutes.reduce((a, b) => a + b) / toutes.length,
          'forteG': extr(false, true), 'forteF': extr(true, true),
          'faibleG': extr(false, false), 'faibleF': extr(true, false),
        };
      }
      final lignes = <Map<String, dynamic>>[];
      final cycle1 = <List<dynamic>>[], cycle2 = <List<dynamic>>[];
      final parNiveau = <String, List<List<dynamic>>>{};
      for (final classe in triees) {
        parNiveau.putIfAbsent('${classe['niveau']}', () => [])
            .addAll(parClasse[classe['id']] ?? []);
      }
      final niveaux = parNiveau.keys.toList()
        ..sort((a, b) => ordre(a).compareTo(ordre(b)));
      for (final niveau in niveaux) {
        final e = parNiveau[niveau]!;
        lignes.add(ligneStats(niveau, e, false));
        (ordre(niveau) <= 3 ? cycle1 : cycle2).addAll(e);
        final derniereDuCycle1 = ordre(niveau) <= 3 &&
            niveaux.where((n) => ordre(n) <= 3).last == niveau;
        if (derniereDuCycle1) lignes.add(ligneStats('TOTAL 1er Cycle', cycle1, true));
      }
      if (cycle2.isNotEmpty) lignes.add(ligneStats('TOTAL 2nd Cycle', cycle2, true));
      lignes.add(ligneStats('TOTAL GENERAL', [...cycle1, ...cycle2], true));
      await Printing.layoutPdf(
        onLayout: (_) => buildStatistiquesPdf(
          etab: Map<String, dynamic>.from(etab),
          anneeScolaire: widget.anneeScolaire,
          logoBytes: logoBytes == null ? null : Uint8List.fromList(logoBytes),
          trimestre: trimestre,
          lignes: lignes,
        ),
        name: 'statistiques_trimestre_$trimestre.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur statistiques : $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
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
                      Row(
                        children: [
                          for (final e in [
                            (Icons.groups, 'Conseil'),
                            (Icons.description, 'Bulletins'),
                            (Icons.fact_check, 'Proc\u00e8s verbal'),
                            (Icons.star, 'Fiche Prof P.'),
                            (Icons.bar_chart, 'Statistiques'),
                          ].asMap().entries) ...[
                            if (e.key > 0) const SizedBox(width: 8),
                            Expanded(
                              child: SizedBox(
                                height: 64,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                                  ),
                                  onPressed: () => e.value.$2 == 'Statistiques'
                                      ? _statistiques()
                                      : e.value.$2 == 'Bulletins'
                                          ? _bulletins()
                                          : e.value.$2 == 'Proc\u00e8s verbal'
                                              ? _procesVerbal()
                                          : _bientot(e.value.$2),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(e.value.$1, size: 22),
                                      const SizedBox(height: 4),
                                      Text(e.value.$2,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(fontSize: 11)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ]),
                  ),
                  const Spacer(),
                ]),
              ),
            ),
    );
  }
}
