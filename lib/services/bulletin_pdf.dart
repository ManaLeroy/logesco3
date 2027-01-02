import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class LigneBulletin {
  final String matiere, professeur;
  final double? note1, note2;
  final double coeff, minNote, maxNote;
  final String? texte1, texte2; // 'A' ou 'J' affiche a la place de la note
  const LigneBulletin(this.matiere, this.professeur, this.note1, this.note2,
      this.coeff, this.minNote, this.maxNote, {this.texte1, this.texte2});
  double get note => ((note1 ?? 0) + (note2 ?? 0)) / 2;
  double get noteCoeff => note * coeff;
}

class GroupeBulletin {
  final String titre;
  final List<LigneBulletin> lignes;
  const GroupeBulletin(this.titre, this.lignes);
  double get totalCoeff => lignes.fold(0, (s, l) => s + l.coeff);
  double get totalNoteCoeff => lignes.fold(0, (s, l) => s + l.noteCoeff);
}

class EleveBulletin {
  final String nom;
  final List<GroupeBulletin> groupes;
  final String matricule, sexe, naissance, parent, contact;
  final bool redoublant;
  final Uint8List? photoBytes;
  const EleveBulletin(this.nom, this.groupes, {
    this.matricule = '', this.sexe = '', this.naissance = '',
    this.parent = '', this.contact = '', this.redoublant = false,
    this.photoBytes,
  });
}

String fmtB(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

String coteB(double n) =>
    n >= 16 ? 'A+' : n >= 14 ? 'A' : n >= 12 ? 'B' : n >= 10 ? 'C' : 'D';

String appreciationB(double n) => n >= 16
    ? 'CTBA' : n >= 14 ? 'CBA' : n >= 12 ? 'CA' : n >= 10 ? 'CCA' : 'CNA';

// En-tete identique a celui de la liste des eleves
pw.Widget _entete(Map<String, dynamic> etab, String anneeScolaire,
    pw.MemoryImage? logo) {
  String txt(dynamic v) => (v ?? '').toString();
  pw.Widget ligne(String t,
      {bool gras = false, bool italique = false, double taille = 9,
      pw.TextAlign align = pw.TextAlign.left}) {
    if (t.isEmpty) return pw.SizedBox();
    return pw.Text(t,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: taille,
          fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: italique ? pw.FontStyle.italic : pw.FontStyle.normal,
        ));
  }

  return pw.Column(children: [
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
            ligne(txt(etab['nom']), gras: true, taille: 11),
            ligne('Tel : ${txt(etab['telephone'])}   BP : ${txt(etab['bp'])}'),
            ligne('e-mail ${txt(etab['email'])}'),
            ligne('Annee Scolaire   $anneeScolaire', gras: true),
          ]),
        ),
        pw.SizedBox(
          width: 90,
          child: pw.Column(children: [
            if (logo != null) pw.Image(logo, width: 54, height: 54),
            pw.SizedBox(height: 4),
            ligne(txt(etab['immatriculation'] ?? etab['numero_immatriculation']),
                gras: true, taille: 8, align: pw.TextAlign.center),
          ]),
        ),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
            ligne(txt(etab['pays']).isEmpty ? 'REPUBLIQUE DU CAMEROUN' : txt(etab['pays']), gras: true, taille: 10,
                align: pw.TextAlign.center),
            ligne(txt(etab['devise']).isEmpty ? 'Paix-Travail-Patrie' : txt(etab['devise']), italique: true,
                align: pw.TextAlign.center),
            if (txt(etab['region']).isNotEmpty)
              ligne("Region de l'${etab['region']}",
                  align: pw.TextAlign.center),
            if (txt(etab['departement']).isNotEmpty)
              ligne('Departement de ${etab['departement']}',
                  align: pw.TextAlign.center),
            if (txt(etab['arrondissement']).isNotEmpty)
              ligne('Arrondissement de ${etab['arrondissement']}',
                  align: pw.TextAlign.center),
          ]),
        ),
      ],
    ),
    pw.SizedBox(height: 6),
    pw.Divider(thickness: 1.2),
    pw.SizedBox(height: 8),
  ]);
}

pw.Widget _cellule(String t, {bool gras = false,
    pw.TextAlign align = pw.TextAlign.center}) =>
  pw.Padding(padding: const pw.EdgeInsets.all(2),
    child: pw.Text(t, textAlign: align,
      style: pw.TextStyle(fontSize: 7.5,
          fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)));

