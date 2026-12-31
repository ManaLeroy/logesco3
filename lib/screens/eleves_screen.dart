import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);

class ElevesScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  final String anneeScolaire;
  const ElevesScreen({super.key, required this.superviseur, required this.etablissementNom, required this.anneeScolaire});
  @override
  State<ElevesScreen> createState() => _ElevesScreenState();
}

class _ElevesScreenState extends State<ElevesScreen> {
  List<Map<String, dynamic>> eleves = [];
  List<Map<String, dynamic>> etablissements = [];
  Map<String, String> classeParEleve = {};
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
        : await client.from('eleves').select().eq('etablissement_id', etablissementId!).order('nom');
    final ins = await client
        .from('inscriptions')
        .select('eleve_id, classes(nom), annees_scolaires(libelle)');
    classeParEleve = {
      for (final i in ins)
        if (i['annees_scolaires']?['libelle'] == widget.anneeScolaire)
          i['eleve_id'] as String: (i['classes']?['nom'] ?? '') as String
    };
    if (!mounted) return;
    setState(() {
      eleves = List<Map<String, dynamic>>.from(data);
      loading = false;
    });
  }

  Future<void> _ouvrirFormulaire([Map<String, dynamic>? eleve]) async {
    if (etablissementId == null) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EleveFormScreen(
          eleve: eleve,
          etablissementId: etablissementId!,
          anneeScolaire: widget.anneeScolaire,
        ),
      ),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final visibles = eleves.where((e) =>
        '${e['nom']} ${e['prenom']} ${e['matricule']}'.toLowerCase().contains(recherche.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Élèves')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ouvrirFormulaire(),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Nouvel élève'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Column(
                        children: [
                          if (widget.superviseur)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: DropdownButtonFormField<String>(
                                initialValue: etablissementId,
                                decoration: const InputDecoration(
                                  labelText: 'Établissement',
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(),
                                ),
                                items: [
                                  for (final e in etablissements)
                                    DropdownMenuItem(value: e['id'] as String, child: Text(e['nom'])),
                                ],
                                onChanged: (v) {
                                  setState(() {
                                    etablissementId = v;
                                    loading = true;
                                  });
                                  _load();
                                },
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  onChanged: (v) => setState(() => recherche = v),
                                  decoration: InputDecoration(
                                    hintText: 'Rechercher un élève, un matricule...',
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
                                avatar: const Icon(Icons.groups, size: 18, color: _blue),
                                label: Text('${visibles.length} élève(s)'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: visibles.isEmpty
                          ? const Center(child: Text('Aucun élève'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: visibles.length,
                              itemBuilder: (_, i) {
                                final e = visibles[i];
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
                                      radius: 26,
                                      backgroundColor: _blue,
                                      backgroundImage: e['photo_url'] != null ? NetworkImage(e['photo_url']) : null,
                                      child: e['photo_url'] == null
                                          ? Text((e['nom'] ?? '?')[0].toUpperCase(),
                                              style: const TextStyle(color: Colors.white))
                                          : null,
                                    ),
                                    title: Text('${e['nom']} ${e['prenom'] ?? ''}',
                                        style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text([
                                      if ((e['matricule'] ?? '') != '') 'Matricule : ${e['matricule']}',
                                      if (classeParEleve[e['id']] != null)
                                        'Classe ${widget.anneeScolaire} : ${classeParEleve[e['id']]}',
                                      if ((e['contact_parent'] ?? '') != '') 'Parent : ${e['contact_parent']}',
                                    ].join('\n')),
                                    isThreeLine: true,
                                    onTap: () => _ouvrirFormulaire(e),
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

class EleveFormScreen extends StatefulWidget {
  final Map<String, dynamic>? eleve;
  final String etablissementId;
  final String anneeScolaire;
  const EleveFormScreen({super.key, this.eleve, required this.etablissementId, required this.anneeScolaire});
  @override
  State<EleveFormScreen> createState() => _EleveFormScreenState();
}

class _EleveFormScreenState extends State<EleveFormScreen> {
  final Map<String, TextEditingController> c = {};
  String? sexe;
  DateTime? dateNaissance;
  String? photoUrl;
  XFile? photoFile;
  List<Map<String, dynamic>> classes = [];
  String? classeId;
  bool redoublant = false;
  bool saving = false;

  static const champs = [
    'matricule', 'nom', 'prenom', 'nationalite', 'lieu_naissance',
    'nom_pere', 'profession_pere', 'nom_mere', 'profession_mere',
    'nom_tuteur', 'contact_parent', 'adresse',
  ];

  @override
  void initState() {
    super.initState();
    for (final f in champs) {
      c[f] = TextEditingController(text: widget.eleve?[f] ?? '');
    }
    sexe = widget.eleve?['sexe'];
    photoUrl = widget.eleve?['photo_url'];
    if (widget.eleve?['date_naissance'] != null) {
      dateNaissance = DateTime.parse(widget.eleve!['date_naissance']);
    }
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    final data = await Supabase.instance.client
        .from('classes').select('id, nom').eq('etablissement_id', widget.etablissementId).order('nom');
    if (!mounted) return;
    setState(() => classes = List<Map<String, dynamic>>.from(data));
  }

  Future<void> _save() async {
    if (c['nom']!.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Le nom de l'élève est obligatoire"), backgroundColor: Colors.red),
      );
      return;
    }
    setState(() => saving = true);
    try {
      final client = Supabase.instance.client;
      if (photoFile != null) {
        final bytes = await photoFile!.readAsBytes();
        final path = 'eleve_${DateTime.now().millisecondsSinceEpoch}.png';
        await client.storage.from('photos').uploadBinary(path, bytes);
        photoUrl = client.storage.from('photos').getPublicUrl(path);
      }
      final data = {
        for (final f in champs) f: c[f]!.text.trim(),
        'sexe': sexe,
        'date_naissance': dateNaissance?.toIso8601String().substring(0, 10),
        'photo_url': photoUrl,
        'etablissement_id': widget.etablissementId,
      };
      if (widget.eleve == null) {
        final inserted = await client.from('eleves').insert(data).select('id').single();
        if (classeId != null) {
          final annee = await client
              .from('annees_scolaires').select('id').eq('libelle', widget.anneeScolaire).single();
          await client.from('inscriptions').insert({
            'eleve_id': inserted['id'],
            'classe_id': classeId,
            'annee_id': annee['id'],
            'redoublant': redoublant,
          });
        }
      } else {
        await client.from('eleves').update(data).eq('id', widget.eleve!['id']);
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

  Widget _champ(String f, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: c[f],
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), border: const OutlineInputBorder()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: Text(widget.eleve == null ? 'Nouvel élève' : "Fiche de l'élève")),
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
                          if (f != null) setState(() => photoFile = f);
                        },
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: _blue,
                          backgroundImage: photoUrl != null && photoFile == null ? NetworkImage(photoUrl!) : null,
                          child: photoUrl == null || photoFile != null
                              ? const Icon(Icons.add_a_photo, color: Colors.white, size: 34)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text("Photo de l'élève", style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _champ('matricule', 'Matricule', Icons.badge_outlined),
                _champ('nom', 'Nom *', Icons.person_outline),
                _champ('prenom', 'Prénom', Icons.person_outline),
                DropdownButtonFormField<String>(
                  initialValue: sexe,
                  decoration: const InputDecoration(labelText: 'Sexe', prefixIcon: Icon(Icons.wc), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'Masculin', child: Text('Masculin')),
                    DropdownMenuItem(value: 'Féminin', child: Text('Féminin')),
                  ],
                  onChanged: (v) => setState(() => sexe = v),
                ),
                const SizedBox(height: 14),
                _champ('nationalite', 'Nationalité', Icons.flag_outlined),
              ]),
              _section('Naissance', [
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: dateNaissance ?? DateTime(2012),
                      firstDate: DateTime(1990),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) setState(() => dateNaissance = d);
                  },
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(dateNaissance == null
                      ? 'Date de naissance'
                      : 'Né(e) le ${dateNaissance!.day}/${dateNaissance!.month}/${dateNaissance!.year}'),
                ),
                const SizedBox(height: 14),
                _champ('lieu_naissance', 'Lieu de naissance', Icons.place_outlined),
              ]),
              _section('Parents / Tuteur', [
                _champ('nom_pere', 'Nom du père', Icons.man_outlined),
                _champ('profession_pere', 'Profession du père', Icons.work_outline),
                _champ('nom_mere', 'Nom de la mère', Icons.woman_outlined),
                _champ('profession_mere', 'Profession de la mère', Icons.work_outline),
                _champ('nom_tuteur', 'Nom du tuteur', Icons.supervisor_account_outlined),
                _champ('contact_parent', 'Contact parent', Icons.phone_outlined),
                _champ('adresse', 'Adresse / Quartier', Icons.home_outlined),
              ]),
              if (widget.eleve == null)
                _section('Inscription ${widget.anneeScolaire}', [
                  DropdownButtonFormField<String>(
                    initialValue: classeId,
                    decoration: const InputDecoration(labelText: 'Classe', prefixIcon: Icon(Icons.meeting_room), border: OutlineInputBorder()),
                    items: [
                      for (final cl in classes)
                        DropdownMenuItem(value: cl['id'] as String, child: Text(cl['nom'])),
                    ],
                    onChanged: (v) => setState(() => classeId = v),
                  ),
                  SwitchListTile(
                    title: const Text('Redoublant'),
                    value: redoublant,
                    onChanged: (v) => setState(() => redoublant = v),
                  ),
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
