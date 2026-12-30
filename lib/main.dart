import 'package:flutter/material.dart';
import 'screens/dashboard_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://tovxfstlbjbubalolptc.supabase.co',
    anonKey: 'sb_publishable_YcsKd9o0axLyeJuvlIHHbA_gKpWUsdF',
  );
  runApp(const LoGeScoApp());
}

class LoGeScoApp extends StatelessWidget {
  const LoGeScoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LoGeSco',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}


class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      if (mounted) setState(() {});
    });
  }

  Future<Widget> _ecran() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return const LoginScreen();
    final prefs = await SharedPreferences.getInstance();
    final profil = await client.from('profils').select('role, etablissement_id').eq('id', user.id).maybeSingle();
    final role = profil?['role'] as String? ?? 'superviseur';
    var etablissement = prefs.getString('etablissement') ?? 'Tous les établissements';
    if (role == 'admin_etablissement' && profil?['etablissement_id'] != null) {
      final e = await client.from('etablissements').select('nom').eq('id', profil!['etablissement_id']).maybeSingle();
      if (e != null) etablissement = e['nom'] as String;
    }
    var annee = prefs.getString('annee');
    if (annee == null) {
      final a = await client.from('annees_scolaires').select('libelle').eq('active', true).maybeSingle();
      annee = a?['libelle'] as String? ?? '2026-2027';
    }
    final modeGeneral = prefs.getBool('modeGeneral') ?? role == 'superviseur';
    return DashboardScreen(
      modeLabel: modeGeneral ? 'Superviseur' : "Administrateur d'établissement",
      anneeScolaire: annee,
      etablissement: modeGeneral ? 'Tous les établissements' : etablissement,
      utilisateur: (user.email ?? '').split('@').first,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _ecran(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return snap.data!;
      },
    );
  }
}

enum LoginMode { general, etablissement }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  LoginMode mode = LoginMode.etablissement;
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool obscure = true;
  String annee = '2026-2027';
  List<String> annees = ['2026-2027'];
  String etablissement = 'Lycée de Maroua';
  List<String> etablissements = ['Lycée de Maroua'];

  @override
  void initState() {
    super.initState();
    _chargerListes();
  }

  Future<void> _chargerListes() async {
    try {
      final client = Supabase.instance.client;
      final a = await client.from('annees_scolaires').select('libelle, active').order('libelle', ascending: false);
      final e = await client.from('etablissements').select('nom').order('nom');
      if (!mounted) return;
      setState(() {
        annees = [for (final r in a) r['libelle'] as String];
        final active = a.where((r) => r['active'] == true);
        if (active.isNotEmpty) annee = active.first['libelle'] as String;
        etablissements = [for (final r in e) r['nom'] as String];
        if (etablissements.isNotEmpty) etablissement = etablissements.first;
      });
    } catch (_) {
      // Hors ligne : on garde les valeurs par defaut.
    }
  }

  @override
  void dispose() {
    emailCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    var email = emailCtrl.text.trim().toLowerCase();
    if (!email.contains('@')) email = '$email@logesco.cm';
    try {
      final res = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: passCtrl.text,
      );
      final profil = await Supabase.instance.client
          .from('profils')
          .select('role, etablissement_id')
          .eq('id', res.user!.id)
          .single();
      final role = profil['role'] as String;
      final roleOk = mode == LoginMode.general
          ? role == 'superviseur'
          : (role == 'admin_etablissement' || role == 'utilisateur' || role == 'superviseur');
      if (roleOk && mode == LoginMode.etablissement && role != 'superviseur') {
        final e = await Supabase.instance.client
            .from('etablissements')
            .select('nom')
            .eq('id', profil['etablissement_id'])
            .single();
        if (e['nom'] != etablissement) {
          await Supabase.instance.client.auth.signOut();
          throw Exception('etablissement');
        }
      }
      if (!roleOk) {
        await Supabase.instance.client.auth.signOut();
        throw Exception('role');
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Identifiant, mot de passe ou établissement incorrect'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('modeGeneral', mode == LoginMode.general);
    await prefs.setString('annee', annee);
    await prefs.setString('etablissement', etablissement);
    if (!mounted) return;
    final label = mode == LoginMode.general
        ? 'Superviseur'
        : "Administrateur d'établissement";
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DashboardScreen(modeLabel: label, anneeScolaire: annee, etablissement: mode == LoginMode.etablissement ? etablissement : 'Tous les établissements', utilisateur: email.split('@').first),
      ),
    );
    // TODO Jour 4 : connexion Supabase + vérification du rôle.
    // Un superviseur pourra choisir l'un des deux modes.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Icon(Icons.school, size: 72, color: Color(0xFF1565C0)),
                          Text(
                            'v-3.0',
                            style: TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                        ],
                      ),
                      SizedBox(width: 14),
                      Padding(
                        padding: EdgeInsets.only(top: 18),
                        child: Text(
                          'LoGeSco',
                          style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  SegmentedButton<LoginMode>(
                    segments: const [
                      ButtonSegment(
                        value: LoginMode.general,
                        icon: Icon(Icons.admin_panel_settings),
                        label: Text('Superviseur'),
                      ),
                      ButtonSegment(
                        value: LoginMode.etablissement,
                        icon: Icon(Icons.apartment),
                        label: Text('Établissement'),
                      ),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => setState(() => mode = s.first),
                  ),
                  const SizedBox(height: 20),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: annee,
                    decoration: const InputDecoration(
                      labelText: 'Année scolaire',
                      prefixIcon: Icon(Icons.calendar_month_outlined),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final a in annees)
                        DropdownMenuItem(value: a, child: Text(a)),
                    ],
                    onChanged: (v) => setState(() => annee = v!),
                  ),
                  if (mode == LoginMode.etablissement) ...[
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: etablissement,
                      decoration: const InputDecoration(
                        labelText: 'Établissement',
                        prefixIcon: Icon(Icons.apartment_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final e in etablissements)
                          DropdownMenuItem(value: e, child: Text(e)),
                      ],
                      onChanged: (v) => setState(() => etablissement = v!),
                    ),
                  ],
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Identifiant',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: 'Mot de passe',
                      prefixIcon: const Icon(Icons.lock_outlined),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => obscure = !obscure),
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _login,
                    icon: const Icon(Icons.login),
                    label: const Text('Se connecter'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
