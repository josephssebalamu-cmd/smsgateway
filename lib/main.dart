import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/admin_screen.dart';
import 'screens/home_screen.dart';
import 'screens/log_screen.dart';
import 'screens/messages_screen.dart';
import 'screens/settings_screen.dart';
import 'services/auth_service.dart';
import 'services/polling_service.dart';
import 'supabase_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GatewaySupabase.initialize();

  // Auto-start the polling service on boot/launch so queued outbound SMS
  // messages are processed immediately.
  if (!kIsWeb) {
    try {
      await PollingService.instance.start();
    } catch (e) {
      debugPrint('Failed to start polling service: $e');
    }
  }

  final preferences = await SharedPreferences.getInstance();
  if (!preferences.containsKey('gateway_phone')) {
    await preferences.setString('gateway_phone', '+256773896818');
  }
  runApp(const GatewayApp());
}

class GatewayApp extends StatelessWidget {
  const GatewayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BUY FROM LANGO',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const GatewayShell(),
    );
  }
}

class GatewayShell extends StatefulWidget {
  const GatewayShell({super.key});

  @override
  State<GatewayShell> createState() => _GatewayShellState();
}

class _GatewayShellState extends State<GatewayShell> {
  int _index = 0;
  bool _isAdmin = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadAdminFlag();
  }

  Future<void> _loadAdminFlag() async {
    final isAdmin = await AuthService.isAdminSession();
    if (!mounted) return;
    setState(() {
      _isAdmin = isAdmin;
      _loaded = true;
      final maxIndex = _isAdmin ? 4 : 3;
      if (_index > maxIndex) _index = maxIndex;
    });
  }

  void _onAdminChanged() {
    _loadAdminFlag();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final screens = <Widget>[
      const HomeScreen(),
      const MessagesScreen(),
      const LogScreen(),
      SettingsScreen(onAdminChanged: _onAdminChanged),
      if (_isAdmin) const AdminScreen(),
    ];
    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard),
        label: 'Dashboard',
      ),
      const NavigationDestination(
        icon: Icon(Icons.message_outlined),
        selectedIcon: Icon(Icons.message),
        label: 'Queue',
      ),
      const NavigationDestination(
        icon: Icon(Icons.article_outlined),
        selectedIcon: Icon(Icons.article),
        label: 'Logs',
      ),
      const NavigationDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings),
        label: 'Settings',
      ),
      if (_isAdmin)
        const NavigationDestination(
          icon: Icon(Icons.shield_outlined),
          selectedIcon: Icon(Icons.shield),
          label: 'Admin',
        ),
    ];

    final safeIndex = _index.clamp(0, screens.length - 1);

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: destinations,
      ),
    );
  }
}
