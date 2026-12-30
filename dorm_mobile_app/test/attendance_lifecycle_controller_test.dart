import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dorm_mobile_app/core/network/api_client.dart';
import 'package:dorm_mobile_app/modules/attendance/lifecycle/attendance_lifecycle_controller.dart';

class _FakeAdapter implements HttpClientAdapter {
  final Map<String, dynamic> handlers;
  final List<String> calls = [];

  _FakeAdapter(this.handlers);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add('${options.method} ${options.path}');
    final raw = handlers[options.path];
    if (raw == null) {
      return ResponseBody.fromString('{"message":"Not found"}', 404);
    }
    final status = raw is Map && raw['status'] is int ? raw['status'] as int : 200;
    final body = raw is Map && raw.containsKey('body') ? raw['body'] : raw;
    return ResponseBody.fromString(
      body is String ? body : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AttendanceLifecycleController _controller(Map<String, dynamic> handlers) {
  final client = ApiClient(baseUrl: 'http://test.local');
  client.dio.httpClientAdapter = _FakeAdapter(handlers);
  return AttendanceLifecycleController(api: client);
}

Map<String, dynamic> _session({
  String id = 's1',
  String status = 'SCHEDULED',
  String type = 'MORNING',
}) {
  return {
    'id': id,
    'title': 'Morning Check',
    'attendanceDate': '2026-12-30',
    'startTime': '06:00',
    'scheduledCloseTime': '07:00',
    'attendanceType': type,
    'buildingId': 'b1',
    'buildingCode': 'BLDG-A',
    'buildingName': 'Main Hall',
    'expectedStudents': 10,
    'status': status,
    'openedByEmail': status == 'OPEN' ? 'proctor@dorm.edu' : null,
    'openedAt': status == 'OPEN' ? '2026-12-30T06:01:00Z' : null,
    'closedByEmail': status == 'CLOSED' ? 'proctor@dorm.edu' : null,
    'closedAt': status == 'CLOSED' ? '2026-12-30T07:00:00Z' : null,
    'reopenCount': 0,
    'recorded': status == 'OPEN' ? 3 : 0,
    'present': 2,
    'absent': 1,
    'late': 0,
    'excused': 0,
    'unrecorded': 7,
    'unverified': 1,
    'completionPercentage': 30.0,
  };
}

void main() {
  group('AttendanceLifecycleController', () {
    test('loads the dashboard with counts and sessions', () async {
      final controller = _controller({
        '/attendance/dashboard': {
          'today': '2026-12-30',
          'todayScheduledCount': 2,
          'activeCount': 1,
          'closedTodayCount': 1,
          'completionRate': 82.5,
          'todayScheduled': [_session(status: 'SCHEDULED')],
          'activeSessions': [_session(id: 's2', status: 'OPEN')],
          'closedToday': [_session(id: 's3', status: 'CLOSED')],
          'incompleteAttendance': [
            {
              'sessionId': 's1',
              'title': 'Morning Check',
              'buildingCode': 'BLDG-A',
              'expectedStudents': 10,
              'recorded': 3,
              'status': 'OPEN',
            },
          ],
          'repeatedAbsences': [
            {'studentCode': 'STU-1', 'fullName': 'Abebe', 'absenceCount': 3},
          ],
          'recentActivity': [
            {
              'action': 'SESSION_OPENED',
              'createdAt': '2026-12-30T06:01:00Z',
              'actorRole': 'PROCTOR',
              'sessionTitle': 'Morning Check',
            },
          ],
        },
      });

      await controller.loadDashboard();

      final d = controller.dashboard.value;
      expect(d, isNotNull);
      expect(d!.todayScheduledCount, 2);
      expect(d.activeCount, 1);
      expect(d.closedTodayCount, 1);
      expect(d.completionRate, 82.5);
      expect(d.todayScheduled.first.status, 'SCHEDULED');
      expect(d.activeSessions.first.isOpen, isTrue);
      expect(d.recentActivity.first['action'], 'SESSION_OPENED');
    });

    test('opens a scheduled session and surfaces duplicate-open conflict', () async {
      final controller = _controller({
        '/attendance/sessions/s1/open': {
          'status': 409,
          'body': {'message': 'Session is already OPEN'},
        },
      });

      final result = await controller.openSession('s1');
      expect(result, isNull);
      expect(controller.actionError.value, 'Session is already OPEN');
    });

    test('records attendance and maps a successful record', () async {
      final controller = _controller({
        '/attendance/sessions/s1/records': {
          'id': 'r1',
          'sessionId': 's1',
          'studentId': 'student-db-1',
          'studentCode': 'STU-1',
          'studentName': 'Abebe Kebede',
          'status': 'PRESENT',
          'remarks': 'On time',
          'recordedBy': 'u1',
          'recordedAt': '2026-12-30T06:02:00Z',
          'verified': true,
        },
      });

      final record = await controller.recordAttendance(
        's1',
        studentId: 'STU-1',
        status: 'PRESENT',
        remarks: 'On time',
        verified: true,
      );

      expect(record, isNotNull);
      expect(record!.studentCode, 'STU-1');
      expect(record.fullName, 'Abebe Kebede');
      expect(record.status, 'PRESENT');
      expect(record.verified, isTrue);
    });

    test('prefetches the close summary with unrecorded students', () async {
      final controller = _controller({
        '/attendance/sessions/s1/close-summary': {
          'expectedStudents': 10,
          'totalStudents': 10,
          'recorded': 4,
          'present': 3,
          'absent': 1,
          'late': 0,
          'excused': 0,
          'unrecorded': 6,
          'unverified': 1,
          'completionPercentage': 40.0,
          'unrecordedStudents': [
            {'studentDbId': 'd1', 'studentCode': 'STU-5', 'fullName': 'Chala'},
          ],
          'unverifiedRecords': [
            {'recordId': 'r2', 'studentCode': 'STU-3', 'status': 'PRESENT'},
          ],
        },
      });

      final summary = await controller.fetchCloseSummary('s1');
      expect(summary, isNotNull);
      expect(summary!.unrecorded, 6);
      expect(summary.unrecordedStudents, hasLength(1));
      expect(summary.unverifiedRecords, hasLength(1));
      expect(controller.closeSummary.value, isNotNull);
    });

    test('closes a session with a missing-resolution policy', () async {
      final controller = _controller({
        '/attendance/sessions/s1/close': _session(status: 'CLOSED'),
        '/attendance/dashboard': {'todayScheduledCount': 0},
        '/attendance/sessions/history': {'items': [], 'total': 0},
      });

      final closed = await controller.closeSession(
        's1',
        missingResolution: 'ABSENT',
      );
      expect(closed, isNotNull);
      expect(closed!.status, 'CLOSED');
    });

    test('reopens a closed session with a reason', () async {
      final controller = _controller({
        '/attendance/sessions/s1/reopen': {
          ..._session(status: 'OPEN'),
          'reopenReason': 'Correction requested',
          'reopenCount': 1,
        },
        '/attendance/dashboard': {},
        '/attendance/sessions/history': {'items': [], 'total': 0},
      });

      final reopened = await controller.reopenSession(
        's1',
        'Correction requested',
      );
      expect(reopened, isNotNull);
      expect(reopened!.status, 'OPEN');
      expect(reopened.reopenReason, 'Correction requested');
      expect(reopened.reopenCount, 1);
    });

    test('loads session details with records, officers and audit timeline', () async {
      final controller = _controller({
        '/attendance/sessions/s1/details': {
          ..._session(status: 'OPEN'),
          'records': [
            {
              'id': 'r1',
              'studentDbId': 'd1',
              'studentCode': 'STU-1',
              'fullName': 'Abebe Kebede',
              'status': 'PRESENT',
              'remarks': 'On time',
              'recordedByEmail': 'proctor@dorm.edu',
              'recordedAt': '2026-12-30T06:02:00Z',
              'verified': true,
            },
          ],
          'officers': [
            {'userId': 'u2', 'email': 'officer@dorm.edu', 'role': 'SUPERVISOR'},
          ],
          'auditTimeline': [
            {
              'id': 'a1',
              'action': 'SESSION_CREATED',
              'actorRole': 'ADMIN',
              'actorEmail': 'admin@dorm.edu',
              'details': {'title': 'Morning Check'},
              'createdAt': '2026-12-30T05:00:00Z',
            },
            {
              'id': 'a2',
              'action': 'SESSION_OPENED',
              'actorRole': 'PROCTOR',
              'actorEmail': 'proctor@dorm.edu',
              'details': {},
              'createdAt': '2026-12-30T06:00:00Z',
            },
          ],
          'summary': {
            'expectedStudents': 10,
            'recorded': 1,
            'present': 1,
            'absent': 0,
            'late': 0,
            'excused': 0,
            'unrecorded': 9,
            'unverified': 0,
            'completionPercentage': 10.0,
          },
        },
      });

      final details = await controller.loadDetails('s1');
      expect(details, isNotNull);
      expect(details!.records, hasLength(1));
      expect(details.records.first.studentCode, 'STU-1');
      expect(details.officers.first['email'], 'officer@dorm.edu');
      expect(details.auditTimeline.map((a) => a.action), contains('SESSION_OPENED'));
      expect(details.auditTimeline.first.label, 'Session created');
      expect(details.summary.unrecorded, 9);
    });

    test('loads attendance history with status, type and date filters', () async {
      final controller = AttendanceLifecycleController(
        api: ApiClient(baseUrl: 'http://test.local'),
      );
      final adapter = _FakeAdapter({
        '/attendance/sessions/history': {
          'items': [_session(status: 'CLOSED')],
          'total': 1,
          'page': 1,
          'limit': 50,
        },
      });
      controller.api.dio.httpClientAdapter = adapter;

      controller.historyStatusFilter.value = 'CLOSED';
      controller.historyTypeFilter.value = 'MORNING';
      controller.historyFrom.value = '2026-12-01';
      controller.historyTo.value = '2026-12-31';
      await controller.loadHistory();

      expect(controller.sessions, hasLength(1));
      expect(controller.sessions.first.status, 'CLOSED');
      expect(adapter.calls.any((c) => c.contains('/attendance/sessions/history')), isTrue);
    });

    test('schedules a session and surfaces validation errors', () async {
      final controller = _controller({
        '/attendance/sessions/schedule': {
          'status': 400,
          'body': {'message': 'startTime must be HH:MM'},
        },
      });

      final result = await controller.scheduleSession(
        title: 'Bad',
        attendanceDate: '2026-12-30',
        startTime: '25:99',
        scheduledCloseTime: '07:00',
        attendanceType: 'MORNING',
      );
      expect(result, isNull);
      expect(controller.actionError.value, 'startTime must be HH:MM');
    });
  });
}