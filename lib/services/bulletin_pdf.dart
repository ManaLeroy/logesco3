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
  const EleveBulletin(this.nom, this.groupes);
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
            ligne('E-mail : ${txt(etab['email'])}'),
            ligne('Annee Scolaire : $anneeScolaire', gras: true),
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
            ligne(txt(etab['pays']), gras: true, taille: 10,
                align: pw.TextAlign.center),
            ligne(txt(etab['devise']), italique: true,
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

Future<Uint8List> buildBulletinsPdf({
  required Map<String, dynamic> etab,
  required String anneeScolaire,
  required Uint8List? logoBytes,
  required String classe,
  required int effectif,
  required String trimestre,
  required List<EleveBulletin> eleves,
}) async {
  final doc = pw.Document();
  final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);
  for (final eleve in eleves) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(18),
      build: (_) => pw.Column(children: [
        _entete(etab, anneeScolaire, logo),
        pw.Text('BULLETIN DE NOTES - $trimestre',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
          pw.Text('Nom : ${eleve.nom}',
              style: const pw.TextStyle(fontSize: 8.5)),
          pw.Text('Classe : $classe', style: const pw.TextStyle(fontSize: 8.5)),
          pw.Text('Effectif : $effectif',
              style: const pw.TextStyle(fontSize: 8.5)),
        ]),
        pw.SizedBox(height: 6),
        _tableau(eleve.groupes),
      ]),
    ));
  }
  return doc.save();
}