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

  Future<void> _formulaire([Map<String, dynamic>? matiere]) async {
    final nom = TextEditingController(text: matiere?['nom'] ?? '');
    final code = TextEditingController(text: matiere?['code'] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(matiere == null ? 'Nouvelle matière' : 'Modifier la matière'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nom, decoration: const InputDecoration(labelText: 'Nom *', hintText: 'Ex : Mathématiques')),
          const SizedBox(height: 12),
          TextField(controller: code, decoration: const InputDecoration(labelText: 'Code', hintText: 'Ex : MATH')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true || nom.text.trim().isEmpty || etablissementId == null) return;
    final client = Supabase.instance.client;
    try {
      if (matiere == null) {
        await client.from('matieres').insert({'nom': nom.text.trim(), 'code': code.text.trim(), 'etablissement_id': etablissementId});
      } else {
        await client.from('matieres').update({'nom': nom.text.trim(), 'code': code.text.trim()}).eq('id', matiere['id']);
      }
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _supprimer(Map<String, dynamic> matiere) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la matière ?'),
        content: Text(matiere['nom']),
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
                    child: matieres.isEmpty
                        ? const Center(child: Text('Aucune matière'))
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 90, top: 8),
                            itemCount: matieres.length,
                            itemBuilder: (_, i) {
                              final m = matieres[i];
                              return Card(
                                elevation: 0,
                                color: Colors.white,
                                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                                child: ListTile(
                                  leading: const CircleAvatar(backgroundColor: _blue, child: Icon(Icons.menu_book, color: Colors.white)),
                                  title: Text(m['nom'], style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: (m['code'] ?? '') != '' ? Text('Code : ${m['code']}') : null,
                                  trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _supprimer(m)),
                                  onTap: () => _formulaire(m),
                                ),
                              );
                            },
                          ),
                  ),
                ]),
              ),
            ),
    );
  }
}
