import io, re
p='lib/services/statistiques_pdf.dart'
s=io.open(p,encoding='utf-8').read()
# --- Entete : bloc etablissement comme la liste des eleves ---
s=s.replace("pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [",
            "pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [",1)
s=re.sub(r"ligne\(txt\(etab\['nom'\]\), gras: true, taille: 12[^)]*\),",
         "ligne(txt(etab['nom']), gras: true, taille: 12, align: pw.TextAlign.left),", s, count=1)
s=re.sub(r"ligne\('BP .*?\),\n",
         "ligne('Tél : ${txt(etab['telephone'])}   BP : ${txt(etab['bp'])}', align: pw.TextAlign.left),\n", s, count=1)
s=re.sub(r"ligne\('e-mail .*?\),\n",
         "ligne('e-mail ${txt(etab['email'])}', align: pw.TextAlign.left),\n", s, count=1)
s=re.sub(r"ligne\('Année Scolaire.*?\),\n",
         "ligne('Année Scolaire   $anneeScolaire', gras: true, align: pw.TextAlign.left),\n", s, count=1)
s=s.replace('ligne("Region de l\'${etab[\'region\']}"', 'ligne("Région de l\'${etab[\'region\']}"')
# --- Pied : comme la liste des eleves ---
ancien = re.search(r"      pw\.SizedBox\(height: 24\),\n      pw\.Padding\(padding: const pw\.EdgeInsets\.only\(right: 42\.5\).*?\]\}\)\)\),\n", s, flags=re.S)
print('pied trouve:', ancien is not None)
nouveau = """      pw.SizedBox(height: 24),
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
"""
s=s[:ancien.start()] + nouveau + s[ancien.end():]
io.open(p,'w',encoding='utf-8',newline='').write(s)
print('OK')