pw.Widget _notesEmpilees(LigneBulletin l) => pw.Column(children: [
      _cellule(l.texte1 ?? (l.note1 == null ? '-' : fmtB(l.note1!))),
      pw.Divider(height: 0.5, thickness: 0.5),
      _cellule(l.texte2 ?? (l.note2 == null ? '-' : fmtB(l.note2!))),
    ]);

pw.Widget _matiereProf(LigneBulletin l) => pw.Padding(
    padding: const pw.EdgeInsets.all(2),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
      pw.Text(l.matiere,
          style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
      pw.Text(l.professeur,
          style: pw.TextStyle(fontSize: 6.5, fontStyle: pw.FontStyle.italic)),
    ]));

pw.Widget _tableau(List<GroupeBulletin> groupes) {
  final totalCoeff = groupes.fold(0.0, (s, g) => s + g.totalCoeff);
  final totalNC = groupes.fold(0.0, (s, g) => s + g.totalNoteCoeff);
  final moyenne = totalCoeff == 0 ? 0.0 : totalNC / totalCoeff;
  final rows = <pw.TableRow>[];
  rows.add(pw.TableRow(
    decoration: const pw.BoxDecoration(color: PdfColors.blue900),
    children: [
      'Matieres/Prof.', 'Notes', 'Note', 'Coeff', 'Note x Coeff',
      'Cote', 'Appreciation', 'Min - Max'
    ].map((t) => pw.Padding(padding: const pw.EdgeInsets.all(3),
        child: pw.Text(t, textAlign: pw.TextAlign.center,
            style: pw.TextStyle(color: PdfColors.white, fontSize: 7.5,
                fontWeight: pw.FontWeight.bold)))).toList(),
  ));
  for (final g in groupes) {
    if (g.lignes.isEmpty) continue;
    rows.add(pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.blue100),
      children: [
        _cellule(g.titre, gras: true, align: pw.TextAlign.left),
        ...List.generate(7, (_) => pw.SizedBox()),
      ],
    ));
    for (final l in g.lignes) {
      rows.add(pw.TableRow(children: [
        _matiereProf(l),
        _notesEmpilees(l),
        _cellule(fmtB(l.note), gras: true),
        _cellule(fmtB(l.coeff)),
        _cellule(fmtB(l.noteCoeff)),
        _cellule(coteB(l.note)),
        _cellule(appreciationB(l.note)),
        _cellule('${fmtB(l.minNote)} - ${fmtB(l.maxNote)}'),
      ]));
    }
    rows.add(pw.TableRow(children: [
      _cellule('Total ${g.titre}', gras: true, align: pw.TextAlign.right),
      pw.SizedBox(), pw.SizedBox(),
      _cellule(fmtB(g.totalCoeff), gras: true),
      _cellule(fmtB(g.totalNoteCoeff), gras: true),
      pw.SizedBox(), pw.SizedBox(), pw.SizedBox(),
    ]));
  }
  rows.add(pw.TableRow(
    decoration: const pw.BoxDecoration(color: PdfColors.grey200),
    children: [
      _cellule('TOTAL GENERAL', gras: true, align: pw.TextAlign.right),
      pw.SizedBox(),
      _cellule(fmtB(moyenne), gras: true),
      _cellule(fmtB(totalCoeff), gras: true),
      _cellule(fmtB(totalNC), gras: true),
      _cellule(coteB(moyenne), gras: true),
      _cellule(appreciationB(moyenne), gras: true),
      pw.SizedBox(),
    ],
  ));
  return pw.Table(
    border: pw.TableBorder.all(width: 0.5),
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    columnWidths: const {
      0: pw.FlexColumnWidth(2.6), 1: pw.FlexColumnWidth(0.85),
      2: pw.FlexColumnWidth(0.85), 3: pw.FlexColumnWidth(0.7),
      4: pw.FlexColumnWidth(1.05), 5: pw.FlexColumnWidth(0.6),
      6: pw.FlexColumnWidth(1.05), 7: pw.FlexColumnWidth(1.35),
    },
    children: rows,
  );
}

