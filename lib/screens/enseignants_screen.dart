import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class EnseignantsScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  const EnseignantsScreen({super.key, required this.superviseur, required this.etablissementNom});
  @override
  State<EnseignantsScreen> createState() => _EnseignantsScreenState();
}

class _EnseignantsScreenState extends State<EnseignantsScreen> {
  List<Map<String, dynamic>> enseignants = [];
  List<Map<String, dynamic>> etablissements = [];
  String? etablissementId;
  bool loading = true;
  String recherche = '';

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
        : await client.from('enseignants').select().eq('etablissement_id', etablissementId!).order('nom');
    if (!mounted) return;
    setState(() {
      enseignants = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _formulaire([Map<String, dynamic>? ens]) async {
    final matricule = TextEditingController(text: ens?['matricule'] ?? '');
    final nom = TextEditingController(text: ens?['nom'] ?? '');
    final prenom = TextEditingController(text: ens?['prenom'] ?? '');
    final telephone = TextEditingController(text: ens?['telephone'] ?? '');
    final email = TextEditingController(text: ens?['email'] ?? '');
    final diplome = TextEditingController(text: ens?['diplome'] ?? '');
    final specialite = TextEditingController(text: ens?['specialite'] ?? '');
    final statut = TextEditingController(text: ens?['statut'] ?? '');
    String sexe = ens?['sexe'] ?? 'M';

    Widget champ(TextEditingController c, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(controller: c, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
        );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ens == null ? 'Nouvel enseignant' : "Modifier l'enseignant"),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              champ(matricule, 'Matricule'),
              champ(nom, 'Nom *'),
              champ(prenom, 'Prénom'),
              DropdownButtonFormField<String>(
                initialValue: sexe,
                decoration: const InputDecoration(labelText: 'Sexe', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'M', child: Text('Masculin')),
                  DropdownMenuItem(value: 'F', child: Text('Féminin')),
                ],
                onChanged: (v) => sexe = v ?? 'M',
              ),
              const SizedBox(height: 12),
              champ(telephone, 'Téléphone'),
              champ(email, 'E-mail'),
              champ(diplome, 'Diplôme'),
              champ(specialite, 'Spécialité'),
              champ(statut, 'Statut (fonctionnaire, vacataire...)'),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true || nom.text.trim().isEmpty || etablissementId == null) return;
    final valeurs = {
      'matricule': matricule.text.trim(),
      'nom': nom.text.trim(),
      'prenom': prenom.text.trim(),
      'sexe': sexe,
      'telephone': telephone.text.trim(),
      'email': email.text.trim(),
      'diplome': diplome.text.trim(),
      'specialite': specialite.text.trim(),
      'statut': statut.text.trim(),
    };
    final client = Supabase.instance.client;
    try {
      if (ens == null) {
        await client.from('enseignants').insert({...valeurs, 'etablissement_id': etablissementId});
      } else {
        await client.from('enseignants').update(valeurs).eq('id', ens['id']);
      }
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _supprimer(Map<String, dynamic> ens) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer l'enseignant ?"),
        content: Text('${ens['nom']} ${ens['prenom'] ?? ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await Supabase.instance.client.from('enseignants').delete().eq('id', ens['id']);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final filtres = enseignants.where((e) {
      final t = '${e['nom']} ${e['prenom'] ?? ''} ${e['matricule'] ?? ''}'.toLowerCase();
      return t.contains(recherche.toLowerCase());
    }).toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Enseignants')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _formulaire(),
        icon: const Icon(Icons.add),
        label: const Text('Nouvel enseignant'),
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: TextField(
                      decoration: const InputDecoration(labelText: 'Rechercher un enseignant', prefixIcon: Icon(Icons.search), filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                      onChanged: (v) => setState(() => recherche = v),
                    ),
                  ),
                  Expanded(
                    child: filtres.isEmpty
                        ? const Center(child: Text('Aucun enseignant'))
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 90, top: 8),
                            itemCount: filtres.length,
                            itemBuilder: (_, i) {
                              final e = filtres[i];
                              final infos = [e['matricule'], e['specialite'], e['telephone']]
                                  .where((x) => x != null && '$x'.isNotEmpty).join('  •  ');
                              return Card(
                                elevation: 0,
                                color: Colors.white,
                                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
                                child: ListTile(
                                  leading: const CircleAvatar(backgroundColor: _blue, child: Icon(Icons.person, color: Colors.white)),
                                  title: Text('${e['nom']} ${e['prenom'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: infos.isEmpty ? null : Text(infos),
                                  trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _supprimer(e)),
                                  onTap: () => _formulaire(e),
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
