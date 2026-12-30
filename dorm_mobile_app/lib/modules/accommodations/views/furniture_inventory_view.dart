import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'asset_details_view.dart';

/// Furniture & Equipment Inventory — separate from bed occupancy.
class FurnitureInventoryView extends StatefulWidget {
  final AccommodationsController controller;

  const FurnitureInventoryView({super.key, required this.controller});

  @override
  State<FurnitureInventoryView> createState() => _FurnitureInventoryViewState();
}

class _FurnitureInventoryViewState extends State<FurnitureInventoryView> {
  final _searchCtrl = TextEditingController();
  List<BuildingItem> _buildings = [];
  List<FloorItem> _floors = [];

  @override
  void initState() {
    super.initState();
    widget.controller.loadAssets();
    widget.controller.loadAssetStats();
    widget.controller.loadAssetCategories();
    widget.controller.loadBuildings().then((_) {
      if (mounted) setState(() => _buildings = widget.controller.buildings.toList());
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCreate({AssetItem? existing}) async {
    final c = widget.controller;
    final nameCtrl = TextEditingController(text: existing?.assetName ?? '');
    final codeCtrl = TextEditingController(text: existing?.assetCode ?? '');
    final typeCtrl = TextEditingController(text: existing?.assetType ?? '');
    final qtyCtrl = TextEditingController(text: '${existing?.quantity ?? 1}');
    final supplierCtrl = TextEditingController(text: existing?.supplier ?? '');
    final priceCtrl = TextEditingController(
      text: existing?.purchasePrice?.toString() ?? '',
    );
    final warrantyCtrl = TextEditingController(
      text: existing?.warrantyInformation ?? '',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String category = existing?.category ?? 'BEDROOM_FURNITURE';
    String condition = existing?.condition ?? 'GOOD';
    String status = existing?.status ?? 'ACTIVE';
    String? buildingId = existing?.buildingId;
    String? floorId;
    String? roomId = existing?.roomId;
    List<Map<String, dynamic>> rooms = [];

    Future<void> loadLocationOptions() async {
      if (buildingId == null) {
        rooms = [];
        return;
      }
      final floors = await c.loadFloors(buildingId: buildingId);
      _floors = floors;
      // Rooms for the selected building via rooms endpoint.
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
      if (roomId != null && !rooms.any((r) => r['id'] == roomId)) {
        roomId = null;
      }
    }

    await loadLocationOptions();
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Register Asset' : 'Edit Asset'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Asset code',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Asset name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'BEDROOM_FURNITURE',
                      child: Text('Bedroom Furniture'),
                    ),
                    DropdownMenuItem(
                      value: 'ELECTRICAL_EQUIPMENT',
                      child: Text('Electrical Equipment'),
                    ),
                    DropdownMenuItem(
                      value: 'OTHER_FACILITIES',
                      child: Text('Other Facilities'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: typeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Asset type (e.g. CHAIR, FAN, LIGHT)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Quantity',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: condition,
                  decoration: const InputDecoration(
                    labelText: 'Condition',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('New')),
                    DropdownMenuItem(value: 'GOOD', child: Text('Good')),
                    DropdownMenuItem(value: 'FAIR', child: Text('Fair')),
                    DropdownMenuItem(value: 'DAMAGED', child: Text('Damaged')),
                    DropdownMenuItem(
                      value: 'UNDER_MAINTENANCE',
                      child: Text('Under Maintenance'),
                    ),
                    DropdownMenuItem(value: 'UNUSABLE', child: Text('Unusable')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => condition = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: buildingId,
                  decoration: const InputDecoration(
                    labelText: 'Building (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('None')),
                    ..._buildings.map(
                      (b) => DropdownMenuItem<String?>(
                        value: b.id,
                        child: Text('${b.name} (${b.code})'),
                      ),
                    ),
                  ],
                  onChanged: (v) async {
                    buildingId = v;
                    floorId = null;
                    roomId = null;
                    await loadLocationOptions();
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: floorId,
                  decoration: const InputDecoration(
                    labelText: 'Floor (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('All')),
                    ..._floors.map(
                      (f) => DropdownMenuItem<String?>(
                        value: f.id,
                        child: Text('Floor ${f.number}'),
                      ),
                    ),
                  ],
                  onChanged: (v) async {
                    floorId = v;
                    roomId = null;
                    await loadLocationOptions();
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: roomId,
                  decoration: const InputDecoration(
                    labelText: 'Room (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Unassigned')),
                    ...rooms.map(
                      (r) => DropdownMenuItem<String?>(
                        value: (r['id'] ?? '').toString(),
                        child: Text('Room ${r['roomNumber'] ?? r['room_number'] ?? ''}'),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => roomId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: supplierCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supplier (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Purchase price (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: warrantyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Warranty information (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (existing != null) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                      DropdownMenuItem(value: 'IN_STORAGE', child: Text('In Storage')),
                      DropdownMenuItem(value: 'RETIRED', child: Text('Retired')),
                      DropdownMenuItem(value: 'DISPOSED', child: Text('Disposed')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => status = v);
                    },
                  ),
                ],
              ],
            ),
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
    if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Asset name and code are required');
      return;
    }
    final payload = {
      'assetName': nameCtrl.text.trim(),
      'assetCode': codeCtrl.text.trim().toUpperCase(),
      'category': category,
      'assetType': typeCtrl.text.trim().isEmpty ? null : typeCtrl.text.trim().toUpperCase(),
      'quantity': int.tryParse(qtyCtrl.text.trim()) ?? 1,
      'condition': condition,
      'supplier': supplierCtrl.text.trim().isEmpty ? null : supplierCtrl.text.trim(),
      'purchasePrice': double.tryParse(priceCtrl.text.trim()),
      'warrantyInformation': warrantyCtrl.text.trim().isEmpty ? null : warrantyCtrl.text.trim(),
      'description': descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
      if (existing == null) 'buildingId': buildingId,
      if (existing == null) 'floorId': floorId,
      if (existing == null) 'roomId': roomId,
      if (existing == null) 'status': status,
    };
    if (existing == null) {
      final result = await c.createAsset(payload);
      if (!mounted) return;
      if (result != null) {
        Get.snackbar('Asset registered', codeCtrl.text.trim().toUpperCase());
      } else {
        Get.snackbar(
          'Failed',
          c.actionError.value ?? 'Unknown error',
          backgroundColor: Colors.red.shade100,
        );
      }
    } else {
      final ok = await c.updateAsset(existing.id, {
        'assetName': payload['assetName'],
        'assetCode': payload['assetCode'],
        'assetType': payload['assetType'],
        'quantity': payload['quantity'],
        'condition': payload['condition'],
        'supplier': payload['supplier'],
        'purchasePrice': payload['purchasePrice'],
        'warrantyInformation': payload['warrantyInformation'],
        'description': payload['description'],
        'status': status,
      });
      if (!mounted) return;
      Get.snackbar(
        ok ? 'Asset updated' : 'Update failed',
        ok ? payload['assetCode'].toString() : (c.actionError.value ?? 'Error'),
      );
    }
  }

  Future<void> _export(String format) async {
    final c = widget.controller;
    final bytes = await c.downloadReport(
      '/accommodations/assets/report/$format',
    );
    if (!mounted) return;
    if (bytes == null) {
      Get.snackbar('Export failed', 'Could not generate the $format report');
      return;
    }
    try {
      final dir = Directory.systemTemp.createTempSync('dorm_assets_');
      final file = File('${dir.path}/furniture-inventory.$format');
      await file.writeAsBytes(bytes);
      Get.snackbar('Report exported', 'Saved to ${file.path}');
    } catch (_) {
      Get.snackbar(
        'Report ready',
        'furniture-inventory.$format (${bytes.length} bytes)',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Furniture Inventory'),
        actions: [
          IconButton(
            tooltip: 'Excel report',
            onPressed: () => _export('xlsx'),
            icon: const Icon(Icons.table_view),
          ),
          IconButton(
            tooltip: 'CSV report',
            onPressed: () => _export('csv'),
            icon: const Icon(Icons.description_outlined),
          ),
          IconButton(
            tooltip: 'PDF report',
            onPressed: () => _export('pdf'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadAssets(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Register asset',
            onPressed: () => _openCreate(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          Obx(() {
            final stats = c.assetStats.value;
            if (stats == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: AccStatCard(
                      label: 'Assets',
                      value: '${stats['totalAssets'] ?? 0}',
                      icon: Icons.chair_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AccStatCard(
                      label: 'Quantity',
                      value: '${stats['totalQuantity'] ?? 0}',
                      icon: Icons.inventory_2_outlined,
                      color: Colors.teal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AccStatCard(
                      label: 'Value',
                      value: '${(stats['totalPurchaseValue'] ?? 0)}',
                      icon: Icons.payments_outlined,
                      color: Colors.indigo.shade600,
                    ),
                  ),
                ],
              ),
            );
          }),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search asset name, code or supplier',
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (v) {
                c.assetSearch.value = v;
                c.loadAssets();
              },
            ),
          ),
          const SizedBox(height: 6),
          Obx(
            () => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final cat in const [
                    ('BEDROOM_FURNITURE', 'Furniture'),
                    ('ELECTRICAL_EQUIPMENT', 'Electrical'),
                    ('OTHER_FACILITIES', 'Facilities'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(cat.$2),
                        selected: c.assetCategoryFilter.value == cat.$1,
                        onSelected: (_) {
                          c.assetCategoryFilter.value =
                              c.assetCategoryFilter.value == cat.$1
                                  ? ''
                                  : cat.$1;
                          c.loadAssets();
                        },
                      ),
                    ),
                  for (final cond in const [
                    'NEW',
                    'GOOD',
                    'FAIR',
                    'DAMAGED',
                    'UNDER_MAINTENANCE',
                    'UNUSABLE',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(cond.replaceAll('_', ' ')),
                        selected: c.assetConditionFilter.value == cond,
                        onSelected: (_) {
                          c.assetConditionFilter.value =
                              c.assetConditionFilter.value == cond ? '' : cond;
                          c.loadAssets();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (c.isLoadingAssets.value && c.assets.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (c.assetsError.value != null && c.assets.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: AccErrorBanner(
                    message: c.assetsError.value!,
                    onRetry: () => c.loadAssets(),
                  ),
                );
              }
              if (c.assets.isEmpty) {
                return AccEmptyState(
                  icon: Icons.chair_outlined,
                  title: 'No assets registered',
                  message:
                      'Register furniture, electrical equipment and other facilities to track the inventory.',
                  action: FilledButton.icon(
                    onPressed: () => _openCreate(),
                    icon: const Icon(Icons.add),
                    label: const Text('Register asset'),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () => c.loadAssets(),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: c.assets.length,
                  itemBuilder: (context, index) {
                    final a = c.assets[index];
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: theme.colorScheme.outlineVariant),
                      ),
                      child: ListTile(
                        onTap: () => Get.to(
                          () => AssetDetailsView(
                            controller: c,
                            assetId: a.id,
                          ),
                        ),
                        leading: Icon(
                          a.category == 'ELECTRICAL_EQUIPMENT'
                              ? Icons.electrical_services
                              : a.category == 'OTHER_FACILITIES'
                                  ? Icons.cleaning_services
                                  : Icons.chair_outlined,
                        ),
                        title: Text('${a.assetName} (${a.assetCode})'),
                        subtitle: Text(
                          '${a.categoryName ?? a.category} • ${a.location} • Qty ${a.quantity}',
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AccStatusChip(status: a.condition),
                            const SizedBox(height: 4),
                            if (a.status != 'ACTIVE')
                              AccStatusChip(status: a.status),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}