pw.Widget _piedBulletin({
  required Map<String, dynamic> etab,
  required EleveBulletin eleve,
  required int rang,
  required double moyGenClasse,
  required double minMoy,
  required double maxMoy,
  required int nombreMoy,
  required double tauxReussite,
}) {
  final totalCoeff = eleve.groupes.fold(0.0, (s, g) => s + g.totalCoeff);
  final totalNC = eleve.groupes.fold(0.0, (s, g) => s + g.totalNoteCoeff);
  final moyenne = totalCoeff == 0 ? 0.0 : totalNC / totalCoeff;
  String rangTxt() => rang == 1 ? '1er' : '${rang}e';
  String dateTxt() =>
      '${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}';

  pw.Widget c(String t, {bool gras = false, pw.TextAlign align = pw.TextAlign.left}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        child: pw.Text(t,
            textAlign: align,
            style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );
  pw.Widget titre(String t) => pw.Container(
        color: PdfColors.grey200,
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Text(t,
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
      );

  final haut = pw.Table(
    border: pw.TableBorder.all(width: 0.5),
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    columnWidths: const {
      0: pw.FlexColumnWidth(1.25), 1: pw.FlexColumnWidth(0.45),
      2: pw.FlexColumnWidth(1.05), 3: pw.FlexColumnWidth(0.45),
      4: pw.FlexColumnWidth(1.15), 5: pw.FlexColumnWidth(0.75),
      6: pw.FlexColumnWidth(1.15), 7: pw.FlexColumnWidth(0.75),
      8: pw.FlexColumnWidth(1.35), 9: pw.FlexColumnWidth(1.0),
    },
    children: [
      pw.TableRow(children: [
        c('Abs NJust'), c('0', gras: true, align: pw.TextAlign.center),
        c('Avt Cond'), c(''),
        c('Total Notes'), c(fmtB(totalNC), gras: true, align: pw.TextAlign.center),
        c('Appr\u00e9ciation'), c(appreciationB(moyenne), gras: true, align: pw.TextAlign.center),
        c('Moy G\u00e9n Classe'), c(fmtB(moyGenClasse), gras: true, align: pw.TextAlign.center),
      ]),
      pw.TableRow(children: [
        c('Abs Just'), c('0', gras: true, align: pw.TextAlign.center),
        c('Bl\u00e2me cond'), c(''),
        c('Total Coeff'), c(fmtB(totalCoeff), gras: true, align: pw.TextAlign.center),
        c('Rang'), c(rangTxt(), gras: true, align: pw.TextAlign.center),
        c('[Min-Max]'), c('[${fmtB(minMoy)};${fmtB(maxMoy)}]', gras: true, align: pw.TextAlign.center),
      ]),
      pw.TableRow(children: [
        c('Retards'), c(''), c('Exclusion'), c(''),
        c('Moyenne'), c(fmtB(moyenne), gras: true, align: pw.TextAlign.center),
        c('Cote'), c(coteB(moyenne), gras: true, align: pw.TextAlign.center),
        c('Nombre Moy.'), c('$nombreMoy', gras: true, align: pw.TextAlign.center),
      ]),
      pw.TableRow(children: [
        c('Consignes'), c(''), c('Exclu. d\u00e9f.'), c(''),
        c(''), c(''), c(''), c(''),
        c('Taux r\u00e9ussite'), c('${fmtB(tauxReussite)} %', gras: true, align: pw.TextAlign.center),
      ]),
    ],
  );

  final bas = pw.Table(
    border: pw.TableBorder.all(width: 0.5),
    columnWidths: const {
      0: pw.FlexColumnWidth(2.4),
      1: pw.FlexColumnWidth(1.4),
      2: pw.FlexColumnWidth(1.6),
      3: pw.FlexColumnWidth(2.6),
    },
    children: [
      pw.TableRow(children: [
        pw.SizedBox(
          height: 64,
          child: c("Appr\u00e9ciation du travail de l'\u00e9l\u00e8ve"),
        ),
        pw.SizedBox(height: 64, child: c('Visa parent/Tuteur')),
        pw.SizedBox(height: 64, child: c('Visa du prof. Principal')),
        pw.SizedBox(
          height: 64,
          child: pw.Column(children: [
            c('${(etab['ville'] ?? '').toString().toUpperCase()}, le ${dateTxt()}',
                align: pw.TextAlign.center),
            c("Le Chef d'\u00c9tablissement", gras: true, align: pw.TextAlign.center),
          ]),
        ),
      ]),
    ],
  );

  final titres = pw.Table(
    border: pw.TableBorder.all(width: 0.5),
    columnWidths: const {
      0: pw.FlexColumnWidth(3.2),
      1: pw.FlexColumnWidth(3.8),
      2: pw.FlexColumnWidth(2.35),
    },
    children: [
      pw.TableRow(children: [
        titre('DISCIPLINE'),
        titre("TRAVAIL DE L'\u00c9L\u00c8VE"),
        titre('PROFIL DE LA CLASSE'),
      ]),
    ],
  );
  return pw.Column(children: [titres, haut, bas]);
}

// Haut du bulletin : photo 4x4 cm a gauche, informations, QR 4x4 cm a droite
pw.Widget _blocEleve(EleveBulletin e, String classe, int effectif, String titulaire) {
  const cote = 113.4; // 4 cm
  pw.Widget champ(String libelle, String valeur) => pw.RichText(text: pw.TextSpan(children: [
    pw.TextSpan(text: '$libelle ', style: const pw.TextStyle(fontSize: 8.5)),
    pw.TextSpan(text: valeur, style: pw.TextStyle(fontSize: 8.5,
      fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline)),
  ]));
  pw.Widget ligne(List<pw.Widget> champs) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 7),
    child: pw.Row(children: [
      for (var i = 0; i < champs.length; i++) ...[
        if (i > 0) pw.SizedBox(width: 10),
        i == 0 ? pw.Expanded(child: champs[i]) : champs[i],
      ],
    ]));
  final photo = e.photoBytes == null ? null : pw.MemoryImage(e.photoBytes!);
  return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Container(width: cote, height: cote,
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.7)),
      child: photo == null
        ? pw.Center(child: pw.Text('Photo', style: const pw.TextStyle(fontSize: 9)))
        : pw.Image(photo, fit: pw.BoxFit.cover)),
    pw.SizedBox(width: 10),
    pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      ligne([champ('Noms et Prénoms', e.nom), champ('Classe', classe)]),
      ligne([champ('Date et lieu de naissance', e.naissance),
             champ('Sexe', e.sexe), champ('Effectif', '$effectif')]),
      ligne([champ('Matricule', e.matricule),
             champ('Redoublant', e.redoublant ? 'Oui' : 'Non'),
             champ('Titulaire', titulaire)]),
      ligne([champ('Parent/Tuteur', e.parent), champ('Contact parent', e.contact)]),
    ])),
    pw.SizedBox(width: 10),
    pw.Container(width: cote, height: cote,
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.7)),
      padding: const pw.EdgeInsets.all(4),
      child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(),
        data: '${e.matricule} | ${e.nom} | $classe')),
  ]);
}

