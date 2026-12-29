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
}
