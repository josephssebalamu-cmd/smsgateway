import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'admin_login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onAdminChanged});

  final VoidCallback? onAdminChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isAdmin = false;
  bool _loadingAdminState = true;

  @override
  void initState() {
    super.initState();
    _loadAdminState();
  }

  Future<void> _loadAdminState() async {
    final isAdmin = await AuthService.isAdminSession();
    if (!mounted) return;
    setState(() {
      _isAdmin = isAdmin;
      _loadingAdminState = false;
    });
  }

  Future<void> _openAdminLogin() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminLoginScreen(onAdminChanged: widget.onAdminChanged),
      ),
    );
    await _loadAdminState();
    widget.onAdminChanged?.call();
  }

  Future<void> _logoutAdmin() async {
    try {
      await AuthService.logoutAdmin();
      await _loadAdminState();
      widget.onAdminChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Admin access disabled.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not logout admin: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const ListTile(
            leading: Icon(Icons.sms_outlined),
            title: Text('SMS Gateway'),
            subtitle: Text('Running on this device'),
          ),
          const ListTile(
            leading: Icon(Icons.cloud_outlined),
            title: Text('Supabase'),
            subtitle: Text('Connected'),
          ),
          const Divider(),
          if (_loadingAdminState)
            const ListTile(
              leading: SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              title: Text('Checking admin access...'),
            )
          else if (_isAdmin) ...[
            const ListTile(
              leading: Icon(Icons.admin_panel_settings_outlined),
              title: Text('Admin Access Enabled'),
              subtitle: Text('You can manage units, locations, and settings.'),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Logout Admin'),
              onTap: _logoutAdmin,
            ),
          ] else
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Login as Admin'),
              subtitle: const Text('Manage units, locations, and settings'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openAdminLogin,
            ),
        ],
      ),
    );
  }
}
