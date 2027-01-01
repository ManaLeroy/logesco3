import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:spreadsheet_decoder/spreadsheet_decoder.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class ElevesScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const ElevesScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<ElevesScreen> createState() => _ElevesScreenState();
}

class _ElevesScreenState extends State<ElevesScreen> {
  List<Map<String, dynamic>> eleves = [];
  List<Map<String, dynamic>> etablissements = [];
  Map<String, String> classeParEleve = {};
  String? etablissementId;
  bool loading = true;
  String recherche = '';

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
    final data = etablissementId == null
        ? []
        : await client.from('eleves').select().eq('etablissement_id', etablissementId!).order('nom');
    final ins = await client
        .from('inscriptions')
        .select('eleve_id, classes(nom), annees_scolaires(libelle)');
    classeParEleve = {
      for (final i in ins)
        if (i['annees_scolaires']?['libelle'] == widget.anneeScolaire)
          i['eleve_id'] as String: (i['classes']?['nom'] ?? '') as String
    };
    if (!mounted) return;
    setState(() {
      eleves = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _ouvrirFormulaire([Map<String, dynamic>? eleve]) async {
    if (etablissementId == null) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EleveFormScreen(
          eleve: eleve,
          etablissementId: etablissementId!,
          anneeScolaire: widget.anneeScolaire,
        ),
      ),
    );
    if (changed == true) _load();
  }

  static const _entetes = [
    'Matricule', 'Nom', 'Prénom', 'Sexe', 'Date de naissance',
    'Lieu de naissance', 'Nationalité', 'Nom du père',
    'Profession du père', 'Nom de la mère', 'Profession de la mère',
    'Nom du tuteur', 'Contact parent', 'Adresse', 'Redoublant',
  ];

  Future<void> _telechargerModele() async {
    final excel = Excel.createExcel();
    final sheet = excel['Élèves'];
    excel.setDefaultSheet('Élèves');
    if (excel.tables.containsKey('Sheet1')) excel.delete('Sheet1');
    sheet.appendRow([for (final h in _entetes) TextCellValue(h)]);
    for (var i = 0; i < _entetes.length; i++) {
      sheet.setColumnWidth(i, 20);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).cellStyle = CellStyle(
        bold: true,
        backgroundColorHex: ExcelColor.fromHexString('#1565C0'),
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      );
    }
    sheet.appendRow([
      TextCellValue('EXEMPLE A REMPLACER'),
      TextCellValue('NGONO'),
      TextCellValue('Marie'),
      TextCellValue('Féminin'),
      TextCellValue('2012-03-15'),
      TextCellValue('Maroua'),
      TextCellValue('Camerounaise'),
      TextCellValue('NGONO Paul'),
      TextCellValue('Cultivateur'),
      TextCellValue('NGONO Anne'),
      TextCellValue('Ménagère'),
      TextCellValue(''),
      TextCellValue('690000000'),
      TextCellValue('Quartier Domayo'),
      TextCellValue('Non'),
    ]);
    final bytes = excel.encode();
    if (bytes == null) return;
    await Share.shareXFiles(
      [
        XFile.fromData(
          Uint8List.fromList(bytes),
          name: 'modele_eleves.xlsx',
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      subject: 'Modèle liste des élèves',
    );
  }

  String _norm(String t) {
    var r = t.toLowerCase().trim();
    const accents = {'é': 'e', 'è': 'e', 'ê': 'e', 'à': 'a', 'î': 'i', 'ô': 'o', 'û': 'u', 'ç': 'c'};
    accents.forEach((k, v) => r = r.replaceAll(k, v));
    return r;
  }

  String _cellText(dynamic v) {
    if (v == null) return '';
    if (v is DateTime) {
      return '${v.year}-${v.month.toString().padLeft(2, '0')}-${v.day.toString().padLeft(2, '0')}';
    }
    var t = v.toString().trim();
    if (t.endsWith('.0')) t = t.substring(0, t.length - 2);
    return t;
  }

  String? _dateIso(String t) {
    if (t.isEmpty) return null;
    if (t.contains('/')) {
      final parts = t.split('/');
      if (parts.length == 3) {
        return '${parts[2]}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
      }
    }
    return t.substring(0, t.length >= 10 ? 10 : t.length);
  }

  Future<void> _importerExcel() async {
    if (etablissementId == null) return;
    final client = Supabase.instance.client;
    final classesData = await client
        .from('classes').select('id, nom').eq('etablissement_id', etablissementId!).order('nom');
    final classes = List<Map<String, dynamic>>.from(classesData);
    if (!mounted) return;
    if (classes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Crée d'abord une classe"), backgroundColor: Colors.red),
      );
      return;
    }
    String? classeId = classes.first['id'];
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Importer dans quelle classe ?'),
        content: StatefulBuilder(
          builder: (ctx, setLocal) => DropdownButtonFormField<String>(
            initialValue: classeId,
            decoration: const InputDecoration(labelText: 'Classe', border: OutlineInputBorder()),
            items: [
              for (final cl in classes)
                DropdownMenuItem(value: cl['id'] as String, child: Text(cl['nom'])),
            ],
            onChanged: (v) => setLocal(() => classeId = v),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Choisir le fichier')),
        ],
      ),
    );
    if (confirme != true || classeId == null) return;

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    final bytes = picked?.files.single.bytes;
    if (bytes == null) return;

