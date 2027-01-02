import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

String _f(double? v) => v == null ? '-' : v.toStringAsFixed(2).replaceAll('.', ',');

Future<Uint8List> buildStatistiquesPdf({
  required Map<String, dynamic> etab,
  required String anneeScolaire,
  required Uint8List? logoBytes,
  required int trimestre,
  required List<Map<String, dynamic>> lignes,
}) async {
  String txt(dynamic v) => (v ?? '').toString();
  final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);
  pw.Widget ligne(String t, {bool gras = false, bool italique = false, double taille = 10, pw.TextAlign align = pw.TextAlign.left}) {
    if (t.isEmpty) return pw.SizedBox();
    return pw.Text(t, textAlign: align, style: pw.TextStyle(fontSize: taille,
      fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontStyle: italique ? pw.FontStyle.italic : pw.FontStyle.normal));
  }
  pw.Widget entete() => pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        ligne(txt(etab['nom']), gras: true, taille: 12),
        ligne('BP ${txt(etab['bp'])} ${txt(etab['ville'])}   Tel  ${txt(etab['telephone'])}'),
        ligne('e-mail ${txt(etab['email'])}'),
        ligne('Année Scolaire   $anneeScolaire', gras: true),
      ])),
      pw.SizedBox(width: 130, child: pw.Column(children: [
        if (logo != null) pw.Image(logo, width: 64, height: 64),
        pw.SizedBox(height: 4),
        ligne(txt(etab['immatriculation'] ?? etab['numero_immatriculation']), gras: true, taille: 9, align: pw.TextAlign.center),
      ])),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        ligne(txt(etab['pays']).isEmpty ? 'REPUBLIQUE DU CAMEROUN' : txt(etab['pays']), gras: true, taille: 11, align: pw.TextAlign.center),
        ligne(txt(etab['devise']).isEmpty ? 'Paix-Travail-Patrie' : txt(etab['devise']), italique: true, align: pw.TextAlign.center),
        if (txt(etab['region']).isNotEmpty) ligne("Region de l'${etab['region']}", align: pw.TextAlign.center),
        if (txt(etab['departement']).isNotEmpty) ligne('Département de ${etab['departement']}', align: pw.TextAlign.center),
        if (txt(etab['arrondissement']).isNotEmpty) ligne('Arrondissement de ${etab['arrondissement']}', align: pw.TextAlign.center),
      ])),
    ]),
    pw.SizedBox(height: 8), pw.Divider(thickness: 1.2), pw.SizedBox(height: 10),
  ]);

  const bleu = PdfColor.fromInt(0xFFBDD7EE);
  pw.Widget c(String t, {bool gras = false, PdfColor? fond}) => pw.Container(
    color: fond, padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 1),
    child: pw.Text(t, textAlign: pw.TextAlign.center,
      style: pw.TextStyle(fontSize: 7, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)));

  List<pw.Widget> rangee(Map<String, dynamic> l) {
    final total = l['total'] == true;
    final fondT = total ? bleu : bleu;
    String n(String k) => '${l[k] ?? 0}';
    String pc(String k) => l[k] == null ? '-' : _f((l[k] as num).toDouble());
    return [
      c('${l['classe']}', gras: total),
      c(n('insG')), c(n('insF')), c(n('insT'), gras: true, fond: fondT),
      c(n('evaG')), c(n('evaF')), c(n('evaT'), gras: true, fond: fondT),
      c(n('supG')), c(n('supF')), c(n('supT'), gras: true, fond: fondT),
      c(pc('pcG')), c(pc('pcF')), c(pc('pcT'), gras: true, fond: fondT),
      c(n('thG')), c(n('thF')), c(n('thT'), gras: true, fond: fondT),
      c(pc('moyGen'), gras: true),
      c(pc('forteG')), c(pc('forteF')),
      c(pc('faibleG')), c(pc('faibleF')),
    ];
  }

  final doc = pw.Document();
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(24),
    build: (_) => pw.Column(children: [
      entete(),
      pw.Text('FICHE STATISTIQUE DES RESULTATS DU ${trimestre}e TRIMESTRE / ANNEE SCOLAIRE $anneeScolaire',
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.Text('ETABLISSEMENT : ${txt(etab['nom'])}',
        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 10),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5),
        columnWidths: {0: const pw.FlexColumnWidth(2.2),
          for (var i = 1; i < 21; i++) i: const pw.FlexColumnWidth(1)},
        children: [
          pw.TableRow(children: [
            c('Classes', gras: true), c('Inscrits', gras: true), c(''), c(''),
            c('Evalués', gras: true), c(''), c(''),
            c('Moy >= 10', gras: true), c(''), c(''),
            c('% de Réussite', gras: true), c(''), c(''),
            c('Nbre T.H.', gras: true), c(''), c(''),
            c('Moy Gen', gras: true),
            c('Plus Forte Moyenne', gras: true), c(''),
            c('Plus Faible Moyenne', gras: true), c(''),
          ]),
          pw.TableRow(children: [
            c(''), c('G', gras: true), c('F', gras: true), c('T', gras: true, fond: bleu),
            c('G', gras: true), c('F', gras: true), c('T', gras: true, fond: bleu),
            c('G', gras: true), c('F', gras: true), c('T', gras: true, fond: bleu),
            c('G', gras: true), c('F', gras: true), c('T', gras: true, fond: bleu),
            c('G', gras: true), c('F', gras: true), c('T', gras: true, fond: bleu),
            c(''), c('G', gras: true), c('F', gras: true), c('G', gras: true), c('F', gras: true),
          ]),
          for (final l in lignes) pw.TableRow(children: rangee(l)),
        ],
      ),
    ]),
  ));
  return doc.save();
}
