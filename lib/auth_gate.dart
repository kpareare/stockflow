import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

String stockFlowAuthEmail(String username) => '${username.trim().toLowerCase()}@accounts.stockflow.invalid';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: Supabase.instance.client.auth.onAuthStateChange,
    builder: (context, snapshot) => Supabase.instance.client.auth.currentSession != null
      ? const HomePage() : const LoginPage(),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool obscure = true;
  String? message;

  @override
  void dispose() { username.dispose(); password.dispose(); super.dispose(); }

  Future<void> submit() async {
    final name = username.text.trim().toLowerCase();
    final valid = RegExp(r'^[a-z0-9._-]{3,30}$').hasMatch(name);
    if (!valid || password.text.length < 8) {
      setState(() => message = 'Username 3–30 karakter (huruf, angka, titik, _ atau -) dan password minimal 8 karakter.');
      return;
    }
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: stockFlowAuthEmail(name), password: password.text,
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => message = e.message);
    } catch (_) {
      if (mounted) setState(() => message = 'Tidak dapat terhubung ke server. Periksa koneksi internet.');
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 62, height: 62, decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(18)),
            child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 32)),
          const SizedBox(height: 20),
          const Text('StockFlow Cloud', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Masuk menggunakan akun yang diberikan Owner.', style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 24),
          TextField(controller: username, autocorrect: false, textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 12),
          TextField(controller: password, obscureText: obscure, onSubmitted: (_) => busy ? null : submit(),
            decoration: InputDecoration(labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(onPressed: () => setState(() => obscure = !obscure),
                icon: Icon(obscure ? Icons.visibility : Icons.visibility_off)))),
          if (message != null) ...[const SizedBox(height: 12), Text(message!, style: TextStyle(color: Theme.of(context).colorScheme.error))],
          const SizedBox(height: 20),
          FilledButton(onPressed: busy ? null : submit, child: Padding(padding: const EdgeInsets.all(12),
            child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Login'))),
        ],
      )),
    ))),
  );
}
