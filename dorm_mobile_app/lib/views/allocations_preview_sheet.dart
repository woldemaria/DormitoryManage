import 'package:flutter/material.dart';

class AllocationsPreviewSheet extends StatelessWidget {
  const AllocationsPreviewSheet({
    super.key,
    required this.preview,
    required this.onConfirmCommit,
    this.isCommitting = false,
  });

  final Map<String, dynamic> preview;
  final Future<void> Function() onConfirmCommit;
  final bool isCommitting;

  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> preview,
    required Future<void> Function() onConfirmCommit,
    bool isCommitting = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AllocationsPreviewSheet(
        preview: preview,
        onConfirmCommit: onConfirmCommit,
        isCommitting: isCommitting,
      ),
    );
  }

  List<Map<String, dynamic>> _extractRows(String key) {
    final raw = preview[key];
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  int _readCount(String key, int fallback) {
    final value = preview[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _extractRows('rows').isNotEmpty
        ? _extractRows('rows')
        : _extractRows('items');
    final errors = _extractRows('errors');
    final warnings = _extractRows('warnings');

    final totalCount = _readCount('totalRows', rows.length);
    final validCount = _readCount(
      'validRows',
      (totalCount - errors.length).clamp(0, totalCount),
    );
    final warningCount = _readCount('warningCount', warnings.length);
    final hasBlockingErrors = errors.isNotEmpty || validCount == 0;

    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Dry-Run Import Preview',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _SummaryChip(label: 'Total: $totalCount'),
                  _SummaryChip(
                    label: 'Ready: $validCount',
                    color: Colors.green.shade700,
                  ),
                  _SummaryChip(
                    label: 'Warnings: $warningCount',
                    color: Colors.amber.shade800,
                  ),
                  _SummaryChip(
                    label: 'Errors: ${errors.length}',
                    color: theme.colorScheme.error,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: rows.isEmpty && errors.isEmpty
                    ? const Center(child: Text('No rows in dry-run preview.'))
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: rows.isNotEmpty
                            ? rows.length
                            : errors.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final row = rows.isNotEmpty
                              ? rows[index]
                              : errors[index];
                          return _PreviewRowCard(row: row);
                        },
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isCommitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: (isCommitting || hasBlockingErrors)
                          ? null
                          : () async {
                              await onConfirmCommit();
                              if (context.mounted) {
                                Navigator.of(context).pop();
                              }
                            },
                      child: isCommitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Commit Import'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final baseColor = color ?? Theme.of(context).colorScheme.primary;
    return Chip(
      label: Text(label),
      labelStyle: TextStyle(color: baseColor, fontWeight: FontWeight.w600),
      side: BorderSide(color: baseColor.withValues(alpha: 0.4)),
      backgroundColor: baseColor.withValues(alpha: 0.08),
    );
  }
}

class _PreviewRowCard extends StatelessWidget {
  const _PreviewRowCard({required this.row});

  final Map<String, dynamic> row;

  List<String> _stringList(String key) {
    final raw = row[key];
    if (raw is! List) return const <String>[];
    return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final studentId =
        (row['studentId'] ?? row['student_id'] ?? 'Unknown Student').toString();
    final block = (row['blockCode'] ?? row['block_code'] ?? '-').toString();
    final room = (row['roomCode'] ?? row['room_code'] ?? '-').toString();
    final gender = (row['gender'] ?? '').toString();
    final specialNeeds =
        row['specialNeeds'] == true || row['special_needs'] == true;
    final errors = _stringList('errors');
    final warnings = _stringList('warnings');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    studentId,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text('$block / $room'),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (gender.isNotEmpty)
                  _Badge(text: gender, tone: Colors.blueGrey),
                if (specialNeeds)
                  _Badge(text: 'Special Needs', tone: Colors.indigo),
                for (final err in errors)
                  _Badge(text: err, tone: Theme.of(context).colorScheme.error),
                for (final warn in warnings)
                  _Badge(text: warn, tone: Colors.amber.shade800),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.tone});

  final String text;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: tone,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
