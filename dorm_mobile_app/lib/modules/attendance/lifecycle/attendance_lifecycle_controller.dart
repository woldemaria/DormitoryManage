import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

int _int(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

double _double(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

String _str(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

class AttendanceSessionItem {
  final String id;
  final String title;
  final String? attendanceDate;
  final String? startTime;
  final String? scheduledCloseTime;
  final String attendanceType;
  final String? buildingId;
  final String? buildingCode;
  final String? buildingName;
  final int expectedStudents;
  final String? instructions;
  final String status;
  final String? openedBy;
  final String? openedByEmail;
  final String? openedAt;
  final String? closedBy;
  final String? closedByEmail;
  final String? closedAt;
  final String? reopenedBy;
  final String? reopenedByEmail;
  final String? reopenedAt;
  final String? reopenReason;
  final int reopenCount;
  final int recorded;
  final int present;
  final int absent;
  final int late;
  final int excused;
  final int unrecorded;
  final int unverified;
  final double completionPercentage;
  final String? createdAt;

  const AttendanceSessionItem({
    required this.id,
    required this.title,
    this.attendanceDate,
    this.startTime,
    this.scheduledCloseTime,
    required this.attendanceType,
    this.buildingId,
    this.buildingCode,
    this.buildingName,
    required this.expectedStudents,
    this.instructions,
    required this.status,
    this.openedBy,
    this.openedByEmail,
    this.openedAt,
    this.closedBy,
    this.closedByEmail,
    this.closedAt,
    this.reopenedBy,
    this.reopenedByEmail,
    this.reopenedAt,
    this.reopenReason,
    required this.reopenCount,
    required this.recorded,
    required this.present,
    required this.absent,
    required this.late,
    required this.excused,
    required this.unrecorded,
    required this.unverified,
    required this.completionPercentage,
    this.createdAt,
  });

  bool get isOpen => status == 'OPEN';
  bool get isClosed => status == 'CLOSED';
  bool get isFinalized => status == 'FINALIZED';
  bool get isScheduled => status == 'SCHEDULED';
  bool get isCancelled => status == 'CANCELLED';
  bool get canOpen => isScheduled;
  bool get canRecord => isOpen;
  bool get canClose => isOpen;
  bool get canReopen => isClosed || isFinalized;

  String get displayStatus {
    switch (status) {
      case 'SCHEDULED':
        return 'Scheduled';
      case 'OPEN':
        return 'Open';
      case 'CLOSED':
        return 'Closed';
      case 'FINALIZED':
        return 'Finalized';
      case 'CANCELLED':
        return 'Cancelled';
      default:
        return status;
    }
  }

  String get displayType {
    switch (attendanceType) {
      case 'MORNING':
        return 'Morning';
      case 'EVENING':
        return 'Evening';
      case 'NIGHT':
        return 'Night';
      default:
        return 'Custom';
    }
  }

  factory AttendanceSessionItem.fromJson(Map<String, dynamic> j) {
    return AttendanceSessionItem(
      id: _str(j['id']),
      title: _str(j['title'], 'Attendance'),
      attendanceDate: j['attendanceDate']?.toString(),
      startTime: j['startTime']?.toString(),
      scheduledCloseTime: j['scheduledCloseTime']?.toString(),
      attendanceType: _str(j['attendanceType'], 'NIGHT'),
      buildingId: j['buildingId']?.toString(),
      buildingCode: j['buildingCode']?.toString(),
      buildingName: j['buildingName']?.toString(),
      expectedStudents: _int(j['expectedStudents']),
      instructions: j['instructions']?.toString(),
      status: _str(j['status'], 'SCHEDULED'),
      openedBy: j['openedBy']?.toString(),
      openedByEmail: j['openedByEmail']?.toString(),
      openedAt: j['openedAt']?.toString(),
      closedBy: j['closedBy']?.toString(),
      closedByEmail: j['closedByEmail']?.toString(),
      closedAt: j['closedAt']?.toString(),
      reopenedBy: j['reopenedBy']?.toString(),
      reopenedByEmail: j['reopenedByEmail']?.toString(),
      reopenedAt: j['reopenedAt']?.toString(),
      reopenReason: j['reopenReason']?.toString(),
      reopenCount: _int(j['reopenCount']),
      recorded: _int(j['recorded'] ?? j['recorded']),
      present: _int(j['present']),
      absent: _int(j['absent']),
      late: _int(j['late']),
      excused: _int(j['excused']),
      unrecorded: _int(j['unrecorded']),
      unverified: _int(j['unverified']),
      completionPercentage: _double(j['completionPercentage']),
      createdAt: j['createdAt']?.toString(),
    );
  }
}

class AttendanceRecordItem {
  final String id;
  final String studentDbId;
  final String studentCode;
  final String fullName;
  final String? gender;
  final String status;
  final String? remarks;
  final String? recordedByEmail;
  final String? recordedAt;
  final bool verified;
  final String? verifiedByEmail;
  final String? verifiedAt;

  const AttendanceRecordItem({
    required this.id,
    required this.studentDbId,
    required this.studentCode,
    required this.fullName,
    this.gender,
    required this.status,
    this.remarks,
    this.recordedByEmail,
    this.recordedAt,
    required this.verified,
    this.verifiedByEmail,
    this.verifiedAt,
  });

  factory AttendanceRecordItem.fromJson(Map<String, dynamic> j) {
    return AttendanceRecordItem(
      id: _str(j['id']),
      studentDbId: _str(j['studentDbId']),
      studentCode: _str(j['studentCode']),
      fullName: _str(j['fullName']),
      gender: j['gender']?.toString(),
      status: _str(j['status'], 'PRESENT'),
      remarks: j['remarks']?.toString() ?? j['notes']?.toString(),
      recordedByEmail: j['recordedByEmail']?.toString(),
      recordedAt: j['recordedAt']?.toString(),
      verified: j['verified'] == true,
      verifiedByEmail: j['verifiedByEmail']?.toString(),
      verifiedAt: j['verifiedAt']?.toString(),
    );
  }
}

class AttendanceAuditEntry {
  final String id;
  final String action;
  final String? actorRole;
  final String? actorEmail;
  final dynamic details;
  final String? createdAt;

  const AttendanceAuditEntry({
    required this.id,
    required this.action,
    this.actorRole,
    this.actorEmail,
    this.details,
    this.createdAt,
  });

  factory AttendanceAuditEntry.fromJson(Map<String, dynamic> j) {
    return AttendanceAuditEntry(
      id: _str(j['id']),
      action: _str(j['action']),
      actorRole: j['actorRole']?.toString(),
      actorEmail: j['actorEmail']?.toString(),
      details: j['details'],
      createdAt: j['createdAt']?.toString(),
    );
  }

  String get label {
    return action
        .replaceAll('_', ' ')
        .toLowerCase()
        .replaceFirstMapped(RegExp(r'^[a-z]'), (m) => m.group(0)!.toUpperCase());
  }
}

class AttendanceSummary {
  final int expectedStudents;
  final int totalStudents;
  final int recorded;
  final int present;
  final int absent;
  final int late;
  final int excused;
  final int unrecorded;
  final int unverified;
  final double completionPercentage;
  final List<Map<String, dynamic>> unrecordedStudents;
  final List<Map<String, dynamic>> unverifiedRecords;

  const AttendanceSummary({
    required this.expectedStudents,
    required this.totalStudents,
    required this.recorded,
    required this.present,
    required this.absent,
    required this.late,
    required this.excused,
    required this.unrecorded,
    required this.unverified,
    required this.completionPercentage,
    required this.unrecordedStudents,
    required this.unverifiedRecords,
  });

  factory AttendanceSummary.fromJson(Map<String, dynamic> j) {
    return AttendanceSummary(
      expectedStudents: _int(j['expectedStudents'] ?? j['totalStudents']),
      totalStudents: _int(j['totalStudents'] ?? j['expectedStudents']),
      recorded: _int(j['recorded']),
      present: _int(j['present']),
      absent: _int(j['absent']),
      late: _int(j['late']),
      excused: _int(j['excused']),
      unrecorded: _int(j['unrecorded']),
      unverified: _int(j['unverified']),
      completionPercentage: _double(j['completionPercentage']),
      unrecordedStudents: ((j['unrecordedStudents'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      unverifiedRecords: ((j['unverifiedRecords'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
    );
  }
}

class AttendanceSessionDetails {
  final AttendanceSessionItem session;
  final List<AttendanceRecordItem> records;
  final List<AttendanceAuditEntry> auditTimeline;
  final AttendanceSummary summary;
  final List<Map<String, dynamic>> officers;

  const AttendanceSessionDetails({
    required this.session,
    required this.records,
    required this.auditTimeline,
    required this.summary,
    required this.officers,
  });
}

class AttendanceDashboardData {
  final String? today;
  final int todayScheduledCount;
  final int activeCount;
  final int closedTodayCount;
  final double completionRate;
  final List<AttendanceSessionItem> todayScheduled;
  final List<AttendanceSessionItem> activeSessions;
  final List<AttendanceSessionItem> closedToday;
  final List<Map<String, dynamic>> incompleteAttendance;
  final List<Map<String, dynamic>> repeatedAbsences;
  final List<Map<String, dynamic>> recentActivity;

  const AttendanceDashboardData({
    this.today,
    required this.todayScheduledCount,
    required this.activeCount,
    required this.closedTodayCount,
    required this.completionRate,
    required this.todayScheduled,
    required this.activeSessions,
    required this.closedToday,
    required this.incompleteAttendance,
    required this.repeatedAbsences,
    required this.recentActivity,
  });

  factory AttendanceDashboardData.fromJson(Map<String, dynamic> j) {
    return AttendanceDashboardData(
      today: j['today']?.toString(),
      todayScheduledCount: _int(j['todayScheduledCount']),
      activeCount: _int(j['activeCount']),
      closedTodayCount: _int(j['closedTodayCount']),
      completionRate: _double(j['completionRate']),
      todayScheduled: _sessions(j['todayScheduled']),
      activeSessions: _sessions(j['activeSessions']),
      closedToday: _sessions(j['closedToday']),
      incompleteAttendance: _maps(j['incompleteAttendance']),
      repeatedAbsences: _maps(j['repeatedAbsences']),
      recentActivity: _maps(j['recentActivity']),
    );
  }

  static List<AttendanceSessionItem> _sessions(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AttendanceSessionItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();

  static List<Map<String, dynamic>> _maps(dynamic raw) =>
      ((raw as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
}

/// Controller for the complete attendance session lifecycle:
/// schedule → open → record → close → reopen, plus history and dashboard.
class AttendanceLifecycleController extends GetxController {
  final ApiClient api;
  AttendanceLifecycleController({required this.api});

  // Dashboard
  final isLoadingDashboard = false.obs;
  final dashboardError = RxnString();
  final dashboard = Rxn<AttendanceDashboardData>();

  // Session list / history
  final isLoadingSessions = false.obs;
  final sessionsError = RxnString();
  final sessions = <AttendanceSessionItem>[].obs;
  final sessionsTotal = 0.obs;
  final historySearch = ''.obs;
  final historyStatusFilter = RxnString();
  final historyTypeFilter = RxnString();
  final historyBuildingFilter = RxnString();
  final historyFrom = RxnString();
  final historyTo = RxnString();

  // Details
  final isLoadingDetails = false.obs;
  final detailsError = RxnString();
  final details = Rxn<AttendanceSessionDetails>();

  // Actions
  final isSubmitting = false.obs;
  final actionError = RxnString();

  // Close summary preview
  final closeSummary = Rxn<AttendanceSummary>();

  // Building options (for filters / scheduling)
  final buildings = <Map<String, dynamic>>[].obs;

  Future<void> loadDashboard() async {
    isLoadingDashboard.value = true;
    dashboardError.value = null;
    try {
      final res = await api.dio.get('/attendance/dashboard');
      dashboard.value = AttendanceDashboardData.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      dashboardError.value = _messageOf(e, 'Failed to load dashboard');
    } catch (e) {
      dashboardError.value = e.toString();
    } finally {
      isLoadingDashboard.value = false;
    }
  }

  Future<void> loadHistory({int page = 1}) async {
    isLoadingSessions.value = true;
    sessionsError.value = null;
    try {
      final query = <String, dynamic>{
        'page': page,
        'limit': 50,
        if (historySearch.value.trim().isNotEmpty)
          'search': historySearch.value.trim(),
        if (historyStatusFilter.value?.isNotEmpty == true)
          'status': historyStatusFilter.value,
        if (historyTypeFilter.value?.isNotEmpty == true)
          'attendanceType': historyTypeFilter.value,
        if (historyBuildingFilter.value?.isNotEmpty == true)
          'buildingId': historyBuildingFilter.value,
        if (historyFrom.value?.isNotEmpty == true) 'from': historyFrom.value,
        if (historyTo.value?.isNotEmpty == true) 'to': historyTo.value,
      };
      final res = await api.dio.get(
        '/attendance/sessions/history',
        queryParameters: query,
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => AttendanceSessionItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      sessions.assignAll(items);
      sessionsTotal.value = _int(data['total'], items.length);
    } on DioException catch (e) {
      sessionsError.value = _messageOf(e, 'Failed to load sessions');
    } catch (e) {
      sessionsError.value = e.toString();
    } finally {
      isLoadingSessions.value = false;
    }
  }

  Future<void> loadBuildings() async {
    try {
      final res = await api.dio.get(
        '/accommodations/buildings',
        queryParameters: {'limit': 100},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      buildings.assignAll(
        ((data['items'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
    } catch (_) {
      // fall back to /dormitory/buildings for legacy payloads
      try {
        final res = await api.dio.get('/dormitory/buildings');
        final list = res.data;
        buildings.assignAll(
          (list is List ? list : (list is Map ? (list['items'] as List? ?? const []) : const []))
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
        );
      } catch (_) {}
    }
  }

  Future<AttendanceSessionItem?> scheduleSession({
    required String title,
    required String attendanceDate,
    required String startTime,
    required String scheduledCloseTime,
    required String attendanceType,
    String? buildingId,
    int? expectedStudents,
    List<String>? officerIds,
    String? instructions,
  }) async {
    isSubmitting.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post('/attendance/sessions/schedule', data: {
        'title': title,
        'attendanceDate': attendanceDate,
        'startTime': startTime,
        'scheduledCloseTime': scheduledCloseTime,
        'attendanceType': attendanceType,
        if (buildingId != null) 'buildingId': buildingId,
        if (expectedStudents != null) 'expectedStudents': expectedStudents,
        if (officerIds != null && officerIds.isNotEmpty) 'officerIds': officerIds,
        if (instructions != null && instructions.trim().isNotEmpty)
          'instructions': instructions.trim(),
      });
      await refreshAfterAction();
      return AttendanceSessionItem.fromJson(Map<String, dynamic>.from(res.data as Map));
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to schedule session');
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<AttendanceSessionDetails?> loadDetails(String sessionId) async {
    isLoadingDetails.value = true;
    detailsError.value = null;
    try {
      final res = await api.dio.get('/attendance/sessions/$sessionId/details');
      final data = Map<String, dynamic>.from(res.data as Map);
      final records = ((data['records'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AttendanceRecordItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final audit = ((data['auditTimeline'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AttendanceAuditEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final summary = AttendanceSummary.fromJson(
        Map<String, dynamic>.from((data['summary'] as Map?) ?? data),
      );
      final session = AttendanceSessionItem.fromJson(data);
      final result = AttendanceSessionDetails(
        session: session,
        records: records,
        auditTimeline: audit,
        summary: summary,
        officers: ((data['officers'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
      details.value = result;
      return result;
    } on DioException catch (e) {
      detailsError.value = _messageOf(e, 'Failed to load session');
      return null;
    } catch (e) {
      detailsError.value = e.toString();
      return null;
    } finally {
      isLoadingDetails.value = false;
    }
  }

  Future<AttendanceSessionItem?> openSession(String sessionId) async {
    isSubmitting.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/attendance/sessions/$sessionId/open',
        data: {},
      );
      await refreshAfterAction();
      return AttendanceSessionItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to open session');
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<AttendanceRecordItem?> recordAttendance(
    String sessionId, {
    required String studentId,
    required String status,
    String? remarks,
    bool verified = false,
  }) async {
    isSubmitting.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/attendance/sessions/$sessionId/records',
        data: {
          'studentId': studentId,
          'status': status,
          if (remarks != null && remarks.trim().isNotEmpty) 'remarks': remarks.trim(),
          'verified': verified,
        },
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      return AttendanceRecordItem.fromJson({
        'id': data['id'],
        'studentDbId': data['studentId'],
        'studentCode': data['studentCode'] ?? studentId,
        'fullName': data['studentName'] ?? '',
        'status': data['status'],
        'remarks': data['remarks'],
        'recordedAt': data['recordedAt'],
        'verified': data['verified'] == true,
      });
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to record attendance');
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<AttendanceSummary?> fetchCloseSummary(String sessionId) async {
    try {
      final res = await api.dio.get(
        '/attendance/sessions/$sessionId/close-summary',
      );
      final summary = AttendanceSummary.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
      closeSummary.value = summary;
      return summary;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to load close summary');
      return null;
    }
  }

  Future<AttendanceSessionItem?> closeSession(
    String sessionId, {
    String? missingResolution,
    bool override = false,
    String? overrideReason,
    String? notes,
    bool markUnverifiedAsPresent = false,
  }) async {
    isSubmitting.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/attendance/sessions/$sessionId/close',
        data: {
          if (missingResolution != null) 'missingResolution': missingResolution,
          'override': override,
          if (overrideReason != null && overrideReason.trim().isNotEmpty)
            'overrideReason': overrideReason.trim(),
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          if (markUnverifiedAsPresent) 'markUnverifiedAsPresent': true,
        },
      );
      await refreshAfterAction();
      return AttendanceSessionItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to close session');
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<AttendanceSessionItem?> reopenSession(
    String sessionId,
    String reason,
  ) async {
    isSubmitting.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/attendance/sessions/$sessionId/reopen',
        data: {'reason': reason},
      );
      await refreshAfterAction();
      return AttendanceSessionItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to reopen session');
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<AttendanceSessionItem?> cancelSession(
    String sessionId,
    String reason,
  ) async {
    isSubmitting.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/attendance/sessions/$sessionId/cancel',
        data: {'reason': reason},
      );
      await refreshAfterAction();
      return AttendanceSessionItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to cancel session');
      return null;
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<AttendanceRecordItem?> verifyRecord(
    String sessionId,
    String recordId,
    bool verified,
  ) async {
    try {
      final res = await api.dio.patch(
        '/attendance/sessions/$sessionId/records/$recordId/verify',
        data: {'verified': verified},
      );
      return AttendanceRecordItem.fromJson({
        'id': res.data['id'],
        'studentCode': res.data['studentId'],
        'fullName': '',
        'status': res.data['status'],
        'verified': res.data['verified'] == true,
      });
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to verify record');
      return null;
    }
  }

  Future<void> refreshAfterAction() async {
    await Future.wait([loadDashboard(), loadHistory()]);
  }

  String _messageOf(DioException e, String fallback) {
    final body = e.response?.data;
    if (body is Map && body['message'] != null) {
      final msg = body['message'];
      if (msg is List) return msg.join(', ');
      return msg.toString();
    }
    return e.message ?? fallback;
  }
}