    setState(() => loading = true);
    var ok = 0;
    final erreurs = <String>[];
    try {
      final decoder = SpreadsheetDecoder.decodeBytes(bytes);
      final table = decoder.tables.values.first;
      final rows = table.rows;
      if (rows.isEmpty) throw 'Fichier vide';
      final colonnes = <String, int>{};
      for (var i = 0; i < rows.first.length; i++) {
        colonnes[_norm(_cellText(rows.first[i]))] = i;
      }
      String val(List<dynamic> row, String entete) {
        final i = colonnes[_norm(entete)];
        if (i == null || i >= row.length) return '';
        return _cellText(row[i]);
      }

      final annee = await client
          .from('annees_scolaires').select('id').eq('libelle', widget.anneeScolaire).single();

      for (final row in rows.skip(1)) {
        final nom = val(row, 'Nom');
        if (nom.isEmpty) continue;
        if (val(row, 'Matricule').contains('EXEMPLE')) continue;
        try {
          var sexe = val(row, 'Sexe');
          if (sexe.toUpperCase().startsWith('M')) sexe = 'Masculin';
          if (sexe.toUpperCase().startsWith('F')) sexe = 'Féminin';
          final inserted = await client.from('eleves').insert({
            'matricule': val(row, 'Matricule'),
            'nom': nom,
            'prenom': val(row, 'Prénom'),
            'sexe': sexe.isEmpty ? null : sexe,
            'date_naissance': _dateIso(val(row, 'Date de naissance')),
            'lieu_naissance': val(row, 'Lieu de naissance'),
            'nationalite': val(row, 'Nationalité'),
            'nom_pere': val(row, 'Nom du père'),
            'profession_pere': val(row, 'Profession du père'),
            'nom_mere': val(row, 'Nom de la mère'),
            'profession_mere': val(row, 'Profession de la mère'),
            'nom_tuteur': val(row, 'Nom du tuteur'),
            'contact_parent': val(row, 'Contact parent'),
            'adresse': val(row, 'Adresse'),
            'etablissement_id': etablissementId,
          }).select('id').single();
          final red = val(row, 'Redoublant').toLowerCase();
          await client.from('inscriptions').insert({
            'eleve_id': inserted['id'],
            'classe_id': classeId,
            'annee_id': annee['id'],
            'redoublant': red == 'oui' || red == 'true' || red == '1',
          });
          ok++;
        } catch (e) {
          erreurs.add('$nom : $e');
        }
      }
    } catch (e) {
      erreurs.add('Lecture du fichier : $e');
    }
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import terminé'),
        content: SingleChildScrollView(
          child: Text(
            '$ok élève(s) importé(s) et inscrit(s).' +
                (erreurs.isEmpty ? '' : '\n\nÉchecs :\n${erreurs.join('\n')}'),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _imprimerListe() async {
    if (etablissementId == null) return;
    final client = Supabase.instance.client;
    final classesData = await client
        .from('classes').select('id, nom').eq('etablissement_id', etablissementId!).order('nom');
    final classes = List<Map<String, dynamic>>.from(classesData);
    if (!mounted) return;
    if (classes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Crée d'abord une classe"), backgroundColor: Colors.red),
      );
      return;
    }
    String? classeId = classes.first['id'];
    String classeNom = classes.first['nom'];
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Imprimer quelle classe ?'),
        content: StatefulBuilder(
          builder: (ctx, setLocal) => DropdownButtonFormField<String>(
            initialValue: classeId,
            decoration: const InputDecoration(labelText: 'Classe', border: OutlineInputBorder()),
            items: [
              for (final cl in classes)
                DropdownMenuItem(value: cl['id'] as String, child: Text(cl['nom'])),
            ],
            onChanged: (v) => setLocal(() {
              classeId = v;
              classeNom = classes.firstWhere((c) => c['id'] == v)['nom'];
            }),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Imprimer')),
        ],
      ),
    );
    if (confirme != true || classeId == null) return;

    final etab = await client
        .from('etablissements').select().eq('id', etablissementId!).single();
    final annee = await client
        .from('annees_scolaires').select('id').eq('libelle', widget.anneeScolaire).single();
    final ins = await client
        .from('inscriptions')
        .select('redoublant, eleves(*)')
        .eq('classe_id', classeId!)
        .eq('annee_id', annee['id']);
    final liste = List<Map<String, dynamic>>.from(ins);
    liste.sort((a, b) => '${a['eleves']['nom']} ${a['eleves']['prenom']}'
        .compareTo('${b['eleves']['nom']} ${b['eleves']['prenom']}'));

    pw.MemoryImage? logo;
    if (etab['logo_url'] != null) {
      try {
        final r = await http.get(Uri.parse(etab['logo_url']));
        if (r.statusCode == 200) logo = pw.MemoryImage(r.bodyBytes);
      } catch (_) {}
    }

    String txt(dynamic v) => (v ?? '').toString();
    pw.Widget ligne(String t, {bool gras = false, bool italique = false, double taille = 10, pw.TextAlign align = pw.TextAlign.left}) {
      if (t.isEmpty) return pw.SizedBox();
      return pw.Text(t,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: taille,
            fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal,
            fontStyle: italique ? pw.FontStyle.italic : pw.FontStyle.normal,
          ));
    }

