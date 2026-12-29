import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class ReportsController extends GetxController {
  final ApiClient api;

  ReportsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final selectedType = 'OCCUPANCY'.obs;
  final rows = RxList<Map<String, dynamic>>();
  final lastExportCsv = ''.obs;

  @override
  void onInit() {
    super.onInit();
    loadReport();
  }

  Future<void> loadReport([String? type]) async {
    if (type != null) {
      selectedType.value = type;
    }

    isLoading.value = true;
    error.value = null;

    final reportType = selectedType.value.toLowerCase();

    try {
      final response = await api.dio.get(
        '/reports/export',
        queryParameters: {'type': reportType, 'format': 'xlsx'},
      );

      final data = response.data;
      final normalized = <Map<String, dynamic>>[];

      if (data is Map && data['rows'] is List) {
        for (final item in data['rows'] as List) {
          if (item is Map) {
            normalized.add(Map<String, dynamic>.from(item));
          }
        }
      }

      rows.assignAll(normalized);
      lastExportCsv.value = _buildCsv(normalized);
    } on DioException catch (e) {
      final body = e.response?.data;

      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.response?.statusCode != null
                ? 'Request failed (${e.response?.statusCode}): ${e.message}'
                : (e.message ?? 'Failed to load report'));
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  String _buildCsv(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return '';

    final headers = <String>{};
    for (final row in items) {
      headers.addAll(row.keys.map((key) => key.toString()));
    }

    final headerList = headers.toList();
    final buffer = StringBuffer()
      ..writeln(headerList.map(_escapeCsv).join(','));

    for (final row in items) {
      final cells = headerList.map((header) {
        return _escapeCsv(row[header]?.toString() ?? '');
      });
      buffer.writeln(cells.join(','));
    }

    return buffer.toString();
  }

  String _escapeCsv(String value) {
    return '"${value.replaceAll('"', '""')}"';
  }
}
