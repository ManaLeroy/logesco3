import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class EtablissementsScreen extends StatefulWidget {
  final bool superviseur;
  final String? etablissementNom;
  const EtablissementsScreen({super.key, this.superviseur = true, this.etablissementNom});
  @override
  State<EtablissementsScreen> createState() => _EtablissementsScreenState();
}

class _EtablissementsScreenState extends State<EtablissementsScreen> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String recherche = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var query = Supabase.instance.client.from('etablissements').select();
    if (!widget.superviseur && widget.etablissementNom != null) {
      query = query.eq('nom', widget.etablissementNom!);
    }
    final data = await query.order('nom');
    if (!mounted) return;
    setState(() {
      items = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _ouvrirFormulaire([Map<String, dynamic>? item]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EtablissementFormScreen(item: item, superviseur: widget.superviseur)),
    );
    if (changed == true) _load();
  }


  Future<void> _creerAdmin(Map<String, dynamic> item) async {
    final email = TextEditingController();
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text("Administrateur de ${item['nom']}"),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Ce compte se connectera en mode Administrateur d'établissement, uniquement pour cet établissement."),
              const SizedBox(height: 16),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Identifiant de connexion', prefixIcon: Icon(Icons.email_outlined), border: OutlineInputBorder()),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pass,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe provisoire', prefixIcon: Icon(Icons.lock_outline), border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Créer le compte')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'create-admin',
        body: {
          'email': email.text.trim().contains('@') ? email.text.trim().toLowerCase() : '${email.text.trim().toLowerCase()}@logesco.cm',
          'password': pass.text,
          'etablissement_id': item['id'],
        },
      );
      if (!mounted) return;
      final data = res.data;
      if (data is Map && data['error'] != null) throw Exception(data['error']);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Administrateur créé : ${email.text.trim()}'), backgroundColor: Colors.green),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer cet établissement ?'),
        content: Text('${item['nom']}\nCette action est définitive.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Supabase.instance.client.from('etablissements').delete().eq('id', item['id']);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final visibles = items.where((e) =>
        (e['nom'] ?? '').toString().toLowerCase().contains(recherche.toLowerCase()) ||
        (e['ville'] ?? '').toString().toLowerCase().contains(recherche.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Établissements')),
      floatingActionButton: !widget.superviseur ? null : FloatingActionButton.extended(
        onPressed: () => _ouvrirFormulaire(),
        icon: const Icon(Icons.add),
        label: const Text('Nouvel établissement'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (v) => setState(() => recherche = v),
                              decoration: InputDecoration(
                                hintText: 'Rechercher un établissement, une ville...',
                                prefixIcon: const Icon(Icons.search),
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Chip(
                            avatar: const Icon(Icons.apartment, size: 18, color: _blue),
                            label: Text('${visibles.length} établissement(s)'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: visibles.isEmpty
                          ? const Center(child: Text('Aucun établissement trouvé'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: visibles.length,
                              itemBuilder: (_, i) {
                                final item = visibles[i];
                                final infos = [item['type'], item['cycle'], item['ville']]
                                    .where((e) => e != null && e != '').join('  •  ');
                                return Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    leading: CircleAvatar(
                                      radius: 28,
                                      backgroundColor: _blue,
                                      backgroundImage: item['logo_url'] != null ? NetworkImage(item['logo_url']) : null,
                                      child: item['logo_url'] == null ? const Icon(Icons.apartment, color: Colors.white) : null,
                                    ),
                                    title: Text(item['nom'] ?? '',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                    subtitle: Text([
                                      if (infos.isNotEmpty) infos,
                                      if ((item['numero_immatriculation'] ?? '') != '')
                                        'Immatriculation : ${item['numero_immatriculation']}',
                                      if ((item['chef_etablissement'] ?? '') != '')
                                        'Chef : ${item['chef_etablissement']}',
                                    ].join('\n')),
                                    isThreeLine: true,
                                    trailing: !widget.superviseur ? IconButton(icon: const Icon(Icons.edit), onPressed: () => _ouvrirFormulaire(item)) : PopupMenuButton<String>(
                                      onSelected: (v) => v == 'edit' ? _ouvrirFormulaire(item) : v == 'admin' ? _creerAdmin(item) : _delete(item),
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit), title: Text('Modifier'))),
                                        PopupMenuItem(value: 'admin', child: ListTile(leading: Icon(Icons.admin_panel_settings_outlined), title: Text("Créer l'administrateur"))),
                                        PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete, color: Colors.red), title: Text('Supprimer'))),
                                      ],
                                    ),
                                    onTap: () => _ouvrirFormulaire(item),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class EtablissementFormScreen extends StatefulWidget {
  final Map<String, dynamic>? item;
  final bool superviseur;
  const EtablissementFormScreen({super.key, this.item, this.superviseur = true});
  @override
  State<EtablissementFormScreen> createState() => _EtablissementFormScreenState();
}

class _EtablissementFormScreenState extends State<EtablissementFormScreen> {
  late final nom = TextEditingController(text: widget.item?['nom'] ?? '');
  late final immat = TextEditingController(text: widget.item?['numero_immatriculation'] ?? '');
  late final ville = TextEditingController(text: widget.item?['ville'] ?? '');
  late final quartier = TextEditingController(text: widget.item?['quartier'] ?? '');
  late final tel = TextEditingController(text: widget.item?['telephone'] ?? '');
  late final email = TextEditingController(text: widget.item?['email'] ?? '');
  late final chef = TextEditingController(text: widget.item?['chef_etablissement'] ?? '');
  late final bp = TextEditingController(text: widget.item?['bp'] ?? '');
  late final region = TextEditingController(text: widget.item?['region'] ?? '');
  late final departement = TextEditingController(text: widget.item?['departement'] ?? '');
  late final arrondissement = TextEditingController(text: widget.item?['arrondissement'] ?? '');
  String? type;
  String? cycle;
  DateTime? dateCreation;
  String? logoUrl;
  XFile? logoFile;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    type = widget.item?['type'];
    cycle = widget.item?['cycle'];
    logoUrl = widget.item?['logo_url'];
    if (widget.item?['date_creation'] != null) {
      dateCreation = DateTime.parse(widget.item!['date_creation']);
    }
  }

  Future<void> _save() async {
    if (nom.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Le nom de l'établissement est obligatoire"), backgroundColor: Colors.red),
      );
      return;
    }
    setState(() => saving = true);
    try {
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
        'bp': bp.text.trim(),
        'region': region.text.trim(),
        'departement': departement.text.trim(),
        'arrondissement': arrondissement.text.trim(),
      };
      if (!widget.superviseur) {
        data.remove('nom');
        data.remove('numero_immatriculation');
      }
      if (widget.item == null) {
        await client.from('etablissements').insert(data);
      } else {
        await client.from('etablissements').update(data).eq('id', widget.item!['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _section(String titre, List<Widget> enfants) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _blue)),
            const SizedBox(height: 16),
            ...enfants,
          ],
        ),
      ),
    );
  }

  Widget _champ(TextEditingController c, String label, IconData icon, {bool actif = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: c,
        enabled: actif,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: Text(widget.item == null ? 'Nouvel établissement' : "Modifier l'établissement"),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _section('Identité', [
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final f = await ImagePicker().pickImage(source: ImageSource.gallery);
                          if (f != null) setState(() => logoFile = f);
                        },
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: _blue,
                          backgroundImage: logoUrl != null && logoFile == null ? NetworkImage(logoUrl!) : null,
                          child: logoUrl == null || logoFile != null
                              ? const Icon(Icons.add_a_photo, color: Colors.white, size: 34)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text('Logo de l\'établissement', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Logo de l\'établissement (toucher pour importer)'),
                const SizedBox(height: 16),
                _champ(nom, "Nom de l'établissement *", Icons.apartment, actif: widget.superviseur),
                _champ(immat, "Numéro d'immatriculation", Icons.badge_outlined, actif: widget.superviseur),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: dateCreation ?? DateTime(2000),
                      firstDate: DateTime(1950),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) setState(() => dateCreation = d);
                  },
                  icon: const Icon(Icons.calendar_month),
                  label: Text(dateCreation == null
                      ? 'Date de création'
                      : 'Créé le ${dateCreation!.day}/${dateCreation!.month}/${dateCreation!.year}'),
                ),
              ]),
              _section('Classification', [
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type', prefixIcon: Icon(Icons.category_outlined), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'Public', child: Text('Public')),
                    DropdownMenuItem(value: 'Privé laïc', child: Text('Privé laïc')),
                    DropdownMenuItem(value: 'Privé confessionnel', child: Text('Privé confessionnel')),
                  ],
                  onChanged: (v) => setState(() => type = v),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: cycle,
                  decoration: const InputDecoration(labelText: 'Cycle', prefixIcon: Icon(Icons.school_outlined), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'Primaire', child: Text('Primaire')),
                    DropdownMenuItem(value: 'Collège', child: Text('Collège')),
                    DropdownMenuItem(value: 'Lycée', child: Text('Lycée')),
                    DropdownMenuItem(value: 'Collège et Lycée', child: Text('Collège et Lycée')),
                  ],
                  onChanged: (v) => setState(() => cycle = v),
                ),
              ]),
              _section('Coordonnées', [
                _champ(ville, 'Ville', Icons.location_city),
                _champ(quartier, 'Quartier / Adresse', Icons.place_outlined),
                _champ(tel, 'Téléphone', Icons.phone_outlined),
                _champ(email, 'Email', Icons.email_outlined),
                _champ(bp, 'BP (boîte postale)', Icons.markunread_mailbox_outlined),
                _champ(region, 'Région (ex : Extrême-Nord)', Icons.map_outlined),
                _champ(departement, 'Département (ex : Mayo-Danay)', Icons.map_outlined),
                _champ(arrondissement, 'Arrondissement (ex : Gobo)', Icons.place_outlined),
              ]),
              _section('Direction', [
                _champ(chef, "Nom du chef d'établissement", Icons.person_outline),
              ]),
              FilledButton.icon(
                onPressed: saving ? null : _save,
                icon: saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save),
                label: Text(saving ? 'Enregistrement...' : 'Enregistrer'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
