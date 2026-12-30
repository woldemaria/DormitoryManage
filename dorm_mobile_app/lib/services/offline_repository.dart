import '../core/storage/local_db.dart';

/// Read repositories over the SQLite cache. Every cached row is tagged with a
/// `synced_at` timestamp so the UI can distinguish cached vs synchronized data.
/// Writes go through [SyncService.enqueue] and the sync queue.

class CachedStudent {
  final String id;
  final String studentCode;
  final String fullName;
  final String? gender;
  final int? yearOfStudy;
  final String? department;
  final String syncedAt;

  const CachedStudent({
    required this.id,
    required this.studentCode,
    required this.fullName,
    this.gender,
    this.yearOfStudy,
    this.department,
    required this.syncedAt,
  });

  factory CachedStudent.fromRow(Map<String, dynamic> r) => CachedStudent(
    id: (r['id'] ?? '').toString(),
    studentCode: (r['student_id'] ?? '').toString(),
    fullName: (r['full_name'] ?? '').toString(),
    gender: r['gender']?.toString(),
    yearOfStudy: r['year_of_study'] is num
        ? (r['year_of_study'] as num).toInt()
        : null,
    department: r['department']?.toString(),
    syncedAt: (r['synced_at'] ?? '').toString(),
  );
}

class CachedBuilding {
  final String id;
  final String name;
  final String code;
  final String? campus;
  final String? gender;
  final String status;
  final String syncedAt;

  const CachedBuilding({
    required this.id,
    required this.name,
    required this.code,
    this.campus,
    this.gender,
    required this.status,
    required this.syncedAt,
  });

  factory CachedBuilding.fromRow(Map<String, dynamic> r) => CachedBuilding(
    id: (r['id'] ?? '').toString(),
    name: (r['name'] ?? '').toString(),
    code: (r['code'] ?? '').toString(),
    campus: r['campus']?.toString(),
    gender: r['gender']?.toString(),
    status: (r['status'] ?? 'ACTIVE').toString(),
    syncedAt: (r['synced_at'] ?? '').toString(),
  );
}

class CachedRoom {
  final String id;
  final String? buildingId;
  final String? buildingCode;
  final int? floorNumber;
  final String roomNumber;
  final String? roomType;
  final int? capacity;
  final String? status;
  final String? genderRestriction;
  final String syncedAt;

  const CachedRoom({
    required this.id,
    this.buildingId,
    this.buildingCode,
    this.floorNumber,
    required this.roomNumber,
    this.roomType,
    this.capacity,
    this.status,
    this.genderRestriction,
    required this.syncedAt,
  });

  factory CachedRoom.fromRow(Map<String, dynamic> r) => CachedRoom(
    id: (r['id'] ?? '').toString(),
    buildingId: r['building_id']?.toString(),
    buildingCode: r['building_code']?.toString(),
    floorNumber: r['floor_number'] is num
        ? (r['floor_number'] as num).toInt()
        : null,
    roomNumber: (r['room_number'] ?? '').toString(),
    roomType: r['room_type']?.toString(),
    capacity: r['capacity'] is num ? (r['capacity'] as num).toInt() : null,
    status: r['status']?.toString(),
    genderRestriction: r['gender_restriction']?.toString(),
    syncedAt: (r['synced_at'] ?? '').toString(),
  );
}

class CachedBed {
  final String id;
  final String? roomId;
  final String bedNumber;
  final String? status;
  final String? studentCode;
  final String? studentName;
  final String syncedAt;

  const CachedBed({
    required this.id,
    this.roomId,
    required this.bedNumber,
    this.status,
    this.studentCode,
    this.studentName,
    required this.syncedAt,
  });

  factory CachedBed.fromRow(Map<String, dynamic> r) => CachedBed(
    id: (r['id'] ?? '').toString(),
    roomId: r['room_id']?.toString(),
    bedNumber: (r['bed_number'] ?? '').toString(),
    status: r['status']?.toString(),
    studentCode: r['student_code']?.toString(),
    studentName: r['student_name']?.toString(),
    syncedAt: (r['synced_at'] ?? '').toString(),
  );
}

class CachedSession {
  final String id;
  final String title;
  final String? attendanceType;
  final String? attendanceDate;
  final String? startTime;
  final String? scheduledCloseTime;
  final String? buildingCode;
  final String? buildingName;
  final int? expectedStudents;
  final String status;
  final String syncedAt;