    pw.Widget entete() {
      return pw.Column(children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                ligne(txt(etab['nom']), gras: true, taille: 12, align: pw.TextAlign.left),
                ligne('Tél : ${txt(etab['telephone'])}   BP : ${txt(etab['bp'])}',
                    align: pw.TextAlign.left),
                ligne('e-mail ${txt(etab['email'])}', align: pw.TextAlign.left),
                ligne('Année Scolaire   ${widget.anneeScolaire}',
                    gras: true, align: pw.TextAlign.left),
              ]),
            ),
            pw.SizedBox(
              width: 130,
              child: pw.Column(children: [
                if (logo != null) pw.Image(logo, width: 64, height: 64),
                pw.SizedBox(height: 4),
                ligne(txt(etab['immatriculation'] ?? etab['numero_immatriculation']),
                    gras: true, taille: 9, align: pw.TextAlign.center),
              ]),
            ),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                ligne(txt(etab['pays']).isEmpty ? 'REPUBLIQUE DU CAMEROUN' : txt(etab['pays']), gras: true, taille: 11, align: pw.TextAlign.center),
                ligne(txt(etab['devise']).isEmpty ? 'Paix-Travail-Patrie' : txt(etab['devise']), italique: true, align: pw.TextAlign.center),
                if (txt(etab['region']).isNotEmpty)
                  ligne("Région de l'${etab['region']}", align: pw.TextAlign.center),
                if (txt(etab['departement']).isNotEmpty)
                  ligne('Département de ${etab['departement']}', align: pw.TextAlign.center),
                if (txt(etab['arrondissement']).isNotEmpty)
                  ligne('Arrondissement de ${etab['arrondissement']}', align: pw.TextAlign.center),
              ]),
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(thickness: 1.2),
        pw.SizedBox(height: 10),
      ]);
    }

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 30, 36, 30),
        header: (_) => entete(),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Page ${ctx.pageNumber} / ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 9)),
        ),
        build: (_) => [
          pw.Center(
            child: pw.Text('LISTE DÉFINITIVE DES ÉLÈVES',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 4),
          pw.Row(children: [
            pw.Expanded(
              child: pw.Text('Classe : $classeNom',
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            ),
            pw.Expanded(
              child: pw.Text(
                'Eff : ${liste.length}    G : ${liste.where((e) => !txt(e['eleves']['sexe']).startsWith('F')).length}    F : ${liste.where((e) => txt(e['eleves']['sexe']).startsWith('F')).length}',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Expanded(child: pw.SizedBox()),
          ]),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['N°', 'Matricule', 'Nom et prénom', 'Sexe', 'Né(e) le', 'À', 'Red.'],
            border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellStyle: const pw.TextStyle(fontSize: 10),
            columnWidths: {
              0: const pw.FixedColumnWidth(30),
              1: const pw.FixedColumnWidth(95),
              2: const pw.FlexColumnWidth(),
              3: const pw.FixedColumnWidth(38),
              4: const pw.FixedColumnWidth(72),
              5: const pw.FixedColumnWidth(85),
              6: const pw.FixedColumnWidth(38),
            },
            data: [
              for (var i = 0; i < liste.length; i++)
                [
                  '${i + 1}',
                  txt(liste[i]['eleves']['matricule']),
                  '${txt(liste[i]['eleves']['nom'])} ${txt(liste[i]['eleves']['prenom'])}',
                  txt(liste[i]['eleves']['sexe']).startsWith('F') ? 'F' : 'M',
                  txt(liste[i]['eleves']['date_naissance']),
                  txt(liste[i]['eleves']['lieu_naissance']),
                  liste[i]['redoublant'] == true ? 'Oui' : '',
                ],
            ],
          ),
          pw.SizedBox(height: 24),
          pw.Row(children: [
            pw.Expanded(child: pw.SizedBox()),
            pw.SizedBox(width: 130),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(
                    'Fait à ${txt(etab['ville'])}, le ${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}'),
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 42),
                  child: pw.Text("Le Chef d'Établissement",
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                ),
              ]),
            ),
          ]),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (_) async => doc.save(),
      name: 'liste_eleves_$classeNom.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibles = eleves.where((e) =>
        '${e['nom']} ${e['prenom']} ${e['matricule']}'.toLowerCase().contains(recherche.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Élèves'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Imprimer la liste par classe',
            onPressed: _imprimerListe,
          ),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Télécharger le modèle Excel',
            onPressed: _telechargerModele,
          ),
          IconButton(
            icon: const Icon(Icons.upload_file),
            tooltip: 'Importer une liste Excel',
            onPressed: _importerExcel,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ouvrirFormulaire(),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Nouvel élève'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Column(
                        children: [
                          if (widget.superviseur)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: DropdownButtonFormField<String>(
                                initialValue: etablissementId,
                                decoration: const InputDecoration(
                                  labelText: 'Établissement',
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(),
                                ),
                                items: [
                                  for (final e in etablissements)
                                    DropdownMenuItem(value: e['id'] as String, child: Text(e['nom'])),
                                ],
                                onChanged: (v) {
                                  setState(() {
                                    etablissementId = v;
                                    loading = true;
                                  });
                                  _load();
                                },
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  onChanged: (v) => setState(() => recherche = v),
                                  decoration: InputDecoration(
                                    hintText: 'Rechercher un élève, un matricule...',
                                    prefixIcon: const Icon(Icons.search),
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Chip(
                                avatar: const Icon(Icons.groups, size: 18, color: _blue),
                                label: Text('${visibles.length} élève(s)'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: visibles.isEmpty
                          ? const Center(child: Text('Aucun élève'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: visibles.length,
                              itemBuilder: (_, i) {
                                final e = visibles[i];
                                return Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      radius: 26,
                                      backgroundColor: _blue,
                                      backgroundImage: e['photo_url'] != null ? NetworkImage(e['photo_url']) : null,
                                      child: e['photo_url'] == null
                                          ? Text((e['nom'] ?? '?')[0].toUpperCase(),
                                              style: const TextStyle(color: Colors.white))
                                          : null,
                                    ),
                                    title: Text('${e['nom']} ${e['prenom'] ?? ''}',
                                        style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text([
                                      if ((e['matricule'] ?? '') != '') 'Matricule : ${e['matricule']}',
                                      if (classeParEleve[e['id']] != null)
                                        'Classe ${widget.anneeScolaire} : ${classeParEleve[e['id']]}',
                                      if ((e['contact_parent'] ?? '') != '') 'Parent : ${e['contact_parent']}',
                                    ].join('\n')),
                                    isThreeLine: true,
                                    onTap: () => _ouvrirFormulaire(e),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class EleveFormScreen extends StatefulWidget {
  final Map<String, dynamic>? eleve;
  final String etablissementId;
  final String anneeScolaire;
  const EleveFormScreen({super.key, this.eleve, required this.etablissementId, required this.anneeScolaire});
  @override
  State<EleveFormScreen> createState() => _EleveFormScreenState();
}

class _EleveFormScreenState extends State<EleveFormScreen> {
  final Map<String, TextEditingController> c = {};
  String? sexe;
  DateTime? dateNaissance;
  String? photoUrl;
  XFile? photoFile;
  List<Map<String, dynamic>> classes = [];
  String? classeId;
  bool redoublant = false;
  bool saving = false;

  static const champs = [
    'matricule', 'nom', 'prenom', 'nationalite', 'lieu_naissance',
    'nom_pere', 'profession_pere', 'nom_mere', 'profession_mere',
    'nom_tuteur', 'contact_parent', 'adresse',
  ];

  @override
  void initState() {
    super.initState();
    for (final f in champs) {
      c[f] = TextEditingController(text: widget.eleve?[f] ?? '');
    }
    sexe = widget.eleve?['sexe'];
    photoUrl = widget.eleve?['photo_url'];
    if (widget.eleve?['date_naissance'] != null) {
      dateNaissance = DateTime.parse(widget.eleve!['date_naissance']);
    }
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    final data = await Supabase.instance.client
        .from('classes').select('id, nom').eq('etablissement_id', widget.etablissementId).order('nom');
    if (!mounted) return;
    setState(() => classes = List<Map<String, dynamic>>.from(data));
  }

  Future<void> _save() async {
    if (c['nom']!.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Le nom de l'élève est obligatoire"), backgroundColor: Colors.red),
      );
      return;
    }
    setState(() => saving = true);
    try {
      final client = Supabase.instance.client;
      if (photoFile != null) {
        final bytes = await photoFile!.readAsBytes();
        final path = 'eleve_${DateTime.now().millisecondsSinceEpoch}.png';
        await client.storage.from('photos').uploadBinary(path, bytes);
        photoUrl = client.storage.from('photos').getPublicUrl(path);
      }
      final data = {
        for (final f in champs) f: c[f]!.text.trim(),
        'sexe': sexe,
        'date_naissance': dateNaissance?.toIso8601String().substring(0, 10),
        'photo_url': photoUrl,
        'etablissement_id': widget.etablissementId,
      };
      if (widget.eleve == null) {
        final inserted = await client.from('eleves').insert(data).select('id').single();
        if (classeId != null) {
          final annee = await client
              .from('annees_scolaires').select('id').eq('libelle', widget.anneeScolaire).single();
          await client.from('inscriptions').insert({
            'eleve_id': inserted['id'],
            'classe_id': classeId,
            'annee_id': annee['id'],
            'redoublant': redoublant,
          });
        }
      } else {
        await client.from('eleves').update(data).eq('id', widget.eleve!['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _section(String titre, List<Widget> enfants) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _blue)),
            const SizedBox(height: 16),
            ...enfants,
          ],
        ),
      ),
    );
  }

  Widget _champ(String f, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: c[f],
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), border: const OutlineInputBorder()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: Text(widget.eleve == null ? 'Nouvel élève' : "Fiche de l'élève")),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _section('Identité', [
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final f = await ImagePicker().pickImage(source: ImageSource.gallery);
                          if (f != null) setState(() => photoFile = f);
                        },
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: _blue,
                          backgroundImage: photoUrl != null && photoFile == null ? NetworkImage(photoUrl!) : null,
                          child: photoUrl == null || photoFile != null
                              ? const Icon(Icons.add_a_photo, color: Colors.white, size: 34)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text("Photo de l'élève", style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _champ('matricule', 'Matricule', Icons.badge_outlined),
                _champ('nom', 'Nom *', Icons.person_outline),
                _champ('prenom', 'Prénom', Icons.person_outline),
                DropdownButtonFormField<String>(
                  initialValue: sexe,
                  decoration: const InputDecoration(labelText: 'Sexe', prefixIcon: Icon(Icons.wc), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'Masculin', child: Text('Masculin')),
                    DropdownMenuItem(value: 'Féminin', child: Text('Féminin')),
                  ],
                  onChanged: (v) => setState(() => sexe = v),
                ),
                const SizedBox(height: 14),
                _champ('nationalite', 'Nationalité', Icons.flag_outlined),
              ]),
              _section('Naissance', [
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: dateNaissance ?? DateTime(2012),
                      firstDate: DateTime(1990),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) setState(() => dateNaissance = d);
                  },
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(dateNaissance == null
                      ? 'Date de naissance'
                      : 'Né(e) le ${dateNaissance!.day}/${dateNaissance!.month}/${dateNaissance!.year}'),
                ),
                const SizedBox(height: 14),
                _champ('lieu_naissance', 'Lieu de naissance', Icons.place_outlined),
              ]),
              _section('Parents / Tuteur', [
                _champ('nom_pere', 'Nom du père', Icons.man_outlined),
                _champ('profession_pere', 'Profession du père', Icons.work_outline),
                _champ('nom_mere', 'Nom de la mère', Icons.woman_outlined),
                _champ('profession_mere', 'Profession de la mère', Icons.work_outline),
                _champ('nom_tuteur', 'Nom du tuteur', Icons.supervisor_account_outlined),
                _champ('contact_parent', 'Contact parent', Icons.phone_outlined),
                _champ('adresse', 'Adresse / Quartier', Icons.home_outlined),
              ]),
              if (widget.eleve == null)
                _section('Inscription ${widget.anneeScolaire}', [
                  DropdownButtonFormField<String>(
                    initialValue: classeId,
                    decoration: const InputDecoration(labelText: 'Classe', prefixIcon: Icon(Icons.meeting_room), border: OutlineInputBorder()),
                    items: [
                      for (final cl in classes)
                        DropdownMenuItem(value: cl['id'] as String, child: Text(cl['nom'])),
                    ],
                    onChanged: (v) => setState(() => classeId = v),
                  ),
                  SwitchListTile(
                    title: const Text('Redoublant'),
                    value: redoublant,
                    onChanged: (v) => setState(() => redoublant = v),
                  ),
                ]),
              FilledButton.icon(
                onPressed: saving ? null : _save,
                icon: saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save),
                label: Text(saving ? 'Enregistrement...' : 'Enregistrer'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
