import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';

/// Asset Details — asset info, condition history, moves, maintenance.
class AssetDetailsView extends StatefulWidget {
  final AccommodationsController controller;
  final String assetId;

  const AssetDetailsView({
    super.key,
    required this.controller,
    required this.assetId,
  });

  @override
  State<AssetDetailsView> createState() => _AssetDetailsViewState();
}

class _AssetDetailsViewState extends State<AssetDetailsView> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final detail = await widget.controller.getAssetDetails(widget.assetId);
    if (!mounted) return;
    setState(() {
      _detail = detail;
      _loading = false;
      if (detail == null) {
        _error = widget.controller.actionError.value ?? 'Failed to load asset';
      }
    });
  }

  Map<String, dynamic> get _asset =>
      Map<String, dynamic>.from((_detail?['asset'] as Map?) ?? const {});
  List<Map<String, dynamic>> get _history =>
      ((_detail?['history'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<Map<String, dynamic>> get _maintenance =>
      ((_detail?['maintenanceHistory'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _updateCondition() async {
    final conditions = const [
      'NEW',
      'GOOD',
      'FAIR',
      'DAMAGED',
      'UNDER_MAINTENANCE',
      'UNUSABLE',
    ];
    String condition = _asset['condition']?.toString() ?? 'GOOD';
    final noteCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Update condition'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: condition,
                decoration: const InputDecoration(
                  labelText: 'Condition',
                  border: OutlineInputBorder(),
                ),
                items: conditions
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c.replaceAll('_', ' ')),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => condition = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final ok = await widget.controller.updateAssetCondition(
      widget.assetId,
      condition,
      notes: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Condition updated', condition.replaceAll('_', ' '));
      await _load();
    } else {
      Get.snackbar(
        'Update failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _moveAsset() async {
    final c = widget.controller;
    final buildings = await c.loadBuildings().then((_) => c.buildings.toList());
    if (!mounted) return;
    String? buildingId = _asset['buildingId']?.toString();
    String? floorId = _asset['floorId']?.toString();
    String? roomId = _asset['roomId']?.toString();
    List<FloorItem> floors = buildingId != null
        ? await c.loadFloors(buildingId: buildingId)
        : [];
    List<Map<String, dynamic>> rooms = [];
    final noteCtrl = TextEditingController();

    Future<void> loadRooms() async {
      if (buildingId == null) {
        rooms = [];
        return;
      }
      final res = await c.api.dio.get(
        '/accommodations/rooms',
        queryParameters: {'buildingId': buildingId, 'limit': 200},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      rooms = ((data['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (floorId != null) {
        rooms = rooms.where((r) => r['floorId'] == floorId).toList();
      }
    }

    await loadRooms();
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Move asset'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AccDropdown(
                label: 'Building',
                icon: Icons.apartment_outlined,
                value: buildingId,
                items: buildings
                    .map((b) => (value: b.id, label: '${b.name} (${b.code})'))
                    .toList(),
                onChanged: (v) async {
                  buildingId = v;
                  floorId = null;
                  roomId = null;
                  floors = v == null ? [] : await c.loadFloors(buildingId: v);
                  await loadRooms();
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),
              AccDropdown(
                label: 'Floor',
                icon: Icons.stairs_outlined,
                value: floorId,
                items: floors
                    .map((f) => (value: f.id, label: 'Floor ${f.number}'))
                    .toList(),
                onChanged: (v) async {
                  floorId = v;
                  roomId = null;
                  await loadRooms();
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),
              AccDropdown(
                label: 'Room',
                icon: Icons.meeting_room_outlined,
                value: roomId,
                items: rooms
                    .map(
                      (r) => (
                        value: (r['id'] ?? '').toString(),
                        label: 'Room ${r['roomNumber'] ?? ''}',
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => roomId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Move reason (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Move'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (roomId == null && floorId == null && buildingId == null) {
      Get.snackbar('Validation', 'Select a destination location');
      return;
    }
    final ok = await c.moveAsset(
      widget.assetId,
      buildingId: buildingId,
      floorId: floorId,
      roomId: roomId,
      notes: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Asset moved', 'Location updated and history recorded');
      await _load();
    } else {
      Get.snackbar(
        'Move failed',
        c.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _reportIssue() async {
    final descCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    String priority = 'MEDIUM';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Report asset maintenance'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description of the problem',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: priority,
                decoration: const InputDecoration(
                  labelText: 'Priority',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'LOW', child: Text('Low')),
                  DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
                  DropdownMenuItem(value: 'HIGH', child: Text('High')),
                  DropdownMenuItem(value: 'URGENT', child: Text('Urgent')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => priority = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (descCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Description is required');
      return;
    }
    final result = await widget.controller.createMaintenance(
      assetId: widget.assetId,
      title: titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
      category: 'FURNITURE',
      priority: priority,
      description: descCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar(
        'Maintenance reported',
        'Asset condition now UNDER MAINTENANCE',
      );
      await _load();
    } else {
      Get.snackbar(
        'Failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _deleteAsset() async {
    final ok = await confirmAction(
      context,
      title: 'Delete asset?',
      message:
          'Delete ${_asset['assetName']} (${_asset['assetCode']})? History will be unrecoverable.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await widget.controller.deleteAsset(widget.assetId);
    if (!mounted) return;
    if (deleted) {
      Get.snackbar('Asset deleted', '${_asset['assetCode']} removed');
      Navigator.of(context).pop();
    } else {
      Get.snackbar(
        'Cannot delete',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = _asset;
    return Scaffold(
      appBar: AppBar(
        title: Text('${a['assetCode'] ?? 'Asset'}'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'condition') _updateCondition();
              if (v == 'move') _moveAsset();
              if (v == 'issue') _reportIssue();
              if (v == 'delete') _deleteAsset();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'condition',
                child: Text('Update condition'),
              ),
              PopupMenuItem(value: 'move', child: Text('Move asset')),
              PopupMenuItem(value: 'issue', child: Text('Report maintenance')),
              PopupMenuItem(value: 'delete', child: Text('Delete asset')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: AccErrorBanner(message: _error!, onRetry: _load),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${a['assetName']}',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              AccStatusChip(
                                status: (a['condition'] ?? '').toString(),
                              ),
                            ],
                          ),
                          Text(
                            '${a['assetCode']} • ${a['categoryName'] ?? a['category']}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const Divider(height: 22),
                          AccInfoRow(
                            label: 'Type',
                            value: '${a['assetType'] ?? '-'}',
                            icon: Icons.category_outlined,
                          ),
                          AccInfoRow(
                            label: 'Quantity',
                            value: '${a['quantity'] ?? 1}',
                            icon: Icons.numbers,
                          ),
                          AccInfoRow(
                            label: 'Location',
                            value: '${a['location'] ?? 'Unassigned'}',
                            icon: Icons.place_outlined,
                          ),
                          AccInfoRow(
                            label: 'Status',
                            value: '${a['status'] ?? 'ACTIVE'}',
                            icon: Icons.info_outline,
                          ),
                          if (a['purchaseDate'] != null)
                            AccInfoRow(
                              label: 'Purchased',
                              value: '${a['purchaseDate']}',
                              icon: Icons.event_outlined,
                            ),
                          if (a['purchasePrice'] != null)
                            AccInfoRow(
                              label: 'Price',
                              value: '${a['purchasePrice']}',
                              icon: Icons.payments_outlined,
                            ),
                          if (a['supplier'] != null)
                            AccInfoRow(
                              label: 'Supplier',
                              value: '${a['supplier']}',
                              icon: Icons.storefront_outlined,
                            ),
                          if (a['warrantyInformation'] != null)
                            AccInfoRow(
                              label: 'Warranty',
                              value: '${a['warrantyInformation']}',
                              icon: Icons.verified_outlined,
                            ),
                          if (a['description'] != null &&
                              a['description'].toString().isNotEmpty)
                            AccInfoRow(
                              label: 'Description',
                              value: '${a['description']}',
                              icon: Icons.notes_outlined,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _updateCondition,
                        icon: const Icon(Icons.tune, size: 16),
                        label: const Text('Condition'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _moveAsset,
                        icon: const Icon(
                          Icons.drive_file_move_outline,
                          size: 16,
                        ),
                        label: const Text('Move'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _reportIssue,
                        icon: const Icon(
                          Icons.report_problem_outlined,
                          size: 16,
                        ),
                        label: const Text('Report'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AccSectionHeader(
                    title: 'Asset history',
                    subtitle: 'Registration, moves and condition changes',
                  ),
                  _history.isEmpty
                      ? const Text('No history yet.')
                      : Column(
                          children: _history.map((h) {
                            return Card(
                              elevation: 0,
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  h['action'] == 'MOVED'
                                      ? Icons.drive_file_move_outline
                                      : h['action'] == 'REGISTERED'
                                      ? Icons.add_box_outlined
                                      : Icons.tune,
                                ),
                                title: Text(
                                  '${h['action']}'.replaceAll('_', ' '),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (h['fromLocation'] != null)
                                      Text(
                                        'From ${h['fromLocation']} → ${h['toLocation'] ?? '-'}',
                                      ),
                                    if (h['previousCondition'] != null)
                                      Text(
                                        'Condition ${h['previousCondition']} → ${h['newCondition'] ?? '-'}',
                                      ),
                                    if (h['notes'] != null)
                                      Text('Notes: ${h['notes']}'),
                                    Text(
                                      '${h['createdAt'] ?? ''}${h['performedBy'] != null ? ' • ${h['performedBy']}' : ''}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                  const SizedBox(height: 12),
                  AccSectionHeader(title: 'Maintenance history'),
                  _maintenance.isEmpty
                      ? const Text('No maintenance requests for this asset.')
                      : Column(
                          children: _maintenance.map((m) {
                            return Card(
                              elevation: 0,
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                dense: true,
                                title: Text(
                                  '${m['title'] ?? m['description']}',
                                ),
                                subtitle: Text(
                                  '${m['priority'] ?? ''} • ${m['technician_name'] ?? 'Unassigned'}',
                                ),
                                trailing: AccStatusChip(
                                  status: (m['status'] ?? '').toString(),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}