  CachedSession({
    required this.id,
    required this.title,
    this.attendanceType,
    this.attendanceDate,
    this.startTime,
    this.scheduledCloseTime,
    this.buildingCode,
    this.buildingName,
    this.expectedStudents,
    required this.status,
    required this.syncedAt,
  });

  bool get isOpen => status == 'OPEN';

  factory CachedSession.fromRow(Map<String, dynamic> r) => CachedSession(
    id: (r['id'] ?? '').toString(),
    title: (r['title'] ?? 'Attendance').toString(),
    attendanceType: r['attendance_type']?.toString(),
    attendanceDate: r['attendance_date']?.toString(),
    startTime: r['start_time']?.toString(),
    scheduledCloseTime: r['scheduled_close_time']?.toString(),
    buildingCode: r['building_code']?.toString(),
    buildingName: r['building_name']?.toString(),
    expectedStudents: r['expected_students'] is num
        ? (r['expected_students'] as num).toInt()
        : null,
    status: (r['status'] ?? 'SCHEDULED').toString(),
    syncedAt: (r['synced_at'] ?? '').toString(),
  );
}

class CachedAllocation {
  final String id;
  final String studentCode;
  final String? fullName;
  final String? buildingCode;
  final String? roomNumber;
  final String? bedNumber;
  final String? status;

  CachedAllocation({
    required this.id,
    required this.studentCode,
    this.fullName,
    this.buildingCode,
    this.roomNumber,
    this.bedNumber,
    this.status,
  });

  String get location =>
      [buildingCode ?? '—', roomNumber ?? '—', bedNumber ?? '—'].join(' / ');

  factory CachedAllocation.fromRow(Map<String, dynamic> r) => CachedAllocation(
    id: (r['id'] ?? '').toString(),
    studentCode: (r['student_id'] ?? '').toString(),
    fullName: r['full_name']?.toString(),
    buildingCode: r['building_code']?.toString(),
    roomNumber: r['room_number']?.toString(),
    bedNumber: r['bed_number']?.toString(),
    status: r['status']?.toString(),
  );
}

class OfflineRepository {
  final LocalDb db;
  OfflineRepository(this.db);

  Future<List<CachedStudent>> cachedStudents() async {
    final rows = await db.readTable(
      'cached_students',
      orderBy: 'student_id ASC',
    );
    return rows.map(CachedStudent.fromRow).toList();
  }

  Future<List<CachedBuilding>> cachedBuildings() async {
    final rows = await db.readTable('cached_buildings', orderBy: 'code ASC');
    return rows.map(CachedBuilding.fromRow).toList();
  }

  Future<List<CachedRoom>> cachedRooms({String? buildingId}) async {
    final rows = await db.readTable(
      'cached_rooms',
      where: buildingId == null ? null : 'building_id = ?',
      whereArgs: buildingId == null ? null : [buildingId],
      orderBy: 'room_number ASC',
    );
    return rows.map(CachedRoom.fromRow).toList();
  }

  Future<List<CachedBed>> cachedBeds({String? roomId}) async {
    final rows = await db.readTable(
      'cached_beds',
      where: roomId == null ? null : 'room_id = ?',
      whereArgs: roomId == null ? null : [roomId],
      orderBy: 'bed_number ASC',
    );
    return rows.map(CachedBed.fromRow).toList();
  }

  Future<List<CachedAllocation>> cachedAllocations({
    String? studentCode,
  }) async {
    final rows = await db.readTable(
      'cached_allocations',
      where: studentCode == null ? null : 'student_id = ?',
      whereArgs: studentCode == null ? null : [studentCode],
    );
    return rows.map(CachedAllocation.fromRow).toList();
  }

  Future<List<CachedSession>> cachedSessions({String? status}) async {
    final rows = await db.readTable(
      'cached_attendance_sessions',
      where: status == null ? null : 'status = ?',
      whereArgs: status == null ? null : [status],
      orderBy: 'attendance_date DESC',
    );
    return rows.map(CachedSession.fromRow).toList();
  }

  Future<List<Map<String, dynamic>>> cachedLeaves() =>
      db.readTable('cached_leaves', orderBy: 'created_at DESC');

  Future<List<Map<String, dynamic>>> cachedComplaints() =>
      db.readTable('cached_complaints', orderBy: 'created_at DESC');

  Future<List<Map<String, dynamic>>> cachedNotifications() =>
      db.readTable('cached_notifications', orderBy: 'created_at DESC');

  Future<Map<String, dynamic>?> cachedProfile() async {
    final rows = await db.readTable('cached_profile', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<DateTime?> lastSyncedAt() => db.getLastSyncedAt();
}
