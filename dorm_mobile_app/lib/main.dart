import 'package:flutter/material.dart';

import 'views/my_room_allocation_view.dart';

import 'package:flutter/services.dart';

import 'modules/audit/views/audit_logs_view.dart';

import 'package:get/get.dart';

import 'core/theme/app_theme.dart';
import 'core/storage/database_initializer.dart';

import 'core/network/api_client.dart';
import 'core/storage/local_db.dart';
import 'modules/allocation/controllers/allocation_controller.dart';
import 'modules/allocation/controllers/allocation_management_controller.dart';
import 'modules/accommodations/controllers/accommodations_controller.dart';
import 'modules/accommodations/views/building_dashboard_view.dart';
import 'modules/accommodations/views/maintenance_management_view.dart';
import 'modules/allocation/views/allocation_view.dart';
import 'modules/announcements/controllers/announcements_controller.dart';
import 'modules/announcements/views/announcements_view.dart';
import 'modules/attendance/lifecycle/attendance_lifecycle_controller.dart';
import 'modules/attendance/lifecycle/attendance_dashboard_view.dart';
import 'modules/audit/controllers/audit_logs_controller.dart';
import 'modules/auth/controllers/auth_controller.dart';
import 'modules/auth/views/login_view.dart';
import 'modules/buildings/controllers/buildings_controller.dart';
import 'modules/buildings/views/buildings_view.dart';
import 'modules/clearance/clearance_page.dart';
import 'modules/complaints/controllers/complaints_controller.dart';
import 'modules/complaints/views/complaints_view.dart';
import 'modules/dashboard/controllers/admin_dashboard_controller.dart';
import 'modules/dashboard/views/admin_dashboard_view.dart';
import 'modules/dashboard/views/student_dashboard_view.dart';
import 'modules/departments/controllers/departments_controller.dart';
import 'modules/departments/views/departments_view.dart';
import 'modules/leaves/controllers/leaves_controller.dart';
import 'modules/leaves/views/leaves_view.dart';
import 'modules/maintenance/controllers/maintenance_controller.dart';
import 'modules/maintenance/views/maintenance_view.dart';
import 'modules/reports/controllers/reports_controller.dart';
import 'modules/reports/views/reports_view.dart';
import 'modules/rooms/controllers/rooms_controller.dart';
import 'modules/rooms/views/rooms_view.dart';
import 'modules/users/controllers/users_controller.dart';
import 'modules/users/services/users_service.dart';
import 'modules/users/views/users_view.dart';
import 'modules/settings/controllers/settings_controller.dart';
import 'modules/import_export/controllers/import_export_controller.dart';
import 'modules/settings/views/settings_view.dart';
import 'modules/import_export/views/import_export_view.dart';
import 'modules/students/controllers/students_controller.dart';
import 'modules/students/views/students_view.dart';
import 'modules/proctor/controllers/proctor_students_controller.dart';
import 'modules/proctor/views/proctor_students_view.dart';
import 'modules/notifications/controllers/notifications_controller.dart';
import 'modules/notifications/views/notifications_view.dart';
import 'services/connectivity_service.dart';
import 'services/sync_service.dart';
import 'services/offline_repository.dart';
import 'services/secure_storage_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDatabaseFactory();
  runApp(const DormApp());
}

class DormApp extends StatelessWidget {
  const DormApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'University Dormitory System',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const RootGate(),
    );
  }
}

class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  late final ApiClient _apiClient;
  late final LocalDb _localDb;
  late final AuthController _authController;
  late final ConnectivityService _connectivity;
  late final SyncService _syncService;
  bool _authenticated = false;

  @override
  void initState() {
    super.initState();
    _apiClient = ApiClient();
    _localDb = LocalDb();
    _connectivity = Get.put(ConnectivityService(), permanent: true);
    _syncService = Get.put(
      SyncService(
        api: _apiClient,
        localDb: _localDb,
        connectivity: _connectivity,
      ),
      permanent: true,
    );
    Get.put(OfflineRepository(_localDb), permanent: true);
    Get.put(SecureStorageService(), permanent: true);
    _authController = Get.put(AuthController(api: _apiClient));
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final restored = await _authController.restoreSession();
    if (restored && mounted) {
      setState(() => _authenticated = true);
      _syncService.syncAll(reason: 'app-open');
    }
  }

  Future<void> _handleLogout() async {
    await _authController.logout();
    if (mounted) setState(() => _authenticated = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_authenticated) {
      return LoginView(
        authController: _authController,
        onSuccess: () {
          setState(() => _authenticated = true);
          _syncService.syncAll(reason: 'login');
        },
      );
    }

    return MainShell(
      apiClient: _apiClient,
      localDb: _localDb,
      authController: _authController,
      onLogout: _handleLogout,
    );
  }
}

class MainShell extends StatefulWidget {
  final ApiClient apiClient;
  final LocalDb localDb;
  final AuthController authController;
  final VoidCallback onLogout;

