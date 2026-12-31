import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/workspace_scaffold.dart';
import '../../../authentication/data/repositories/auth_repository_impl.dart';
import '../../../authentication/domain/entities/user_entity.dart';
import '../../../authentication/presentation/screens/login_screen.dart';
import '../../../check_in/data/datasources/check_in_local_data_source.dart';
import '../../../check_in/data/datasources/check_in_remote_data_source.dart';
import '../../../check_in/data/repositories/check_in_repository_impl.dart';
import '../../../check_in/domain/check_in_repository.dart';
import '../../../check_in/presentation/controller/check_in_controller.dart';
import '../../../check_in/presentation/screens/check_in_screen.dart';
import '../../../check_in/presentation/screens/kit_support_screen.dart';
import 'staff_event_selection_screen.dart';
import '../../data/staff_event_selection_store.dart';
import '../../../check_in/presentation/screens/staff_athletes_screen.dart';
import '../../../positioning/presentation/position_tracking.dart';

class StaffScreen extends StatefulWidget {
  final UserEntity user;
  final CheckInRepository? repository;
  final PositionTracking? tracking;

  const StaffScreen({
    super.key,
    required this.user,
    this.repository,
    this.tracking,
  });

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> with WidgetsBindingObserver {
  CheckInController? _controller;
  Timer? _timer;
  String? _startupError;
  bool _showAthletes = false;
  bool _showKitSupport = false;
  bool _staffCheckedIn = false;
  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final repository =
          widget.repository ??
          CheckInRepositoryImpl(
            remote: CheckInRemoteDataSource(),
            local: CheckInLocalDataSource(preferences, widget.user.id!),
          );
      if (!mounted) return;
      final controller = CheckInController(
        repository,
        canUseOperations: () => _staffCheckedIn,
        selectionStore: StaffEventSelectionStore(
          preferences,
          widget.user.id ?? widget.user.username,
        ),
      );
      setState(() => _controller = controller);
      await controller.refresh();
      if (!mounted) return;
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            (controller.selected != null || controller.pending.isNotEmpty)) {
          controller.refresh();
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _startupError =
              'Không thể khởi tạo dữ liệu. Vui lòng đăng nhập lại.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _controller?.refresh();
  }

  Future<void> _logout() async {
    if (_controller?.busy ?? false) return;
    final count = _controller?.pending.length ?? 0;
    if (count > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          icon: const Icon(Icons.cloud_upload_outlined),
          iconColor: AppColors.warning,
          title: const Text('Còn lượt chờ đồng bộ'),
          content: Text(
            '$count lượt vẫn được giữ trên máy và chỉ đồng bộ khi đăng nhập lại đúng tài khoản này.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Ở lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Đăng xuất'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    _timer?.cancel();
    await AuthRepositoryImpl().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return WorkspaceScaffold(
        title: 'Staff',
        user: widget.user,
        onLogout: _logout,
        body: StaffContent(
          children: [
            const StaffHeader(
              icon: Icons.assignment_ind_outlined,
              title: 'Giải được phân công',
            ),
            const SizedBox(height: 12),
            if (_startupError case final error?)
              StatusPanel(
                message: error,
                color: AppColors.error,
                icon: Icons.error_outline,
              )
            else
              const LinearProgressIndicator(),
          ],
        ),
      );
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selected = controller.selected;
        return PopScope(
          canPop: selected == null,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            // Menu đang mở thì nút quay lại của điện thoại chỉ đóng menu.
            final scaffold = _scaffold.currentState;
            if (scaffold != null && scaffold.isDrawerOpen) {
              scaffold.closeDrawer();
            } else {
              controller.clearSelection();
            }
          },
          child: WorkspaceScaffold(
            scaffoldKey: _scaffold,
            title: 'Staff',
            user: widget.user,
            tracking: widget.tracking,
            requireStaffCheckIn: true,
            onDutyChanged: (ready) {
              _staffCheckedIn = ready;
              if (ready) {
                controller.refresh();
              } else {
                controller.clearDutyData();
              }
            },
            assignments: controller.assignments,
            selectedEventId: selected?.eventId,
            page: _showKitSupport
                ? WorkspacePage.kitSupport
                : _showAthletes
                ? WorkspacePage.athletes
                : WorkspacePage.checkIn,
            onRefresh: controller.busy || controller.kitBusy != null
                ? null
                : controller.refresh,
            onChooseEvent:
                selected == null ||
                    controller.busy ||
                    controller.kitBusy != null
                ? null
                : controller.clearSelection,
            onLogout: controller.busy ? null : _logout,
            onOpenAthletes: () => setState(() {
              _showAthletes = true;
              _showKitSupport = false;
            }),
            onOpenRunnerCheckIn: () => setState(() {
              _showAthletes = false;
              _showKitSupport = false;
            }),
            onOpenKitSupport: () => setState(() => _showKitSupport = true),
            kitSupportCount: controller.entries
                .where(
                  (row) =>
                      row.kitNotReceivedReportedAt != null &&
                      row.data['kitSupportResolvedAtUtc'] == null,
                )
                .length,
            drawerNotices: [
              if (controller.pending.isNotEmpty)
                StatusPanel(
                  title: 'Chờ đồng bộ check-in',
                  message:
                      '${controller.pending.length} lượt chưa được máy chủ xác nhận. Tự đồng bộ khi kết nối lại.',
                  icon: Icons.cloud_upload_outlined,
                  color: AppColors.warning,
                  action: TextButton(
                    onPressed: controller.busy ? null : controller.refresh,
                    child: const Text('Đồng bộ ngay'),
                  ),
                ),
              for (final pending in controller.pending)
                if (pending.error case final error?)
                  StatusPanel(
                    title: 'BIB ${pending.bib} · ${pending.fullName}',
                    color: AppColors.error,
                    icon: Icons.error_outline,
                    message: error,
                  ),
            ],
            body: selected == null
                ? StaffEventSelectionScreen(controller: controller)
                : _showKitSupport
                ? KitSupportScreen(
                    key: ValueKey('kit-support:${selected.eventId}'),
                    assignment: selected,
                    controller: controller,
                  )
                : _showAthletes
                ? StaffAthletesScreen(
                    key: ValueKey('athletes:${selected.eventId}'),
                    assignment: selected,
                    controller: controller,
                  )
                : CheckInScreen(
                    key: ValueKey(selected.eventId),
                    controller: controller,
                  ),
          ),
        );
      },
    );
  }
}
