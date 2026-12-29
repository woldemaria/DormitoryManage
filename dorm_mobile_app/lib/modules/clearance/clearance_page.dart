import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/network/api_client.dart';

class ClearancePage extends StatefulWidget {
  final ApiClient apiClient;

  const ClearancePage({
    super.key,
    required this.apiClient,
  });

  @override
  State<ClearancePage> createState() => _ClearancePageState();
}

class _ClearancePageState extends State<ClearancePage> {
  bool _loading = true;
  String? _error;
  List<dynamic> _items = [];

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient.dio.get('/clearance/pending');
      final data = res.data;
      if (data is List) {
        setState(() {
          _items = data
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      } else {
        setState(() => _items = []);
      }
    } on DioException catch (e) {
      final body = e.response?.data;
      setState(() {
        _error = body is Map && body['message'] != null
            ? body['message'].toString()
            : (e.message ?? 'Failed to load pending clearances');
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve(String id, bool passed) async {
    try {
      await widget.apiClient.dio.patch(
        '/clearance/$id/approve',
        data: {'inspectionPassed': passed},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            passed ? 'Clearance approved & bed released' : 'Clearance rejected',
          ),
        ),
      );
      await _loadPending();
    } on DioException catch (e) {
      if (!mounted) return;
      final status = e.response?.statusCode;
      final body = e.response?.data;
      final msg = body is Map && body['message'] != null
          ? body['message'].toString()
          : 'Action failed (${status ?? 'network'})';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor:
              status == 409 ? Colors.orange.shade800 : Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _openApplyDialog() async {
    final studentCtrl = TextEditingController();
    final reasonCtrl = TextEditingController(text: 'End of semester checkout');

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apply for Clearance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: studentCtrl,
              decoration: const InputDecoration(labelText: 'Student ID'),
            ),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason'),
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
    );

    if (submitted != true || studentCtrl.text.trim().isEmpty) return;

    try {
      await widget.apiClient.dio.post(
        '/clearance',
        data: {
          'studentId': studentCtrl.text.trim(),
          'reason': reasonCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clearance request submitted')),
      );
      await _loadPending();
    } on DioException catch (e) {
      if (!mounted) return;
      final body = e.response?.data;
      final msg = body is Map && body['message'] != null
          ? body['message'].toString()
          : 'Failed to submit clearance';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clearance & Checkout'),
        actions: [
          IconButton(onPressed: _loadPending, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openApplyDialog,
        icon: const Icon(Icons.add),
        label: const Text('Apply'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _loadPending,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final row = _items[i];
                      final id = row['id'].toString();
                      final studentId = row['student_id'].toString();
                      final status = row['status'].toString();
                      final reason = (row['reason'] ?? '').toString();

                      return Card(
                        child: ListTile(
                          title: Text('Student: $studentId'),
                          subtitle: Text(
                            'Status: $status${reason.isEmpty ? '' : ' • $reason'}',
                          ),
                          trailing: Wrap(
                            spacing: 6,
                            children: [
                              FilledButton(
                                onPressed: () => _approve(id, true),
                                child: const Text('Approve'),
                              ),
                              OutlinedButton(
                                onPressed: () => _approve(id, false),
                                child: const Text('Reject'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
