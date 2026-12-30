import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
    final data = await Supabase.instance.client.from('etablissements').select().order('nom');
    if (!mounted) return;
    setState(() {
      items = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _form([Map<String, dynamic>? item]) async {
    final nom = TextEditingController(text: item?['nom'] ?? '');
    final immat = TextEditingController(text: item?['numero_immatriculation'] ?? '');
    final ville = TextEditingController(text: item?['ville'] ?? '');
    final quartier = TextEditingController(text: item?['quartier'] ?? '');
    final tel = TextEditingController(text: item?['telephone'] ?? '');
    final email = TextEditingController(text: item?['email'] ?? '');
    final chef = TextEditingController(text: item?['chef_etablissement'] ?? '');
    String? type = item?['type'];
    String? cycle = item?['cycle'];
    DateTime? dateCreation = item?['date_creation'] != null ? DateTime.parse(item!['date_creation']) : null;
    String? logoUrl = item?['logo_url'];
    XFile? logoFile;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(item == null ? 'Nouvel établissement' : 'Modifier'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () async {
                      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
                      if (f != null) setLocal(() => logoFile = f);
                    },
                    child: CircleAvatar(
                      radius: 42,
                      backgroundColor: const Color(0xFF1565C0),
                      backgroundImage: logoUrl != null && logoFile == null ? NetworkImage(logoUrl!) : null,
                      child: logoUrl == null || logoFile != null
                          ? const Icon(Icons.add_a_photo, color: Colors.white, size: 30)
                          : null,
                    ),
                  ),
                  const Text('Logo', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  TextField(controller: nom, decoration: const InputDecoration(labelText: "Nom de l'établissement *")),
                  TextField(controller: immat, decoration: const InputDecoration(labelText: "Numéro d'immatriculation")),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(dateCreation == null ? 'Date de création' : 'Créé le ${dateCreation!.day}/${dateCreation!.month}/${dateCreation!.year}'),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: dateCreation ?? DateTime(2000),
                        firstDate: DateTime(1950),
                        lastDate: DateTime.now(),
                      );
                      if (d != null) setLocal(() => dateCreation = d);
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: const [
                      DropdownMenuItem(value: 'Public', child: Text('Public')),
                      DropdownMenuItem(value: 'Privé laïc', child: Text('Privé laïc')),
                      DropdownMenuItem(value: 'Privé confessionnel', child: Text('Privé confessionnel')),
                    ],
                    onChanged: (v) => setLocal(() => type = v),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: cycle,
                    decoration: const InputDecoration(labelText: 'Cycle'),
                    items: const [
                      DropdownMenuItem(value: 'Primaire', child: Text('Primaire')),
                      DropdownMenuItem(value: 'Collège', child: Text('Collège')),
                      DropdownMenuItem(value: 'Lycée', child: Text('Lycée')),
                      DropdownMenuItem(value: 'Collège et Lycée', child: Text('Collège et Lycée')),
                    ],
                    onChanged: (v) => setLocal(() => cycle = v),
                  ),
                  TextField(controller: ville, decoration: const InputDecoration(labelText: 'Ville')),
                  TextField(controller: quartier, decoration: const InputDecoration(labelText: 'Quartier / Adresse')),
                  TextField(controller: tel, decoration: const InputDecoration(labelText: 'Téléphone')),
                  TextField(controller: email, decoration: const InputDecoration(labelText: 'Email')),
                  TextField(controller: chef, decoration: const InputDecoration(labelText: "Nom du chef d'établissement")),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true || nom.text.trim().isEmpty) return;

    final client = Supabase.instance.client;
    if (logoFile != null) {
      final bytes = await logoFile!.readAsBytes();
      final path = 'logo_${DateTime.now().millisecondsSinceEpoch}.png';
      await client.storage.from('logos').uploadBinary(path, bytes);
      logoUrl = client.storage.from('logos').getPublicUrl(path);
    }
    final data = {
      'nom': nom.text.trim(),
      'numero_immatriculation': immat.text.trim(),
      'date_creation': dateCreation?.toIso8601String().substring(0, 10),
      'type': type,
      'cycle': cycle,
      'ville': ville.text.trim(),
      'quartier': quartier.text.trim(),
      'telephone': tel.text.trim(),
      'email': email.text.trim(),
      'chef_etablissement': chef.text.trim(),
      'logo_url': logoUrl,
    };
    if (item == null) {
      await client.from('etablissements').insert(data);
    } else {
      await client.from('etablissements').update(data).eq('id', item['id']);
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
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF1565C0),
                      backgroundImage: item['logo_url'] != null ? NetworkImage(item['logo_url']) : null,
                      child: item['logo_url'] == null ? const Icon(Icons.apartment, color: Colors.white) : null,
                    ),
                    title: Text(item['nom'] ?? ''),
                    subtitle: Text([item['type'], item['cycle'], item['ville']].where((e) => e != null && e != '').join(' • ')),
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
