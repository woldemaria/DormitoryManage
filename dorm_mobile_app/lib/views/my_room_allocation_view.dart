import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../core/network/api_client.dart';

class MyRoomAllocationView extends StatefulWidget {
  final ApiClient apiClient;

  const MyRoomAllocationView({super.key, required this.apiClient});

  @override
  State<MyRoomAllocationView> createState() => _MyRoomAllocationViewState();
}

class _MyRoomAllocationViewState extends State<MyRoomAllocationView> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _allocation;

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

    const paths = ['/allocations/me', '/allocations'];
    DioException? lastDioErr;

    for (final path in paths) {
      try {
        final Response<dynamic> res = await widget.apiClient.dio.get(path);
        final raw = res.data;
        final data = raw is Map && raw.containsKey('data') ? raw['data'] : raw;

        Map<String, dynamic>? item;
        if (data is Map) {
          item = Map<String, dynamic>.from(data);
        } else if (data is List && data.isNotEmpty && data.first is Map) {
          item = Map<String, dynamic>.from(data.first as Map);
        }

        if (!mounted) return;
        setState(() {
          _allocation = item;
          _loading = false;
        });
        return;
      } on DioException catch (e) {
        lastDioErr = e;
        if (e.response?.statusCode == 404) continue;
        break;
      }
    }

    if (!mounted) return;
    final msg = lastDioErr?.response?.data is Map &&
            (lastDioErr!.response!.data as Map)['message'] != null
        ? (lastDioErr.response!.data as Map)['message'].toString()
        : (lastDioErr?.message ?? 'Could not load allocation');
    setState(() {
      _error = msg;
      _loading = false;
    });
  }

  String _pick(List<String> keys, {String fallback = '-'}) {
    final map = _allocation;
    if (map == null) return fallback;
    for (final k in keys) {
      final v = map[k];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString();
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Room & Allocation'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ),
                )
              : _allocation == null
                  ? const Center(child: Text('No room allocated yet.'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.bed),
                            title: Text(
                              'Room ${_pick(['room_number', 'roomNumber'])}'
                              ' • Bed ${_pick(['bed_number', 'bedNumber'])}',
                            ),
                            subtitle: Text(
                              'Block: ${_pick(['block_code', 'blockName', 'block_name'])}'
                              ' • Status: ${_pick(['status'], fallback: 'ACTIVE')}',
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}
