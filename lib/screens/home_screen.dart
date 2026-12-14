import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/polling_service.dart';
import '../services/sms_receiver_service.dart';
import '../supabase_client.dart';
import '../utils/app_logger.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PollingService _polling = PollingService();
  final SmsReceiverService _receiver = SmsReceiverService();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  String _activeSim = 'No SIM selected';
  List<Map<String, dynamic>> _activeSessions = [];
  int _totalUsers = 0;
  int _totalListings = 0;
  int _totalSessions = 0;
  bool _connected = false;
  bool _loadingSessions = true;
  bool _loadingMetrics = true;
  String? _metricsError;

  @override
  void initState() {
    super.initState();
    _loadActiveSim();
    if (!kIsWeb) {
      _ensureBootAndBackgroundPermissions();
      _receiver.start().catchError((Object error) {
        AppLogger.instance.error('Could not start SMS receiver: $error');
      });
    }
    _listenForConnectivity();
    _refreshDashboard();
  }

  Future<void> _ensureBootAndBackgroundPermissions() async {
    if (kIsWeb) return;
    try {
      // RECEIVE_BOOT_COMPLETED is a normal install-time permission declared in
      // the manifest; verify/requesting battery optimization exemption is still
      // required on many OEM devices for reliable boot receivers and polling.
      final batteryStatus = await Permission.ignoreBatteryOptimizations.status;
      if (!batteryStatus.isGranted) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (error) {
      AppLogger.instance.error(
        'Could not verify background startup permissions: $error',
      );
    }
  }

  void _listenForConnectivity() {
    Connectivity().checkConnectivity().then(_updateConnectivity).catchError((
      Object error,
    ) {
      if (mounted) {
        setState(() => _connected = false);
      }
    });
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      _updateConnectivity(results);
    });
  }

  Future<void> _updateConnectivity(List<ConnectivityResult> results) async {
    final connected =
        results.isNotEmpty &&
        !results.every((r) => r == ConnectivityResult.none);
    if (!mounted) return;
    setState(() => _connected = connected);
    try {
      if (connected && !_polling.isPolling) {
        final started = await _polling.start();
        if (!started) {
          AppLogger.instance.error('Background polling could not be started');
        }
      } else if (!connected && _polling.isPolling) {
        await _polling.stop();
      }
    } catch (error) {
      AppLogger.instance.error('Could not update background polling: $error');
    }
    if (mounted) setState(() {});
  }

  Future<void> _refreshSessions() async {
    setState(() => _loadingSessions = true);
    try {
      final rows = await GatewaySupabase.client
          .from('sessions')
          .select('phone,current_menu,updated_at')
          .order('updated_at', ascending: false)
          .limit(50);
      if (!mounted) return;
      setState(() {
        _activeSessions = rows.cast<Map<String, dynamic>>();
        _loadingSessions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingSessions = false);
      AppLogger.instance.error('Could not load active sessions: $error');
    }
  }

  Future<void> _refreshMetrics() async {
    setState(() {
      _loadingMetrics = true;
      _metricsError = null;
    });
    try {
      final client = GatewaySupabase.client;
      final counts = await Future.wait([
        client.from('users').count(),
        client.from('products').count(),
        client.from('sessions').count(),
      ]);
      if (!mounted) return;
      setState(() {
        _totalUsers = counts[0];
        _totalListings = counts[1];
        _totalSessions = counts[2];
        _loadingMetrics = false;
      });
    } catch (error) {
      AppLogger.instance.error('Could not load gateway metrics: $error');
      if (!mounted) return;
      setState(() {
        _metricsError = error.toString();
        _loadingMetrics = false;
      });
    }
  }

  Future<void> _refreshDashboard() async {
    await Future.wait([_refreshMetrics(), _refreshSessions()]);
  }

  Future<void> _loadActiveSim() async {
    final preferences = await SharedPreferences.getInstance();
    final name = preferences.getString('sim_display_name');
    if (mounted) {
      setState(() => _activeSim = name ?? 'No SIM selected');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BUY FROM LANGO'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(
              Icons.wifi,
              color: _connected ? Colors.green : Colors.red,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshDashboard,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _polling.isPolling
                          ? 'Gateway polling active'
                          : 'Gateway polling stopped',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text('Active SIM: $_activeSim'),
                    Text(
                      'Last poll: ${_polling.lastPollTime?.toLocal().toString() ?? 'Never'}',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_loadingMetrics)
              const Center(child: CircularProgressIndicator())
            else if (_metricsError != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.error_outline, color: Colors.red),
                  title: const Text('Dashboard metrics unavailable'),
                  subtitle: Text(_metricsError!),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DashboardMetric(label: 'Total users', value: _totalUsers),
                  _DashboardMetric(
                    label: 'Total listings',
                    value: _totalListings,
                  ),
                  _DashboardMetric(
                    label: 'Active sessions',
                    value: _totalSessions,
                  ),
                ],
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                if (_polling.isPolling) {
                  await _polling.stop();
                } else {
                  await _polling.start();
                }
                if (mounted) setState(() {});
              },
              icon: Icon(_polling.isPolling ? Icons.stop : Icons.play_arrow),
              label: Text(
                _polling.isPolling ? 'Stop polling' : 'Start polling',
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Active Sessions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (_loadingSessions)
              const Center(child: CircularProgressIndicator())
            else if (_activeSessions.isEmpty)
              const Card(
                child: ListTile(
                  title: Text('No users are currently in a menu'),
                ),
              )
            else
              ..._activeSessions.map((session) {
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      session['phone']?.toString() ?? 'Unknown phone',
                    ),
                    subtitle: Text(
                      'Menu: ${session['current_menu'] ?? 'Unknown'}\n'
                      'Updated: ${session['updated_at'] ?? ''}',
                    ),
                    isThreeLine: true,
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }
}

class _DashboardMetric extends StatelessWidget {
  const _DashboardMetric({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 8),
              Text(
                value.toString(),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
