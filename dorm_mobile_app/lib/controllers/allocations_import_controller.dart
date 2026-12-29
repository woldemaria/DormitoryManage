import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../config/api_endpoints.dart';
import '../services/api_error_handler.dart';
import '../services/auth_session_service.dart';

class AllocationsImportController extends GetxController {
  final isPicking = false.obs;
  final isUploading = false.obs;
  final selectedFile = Rxn<PlatformFile>();
  final preview = Rxn<Map<String, dynamic>>();
  final lastError = ''.obs;

  String get _token => Get.isRegistered<AuthSessionService>()
      ? Get.find<AuthSessionService>().token.value.trim()
      : '';

  Future<void> pickFile() async {
    isPicking.value = true;
    lastError.value = '';
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx', 'xls'],
      );
      if (file == null) return;
      selectedFile.value = file;
    } catch (e) {
      lastError.value = e.toString();
      Get.snackbar('File picker error', lastError.value);
    } finally {
      isPicking.value = false;
    }
  }

  Future<Map<String, dynamic>?> uploadImport({required bool dryRun}) async {
    final file = selectedFile.value;
    if (file == null) {
      Get.snackbar('No file selected', 'Pick a CSV or XLSX file first.');
      return null;
    }
    if (_token.isEmpty) {
      Get.snackbar('Auth required', 'Missing bearer token.');
      return null;
    }

    isUploading.value = true;
    lastError.value = '';
    try {
      final uri = ApiEndpoints.allocationsImport(dryRun: dryRun);
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = 'Bearer $_token';

      final bytes = await file.readAsBytes();
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: file.name),
      );

      final streamed = await request.send();
      final res = await http.Response.fromStream(streamed);
      ApiErrorHandler.ensureSuccess(
        res,
        fallbackMessage: dryRun
            ? 'Dry-run import failed'
            : 'Allocations import failed',
      );

      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        if (dryRun) {
          preview.value = decoded;
        }
        return decoded;
      }
      final wrapped = <String, dynamic>{'data': decoded};
      if (dryRun) {
        preview.value = wrapped;
      }
      return wrapped;
    } catch (e) {
      lastError.value = e.toString();
      Get.snackbar('Import failed', lastError.value);
      return null;
    } finally {
      isUploading.value = false;
    }
  }
}