Future<Uint8List> buildBulletinsPdf({
  required Map<String, dynamic> etab,
  required String anneeScolaire,
  required Uint8List? logoBytes,
  required String classe,
  required int effectif,
  required String trimestre,
  required List<EleveBulletin> eleves,
  String titulaire = '',
}) async {
  final doc = pw.Document();
  final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);
  double moyenneEleve(EleveBulletin e) {
    final tc = e.groupes.fold(0.0, (s, g) => s + g.totalCoeff);
    final tn = e.groupes.fold(0.0, (s, g) => s + g.totalNoteCoeff);
    return tc == 0 ? 0.0 : tn / tc;
  }
  final moyennesClasse = [for (final e in eleves) moyenneEleve(e)];
  final triees = [...moyennesClasse]..sort((a, b) => b.compareTo(a));
  final moyGenClasse = moyennesClasse.isEmpty
      ? 0.0
      : moyennesClasse.reduce((a, b) => a + b) / moyennesClasse.length;
  final minMoy = triees.isEmpty ? 0.0 : triees.last;
  final maxMoy = triees.isEmpty ? 0.0 : triees.first;
  final nombreMoy = moyennesClasse.where((m) => m >= 10).length;
  final tauxReussite = moyennesClasse.isEmpty
      ? 0.0
      : nombreMoy * 100 / moyennesClasse.length;
  for (final eleve in eleves) {
    final rang = triees.indexOf(moyenneEleve(eleve)) + 1;
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(12),
      build: (_) => pw.FittedBox(fit: pw.BoxFit.contain, alignment: pw.Alignment.topCenter, child: pw.SizedBox(width: 571, child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        _entete(etab, anneeScolaire, logo),
        pw.Text('BULLETIN DE NOTES - $trimestre',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
                      _blocEleve(eleve, classe, effectif, titulaire),
                      pw.SizedBox(height: 6),
        _tableau(eleve.groupes),
        pw.SizedBox(height: 8),
        _piedBulletin(etab: etab, eleve: eleve, rang: rang, moyGenClasse: moyGenClasse, minMoy: minMoy, maxMoy: maxMoy, nombreMoy: nombreMoy, tauxReussite: tauxReussite),
      ]))),
    ));
  }
  return doc.save();
}