  const MainShell({
    super.key,
    required this.apiClient,
    required this.localDb,
    required this.authController,
    required this.onLogout,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  late final AllocationController _allocationController;
  late final AdminDashboardController _dashboardController;
  late final AuditLogsController _auditController;
  late final StudentsController _studentsController;
  late final DepartmentsController _departmentsController;
  late final BuildingsController _buildingsController;
  late final RoomsController _roomsController;
  late final AccommodationsController _accommodationsController;
  late final AttendanceLifecycleController _attendanceLifecycleController;
  late final LeavesController _leavesController;
  late final MaintenanceController _maintenanceController;
  late final AnnouncementsController _announcementsController;
  late final ComplaintsController _complaintsController;
  late final ReportsController _reportsController;
  late final SettingsController _settingsController;
  late final UsersController _usersController;
  late final ProctorStudentsController _proctorStudentsController;
  NotificationsController? _notificationsController;

  @override
  void initState() {
    super.initState();

    final role = widget.authController.userRole.value.trim().toUpperCase();
    if (role == 'PROCTOR') {
      _proctorStudentsController = Get.put(
        ProctorStudentsController(api: widget.apiClient),
      );
      return;
    }

    _allocationController = Get.put(AllocationController(api: widget.apiClient));
    Get.put(
      AllocationManagementController(api: widget.apiClient),
      permanent: true,
    );
    _dashboardController = Get.put(
      AdminDashboardController(
        api: widget.apiClient,
        allocationController: _allocationController,
      ),
    );
    _auditController = Get.put(AuditLogsController(api: widget.apiClient));
    _studentsController = Get.put(
      StudentsController(api: widget.apiClient, localDb: widget.localDb),
    );
    _departmentsController = Get.put(
      DepartmentsController(api: widget.apiClient),
    );
    _buildingsController = Get.put(BuildingsController(api: widget.apiClient));
    _roomsController = Get.put(RoomsController(api: widget.apiClient));
    _accommodationsController = Get.put(
      AccommodationsController(api: widget.apiClient),
    );
    _attendanceLifecycleController = Get.put(
      AttendanceLifecycleController(api: widget.apiClient),
      permanent: true,
    );
    _leavesController = Get.put(LeavesController(api: widget.apiClient));
    _maintenanceController = Get.put(
      MaintenanceController(api: widget.apiClient),
    );
    _announcementsController = Get.put(
      AnnouncementsController(api: widget.apiClient),
    );
    _complaintsController = Get.put(
      ComplaintsController(api: widget.apiClient),
    );
    _reportsController = Get.put(ReportsController(api: widget.apiClient));
    _settingsController = Get.put(SettingsController(api: widget.apiClient));
    _usersController = Get.put(
      UsersController(usersService: UsersService(api: widget.apiClient)),
    );
    _notificationsController = Get.put(
      NotificationsController(api: widget.apiClient),
    );
  }

  void _openPage(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  // Centralized navigation for all application modules.
  void _openModule(String key) {
    switch (key) {
      case 'dashboard':
        setState(() => _currentIndex = 0);
        break;
      case 'allocation':
        setState(() => _currentIndex = 1);
        break;
      case 'clearance':
        setState(() => _currentIndex = 2);
        break;
      case 'settings':
        setState(() => _currentIndex = 3);
        break;
      case 'audit':
        _openPage(AuditLogsView(controller: _auditController));
        break;
      case 'students':
        _openPage(StudentsView(controller: _studentsController));
        break;
      case 'departments':
        _openPage(DepartmentsView(controller: _departmentsController));
        break;
      case 'buildings':
        _openPage(
          BuildingDashboardView(controller: _accommodationsController),
        );
        break;
      case 'rooms':
        _openPage(
          BuildingDashboardView(controller: _accommodationsController),
        );
        break;
      case 'attendance':
        _openPage(
          AttendanceDashboardView(controller: _attendanceLifecycleController),
        );
        break;
      case 'leaves':
        _openPage(LeavesView(controller: _leavesController));
        break;
      case 'maintenance':
        _openPage(
          MaintenanceManagementView(controller: _accommodationsController),
        );
        break;
      case 'announcements':
        _openPage(AnnouncementsView(controller: _announcementsController));
        break;
      case 'notifications':
        if (_notificationsController != null) {
          _notificationsController!.loadNotifications();
          _openPage(NotificationsView(controller: _notificationsController!));
        }
        break;
      case 'complaints':
        _openPage(ComplaintsView(controller: _complaintsController));
        break;
      case 'reports':
        _openPage(ReportsView(controller: _reportsController));
        break;
      case 'users':
        _openPage(UsersView(controller: _usersController));
        break;
      case 'import_export':
        Get.put(ImportExportController(api: widget.apiClient));
        _openPage(ImportExportView(apiClient: widget.apiClient));
        break;
      default:
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Unknown module: $key')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.authController.userRole.value.trim().toUpperCase();
    if (role == 'PROCTOR') {
      return ProctorStudentsView(
        controller: _proctorStudentsController,
        onLogout: widget.onLogout,
      );
    }

    final isStudent =
        widget.authController.userRole.value.trim().toUpperCase() == 'STUDENT';
    final maxIndex = isStudent ? 1 : 3;
    final safeIndex = _currentIndex.clamp(0, maxIndex);
    final pages = <Widget>[
      Obx(() {
        final role = widget.authController.userRole.value.trim().toUpperCase();
        if (role == 'STUDENT') {
          return StudentDashboardView(
            email: widget.authController.userEmail.value,
            role: role,
            onLogout: widget.onLogout,
            onOpenLeaves: () =>
                _openPage(LeavesView(controller: _leavesController)),
            onOpenMaintenance: () =>
                _openPage(MaintenanceView(controller: _maintenanceController)),
            onOpenComplaints: () =>
                _openPage(ComplaintsView(controller: _complaintsController)),
            onOpenAttendance: () => _openPage(
              AttendanceDashboardView(controller: _attendanceLifecycleController),
            ),
            onOpenMyRoom: () =>
                _openPage(MyRoomAllocationView(apiClient: widget.apiClient)),
          );
        }
        return Obx(
          () => AdminDashboardView(
            controller: _dashboardController,
            apiClient: widget.apiClient,
            adminEmail: widget.authController.userEmail.value,
            avatarUrl: widget.authController.avatarUrl.value,
            onOpenTab: (tabIndex) => setState(() => _currentIndex = tabIndex),
            onOpenModule: _openModule,
            onLogout: widget.onLogout,
          ),
        );
      }),
      if (!isStudent) const AllocationView(),
      if (!isStudent) ClearancePage(apiClient: widget.apiClient),
      SettingsView(
        controller: _settingsController,
        authController: widget.authController,
        auditController: _auditController,
        onLogout: widget.onLogout,
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !mounted) return;

        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          _dashboardController.refreshSummary();
          return;
        }

        final shouldExit = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Exit Application?'),
            content: const Text(
              'Are you sure you want to close the Dormitory Management System?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Exit'),
              ),
            ],
          ),
        );

        if (shouldExit == true && mounted) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        drawer: Drawer(
          child: ListView(
            children: [
              const DrawerHeader(child: Text('Dormitory Modules')),
              ListTile(
                leading: const Icon(Icons.dashboard),
                title: const Text('2. Admin Dashboard'),
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _currentIndex = 0);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people),
                title: const Text('3. Student Management'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(StudentsView(controller: _studentsController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.account_tree),
                title: const Text('4. Department Management'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(
                    DepartmentsView(controller: _departmentsController),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.apartment),
                title: const Text('5. Dormitory Buildings'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(BuildingsView(controller: _buildingsController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.meeting_room),
                title: const Text('6. Room & Bed Management'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(RoomsView(controller: _roomsController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.bed),
                title: const Text('7. Room Allocation'),
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _currentIndex = 1);
                },
              ),
              ListTile(
                leading: const Icon(Icons.how_to_reg),
                title: const Text('8. Attendance'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(
                    AttendanceDashboardView(
                      controller: _attendanceLifecycleController,
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.event_busy),
                title: const Text('9. Leave Requests'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(LeavesView(controller: _leavesController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.fact_check),
                title: const Text('10. Clearance'),
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _currentIndex = 2);
                },
              ),
              ListTile(
                leading: const Icon(Icons.build),
                title: const Text('11. Maintenance'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(
                    MaintenanceView(controller: _maintenanceController),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.campaign),
                title: const Text('12. Announcements'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(
                    AnnouncementsView(controller: _announcementsController),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.report_problem),
                title: const Text('13. Complaints'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(ComplaintsView(controller: _complaintsController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.assessment),
                title: const Text('14. Reports'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(ReportsView(controller: _reportsController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_alt),
                title: const Text('15. User Management'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(UsersView(controller: _usersController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.history),
                title: const Text('16. Audit Logs'),
                onTap: () {
                  Navigator.pop(context);
                  _openPage(AuditLogsView(controller: _auditController));
                },
              ),
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('18. Notifications'),
                onTap: () {
                  Navigator.pop(context);
                  if (_notificationsController != null) {
                    _notificationsController!.loadNotifications();
                    _openPage(
                      NotificationsView(controller: _notificationsController!),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.settings),
                title: const Text('17. Settings'),

                onTap: () {
                  Navigator.pop(context);
                  setState(() => _currentIndex = 3);
                },
              ),
            ],
          ),
        ),
        body: IndexedStack(index: safeIndex, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: safeIndex,
          onDestinationSelected: (index) {
            setState(() => _currentIndex = index);
            if (index == 0) {
              if (!isStudent) _dashboardController.refreshSummary();
            } else if (!isStudent && index == 3) {
              _auditController.fetchLogs();
            }
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Dashboard',
            ),
            if (!isStudent)
              const NavigationDestination(
                icon: Icon(Icons.bed_outlined),
                selectedIcon: Icon(Icons.bed),
                label: 'Allocation',
              ),
            if (!isStudent)
              const NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                selectedIcon: Icon(Icons.fact_check),
                label: 'Clearance',
              ),
            const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
