import 'dart:io';
import 'dart:typed_data';

import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../config/api_endpoints.dart';

class ImportExportController extends GetxController {
  final ApiClient api;
  ImportExportController({required this.api});

  final RxString module = ''.obs;
  final RxBool isLoading = false.obs;
  final RxBool isImporting = false.obs;
  final RxBool isExporting = false.obs;
  final RxString status = ''.obs;
  final RxList<Map<String, dynamic>> previewRows = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> errors = <Map<String, dynamic>>[].obs;
  final RxInt successCount = 0.obs;
  final RxInt failedCount = 0.obs;
  final RxInt totalRows = 0.obs;
  final RxString message = ''.obs;
  final Rx<String?> exportPath = Rx<String?>(null);

  PlatformFile? _pickedFile;
  PlatformFile? get pickedFile => _pickedFile;

  void setModule(String m) => module.value = m;

  Future<void> pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (result.isNotEmpty) {
      _pickedFile = result.first;
      status.value = 'Selected: ${_pickedFile!.name}';
      previewRows.clear();
      errors.clear();
      successCount.value = 0;
      failedCount.value = 0;
      totalRows.value = 0;
      message.value = '';
    }
  }

  Future<Uint8List?> _readFileBytes() async {
    if (_pickedFile == null) return null;
    return _pickedFile!.readAsBytes();
  }

  Future<void> importFile() async {
    if (_pickedFile == null) {
      message.value = 'Please select a file first';
      return;
    }
    final bytes = await _readFileBytes();
    if (bytes == null) {
      message.value = 'Unable to read file bytes';
      return;
    }
    final ext = p.extension(_pickedFile!.name).toLowerCase();

    isImporting.value = true;
    message.value = '';
    errors.clear();

    try {
      String endpoint;
      if (module.value == 'students') {
        endpoint = ext == '.csv'
            ? ApiEndpoints.studentsImportCsv().toString()
            : ApiEndpoints.studentsImportXlsx().toString();
      } else if (module.value == 'buildings') {
        endpoint = ext == '.csv'
            ? ApiEndpoints.buildingsImportCsv().toString()
            : ApiEndpoints.buildingsImportXlsx().toString();
      } else if (module.value == 'allocations') {
        endpoint = ext == '.csv'
            ? ApiEndpoints.allocationsImportCsv().toString()
            : ApiEndpoints.allocationsImportXlsx().toString();
      } else {
        message.value = 'Unknown module';
        return;
      }

      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: _pickedFile!.name),
      });

      final res = await api.dio.post(endpoint, data: formData);
      final data = res.data;

      totalRows.value = data['totalRows'] ?? 0;
      successCount.value = data['successCount'] ?? 0;
      failedCount.value = data['failedCount'] ?? 0;
      status.value = data['status'] ?? '';

      final rows = (data['rows'] as List? ?? [])
          .map<Map<String, dynamic>>((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      previewRows.value = rows;
      errors.value = rows
          .where((r) => r['isSuccess'] == false)
          .cast<Map<String, dynamic>>()
          .toList();
      message.value =
          'Import complete: $successCount succeeded, $failedCount failed';
    } on DioException catch (e) {
      message.value =
          e.response?.data?['message'] ?? e.message ?? 'Import failed';
    } catch (e) {
      message.value = e.toString();
    } finally {
      isImporting.value = false;
    }
  }

  Future<void> exportFile({required String format}) async {
    isExporting.value = true;
    message.value = '';
    try {
      String endpoint;
      if (module.value == 'students') {
        endpoint = format == 'csv'
            ? ApiEndpoints.studentsExportCsv().toString()
            : ApiEndpoints.studentsExportXlsx().toString();
      } else if (module.value == 'buildings') {
        endpoint = format == 'csv'
            ? ApiEndpoints.buildingsExportCsv().toString()
            : ApiEndpoints.buildingsExportXlsx().toString();
      } else if (module.value == 'allocations') {
        endpoint = format == 'csv'
            ? ApiEndpoints.allocationsExportCsv().toString()
            : ApiEndpoints.allocationsExportXlsx().toString();
      } else {
        message.value = 'Unknown module';
        return;
      }

      final res = await api.dio.get(
        endpoint,
        options: Options(responseType: ResponseType.bytes),
      );

      final dir = await getApplicationDocumentsDirectory();
      final fileName = '${module.value}_export.$format';
      final filePath = p.join(dir.path, fileName);
      final file = File(filePath);
      await file.writeAsBytes(res.data as List<int>);
      exportPath.value = filePath;
      message.value = 'Exported to $filePath';
    } on DioException catch (e) {
      message.value =
          e.response?.data?['message'] ?? e.message ?? 'Export failed';
    } catch (e) {
      message.value = e.toString();
    } finally {
      isExporting.value = false;
    }
  }

  List<String> get studentTemplateHeaders => [
    'student_id',
    'full_name',
    'phone',
    'department',
    'year_of_study',
    'gender',
    'status',
  ];

  List<String> get buildingTemplateHeaders => ['name', 'code', 'gender'];

  List<List<String>> get studentTemplateRows => [
    ['S001', 'John Doe', '555-0101', 'Computer Science', '2', 'MALE', 'ACTIVE'],
  ];

  List<List<String>> get buildingTemplateRows => [
    ['North Hall', 'NH-01', 'MALE'],
  ];

  Future<void> downloadTemplate({required String format}) async {
    isExporting.value = true;
    try {
      final excel = Excel.createExcel();
      List<String> headers;
      List<List<String>> rows;
      String sheetName;

      if (module.value == 'students') {
        headers = studentTemplateHeaders;
        rows = studentTemplateRows;
        sheetName = 'Students';
      } else if (module.value == 'buildings') {
        headers = buildingTemplateHeaders;
        rows = buildingTemplateRows;
        sheetName = 'Buildings';
      } else {
        message.value = 'Template not available for this module';
        return;
      }

      final sheet = excel[sheetName];
      sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
      for (final row in rows) {
        sheet.appendRow(row.map((c) => TextCellValue(c)).toList());
      }

      final bytes = excel.save();
      if (bytes == null) throw Exception('Failed to generate template');

      final dir = await getApplicationDocumentsDirectory();
      final ext = format == 'csv' ? 'csv' : 'xlsx';
      final fileName = '${module.value}_template.$ext';
      final filePath = p.join(dir.path, fileName);
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      exportPath.value = filePath;
      message.value = 'Template saved to $filePath';
    } catch (e) {
      message.value = e.toString();
    } finally {
      isExporting.value = false;
    }
  }
}
