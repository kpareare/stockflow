import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'workspace.dart';

class TeamPage extends StatefulWidget {
  const TeamPage({super.key});
  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  List<Map<String, dynamic>> members = [];
  bool loading = true, busy = false, obscure = true;
  String? error;
  final username = TextEditingController();
  final password = TextEditingController();
  String newRole = 'staff';
  SupabaseClient get client => Supabase.instance.client;
  StockWorkspace get workspace => StockWorkspace.instance;

  @override
  void initState() { super.initState(); loadMembers(); }
  @override
  void dispose() { username.dispose(); password.dispose(); super.dispose(); }

  Future<void> loadMembers() async {
    setState(() { loading = true; error = null; });
    try {
      final result = await client.rpc('list_business_members');
      members = (result as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) { error = e.toString(); }
    finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> createAccount() async {
    final name = username.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9._-]{3,30}$').hasMatch(name) || password.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Username 3–30 karakter dan password minimal 8 karakter.')));
      return;
    }
    setState(() => busy = true);
    try {
      final response = await client.functions.invoke('create-business-user', body: {
        'username': name, 'password': password.text, 'role': newRole,
      });
      if (response.status < 200 || response.status >= 300) {
        throw Exception((response.data is Map ? response.data['error'] : response.data)?.toString() ?? 'Gagal membuat akun.');
      }
      username.clear(); password.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Akun $name berhasil dibuat sebagai ${newRole.toUpperCase()}.')));
      await loadMembers();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal membuat akun: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> changeRole(Map<String, dynamic> member, String role) async {
    try {
      await client.rpc('update_business_member_role', params: {'p_user_id': member['user_id'], 'p_role': role});
      await loadMembers();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengubah role: $e'))); }
  }

  Future<void> remove(Map<String, dynamic> member) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Nonaktifkan akses anggota?'),
      content: Text('Akses username ${member['username']} ke bisnis ini akan dicabut.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cabut akses')),
      ],
    ));
    if (yes != true) return;
    try {
      await client.rpc('remove_business_member', params: {'p_user_id': member['user_id']});
      await loadMembers();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mencabut akses: $e'))); }
  }

  Future<void> renameBusiness() async {
    if (!workspace.isOwner) return;
    final controller = TextEditingController(text: workspace.businessName);
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Nama bisnis'),
      content: TextField(controller: controller, decoration: const InputDecoration(labelText: 'Nama bisnis')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
      ],
    ));
    if (yes == true && controller.text.trim().isNotEmpty) {
      try {
        await client.rpc('rename_business', params: {'p_name': controller.text.trim()});
        workspace.businessName = controller.text.trim();
        if (mounted) setState(() {});
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengubah nama: $e'))); }
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = workspace.canManageTeam;
    return Scaffold(
      appBar: AppBar(title: const Text('Tim bisnis')),
      body: loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: loadMembers,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.storefront_outlined)),
            title: Text(workspace.businessName, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('Peran kamu: ${workspace.role.toUpperCase()}'),
            trailing: workspace.isOwner ? IconButton(icon: const Icon(Icons.edit_outlined), onPressed: renameBusiness) : null,
          )),
          const SizedBox(height: 18),
          const Text('Anggota bisnis', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ...members.map((member) {
            final isOwner = member['role'] == 'owner';
            final isSelf = member['user_id'] == client.auth.currentUser?.id;
            final canEdit = workspace.isOwner || (workspace.role == 'admin' && member['role'] == 'staff');
            return Card(child: ListTile(
              leading: CircleAvatar(child: Icon(isOwner ? Icons.workspace_premium : member['role'] == 'admin' ? Icons.manage_accounts : Icons.person_outline)),
              title: Text(member['username']?.toString() ?? 'Anggota'),
              subtitle: Text('${member['role']} ${isSelf ? '• Kamu' : ''}'),
              trailing: canEdit && !isOwner && !isSelf ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'admin' || value == 'staff') changeRole(member, value);
                  if (value == 'remove') remove(member);
                },
                itemBuilder: (_) => [
                  if (workspace.isOwner) PopupMenuItem(value: member['role'] == 'admin' ? 'staff' : 'admin', child: Text(member['role'] == 'admin' ? 'Jadikan staff' : 'Jadikan admin')),
                  const PopupMenuItem(value: 'remove', child: Text('Cabut akses')),
                ],
              ) : null,
            ));
          }),
          if (canCreate) ...[
            const SizedBox(height: 22),
            const Text('Buat akun anggota', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            TextField(controller: username, autocorrect: false, decoration: const InputDecoration(labelText: 'Username')),
            const SizedBox(height: 10),
            TextField(controller: password, obscureText: obscure, decoration: InputDecoration(
              labelText: 'Password awal (minimal 8 karakter)',
              suffixIcon: IconButton(onPressed: () => setState(() => obscure = !obscure), icon: Icon(obscure ? Icons.visibility : Icons.visibility_off)),
            )),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: newRole, decoration: const InputDecoration(labelText: 'Role'),
              items: [
                if (workspace.isOwner) const DropdownMenuItem(value: 'admin', child: Text('Admin')),
                const DropdownMenuItem(value: 'staff', child: Text('Staff')),
              ],
              onChanged: (value) => setState(() => newRole = value ?? 'staff'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: busy ? null : createAccount, icon: const Icon(Icons.person_add_alt_1),
              label: Text(busy ? 'Membuat akun...' : 'Buat akun')),
            const SizedBox(height: 8),
            const Text('Berikan username dan password awal kepada anggota melalui jalur pribadi. Password tidak ditampilkan kembali dan tidak disimpan di tabel bisnis.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
          if (!canCreate) const Text('Kamu tidak memiliki izin membuat akun.', style: TextStyle(color: Colors.grey)),
        ]),
      ),
    );
  }
}
