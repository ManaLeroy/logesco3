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
        ligne(txt(etab['nom']), gras: true, taille: 12, align: pw.TextAlign.left),
        ligne('Tél : ${txt(etab['telephone'])}   BP : ${txt(etab['bp'])}', align: pw.TextAlign.left),
        ligne('e-mail ${txt(etab['email'])}', align: pw.TextAlign.left),
        ligne('Année Scolaire   $anneeScolaire', gras: true, align: pw.TextAlign.left),
      ])),
      pw.SizedBox(width: 130, child: pw.Column(children: [
        if (logo != null) pw.Image(logo, width: 64, height: 64),
        pw.SizedBox(height: 4),
        ligne(txt(etab['immatriculation'] ?? etab['numero_immatriculation']), gras: true, taille: 9, align: pw.TextAlign.center),
      ])),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        ligne(txt(etab['pays']).isEmpty ? 'REPUBLIQUE DU CAMEROUN' : txt(etab['pays']), gras: true, taille: 11, align: pw.TextAlign.center),
        ligne(txt(etab['devise']).isEmpty ? 'Paix-Travail-Patrie' : txt(etab['devise']), italique: true, align: pw.TextAlign.center),
        if (txt(etab['region']).isNotEmpty) ligne("Région de l'${etab['region']}", align: pw.TextAlign.center),
        if (txt(etab['departement']).isNotEmpty) ligne('Département de ${etab['departement']}', align: pw.TextAlign.center),
        if (txt(etab['arrondissement']).isNotEmpty) ligne('Arrondissement de ${etab['arrondissement']}', align: pw.TextAlign.center),
      ])),
    ]),
    pw.SizedBox(height: 8), pw.Divider(thickness: 1.2), pw.SizedBox(height: 10),
  ]);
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
  pw.Widget c(String t, {bool gras = false, PdfColor? fond, pw.TextAlign align = pw.TextAlign.center}) => pw.Container(
    color: fond, alignment: pw.Alignment.center,
    padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 1),
    child: pw.Text(t, textAlign: align,
      style: pw.TextStyle(fontSize: 7, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)));
  pw.Widget ch(String t, {PdfColor? fond}) => pw.Container(
    decoration: pw.BoxDecoration(color: fond, border: pw.Border.all(width: 0.5)),
    alignment: pw.Alignment.center,
    padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 1),
    child: pw.Text(t, textAlign: pw.TextAlign.center,
      style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)));
  pw.Widget groupe(String t) => pw.Expanded(flex: 30, child: pw.Column(children: [
    pw.Expanded(child: ch(t)),
    pw.SizedBox(height: 13, child: pw.Row(children: [
      pw.Expanded(child: ch('G')), pw.Expanded(child: ch('F')),
      pw.Expanded(child: ch('T', fond: bleu)),
    ])),
  ]));
  pw.Widget groupe2(String t) => pw.Expanded(flex: 20, child: pw.Column(children: [
    pw.Expanded(child: ch(t)),
    pw.SizedBox(height: 13, child: pw.Row(children: [
      pw.Expanded(child: ch('G')), pw.Expanded(child: ch('F')),
    ])),
  ]));
  pw.Widget enteteTableau() => pw.SizedBox(height: 36, child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Expanded(flex: 22, child: ch('CLASSES')),
      groupe('INSCRITS'), groupe('EVALUÉS'), groupe('MOY >= 10'),
      groupe('% DE\nRÉUSSITE'), groupe('NBRE\nT.H.'),
      pw.Expanded(flex: 10, child: ch('MOY\nGEN')),
      groupe2('PLUS FORTE\nMOYENNE'), groupe2('PLUS FAIBLE\nMOYENNE'),
    ]));

  List<pw.Widget> rangee(Map<String, dynamic> l) {
    final total = l['total'] == true;
    final fondLigne = total ? bleu : null;
    String n(String k) => '${l[k] ?? 0}';
    String pc(String k) => l[k] == null ? '-' : _f((l[k] as num).toDouble());
    return [
      c('${l['classe']}', gras: total, fond: fondLigne, align: pw.TextAlign.left),
      c(n('insG'), fond: fondLigne), c(n('insF'), fond: fondLigne), c(n('insT'), gras: true, fond: bleu),
      c(n('evaG'), fond: fondLigne), c(n('evaF'), fond: fondLigne), c(n('evaT'), gras: true, fond: bleu),
      c(n('supG'), fond: fondLigne), c(n('supF'), fond: fondLigne), c(n('supT'), gras: true, fond: bleu),
      c(pc('pcG'), fond: fondLigne), c(pc('pcF'), fond: fondLigne), c(pc('pcT'), gras: true, fond: bleu),
      c(n('thG'), fond: fondLigne), c(n('thF'), fond: fondLigne), c(n('thT'), gras: true, fond: bleu),
      c(pc('moyGen'), gras: true, fond: fondLigne),
      c(pc('forteG'), fond: fondLigne), c(pc('forteF'), fond: fondLigne),
      c(pc('faibleG'), fond: fondLigne), c(pc('faibleF'), fond: fondLigne),
    ];
  }

  final maintenant = DateTime.now();
  final date = '${maintenant.day.toString().padLeft(2, '0')}/${maintenant.month.toString().padLeft(2, '0')}/${maintenant.year}';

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
      enteteTableau(),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5),
        columnWidths: {0: const pw.FlexColumnWidth(22),
          for (var i = 1; i < 21; i++) i: const pw.FlexColumnWidth(10)},
        children: [
          for (final l in lignes) pw.TableRow(children: rangee(l)),
        ],
      ),
      pw.SizedBox(height: 24),
      pw.Row(children: [
        pw.Expanded(child: pw.SizedBox()),
        pw.SizedBox(width: 130),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Fait à ${txt(etab['ville'])}, le $date'),
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 42),
              child: pw.Text("Le Chef d'Établissement",
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ),
          ]),
        ),
      ]),
    ]),
  ));
  return doc.save();
}
