import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class MatieresScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  const MatieresScreen({super.key, required this.superviseur, required this.etablissementNom});
  @override
  State<MatieresScreen> createState() => _MatieresScreenState();
}

class _MatieresScreenState extends State<MatieresScreen> {
  List<Map<String, dynamic>> matieres = [];
  List<Map<String, dynamic>> etablissements = [];
  String? etablissementId;
  bool loading = true;

  List<Map<String, dynamic>> get parentes => matieres.where((m) => m['parent_id'] == null).toList();
  List<Map<String, dynamic>> enfants(String id) => matieres.where((m) => m['parent_id'] == id).toList();

  num coefficientTotal(Map<String, dynamic> m) {
    final sous = enfants(m['id']);
    if (sous.isEmpty) return (m['coefficient'] as num?) ?? 1;
    return sous.fold<num>(0, (s, x) => s + ((x['coefficient'] as num?) ?? 1));
  }

  String fmt(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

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
        : await client.from('matieres').select().eq('etablissement_id', etablissementId!).order('nom');
    if (!mounted) return;
    setState(() {
      matieres = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _formulaire([Map<String, dynamic>? matiere, String? parentIdForce]) async {
    final nom = TextEditingController(text: matiere?['nom'] ?? '');
    final code = TextEditingController(text: matiere?['code'] ?? '');
    final groupe = TextEditingController(text: matiere?['groupe_option'] ?? '');
    final coef = TextEditingController(text: fmt((matiere?['coefficient'] as num?) ?? 1));
    String? parentId = matiere?['parent_id'] ?? parentIdForce;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(matiere == null ? 'Nouvelle matière' : 'Modifier la matière'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nom, decoration: const InputDecoration(labelText: 'Nom *', hintText: 'Ex : Français')),
            const SizedBox(height: 12),
            TextField(controller: code, decoration: const InputDecoration(labelText: 'Code', hintText: 'Ex : FR')),
            const SizedBox(height: 12),
            TextField(controller: groupe, decoration: const InputDecoration(labelText: "Groupe d'option", hintText: 'Ex : LV2 pour Allemand, Espagnol, Chinois')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: parentId,
              decoration: const InputDecoration(labelText: 'Sous-matière de', border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('— Matière principale —')),
                for (final p in parentes.where((p) => p['id'] != matiere?['id']))
                  DropdownMenuItem<String?>(value: p['id'] as String, child: Text(p['nom'])),
              ],
              onChanged: (v) => setLocal(() => parentId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: coef,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Coefficient',
                helperText: parentId == null ? 'Si elle a des sous-matières, le total sera la somme des leurs' : null,
                border: const OutlineInputBorder(),
              ),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true || nom.text.trim().isEmpty || etablissementId == null) return;
    final valeurs = {
      'nom': nom.text.trim(),
      'code': code.text.trim(),
      'parent_id': parentId,
      'coefficient': num.tryParse(coef.text.replaceAll(',', '.')) ?? 1,
    };
    final client = Supabase.instance.client;
    try {
      if (matiere == null) {
        await client.from('matieres').insert({...valeurs, 'etablissement_id': etablissementId});
      } else {
        await client.from('matieres').update(valeurs).eq('id', matiere['id']);
      }
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _supprimer(Map<String, dynamic> matiere) async {
    final sous = enfants(matiere['id']).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la matière ?'),
        content: Text(sous > 0 ? '${matiere['nom']} et ses $sous sous-matière(s) seront supprimées.' : matiere['nom']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await Supabase.instance.client.from('matieres').delete().eq('id', matiere['id']);
    _load();
  }

  Widget _carte(Map<String, dynamic> m, {bool sous = false}) {
    final total = coefficientTotal(m);
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.fromLTRB(sous ? 48 : 16, 6, 16, 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: sous ? Colors.blueGrey : _blue,
          child: Icon(sous ? Icons.subdirectory_arrow_right : Icons.menu_book, color: Colors.white),
        ),
        title: Text(m['nom'], style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text([
          if ((m['code'] ?? '') != '') 'Code : ${m['code']}',
          if ((m['groupe_option'] ?? '') != '') "Option : ${m['groupe_option']}",
          'Coefficient : ${fmt(total)}${!sous && enfants(m['id']).isNotEmpty ? ' (somme des sous-matières)' : ''}',
        ].join('  •  ')),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (!sous)
            IconButton(
              icon: const Icon(Icons.add_circle_outline, color: _blue),
              tooltip: 'Ajouter une sous-matière',
              onPressed: () => _formulaire(null, m['id']),
            ),
          IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _supprimer(m)),
        ]),
        onTap: () => _formulaire(m),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Matières')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _formulaire(),
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle matière'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  if (widget.superviseur)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: DropdownButtonFormField<String>(
                        initialValue: etablissementId,
                        decoration: const InputDecoration(labelText: 'Établissement', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                        items: [for (final e in etablissements) DropdownMenuItem(value: e['id'] as String, child: Text(e['nom']))],
                        onChanged: (v) {
                          setState(() { etablissementId = v; loading = true; });
                          _load();
                        },
                      ),
                    ),
                  Expanded(
                    child: parentes.isEmpty
                        ? const Center(child: Text('Aucune matière'))
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 90, top: 8),
                            children: [
                              for (final p in parentes) ...[
                                _carte(p),
                                for (final s in enfants(p['id'])) _carte(s, sous: true),
                              ],
                            ],
                          ),
                  ),
                ]),
              ),
            ),
    );
  }
}
