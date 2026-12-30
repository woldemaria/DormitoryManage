import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';

/// Occupancy Reports — real occupancy figures plus XLSX/CSV exports.
class OccupancyReportView extends StatefulWidget {
  final AccommodationsController controller;

  const OccupancyReportView({super.key, required this.controller});

  @override
  State<OccupancyReportView> createState() => _OccupancyReportViewState();
}

class _OccupancyReportViewState extends State<OccupancyReportView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadOccupancyReport();
  }

  Future<void> _export(String format) async {
    final bytes = await widget.controller.downloadReport(
      '/accommodations/occupancy-report/$format',
    );
    if (!mounted) return;
    if (bytes == null) {
      Get.snackbar('Export failed', 'Could not generate the $format report');
      return;
    }
    await _save(bytes, 'occupancy-report.$format');
  }

  Future<void> _save(Uint8List bytes, String fileName) async {
    try {
      final dir = Directory.systemTemp.createTempSync('dorm_occ_');
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      if (!mounted) return;
      Get.snackbar('Report exported', 'Saved to ${file.path}');
    } catch (_) {
      if (!mounted) return;
      Get.snackbar('Report ready', '$fileName (${bytes.length} bytes)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Occupancy Reports'),
        actions: [
          IconButton(
            tooltip: 'Excel export',
            onPressed: () => _export('xlsx'),
            icon: const Icon(Icons.table_view),
          ),
          IconButton(
            tooltip: 'CSV export',
            onPressed: () => _export('csv'),
            icon: const Icon(Icons.description_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadOccupancyReport(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Obx(() {
        if (c.isLoadingOccupancy.value && c.occupancySummary.value == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.occupancyError.value != null &&
            c.occupancySummary.value == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: AccErrorBanner(
              message: c.occupancyError.value!,
              onRetry: () => c.loadOccupancyReport(),
            ),
          );
        }
        final s = c.occupancySummary.value;
        if (s == null) {
          return const AccEmptyState(
            icon: Icons.summarize_outlined,
            title: 'No occupancy data',
            message: 'Occupancy figures appear once buildings are configured.',
          );
        }
        return RefreshIndicator(
          onRefresh: () => c.loadOccupancyReport(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                color: theme.colorScheme.primaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.insights, size: 22),
                          const SizedBox(width: 8),
                          Text(
                            'Overall occupancy',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AccProgressBar(
                        value: s.occupancyPercentage,
                        label:
                            '${s.occupiedBeds}/${s.totalBeds} beds occupied across ${s.totalBuildings} buildings',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width >= 900
                    ? 4
                    : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.25,
                children: [
                  AccStatCard(
                    label: 'Buildings',
                    value: '${s.totalBuildings}',
                    icon: Icons.apartment_outlined,
                  ),
                  AccStatCard(
                    label: 'Rooms',
                    value: '${s.totalRooms}',
                    icon: Icons.meeting_room_outlined,
                    color: Colors.blue.shade700,
                  ),
                  AccStatCard(
                    label: 'Total Beds',
                    value: '${s.totalBeds}',
                    icon: Icons.bed_outlined,
                    color: Colors.indigo.shade600,
                  ),
                  AccStatCard(
                    label: 'Occupied',
                    value: '${s.occupiedBeds}',
                    icon: Icons.person_outline,
                    color: Colors.green.shade700,
                  ),
                  AccStatCard(
                    label: 'Available',
                    value: '${s.availableBeds}',
                    icon: Icons.check_circle_outline,
                    color: Colors.cyan.shade700,
                  ),
                  AccStatCard(
                    label: 'Reserved',
                    value: '${s.reservedBeds}',
                    icon: Icons.bookmark_outline,
                    color: Colors.purple.shade600,
                  ),
                  AccStatCard(
                    label: 'Maintenance',
                    value: '${s.maintenanceBeds}',
                    icon: Icons.build_outlined,
                    color: Colors.orange.shade700,
                  ),
                  AccStatCard(
                    label: 'Occupancy',
                    value: '${s.occupancyPercentage.toStringAsFixed(1)}%',
                    icon: Icons.pie_chart_outline,
                    color: Colors.deepOrange.shade600,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              AccSectionHeader(
                title: 'Building breakdown',
                subtitle: 'Occupancy per building',
              ),
              if (c.occupancyBuildings.isEmpty)
                const Text('No buildings in the report.')
              else
                ...c.occupancyBuildings.map((b) {
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${b.name} (${b.code})',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              AccStatusChip(status: b.status),
                            ],
                          ),
                          const SizedBox(height: 8),
                          AccProgressBar(
                            value: b.occupancyPercentage,
                            label:
                                '${b.occupiedBeds}/${b.totalBeds} occupied • ${b.availableBeds} available',
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 12,
                            children: [
                              Text('${b.floorCount} floors'),
                              Text('${b.roomCount} rooms'),
                              Text('${b.reservedBeds} reserved'),
                              Text('${b.maintenanceBeds} maintenance'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 24),
            ],
          ),
        );
      }),
    );
  }
}
