import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EtablissementsScreen extends StatefulWidget {
  const EtablissementsScreen({super.key});
  @override
  State<EtablissementsScreen> createState() => _EtablissementsScreenState();
}

class _EtablissementsScreenState extends State<EtablissementsScreen> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await Supabase.instance.client
        .from('etablissements')
        .select()
        .order('nom');
    if (!mounted) return;
    setState(() {
      items = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _form([Map<String, dynamic>? item]) async {
    final nomCtrl = TextEditingController(text: item?['nom'] ?? '');
    final villeCtrl = TextEditingController(text: item?['ville'] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(item == null ? 'Nouvel établissement' : 'Modifier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: "Nom de l'établissement")),
            TextField(controller: villeCtrl, decoration: const InputDecoration(labelText: 'Ville')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true || nomCtrl.text.trim().isEmpty) return;
    final client = Supabase.instance.client;
    if (item == null) {
      await client.from('etablissements').insert({'nom': nomCtrl.text.trim(), 'ville': villeCtrl.text.trim()});
    } else {
      await client.from('etablissements').update({'nom': nomCtrl.text.trim(), 'ville': villeCtrl.text.trim()}).eq('id', item['id']);
    }
    _load();
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer ?'),
        content: Text(item['nom']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await Supabase.instance.client.from('etablissements').delete().eq('id', item['id']);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Établissements')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final item = items[i];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: ListTile(
                    leading: const Icon(Icons.apartment, color: Color(0xFF1565C0)),
                    title: Text(item['nom'] ?? ''),
                    subtitle: Text(item['ville'] ?? ''),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(icon: const Icon(Icons.edit), onPressed: () => _form(item)),
                        IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _delete(item)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
