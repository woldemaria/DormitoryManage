import 'package:flutter/material.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Room and Bed Availability — live occupancy from the accommodations tables.
class RoomBedAvailabilityView extends StatefulWidget {
  final AllocationManagementController controller;

  const RoomBedAvailabilityView({super.key, required this.controller});

  @override
  State<RoomBedAvailabilityView> createState() =>
      _RoomBedAvailabilityViewState();
}

class _RoomBedAvailabilityViewState extends State<RoomBedAvailabilityView> {
  List<Map<String, dynamic>> _buildings = [];
  List<Map<String, dynamic>> _rooms = [];
  String? _buildingId;
  bool _loading = false;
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
    try {
      final buildings = await widget.controller.availableBuildings();
      final rooms = await widget.controller.availableRooms(
        buildingId: _buildingId,
      );
      if (!mounted) return;
      setState(() {
        _buildings = buildings;
        _rooms = rooms;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _filterBuilding(String? id) async {
    setState(() => _buildingId = id);
    await _load();
  }

  Future<void> _showBeds(Map<String, dynamic> room) async {
    final beds = await widget.controller.availableBeds(
      room['id'] as String,
      includeUnavailable: true,
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.3,
          maxChildSize: 0.9,
          builder: (context, controller) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Room ${room['room_number']} — beds',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: controller,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: beds.length,
                    itemBuilder: (context, index) {
                      final bed = beds[index];
                      final status = (bed['status'] ?? '').toString();
                      final occupant = bed['occupant_name']?.toString();
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            status == 'AVAILABLE'
                                ? Icons.bed
                                : status == 'MAINTENANCE'
                                ? Icons.build
                                : Icons.person,
                          ),
                          title: Text(
                            'Bed ${bed['bed_number']}${bed['is_accessible'] == true ? ' (accessible)' : ''}',
                          ),
                          subtitle: occupant != null
                              ? Text(
                                  '$occupant (${bed['occupant_student_code'] ?? ''})',
                                )
                              : null,
                          trailing: AllocationStatusChip(status: status),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Room & Bed Availability'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: DropdownButtonFormField<String?>(
              initialValue: _buildingId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Filter by building',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.apartment_outlined),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All buildings'),
                ),
                ..._buildings.map(
                  (b) => DropdownMenuItem<String?>(
                    value: b['id'] as String,
                    child: Text(
                      '${b['name']} (${b['code']}) — ${b['available_beds']} free',
                    ),
                  ),
                ),
              ],
              onChanged: _filterBuilding,
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: AllocationErrorBanner(
                      message: _error!,
                      onRetry: _load,
                    ),
                  )
                : _rooms.isEmpty
                ? const AllocationEmptyState(
                    icon: Icons.bed_outlined,
                    title: 'No rooms found',
                    message: 'Rooms and beds will appear here once buildings are configured.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _rooms.length,
                      itemBuilder: (context, index) {
                        final room = _rooms[index];
                        final capacity = room['capacity'] as num? ?? 0;
                        final available = room['available_beds'] as num? ?? 0;
                        final occupied = room['occupied_beds'] as num? ?? 0;
                        final reserved = room['reserved_beds'] as num? ?? 0;
                        final maintenance =
                            room['maintenance_beds'] as num? ?? 0;
                        final ratio = capacity == 0 ? 0.0 : occupied / capacity;
                        return Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _showBeds(room),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${room['building_code']} • Floor ${room['floor_number']} • Room ${room['room_number']}',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      if (room['is_accessible'] == true)
                                        const Tooltip(
                                          message: 'Accessible',
                                          child: Icon(
                                            Icons.accessible,
                                            size: 18,
                                          ),
                                        ),
                                      const Icon(Icons.chevron_right, size: 18),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${room['room_type']} • capacity $capacity • ${room['available_beds']} free',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  AllocationProgressBar(
                                    value: ratio * 100,
                                    label: 'Occupied $occupied/$capacity',
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 10,
                                    children: [
                                      Text('Available: $available'),
                                      Text('Reserved: $reserved'),
                                      Text('Maintenance: $maintenance'),
                                      if (room['gender_restriction'] != null)
                                        Text(
                                          'Gender: ${room['gender_restriction']}',
                                        ),
                                      if (room['special_needs'] != null)
                                        Text('Needs: ${room['special_needs']}'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
