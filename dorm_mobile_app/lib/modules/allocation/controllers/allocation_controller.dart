import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class StudentAllocationItem {
  final String studentId;
  final String fullName;
  final String department;
  final int year;
  final String status;
  final String? currentRoom;

  const StudentAllocationItem({
    required this.studentId,
    required this.fullName,
    required this.department,
    required this.year,
    required this.status,
    this.currentRoom,
  });
}

class AllocationController extends GetxController {
  final ApiClient? api;
  AllocationController({this.api});

  final isSubmitting = false.obs;
  final error = RxnString();

  final totalStudents = 120.obs;
  final allocatedCount = 100.obs;
  final pendingCount = 20.obs;

  final selectedBuilding = 'Main Dormitory'.obs;
  final selectedRoomType = 'Single Room'.obs;
  final selectedAcademicYear = '2024/2025'.obs;
  final searchQuery = ''.obs;

  final selectedStudent = Rxn<StudentAllocationItem>();
  final selectedRoom = 'Room 101 (Single)'.obs;
  final notes = ''.obs;

  final students = <StudentAllocationItem>[
    const StudentAllocationItem(
      studentId: 'STU-2024001',
      fullName: 'Abebe Kebede',
      department: 'Computer Science',
      year: 2,
      status: 'Not Allocated',
    ),
    const StudentAllocationItem(
      studentId: 'STU-2024003',
      fullName: 'Birtukan Seyoum',
      department: 'Mechanical Eng.',
      year: 3,
      status: 'Already Allocated',
      currentRoom: 'Room 101',
    ),
  ].obs;

  double get allocationRate => totalStudents.value == 0
      ? 0
      : (allocatedCount.value / totalStudents.value) * 100;

  List<StudentAllocationItem> get filteredStudents {
    final q = searchQuery.value.trim().toLowerCase();
    if (q.isEmpty) return students;
    return students
        .where(
          (s) =>
              s.studentId.toLowerCase().contains(q) ||
              s.fullName.toLowerCase().contains(q) ||
              s.department.toLowerCase().contains(q),
        )
        .toList();
  }

  void selectStudent(StudentAllocationItem item) {
    selectedStudent.value = item;
    error.value = null;
  }

  Future<bool> confirmAllocationBackend() async {
    final current = selectedStudent.value;
    if (current == null) {
      error.value = 'Please select a student first';
      return false;
    }

    if (api == null) {
      confirmAllocation();
      return true;
    }

    isSubmitting.value = true;
    error.value = null;
    try {
      await api!.dio.post(
        '/allocations',
        data: {
          'studentId': current.studentId,
          'building': selectedBuilding.value,
          'roomType': selectedRoomType.value,
          'academicYear': selectedAcademicYear.value,
          'room': selectedRoom.value,
          'notes': notes.value.trim(),
        },
      );
      confirmAllocation();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      final message = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Allocation failed');
      error.value = e.response?.statusCode == 409
          ? 'Conflict: $message'
          : message;
      return false;
    } catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSubmitting.value = false;
    }
  }

  void confirmAllocation() {
    final current = selectedStudent.value;
    if (current == null) return;
    final idx = students.indexWhere((s) => s.studentId == current.studentId);
    if (idx != -1) {
      final updated = StudentAllocationItem(
        studentId: current.studentId,
        fullName: current.fullName,
        department: current.department,
        year: current.year,
        status: 'Already Allocated',
        currentRoom: selectedRoom.value.split(' ').take(2).join(' '),
      );
      students[idx] = updated;
      selectedStudent.value = updated;
      if (current.status != 'Already Allocated') {
        allocatedCount.value += 1;
        pendingCount.value = (pendingCount.value - 1).clamp(
          0,
          totalStudents.value,
        );
      }
    }
    Get.snackbar('Allocation', 'Room allocated for ${current.fullName}');
  }
}
