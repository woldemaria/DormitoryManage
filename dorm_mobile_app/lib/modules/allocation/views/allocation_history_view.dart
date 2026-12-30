import 'package:flutter/material.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Allocation History — allocation and transfer history from the reports API.
class AllocationHistoryView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationHistoryView({super.key, required this.controller});

  @override
  State<AllocationHistoryView> createState() => _AllocationHistoryViewState();
}

class _AllocationHistoryViewState extends State<AllocationHistoryView> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  String _type = 'allocation-history';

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
      final rows = await widget.controller.reportRows(_type);
      if (!mounted) return;
      setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _switchType(String type) async {
    setState(() => _type = type);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Allocation History'),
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
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Allocations'),
                  selected: _type == 'allocation-history',
                  onSelected: (_) => _switchType('allocation-history'),
                ),
                ChoiceChip(
                  label: const Text('Transfers'),
                  selected: _type == 'transfer-history',
                  onSelected: (_) => _switchType('transfer-history'),
                ),
              ],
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
                : _rows.isEmpty
                ? const AllocationEmptyState(
                    icon: Icons.history,
                    title: 'No history yet',
                    message: 'Allocation and transfer records will appear here once students are allocated.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _rows.length,
                      itemBuilder: (context, index) {
                        final row = _rows[index];
                        final status = (row['status'] ?? '').toString();
                        final isTransfer = _type == 'transfer-history';
                        final title = isTransfer
                            ? '${row['full_name'] ?? ''} (${row['student_id'] ?? ''})'
                            : '${row['full_name'] ?? ''} (${row['student_id'] ?? ''})';
                        final location = isTransfer
                            ? '${row['previous_building'] ?? '—'} / ${row['previous_room'] ?? '—'} / ${row['previous_bed'] ?? '—'} → ${row['new_building'] ?? '—'} / ${row['new_room'] ?? '—'} / ${row['new_bed'] ?? '—'}'
                            : '${row['building_code'] ?? '—'} / ${row['room_number'] ?? '—'} / ${row['bed_number'] ?? '—'}';
                        return Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: ListTile(
                            title: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  location,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Allocated: ${row['allocated_at'] ?? '—'}',
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (row['released_at'] != null)
                                  Text(
                                    'Released: ${row['released_at']}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                if (row['notes'] != null &&
                                    row['notes'].toString().isNotEmpty)
                                  Text(
                                    'Notes: ${row['notes']}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                              ],
                            ),
                            trailing: AllocationStatusChip(status: status),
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
