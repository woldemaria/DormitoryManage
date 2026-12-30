import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'bed_details_view.dart';

/// Bed Management — all beds with status filters and quick actions.
class BedManagementView extends StatefulWidget {
  final AccommodationsController controller;
  final String? buildingId;
  final String? roomId;

  const BedManagementView({
    super.key,
    required this.controller,
    this.buildingId,
    this.roomId,
  });

  @override
  State<BedManagementView> createState() => _BedManagementViewState();
}

class _BedManagementViewState extends State<BedManagementView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadBeds(
      buildingId: widget.buildingId,
      roomId: widget.roomId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bed Management'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadBeds(
              buildingId: widget.buildingId,
              roomId: widget.roomId,
            ),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Obx(
              () => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in const [
                      'AVAILABLE',
                      'OCCUPIED',
                      'RESERVED',
                      'MAINTENANCE',
                      'INACTIVE',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(s),
                          selected: c.bedStatusFilter.value == s,
                          onSelected: (_) {
                            c.bedStatusFilter.value =
                                c.bedStatusFilter.value == s ? '' : s;
                            c.loadBeds(
                              buildingId: widget.buildingId,
                              roomId: widget.roomId,
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (c.isLoadingBeds.value && c.beds.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (c.bedsError.value != null && c.beds.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: AccErrorBanner(
                    message: c.bedsError.value!,
                    onRetry: () => c.loadBeds(
                      buildingId: widget.buildingId,
                      roomId: widget.roomId,
                    ),
                  ),
                );
              }
              if (c.beds.isEmpty) {
                return const AccEmptyState(
                  icon: Icons.bed_outlined,
                  title: 'No beds',
                  message: 'Beds are created inside rooms. Open a room and generate beds up to its capacity.',
                );
              }
              return RefreshIndicator(
                onRefresh: () => c.loadBeds(
                  buildingId: widget.buildingId,
                  roomId: widget.roomId,
                ),
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: c.beds.length,
                  itemBuilder: (context, index) {
                    final b = c.beds[index];
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: ListTile(
                        onTap: () => Get.to(
                          () => BedDetailsView(
                            controller: c,
                            bedId: b.id,
                            roomId: b.roomId,
                          ),
                        ),
                        leading: Icon(
                          b.status == 'OCCUPIED'
                              ? Icons.person
                              : b.status == 'MAINTENANCE'
                              ? Icons.build
                              : Icons.bed,
                        ),
                        title: Text(
                          '${b.buildingCode} / ${b.roomNumber} / Bed ${b.bedNumber}',
                        ),
                        subtitle: Text(
                          b.studentName != null
                              ? 'Occupant: ${b.studentName} (${b.studentCode})'
                              : 'Floor ${b.floorNumber} • ${b.bedType}',
                        ),
                        trailing: AccStatusChip(status: b.status),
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
