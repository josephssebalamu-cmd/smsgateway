import 'package:flutter/material.dart';

import '../supabase_client.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin Dashboard'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Units'),
              Tab(text: 'Locations'),
              Tab(text: 'Settings'),
              Tab(text: 'Listings'),
              Tab(text: 'Moderation'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _UnitsTab(),
            _LocationsTab(),
            _SettingsTab(),
            _AdminListingsTab(),
            _ModerationTab(),
          ],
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
        .from('districts')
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
      await GatewaySupabase.client.from('districts').insert({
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
          .from('districts')
          .delete()
          .eq('id', int.tryParse(id) ?? id);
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
    final parentId = int.tryParse(districtId) ?? districtId;
    return GatewaySupabase.client
        .from('subcounties')
        .stream(primaryKey: ['id'])
        .eq('district_id', parentId)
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
      await GatewaySupabase.client.from('subcounties').insert({
        'name': name,
        'district_id': int.tryParse(districtId) ?? districtId,
      });
      if (context.mounted) _showSuccess(context, 'Subcounty added.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not add subcounty: $e');
    }
  }

  Future<void> _delete(BuildContext context, String id) async {
    try {
      await GatewaySupabase.client
          .from('subcounties')
          .delete()
          .eq('id', int.tryParse(id) ?? id);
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
                          _WardsScreen(subcountyId: id, subcountyName: name),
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

class _WardsScreen extends StatelessWidget {
  const _WardsScreen({
    required this.subcountyId,
    required this.subcountyName,
  });

  final String subcountyId;
  final String subcountyName;

  Stream<List<Map<String, dynamic>>> _stream() {
    final parentId = int.tryParse(subcountyId) ?? subcountyId;
    return GatewaySupabase.client
        .from('wards')
        .stream(primaryKey: ['id'])
        .eq('subcounty_id', parentId)
        .order('name');
  }

  Future<void> _add(BuildContext context) async {
    final name = await _promptForText(
      context,
      title: 'Add Ward',
      label: 'Ward name',
      confirmLabel: 'Add',
      maxLength: 20,
    );
    if (name == null) return;
    try {
      await GatewaySupabase.client.from('wards').insert({
        'name': name,
        'subcounty_id': int.tryParse(subcountyId) ?? subcountyId,
      });
      if (context.mounted) _showSuccess(context, 'Ward added.');
    } catch (e) {
      if (context.mounted) _showError(context, 'Could not add ward: $e');
    }
  }

  Future<void> _delete(BuildContext context, String id) async {
    try {
      await GatewaySupabase.client
          .from('wards')
          .delete()
          .eq('id', int.tryParse(id) ?? id);
      if (context.mounted) _showSuccess(context, 'Ward deleted.');
    } catch (e) {
      if (context.mounted) {
        _showError(context, 'Could not delete ward: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Wards - $subcountyName')),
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
              child: Text('No wards yet. Tap + to add one.'),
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

class _AdminListingsTab extends StatefulWidget {
  const _AdminListingsTab();

  @override
  State<_AdminListingsTab> createState() => _AdminListingsTabState();
}

class _AdminListingsTabState extends State<_AdminListingsTab> {
  List<Map<String, dynamic>> _listings = [];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await GatewaySupabase.client
          .from('products')
          .select(
            'id,name,farmer_phone,quantity_kg,unit,price_per_kg,status,is_blocked,created_at',
          )
          .order('created_at', ascending: false)
          .limit(200);
      if (!mounted) return;
      setState(() {
        _listings = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _setVisibility(
    Map<String, dynamic> listing,
    bool blocked,
  ) async {
    final id = listing['id']?.toString();
    if (id == null) return;
    try {
      await GatewaySupabase.client
          .from('products')
          .update({
            'is_blocked': blocked,
            'blocked_at': blocked
                ? DateTime.now().toUtc().toIso8601String()
                : null,
            'blocked_reason': blocked ? 'Disabled by administrator' : null,
          })
          .eq('id', id);
      if (!mounted) return;
      _showSuccess(
        context,
        blocked
            ? 'Listing hidden from marketplace.'
            : 'Listing restored to marketplace.',
      );
      await _refresh();
    } catch (error) {
      if (mounted) {
        _showError(context, 'Could not change listing visibility: $error');
      }
    }
  }

  Future<void> _deleteListing(Map<String, dynamic> listing) async {
    final id = listing['id']?.toString();
    if (id == null) return;
    final name = listing['name']?.toString() ?? 'this listing';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete listing permanently?'),
        content: Text('Delete "$name" and its associated orders?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    try {
      final client = GatewaySupabase.client;
      await client.from('orders').delete().eq('product_id', id);
      await client.from('products').delete().eq('id', id);
      if (!mounted) return;
      _showSuccess(context, 'Listing deleted.');
      await _refresh();
    } catch (error) {
      if (mounted) _showError(context, 'Could not delete listing: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Could not load listings: $_error'),
            const SizedBox(height: 8),
            FilledButton(onPressed: _refresh, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_listings.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [ListTile(title: Text('No listings found.'))],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _listings.length,
        itemBuilder: (context, index) {
          final listing = _listings[index];
          final blocked = listing['is_blocked'] == true;
          final quantity = listing['quantity_kg']?.toString() ?? '0';
          final unit = listing['unit']?.toString() ?? 'KG';
          final price = listing['price_per_kg']?.toString() ?? '0';
          return ListTile(
            title: Text(listing['name']?.toString() ?? 'Untitled listing'),
            subtitle: Text(
              '$quantity $unit · $price UGX\n'
              'Seller: ${listing['farmer_phone'] ?? 'Unknown'}\n'
              '${blocked ? 'Hidden from marketplace' : 'Visible in marketplace'} · '
              '${listing['status'] ?? 'unknown'}',
            ),
            isThreeLine: true,
            trailing: Wrap(
              spacing: 4,
              children: [
                IconButton(
                  tooltip: blocked
                      ? 'Enable marketplace listing'
                      : 'Disable marketplace listing',
                  icon: Icon(
                    blocked
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => _setVisibility(listing, !blocked),
                ),
                IconButton(
                  tooltip: 'Delete listing permanently',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteListing(listing),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ModerationTab extends StatelessWidget {
  const _ModerationTab();

  Stream<List<Map<String, dynamic>>> _stream() {
    return GatewaySupabase.client
        .from('moderation_reports')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
  }

  Future<void> _review(
    BuildContext context,
    Map<String, dynamic> report,
    String action,
  ) async {
    final id = report['id']?.toString();
    final targetType = report['target_type']?.toString();
    final targetPhone = report['target_phone']?.toString() ?? '';
    final productId = report['target_product_id']?.toString();
    if (id == null || (targetType != 'item' && targetType != 'account')) return;

    final destructive =
        action == 'remove_listing' || action == 'delete_account';
    if (destructive) {
      final title = action == 'remove_listing'
          ? 'Permanently remove listing?'
          : 'Permanently delete account?';
      final details = action == 'remove_listing'
          ? 'This removes the listing and its related orders.'
          : 'This deletes the account, its listings, and related orders.';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(details),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final client = GatewaySupabase.client;
      final now = DateTime.now().toUtc().toIso8601String();
      switch (action) {
        case 'block':
        case 'unblock':
          final blocked = action == 'block';
          final values = {
            'is_blocked': blocked,
            'blocked_at': blocked ? now : null,
            'blocked_reason': blocked ? report['reason']?.toString() : null,
          };
          if (targetType == 'item') {
            if (productId == null) {
              throw StateError('Reported listing no longer exists.');
            }
            await client.from('products').update(values).eq('id', productId);
          } else {
            await client.from('users').update(values).eq('phone', targetPhone);
          }
          break;
        case 'remove_listing':
          if (productId == null) {
            throw StateError('Reported listing no longer exists.');
          }
          await client.from('orders').delete().eq('product_id', productId);
          await client.from('products').delete().eq('id', productId);
          break;
        case 'delete_account':
          final productRows = await client
              .from('products')
              .select('id')
              .eq('farmer_phone', targetPhone);
          final productIds = productRows
              .cast<Map<String, dynamic>>()
              .map((row) => row['id']?.toString())
              .whereType<String>()
              .toList();
          await client.from('orders').delete().eq('buyer_phone', targetPhone);
          await client.from('orders').delete().eq('seller_phone', targetPhone);
          if (productIds.isNotEmpty) {
            await client
                .from('orders')
                .delete()
                .inFilter('product_id', productIds);
          }
          await client
              .from('products')
              .delete()
              .eq('farmer_phone', targetPhone);
          await client.from('sessions').delete().eq('phone', targetPhone);
          await client.from('users').delete().eq('phone', targetPhone);
          break;
        case 'dismiss':
          break;
        default:
          throw ArgumentError.value(
            action,
            'action',
            'Unknown moderation action',
          );
      }

      final dismissed = action == 'dismiss';
      await client
          .from('moderation_reports')
          .update({
            'status': dismissed ? 'dismissed' : 'actioned',
            'action': action,
            'reviewed_at': now,
          })
          .eq('id', id);
      if (context.mounted) {
        _showSuccess(
          context,
          dismissed ? 'Report dismissed.' : 'Moderation action applied.',
        );
      }
    } catch (error) {
      if (context.mounted) {
        _showError(context, 'Could not review report: $error');
      }
    }
  }

  Future<void> _chooseAction(
    BuildContext context,
    Map<String, dynamic> report,
  ) async {
    final targetType = report['target_type']?.toString();
    final targetPhone = report['target_phone']?.toString() ?? '';
    final productId = report['target_product_id']?.toString();
    var blocked = false;
    try {
      if (targetType == 'item' && productId != null) {
        final row = await GatewaySupabase.client
            .from('products')
            .select('is_blocked')
            .eq('id', productId)
            .maybeSingle();
        blocked = row?['is_blocked'] == true;
      } else if (targetType == 'account') {
        final row = await GatewaySupabase.client
            .from('users')
            .select('is_blocked')
            .eq('phone', targetPhone)
            .maybeSingle();
        blocked = row?['is_blocked'] == true;
      }
    } catch (error) {
      if (context.mounted) {
        _showError(context, 'Could not load target status: $error');
      }
      return;
    }
    if (!context.mounted) return;

    final action = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Review report'),
        children: [
          SimpleDialogOption(
            onPressed: () =>
                Navigator.pop(context, blocked ? 'unblock' : 'block'),
            child: Text(blocked ? 'Unblock target' : 'Block target'),
          ),
          if (targetType == 'item')
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'remove_listing'),
              child: const Text('Permanently remove listing'),
            ),
          if (targetType == 'account')
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'delete_account'),
              child: const Text('Permanently delete account'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'dismiss'),
            child: const Text('Dismiss report'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (context.mounted && action != null) {
      await _review(context, report, action);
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
        final reports = snapshot.data!;
        if (reports.isEmpty) {
          return const Center(child: Text('No moderation reports.'));
        }
        return ListView.builder(
          itemCount: reports.length,
          itemBuilder: (context, index) {
            final report = reports[index];
            final type = report['target_type']?.toString() ?? 'target';
            final target = type == 'item'
                ? report['target_product_id']?.toString() ?? 'Removed listing'
                : report['target_phone']?.toString() ?? 'Unknown account';
            return ListTile(
              title: Text(
                '${type == 'item' ? 'Listing' : 'Account'} · $target',
              ),
              subtitle: Text(
                '${report['reason'] ?? ''}\n'
                'Reported by ${report['reported_by_phone'] ?? 'unknown'} · '
                '${report['status'] ?? 'open'}',
              ),
              isThreeLine: true,
              trailing: IconButton(
                tooltip: 'Review report',
                icon: const Icon(Icons.gavel),
                onPressed:
                    report['status'] == 'open' ||
                        (report['status'] == 'actioned' &&
                            report['target_type'] == 'account')
                    ? () => _chooseAction(context, report)
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}
