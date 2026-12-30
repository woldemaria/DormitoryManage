import 'api_config.dart';

class ApiEndpoints {
  ApiEndpoints._();

  static Uri authMe() => ApiConfig.uri('/auth/me');

  static Uri allocationsAutoAssign() =>
      ApiConfig.uri('/allocations/auto-assign');

  static Uri allocationsImport({bool dryRun = true}) => ApiConfig.uri(
    '/allocations/import',
    {'dryRun': dryRun ? 'true' : 'false'},
  );

  static Uri allocationsExport({String format = 'csv'}) =>
      ApiConfig.uri('/allocations/export', {'format': format});

  static Uri swapRequests({String? status}) => ApiConfig.uri(
    '/allocations/swap-requests',
    status == null ? null : {'status': status},
  );

  static Uri swapRequestDecision(String id) =>
      ApiConfig.uri('/allocations/swap-requests/$id/decision');

  static Uri attendanceSessions() => ApiConfig.uri('/attendance/sessions');

  static Uri attendanceSessionRecords(String sessionId) =>
      ApiConfig.uri('/attendance/sessions/$sessionId/records');

  // Student import/export
  static Uri studentsImportXlsx() => ApiConfig.uri('/students/import/xlsx');
  static Uri studentsImportCsv() => ApiConfig.uri('/students/import/csv');
  static Uri studentsExportXlsx() => ApiConfig.uri('/students/export/xlsx');
  static Uri studentsExportCsv() => ApiConfig.uri('/students/export/csv');

  // Building import/export
  static Uri buildingsImportXlsx() =>
      ApiConfig.uri('/dormitory/buildings/import/xlsx');
  static Uri buildingsImportCsv() =>
      ApiConfig.uri('/dormitory/buildings/import/csv');
  static Uri buildingsExportXlsx() =>
      ApiConfig.uri('/dormitory/buildings/export/xlsx');
  static Uri buildingsExportCsv() =>
      ApiConfig.uri('/dormitory/buildings/export/csv');

  // Allocation import/export
  static Uri allocationsImportXlsx() =>
      ApiConfig.uri('/allocations/import/xlsx');
  static Uri allocationsImportCsv() => ApiConfig.uri('/allocations/import/csv');
  static Uri allocationsExportXlsx() =>
      ApiConfig.uri('/allocations/export/xlsx');
  static Uri allocationsExportCsv() => ApiConfig.uri('/allocations/export/csv');
}
