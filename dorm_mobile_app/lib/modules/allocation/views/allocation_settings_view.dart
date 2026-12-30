import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Allocation Settings — configure the allocation policy rules and priorities.
class AllocationSettingsView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationSettingsView({super.key, required this.controller});

  @override
  State<AllocationSettingsView> createState() => _AllocationSettingsViewState();
}

class _AllocationSettingsViewState extends State<AllocationSettingsView> {
  Map<String, dynamic>? _policy;
  bool _loading = true;
  bool _dirty = false;
  String? _error;

  static const _booleanRules = <String, String>{
    'requireEligibility': 'Only eligible students may be allocated',
    'enforceGenderRestrictions': 'Respect building/room gender restrictions',
    'enforceAcademicYearRestrictions': 'Respect academic year restrictions',
    'enforceDepartmentRestrictions': 'Respect department restrictions',
    'enforceAccessibility': 'Respect accessibility requirements',
    'enforceSpecialAccommodation': 'Respect special accommodation needs',
    'enforceRoomCapacity': 'Never exceed room capacity',
    'requireActiveAccommodation': 'Never use inactive buildings or rooms',
    'availableBedsOnly': 'Only allocate available beds',
    'packRooms': 'Fill rooms before opening new ones',
  };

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
    final policy = await widget.controller.loadPolicy();
    if (!mounted) return;
    setState(() {
      _policy = policy;
      _loading = false;
      _dirty = false;
      if (policy == null) {
        _error = 'Failed to load allocation policy';
      }
    });
  }

  void _toggleBool(String key, bool value) {
    final policy = _policy;
    if (policy == null) return;
    setState(() {
      policy[key] = value;
      _dirty = true;
    });
  }

  void _updatePriority(int index, String field, dynamic value) {
    final policy = _policy;
    if (policy == null) return;
    final priorities = (policy['priorities'] as List?) ?? const [];
    if (index < 0 || index >= priorities.length) return;
    final entry = Map<String, dynamic>.from(priorities[index] as Map);
    entry[field] = value;
    priorities[index] = entry;
    setState(() {
      policy['priorities'] = priorities;
      _dirty = true;
    });
  }

  Future<void> _save() async {
    final policy = _policy;
    if (policy == null) return;
    final payload = <String, dynamic>{
      ...policy,
      'priorities': (policy['priorities'] as List? ?? const [])
          .whereType<Map>()
          .map((p) => Map<String, dynamic>.from(p))
          .toList(),
    };
    final result = await widget.controller.updatePolicy(payload);
    if (!mounted) return;
    if (result != null) {
      setState(() {
        _policy = result;
        _dirty = false;
      });
      Get.snackbar('Policy saved', 'Allocation rules updated');
    } else {
      setState(() => _error = widget.controller.allocationError.value);
      Get.snackbar(
        'Save failed',
        widget.controller.allocationError.value ?? 'Unknown error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Allocation Settings'),
        actions: [
          IconButton(
            tooltip: 'Reload policy',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _policy == null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: AllocationErrorBanner(
                message: _error ?? 'Policy unavailable',
                onRetry: _load,
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          'These rules drive the deterministic allocation engine and are stored in the database (system_settings).',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        AllocationSectionHeader(title: 'Allocation rules'),
                        ..._booleanRules.entries.map((entry) {
                          return SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(entry.value),
                            value: _policy![entry.key] == true,
                            onChanged: (v) => _toggleBool(entry.key, v),
                          );
                        }),
                        const SizedBox(height: 8),
                        AllocationSectionHeader(
                          title: 'Bed ordering',
                          subtitle: 'Tie-break order for candidate beds',
                        ),
                        DropdownButtonFormField<String>(
                          initialValue:
                              (_policy!['ordering'] ?? 'BUILDING_CODE_ASC')
                                  .toString(),
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'BUILDING_CODE_ASC',
                              child: Text('Building code ascending'),
                            ),
                            DropdownMenuItem(
                              value: 'PRIORITY_DESC',
                              child: Text('Room priority descending'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _policy!['ordering'] = v;
                              _dirty = true;
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        AllocationSectionHeader(
                          title: 'Priority categories',
                          subtitle: 'Higher weights are allocated first',
                        ),
                        ..._priorityTiles(context),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Obx(
                      () => SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: widget.controller.isSaving.value || !_dirty
                              ? null
                              : _save,
                          icon: widget.controller.isSaving.value
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save),
                          label: Text(_dirty ? 'Save policy' : 'Policy saved'),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  List<Widget> _priorityTiles(BuildContext context) {
    final priorities = (_policy!['priorities'] as List?) ?? const <dynamic>[];
    final tiles = <Widget>[];
    for (var i = 0; i < priorities.length; i++) {
      final p = Map<String, dynamic>.from(priorities[i] as Map);
      final weight = (p['weight'] as num? ?? 0).toDouble();
      tiles.add(
        Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (p['label'] ?? p['key'] ?? 'Priority').toString(),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Switch(
                      value: p['enabled'] != false,
                      onChanged: (v) => _updatePriority(i, 'enabled', v),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: weight.clamp(0, 200).toDouble(),
                        max: 200,
                        divisions: 40,
                        label: weight.round().toString(),
                        onChanged: (v) =>
                            _updatePriority(i, 'weight', v.round()),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        weight.round().toString(),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    return tiles;
  }
}
