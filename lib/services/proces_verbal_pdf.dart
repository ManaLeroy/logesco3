import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'bulletin_pdf.dart';

String decisionB(double? n, {bool annuel = false}) {
  if (n == null) return '';
  if (n >= 16) return "TH + Félicitations";
  if (n >= 14) return "TH + Encouragements";
  if (n >= 12) return "TH";
  if (n >= 8) return '';
  if (n >= 7) return 'Avt T';
  if (n >= 6) return 'Blâme Travail';
  return annuel ? 'Exclusion définitive' : 'Exclusion temporaire';
}

Future<Uint8List> buildProcesVerbalPdf({
  required Map<String, dynamic> etab,
  required String anneeScolaire,
  required Uint8List? logoBytes,
  required String classe,
  required int effectif,
  required int garcons,
  required int filles,
  required String trimestre,
  required List<Map<String, dynamic>> eleves,
}) async {
  String txt(dynamic v) => (v ?? '').toString();
  final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);

  pw.Widget ligne(String t,
      {bool gras = false, bool italique = false, double taille = 10,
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

  pw.Widget entete() {
    return pw.Column(children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              ligne(txt(etab['nom']), gras: true, taille: 12),
              ligne('T\u00e9l : ${txt(etab['telephone'])}   BP : ${txt(etab['bp'])}'),
              ligne('e-mail ${txt(etab['email'])}'),
              ligne('Ann\u00e9e Scolaire   $anneeScolaire', gras: true),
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
                ligne("R\u00e9gion de l'${etab['region']}", align: pw.TextAlign.center),
              if (txt(etab['departement']).isNotEmpty)
                ligne('D\u00e9partement de ${etab['departement']}', align: pw.TextAlign.center),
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

  final moyennes = [
    for (final e in eleves)
      if (e['moyenne'] != null) (e['moyenne'] as num).toDouble(),
  ];
  final moyClasse = moyennes.isEmpty
      ? 0.0
      : moyennes.reduce((a, b) => a + b) / moyennes.length;
  final plusForte = moyennes.isEmpty
      ? 0.0
      : moyennes.reduce((a, b) => a > b ? a : b);
  final plusFaible = moyennes.isEmpty
      ? 0.0
      : moyennes.reduce((a, b) => a < b ? a : b);
  final ayantMoyenne = moyennes.where((m) => m >= 10).length;
  final pourcentage = moyennes.isEmpty
      ? 0.0
      : ayantMoyenne * 100 / moyennes.length;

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
          child: pw.Text('PROC\u00c8S VERBAL DU CONSEIL DE CLASSE',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 4),
        pw.Row(children: [
          pw.Expanded(
            child: pw.Text('Classe : $classe',
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          ),
          pw.Expanded(
            child: pw.Text('Eff : $effectif    G : $garcons    F : $filles',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          ),
          pw.Expanded(
            child: pw.Text(trimestre,
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          ),
        ]),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: ['Rang', 'Nom et pr\u00e9nom', 'Moyenne', 'C\u00f4te',
              'Appr\u00e9ciation', 'D\u00e9cision du conseil'],
          border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellAlignments: {
            0: pw.Alignment.center,
            2: pw.Alignment.center,
            3: pw.Alignment.center,
            4: pw.Alignment.center,
          },
          columnWidths: {
            0: const pw.FixedColumnWidth(42),
            1: const pw.FlexColumnWidth(2.2),
            2: const pw.FixedColumnWidth(62),
            3: const pw.FixedColumnWidth(42),
            4: const pw.FixedColumnWidth(82),
            5: const pw.FlexColumnWidth(1.8),
          },
          data: [
            for (final e in eleves)
              [
                '${e['rang'] ?? '-'}',
                '${e['nom']}',
                e['moyenne'] == null ? '-' : fmtB((e['moyenne'] as num).toDouble()),
                e['moyenne'] == null ? '' : coteB((e['moyenne'] as num).toDouble()),
                e['moyenne'] == null ? '' : appreciationB((e['moyenne'] as num).toDouble()),
                decisionB(e['moyenne'] == null ? null : (e['moyenne'] as num).toDouble(), annuel: trimestre.toLowerCase().contains('annu')),
              ],
          ],
        ),
        pw.SizedBox(height: 16),
        pw.Text('Bilan de la classe',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text('Moyenne de la classe : ${fmtB(moyClasse)}'),
        pw.Text('Plus forte moyenne : ${fmtB(plusForte)}'),
        pw.Text('Plus faible moyenne : ${fmtB(plusFaible)}'),
        pw.Text("\u00c9l\u00e8ves ayant la moyenne : $ayantMoyenne / ${moyennes.length} "
            '(${fmtB(pourcentage)} %)'),
        pw.SizedBox(height: 24),
        pw.Row(children: [
          pw.Expanded(child: pw.SizedBox()),
          pw.SizedBox(width: 130),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(
                  'Fait \u00e0 ${txt(etab['ville'])}, le ${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}'),
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 42),
                child: pw.Text("Le Chef d'\u00c9tablissement",
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ),
            ]),
          ),
        ]),
      ],
    ),
  );
  return doc.save();
}