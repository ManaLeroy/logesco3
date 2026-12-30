import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class UtilisateursScreen extends StatefulWidget {
  final bool superviseur;
  const UtilisateursScreen({super.key, required this.superviseur});
  @override
  State<UtilisateursScreen> createState() => _UtilisateursScreenState();
}

class _UtilisateursScreenState extends State<UtilisateursScreen> {
  List<Map<String, dynamic>> profils = [];
  List<Map<String, dynamic>> etablissements = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = Supabase.instance.client;
    final p = await client.from('profils').select().order('email');
    final e = await client.from('etablissements').select('id, nom').order('nom');
    if (!mounted) return;
    setState(() {
      profils = List<Map<String, dynamic>>.from(p);
      etablissements = List<Map<String, dynamic>>.from(e);
      loading = false;
    });
  }

  String _nomEtab(dynamic id) {
    for (final e in etablissements) {
      if (e['id'] == id) return e['nom'];
    }
    return 'Tous les établissements';
  }

  String _libelleRole(String? role) {
    switch (role) {
      case 'superviseur':
        return 'Superviseur';
      case 'admin_etablissement':
        return "Administrateur d'établissement";
      default:
        return 'Utilisateur';
    }
  }

  Future<void> _creer() async {
    final identifiant = TextEditingController();
    final pass = TextEditingController();
    String role = 'utilisateur';
    String? etablissementId = etablissements.isNotEmpty ? etablissements.first['id'] : null;
    final roles = widget.superviseur
        ? const [
            DropdownMenuItem(value: 'utilisateur', child: Text('Utilisateur ordinaire')),
            DropdownMenuItem(value: 'admin_etablissement', child: Text("Administrateur d'établissement")),
            DropdownMenuItem(value: 'superviseur', child: Text('Superviseur')),
          ]
        : const [
            DropdownMenuItem(value: 'utilisateur', child: Text('Utilisateur ordinaire')),
            DropdownMenuItem(value: 'admin_etablissement', child: Text("Administrateur d'établissement")),
          ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Nouveau compte utilisateur'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: identifiant,
                  decoration: const InputDecoration(
                    labelText: 'Identifiant de connexion',
                    hintText: 'ex : prof.martin ou son adresse email',
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: pass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Mot de passe provisoire',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Type de compte', border: OutlineInputBorder()),
                  items: roles,
                  onChanged: (v) => setLocal(() => role = v!),
                ),
                if (widget.superviseur && role != 'superviseur') ...[
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: etablissementId,
                    decoration: const InputDecoration(labelText: 'Établissement', border: OutlineInputBorder()),
                    items: [
                      for (final e in etablissements)
                        DropdownMenuItem(value: e['id'] as String, child: Text(e['nom'])),
                    ],
                    onChanged: (v) => setLocal(() => etablissementId = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Créer le compte')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final id = identifiant.text.trim().toLowerCase();
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'create-admin',
        body: {
          'email': id.contains('@') ? id : '$id@logesco.cm',
          'password': pass.text,
          'role': role,
          'etablissement_id': etablissementId,
        },
      );
      if (!mounted) return;
      final data = res.data;
      if (data is Map && data['error'] != null) throw Exception(data['error']);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Compte créé : $id'), backgroundColor: Colors.green),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Utilisateurs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creer,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Nouveau compte'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: ListView.builder(
                  padding: const EdgeInsets.only(top: 10, bottom: 90),
                  itemCount: profils.length,
                  itemBuilder: (_, i) {
                    final p = profils[i];
                    final email = (p['email'] ?? '') as String;
                    return Card(
                      elevation: 0,
                      color: Colors.white,
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: _blue,
                          child: Text(email.isNotEmpty ? email[0].toUpperCase() : '?',
                              style: const TextStyle(color: Colors.white)),
                        ),
                        title: Text(email.replaceAll('@logesco.cm', ''),
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${_libelleRole(p['role'])}\n${_nomEtab(p['etablissement_id'])}'),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
              ),
            ),
    );
  }
}
