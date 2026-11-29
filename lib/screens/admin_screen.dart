import 'package:flutter/material.dart';

import '../supabase_client.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin Dashboard'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Units'),
              Tab(text: 'Locations'),
              Tab(text: 'Settings'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_UnitsTab(), _LocationsTab(), _SettingsTab()],
        ),
      ),
    );
  }
}

void _showSuccess(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: Colors.green),
  );
}

void _showError(BuildContext context, String message) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.red));
}

Future<String?> _promptForText(
  BuildContext context, {
  required String title,
  required String label,
  String? initialValue,
  String confirmLabel = 'Save',
  String hintText = '',
  int? maxLength,
}) async {
  final controller = TextEditingController(text: initialValue ?? '');
  final result = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLength: maxLength,
          onChanged: (_) => setDialogState(() {}),
          decoration: InputDecoration(
            labelText: label,
            hintText: hintText,
            helperText: maxLength == null
                ? 'Characters: ${controller.text.length}'
                : 'Characters: ${controller.text.length}/$maxLength',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
  if (result == null || result.isEmpty) return null;
  return result;
}

class _UnitsTab extends StatelessWidget {
  const _UnitsTab();

  Stream<List<Map<String, dynamic>>> _stream() {
    return GatewaySupabase.client
        .from('units')
        .stream(primaryKey: ['id'])
        .order('name');
  }

  Future<void> _addUnit(BuildContext context) async {
    final name = await _promptForText(
      context,
      title: 'Add Unit',
      label: 'Unit name',
      hintText: 'e.g. Bag, Ton',
      confirmLabel: 'Add',
      maxLength: 20,
    );
    if (name == null) return;
    try {
      await GatewaySupabase.client.from('units').insert({'name': name});
      if (context.mounted) _showSuccess(context, 'Unit added.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not add unit: $e');
    }
  }

  Future<void> _deleteUnit(BuildContext context, String id) async {
    try {
      await GatewaySupabase.client.from('units').delete().eq('id', id);
      if (context.mounted) _showSuccess(context, 'Unit deleted.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not delete unit: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final units = snapshot.data!;
          if (units.isEmpty) {
            return const Center(child: Text('No units yet. Tap + to add one.'));
          }
          return ListView.builder(
            itemCount: units.length,
            itemBuilder: (context, index) {
              final unit = units[index];
              final id = unit['id']?.toString() ?? '';
              final name = unit['name']?.toString() ?? '';
              return ListTile(
                title: Text(name),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete',
                  onPressed: () => _deleteUnit(context, id),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addUnit(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _LocationsTab extends StatelessWidget {
  const _LocationsTab();

  Stream<List<Map<String, dynamic>>> _districtsStream() {
    return GatewaySupabase.client
        .from('lango_districts')
        .stream(primaryKey: ['id'])
        .order('name');
  }

  Future<void> _addDistrict(BuildContext context) async {
    final name = await _promptForText(
      context,
      title: 'Add District',
      label: 'District name',
      confirmLabel: 'Add',
      maxLength: 20,
    );
    if (name == null) return;
    try {
      await GatewaySupabase.client.from('lango_districts').insert({
        'name': name,
      });
      if (context.mounted) _showSuccess(context, 'District added.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not add district: $e');
    }
  }

  Future<void> _deleteDistrict(BuildContext context, String id) async {
    try {
      await GatewaySupabase.client
          .from('lango_districts')
          .delete()
          .eq('id', id);
      if (context.mounted) _showSuccess(context, 'District deleted.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not delete district: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _districtsStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final districts = snapshot.data!;
          if (districts.isEmpty) {
            return const Center(
              child: Text('No districts yet. Tap + to add one.'),
            );
          }
          return ListView.builder(
            itemCount: districts.length,
            itemBuilder: (context, index) {
              final district = districts[index];
              final id = district['id']?.toString() ?? '';
              final name = district['name']?.toString() ?? '';
              return ListTile(
                title: Text(name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete',
                      onPressed: () => _deleteDistrict(context, id),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => _SubcountiesScreen(
                        districtId: id,
                        districtName: name,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addDistrict(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _SubcountiesScreen extends StatelessWidget {
  const _SubcountiesScreen({
    required this.districtId,
    required this.districtName,
  });

  final String districtId;
  final String districtName;

  Stream<List<Map<String, dynamic>>> _stream() {
    return GatewaySupabase.client
        .from('lango_subcounties')
        .stream(primaryKey: ['id'])
        .eq('district_id', districtId)
        .order('name');
  }

  Future<void> _add(BuildContext context) async {
    final name = await _promptForText(
      context,
      title: 'Add Subcounty',
      label: 'Subcounty name',
      confirmLabel: 'Add',
      maxLength: 20,
    );
    if (name == null) return;
    try {
      await GatewaySupabase.client.from('lango_subcounties').insert({
        'name': name,
        'district_id': districtId,
      });
      if (context.mounted) _showSuccess(context, 'Subcounty added.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not add subcounty: $e');
    }
  }

  Future<void> _delete(BuildContext context, String id) async {
    try {
      await GatewaySupabase.client
          .from('lango_subcounties')
          .delete()
          .eq('id', id);
      if (context.mounted) _showSuccess(context, 'Subcounty deleted.');
    } catch (e) {
      if (context.mounted) {
        _showError(context, 'Could not delete subcounty: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Subcounties - $districtName')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!;
          if (items.isEmpty) {
            return const Center(
              child: Text('No subcounties yet. Tap + to add one.'),
            );
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final id = item['id']?.toString() ?? '';
              final name = item['name']?.toString() ?? '';
              return ListTile(
                title: Text(name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete',
                      onPressed: () => _delete(context, id),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          _ParishesScreen(subcountyId: id, subcountyName: name),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _add(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _ParishesScreen extends StatelessWidget {
  const _ParishesScreen({
    required this.subcountyId,
    required this.subcountyName,
  });

  final String subcountyId;
  final String subcountyName;

  Stream<List<Map<String, dynamic>>> _stream() {
    return GatewaySupabase.client
        .from('lango_parishes')
        .stream(primaryKey: ['id'])
        .eq('subcounty_id', subcountyId)
        .order('name');
  }

  Future<void> _add(BuildContext context) async {
    final name = await _promptForText(
      context,
      title: 'Add Parish',
      label: 'Parish name',
      confirmLabel: 'Add',
      maxLength: 20,
    );
    if (name == null) return;
    try {
      await GatewaySupabase.client.from('lango_parishes').insert({
        'name': name,
        'subcounty_id': subcountyId,
      });
      if (context.mounted) _showSuccess(context, 'Parish added.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not add parish: $e');
    }
  }

  Future<void> _delete(BuildContext context, String id) async {
    try {
      await GatewaySupabase.client.from('lango_parishes').delete().eq('id', id);
      if (context.mounted) _showSuccess(context, 'Parish deleted.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not delete parish: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Parishes - $subcountyName')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!;
          if (items.isEmpty) {
            return const Center(
              child: Text('No parishes yet. Tap + to add one.'),
            );
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final id = item['id']?.toString() ?? '';
              final name = item['name']?.toString() ?? '';
              return ListTile(
                title: Text(name),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete',
                  onPressed: () => _delete(context, id),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _add(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab();

  Stream<List<Map<String, dynamic>>> _stream() {
    return GatewaySupabase.client
        .from('settings')
        .stream(primaryKey: ['key'])
        .order('key');
  }

  Future<void> _editSetting(
    BuildContext context,
    Map<String, dynamic> setting,
  ) async {
    final key = setting['key']?.toString() ?? '';
    final value = setting['value']?.toString() ?? '';
    final result = await _promptForText(
      context,
      title: 'Edit $key',
      label: 'Value',
      initialValue: value,
      confirmLabel: 'Save',
      maxLength: 40,
    );
    if (result == null) return;
    try {
      await GatewaySupabase.client.from('settings').upsert({
        'key': key,
        'value': result,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (context.mounted) _showSuccess(context, 'Setting updated.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not update setting: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final settings = snapshot.data!;
        if (settings.isEmpty) {
          return const Center(child: Text('No settings found.'));
        }
        return ListView.builder(
          itemCount: settings.length,
          itemBuilder: (context, index) {
            final setting = settings[index];
            final key = setting['key']?.toString() ?? '';
            final value = setting['value']?.toString() ?? '';
            return ListTile(
              title: Text(key),
              subtitle: Text(value),
              trailing: const Icon(Icons.edit),
              onTap: () => _editSetting(context, setting),
            );
          },
        );
      },
    );
  }
}
