import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _blue = Color(0xFF1565C0);
const _niveaux = ['6eme', '5eme', '4eme', '3eme', '2nde', '1ere', 'Tle'];

int _cyclePour(String niveau) =>
    ['6eme', '5eme', '4eme', '3eme'].contains(niveau) ? 1 : 2;

class ClassesScreen extends StatefulWidget {
  final bool superviseur;
  final String etablissementNom;
  const ClassesScreen({super.key, required this.superviseur, required this.etablissementNom});
  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  List<Map<String, dynamic>> classes = [];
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
    final c = etablissementId == null
        ? []
        : await client.from('classes').select().eq('etablissement_id', etablissementId!).order('nom');
    if (!mounted) return;
    setState(() {
      classes = List<Map<String, dynamic>>.from(c);
      loading = false;
    });
  }

  Future<void> _ajouter() async {
    final nom = TextEditingController();
    String niveau = '6eme';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Nouvelle classe'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: niveau,
                  decoration: const InputDecoration(labelText: 'Niveau', border: OutlineInputBorder()),
                  items: [for (final n in _niveaux) DropdownMenuItem(value: n, child: Text(n))],
                  onChanged: (v) => setLocal(() => niveau = v!),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nom,
                  decoration: InputDecoration(
                    labelText: 'Nom de la classe',
                    hintText: 'ex : $niveau A',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Ajouter')),
          ],
        ),
      ),
    );
    if (ok != true || nom.text.trim().isEmpty || etablissementId == null) return;
    try {
      await Supabase.instance.client.from('classes').insert({
        'nom': nom.text.trim(),
        'niveau': niveau,
        'cycle': _cyclePour(niveau),
        'etablissement_id': etablissementId,
      });
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _generer() async {
    String niveau = '6eme';
    String debut = 'A';
    String fin = 'F';
    final lettres = [for (var i = 65; i <= 90; i++) String.fromCharCode(i)];
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Générer des classes'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: niveau,
                  decoration: const InputDecoration(labelText: 'Niveau', border: OutlineInputBorder()),
                  items: [for (final n in _niveaux) DropdownMenuItem(value: n, child: Text(n))],
                  onChanged: (v) => setLocal(() => niveau = v!),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: debut,
                        decoration: const InputDecoration(labelText: 'De', border: OutlineInputBorder()),
                        items: [for (final l in lettres) DropdownMenuItem(value: l, child: Text(l))],
                        onChanged: (v) => setLocal(() => debut = v!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: fin,
                        decoration: const InputDecoration(labelText: 'À', border: OutlineInputBorder()),
                        items: [for (final l in lettres) DropdownMenuItem(value: l, child: Text(l))],
                        onChanged: (v) => setLocal(() => fin = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Exemple : $niveau $debut à $niveau $fin',
                    style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Générer')),
          ],
        ),
      ),
    );
    if (ok != true || etablissementId == null) return;
    final rows = [
      for (var i = debut.codeUnitAt(0); i <= fin.codeUnitAt(0); i++)
        {
          'nom': '$niveau ${String.fromCharCode(i)}',
          'niveau': niveau,
          'cycle': _cyclePour(niveau),
          'etablissement_id': etablissementId,
        }
    ];
    try {
      await Supabase.instance.client.from('classes').upsert(rows, onConflict: 'nom,etablissement_id', ignoreDuplicates: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${rows.length} classe(s) générée(s)'), backgroundColor: Colors.green),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _supprimer(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer cette classe ?'),
        content: Text(c['nom']),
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
    await Supabase.instance.client.from('classes').delete().eq('id', c['id']);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Classes')),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'generer',
            onPressed: _generer,
            icon: const Icon(Icons.auto_awesome_motion),
            label: const Text('Générer en masse'),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'ajouter',
            onPressed: _ajouter,
            icon: const Icon(Icons.add),
            label: const Text('Nouvelle classe'),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  children: [
                    if (widget.superviseur)
                      Padding(
                        padding: const EdgeInsets.all(16),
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
                    Expanded(
                      child: classes.isEmpty
                          ? const Center(child: Text('Aucune classe pour cet établissement'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(top: 8, bottom: 140),
                              itemCount: classes.length,
                              itemBuilder: (_, i) {
                                final c = classes[i];
                                return Card(
                                  elevation: 0,
                                  color: Colors.white,
                                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      backgroundColor: _blue,
                                      child: Icon(Icons.meeting_room, color: Colors.white),
                                    ),
                                    title: Text(c['nom'], style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text('Niveau ${c['niveau']}  •  Cycle ${c['cycle']}'),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete, color: Colors.red),
                                      onPressed: () => _supprimer(c),
                                    ),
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
