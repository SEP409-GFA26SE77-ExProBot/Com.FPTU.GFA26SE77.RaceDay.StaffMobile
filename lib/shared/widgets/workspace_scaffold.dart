import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../features/authentication/domain/entities/user_entity.dart';
import '../../features/check_in/domain/check_in_models.dart';
import '../../features/staff/domain/staff_assignment_schedule.dart'
    show staffAssignmentSchedule;
import '../../features/staff/presentation/screens/staff_profile_screen.dart';
import '../../features/positioning/presentation/position_tracking.dart';
import '../../features/positioning/presentation/staff_check_in_scan_screen.dart';
import '../../features/positioning/presentation/staff_report_screen.dart';
import 'brand_logo.dart';
import 'staff_layout.dart';
import 'status_panel.dart';

/// Trang nghiệp vụ đang mở, được tô sáng trong menu RaceDay.
enum WorkspacePage { checkIn, athletes, kitSupport }

class WorkspaceScaffold extends StatefulWidget {
  final String title;
  final UserEntity user;
  final List<StaffAssignment> assignments;
  final String? selectedEventId;
  final WorkspacePage? page;
  final VoidCallback? onRefresh;
  final VoidCallback? onChooseEvent;
  final VoidCallback? onOpenAthletes, onOpenRunnerCheckIn;
  final VoidCallback? onOpenKitSupport;
  final int kitSupportCount;
  final VoidCallback? onLogout;
  final List<Widget> drawerNotices;
  final Widget body;
  final bool requireStaffCheckIn;
  final ValueChanged<bool>? onDutyChanged;
  final PositionTracking? tracking;
  final GlobalKey<ScaffoldState>? scaffoldKey;

  const WorkspaceScaffold({
    super.key,
    required this.title,
    required this.user,
    required this.body,
    required this.onLogout,
    this.assignments = const [],
    this.selectedEventId,
    this.page,
    this.onRefresh,
    this.onChooseEvent,
    this.onOpenAthletes,
    this.onOpenRunnerCheckIn,
    this.onOpenKitSupport,
    this.kitSupportCount = 0,
    this.drawerNotices = const [],
    this.requireStaffCheckIn = false,
    this.onDutyChanged,
    this.tracking,
    this.scaffoldKey,
  });

  @override
  State<WorkspaceScaffold> createState() => _WorkspaceScaffoldState();
}

class _WorkspaceScaffoldState extends State<WorkspaceScaffold>
    with WidgetsBindingObserver {
  late final PositionTracking _tracking;
  Timer? _dutyTimer;
  bool _lastDuty = false;

  @override
  void initState() {
    super.initState();
    _tracking = widget.tracking ?? PositionTracking(widget.user.token);
    _tracking.addListener(_dutyChanged);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null) _tracking.lifecycle(lifecycle);
    _selectTrackingEvent();
    _dutyTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _tracking.refreshDuty(),
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(WorkspaceScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selectTrackingEvent();
  }

  /// A user can hold several assignments at one event; GPS is shared when any
  /// of them is a photographer or the broom wagon.
  void _selectTrackingEvent() {
    final changed = _tracking.eventId != widget.selectedEventId;
    _tracking.selectEvent(
      widget.selectedEventId,
      sendsGps: widget.assignments.any(
        (assignment) =>
            assignment.eventId == widget.selectedEventId && assignment.sendsGps,
      ),
    );
    if (changed) {
      _dutyChanged();
      unawaited(_tracking.refreshDuty());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _tracking.lifecycle(state);
    if (state == AppLifecycleState.resumed) unawaited(_tracking.refreshDuty());
  }

  void _dutyChanged() {
    final ready = _tracking.checkedIn && !_tracking.checkoutPending;
    if (_lastDuty == ready) return;
    _lastDuty = ready;
    final eventId = widget.selectedEventId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.selectedEventId == eventId) {
        if (!ready) {
          final owner = ModalRoute.of(context);
          if (owner != null) {
            Navigator.of(context).popUntil((route) => route == owner);
          }
        }
        widget.onDutyChanged?.call(ready);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dutyTimer?.cancel();
    _tracking.removeListener(_dutyChanged);
    _tracking.dispose();
    super.dispose();
  }

  bool _isOpen(WorkspacePage page) =>
      _tracking.checkedIn && widget.page == page;

  StaffAssignment? get _selected => widget.assignments
      .where((assignment) => assignment.eventId == widget.selectedEventId)
      .firstOrNull;

  Widget _eventHeader() {
    final selected = _selected;
    return StaffHeader(
      icon: Icons.event_outlined,
      title: selected?.eventName ?? 'Chưa chọn giải',
      subtitle: selected == null ? null : staffAssignmentSchedule(selected),
    );
  }

  Widget _trackingNotices() => ListenableBuilder(
    listenable: _tracking,
    builder: (context, _) {
      final checkpoint = _tracking.broomArrival;
      if (!_tracking.outsideZone && checkpoint == null) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                if (_tracking.outsideZone)
                  _trackingNotice(
                    message:
                        'Bạn đang ở ngoài vùng hoạt động được phân công. '
                        'Hãy quay lại vùng của mình.',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.error,
                  ),
                if (_tracking.outsideZone && checkpoint != null)
                  const SizedBox(height: 8),
                if (checkpoint != null)
                  _trackingNotice(
                    message: 'Đã tới checkpoint $checkpoint',
                    icon: Icons.flag_outlined,
                    color: AppColors.success,
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _trackingNotice({
    required String message,
    required IconData icon,
    required Color color,
  }) => Semantics(
    liveRegion: true,
    child: Material(
      color: AppColors.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: StatusPanel(message: message, icon: icon, color: color),
    ),
  );

  /// Turning Check-in on opens the QR scanner; GPS starts only after the
  /// organizer's code is accepted.
  Future<void> _toggleCheckIn(bool enabled) async {
    if (!enabled) {
      await _tracking.checkOut();
      return;
    }
    final eventId = widget.selectedEventId;
    if (eventId == null || _tracking.checkoutPending) return;
    final eventName = widget.assignments
        .where((assignment) => assignment.eventId == eventId)
        .map((assignment) => assignment.eventName)
        .firstOrNull;
    final checkedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StaffCheckInScanScreen(
          eventName: eventName ?? 'Check-in nhân sự',
          onCode: _tracking.checkIn,
        ),
      ),
    );
    if (checkedIn != true || !mounted) return;
    if (widget.selectedEventId != eventId) return;
    await _tracking.start();
  }

  Future<void> _openReport() async {
    if (widget.selectedEventId == null || !_tracking.checkedIn) return;
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StaffReportScreen(
          eventName: _selected?.eventName ?? 'Báo cáo sự cố',
          onSubmit: _tracking.submitReport,
        ),
      ),
    );
    if (sent != true || !mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Đã gửi báo cáo tới Ban tổ chức.')),
    );
  }

  void _openProfile() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            StaffProfileScreen(user: widget.user, assignment: _selected),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _tracking,
    builder: (context, _) => Scaffold(
      key: widget.scaffoldKey,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        titleSpacing: 8,
        title: widget.selectedEventId == null
            ? const FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: BrandLogo(),
              )
            : Builder(
                builder: (context) => Tooltip(
                  message: 'Mở menu RaceDay',
                  child: TextButton(
                    onPressed: Scaffold.of(context).openDrawer,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.menu_rounded,
                          size: 24,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: BrandLogo(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        actions: [
          if (widget.selectedEventId == null) ...[
            IconButton(
              tooltip: 'Thông tin nhân sự',
              onPressed: _openProfile,
              icon: const Icon(Icons.badge_outlined),
            ),
            IconButton(
              tooltip: 'Đăng xuất',
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout),
            ),
          ] else
            IconButton(
              tooltip: 'Báo cáo sự cố',
              onPressed: _tracking.checkedIn ? _openReport : null,
              icon: const Icon(Icons.report_outlined),
            ),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: widget.onRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      drawer: widget.selectedEventId == null
          ? null
          : Drawer(
              child: SafeArea(
                child: Builder(
                  builder: (context) => ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      _eventHeader(),
                      const SizedBox(height: 12),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: const Icon(Icons.arrow_back),
                          title: const Text('Chọn giải khác'),
                          enabled: widget.onChooseEvent != null,
                          onTap: () {
                            Scaffold.of(context).closeDrawer();
                            widget.onChooseEvent?.call();
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: const Icon(Icons.badge_outlined),
                          title: const Text('Thông tin nhân sự'),
                          subtitle: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.user.fullName ?? widget.user.username,
                              ),
                              Text(_selected?.roleLabel ?? widget.title),
                            ],
                          ),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Scaffold.of(context).closeDrawer();
                            _openProfile();
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.onOpenAthletes != null) ...[
                              ListTile(
                                leading: const Icon(Icons.groups_outlined),
                                selected: _isOpen(WorkspacePage.athletes),
                                title: const Text('Danh sách VĐV'),
                                enabled: _tracking.checkedIn,
                                onTap: !_tracking.checkedIn
                                    ? null
                                    : () {
                                        Scaffold.of(context).closeDrawer();
                                        widget.onOpenAthletes!();
                                      },
                              ),
                              ListTile(
                                leading: const Icon(Icons.qr_code_scanner),
                                selected: _isOpen(WorkspacePage.checkIn),
                                title: const Text('Check-in runner'),
                                enabled:
                                    _tracking.checkedIn &&
                                    widget.onOpenRunnerCheckIn != null,
                                onTap: !_tracking.checkedIn
                                    ? null
                                    : () {
                                        Scaffold.of(context).closeDrawer();
                                        widget.onOpenRunnerCheckIn?.call();
                                      },
                              ),
                            ],
                            if (widget.onOpenKitSupport != null)
                              ListTile(
                                leading: const Icon(Icons.inventory_2_outlined),
                                selected: _isOpen(WorkspacePage.kitSupport),
                                title: Text(
                                  'Hỗ trợ kit (${widget.kitSupportCount})',
                                ),
                                enabled: _tracking.checkedIn,
                                onTap: !_tracking.checkedIn
                                    ? null
                                    : () {
                                        Scaffold.of(context).closeDrawer();
                                        widget.onOpenKitSupport!();
                                      },
                              ),
                            const Divider(height: 1, indent: 16, endIndent: 16),
                            ListenableBuilder(
                              listenable: _tracking,
                              builder: (context, _) => SwitchListTile(
                                secondary: const Icon(Icons.my_location),
                                title: const Text('Check-in'),
                                subtitle: Text(
                                  widget.selectedEventId == null
                                      ? 'Chọn giải để check-in.'
                                      : _tracking.status ??
                                            (_tracking.requesting
                                                ? 'Đang xin quyền vị trí…'
                                                : _tracking.enabled
                                                ? 'Đang lấy vị trí GPS…'
                                                : _tracking.sendsGps
                                                ? 'Quét QR của BTC để check-in và chia sẻ vị trí.'
                                                : 'Quét QR của BTC để check-in.'),
                                ),
                                value: _tracking.checkedIn,
                                onChanged:
                                    widget.selectedEventId == null ||
                                        _tracking.requesting ||
                                        _tracking.checkoutPending
                                    ? null
                                    : (enabled) => _toggleCheckIn(enabled),
                              ),
                            ),
                            const Divider(height: 1, indent: 16, endIndent: 16),
                            ListTile(
                              leading: const Icon(Icons.report_outlined),
                              title: const Text('Báo cáo'),
                              subtitle: const Text(
                                'Gửi sự cố tới Ban tổ chức.',
                              ),
                              enabled: _tracking.checkedIn,
                              onTap: !_tracking.checkedIn
                                  ? null
                                  : () {
                                      Scaffold.of(context).closeDrawer();
                                      _openReport();
                                    },
                            ),
                          ],
                        ),
                      ),
                      for (final notice in widget.drawerNotices)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: notice,
                        ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.logout),
                        label: const Text('Đăng xuất'),
                        onPressed: widget.onLogout == null
                            ? null
                            : () {
                                Scaffold.of(context).closeDrawer();
                                widget.onLogout!();
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ),
      body: Stack(
        children: [
          Positioned.fill(
            child:
                widget.selectedEventId != null &&
                    widget.requireStaffCheckIn &&
                    !_tracking.checkedIn
                ? _dutyGate()
                : Column(
                    children: [
                      if (widget.selectedEventId != null &&
                          !_tracking.checkedIn)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: StatusPanel(
                            message:
                                _tracking.status ??
                                'Điểm danh nhân sự trước khi sử dụng nghiệp vụ của giải.',
                            icon: Icons.badge_outlined,
                            color: AppColors.warning,
                            action: TextButton(
                              onPressed: _tracking.checkoutPending
                                  ? _tracking.checkOut
                                  : () => _toggleCheckIn(true),
                              child: Text(
                                _tracking.checkoutPending
                                    ? 'Thử tắt check-in lại'
                                    : 'Quét QR của BTC',
                              ),
                            ),
                          ),
                        ),
                      Expanded(child: widget.body),
                    ],
                  ),
          ),
          Positioned(top: 0, left: 0, right: 0, child: _trackingNotices()),
        ],
      ),
    ),
  );

  Widget _dutyGate() => StaffContent(
    children: [
      _eventHeader(),
      const SizedBox(height: 16),
      StatusPanel(
        title: 'Check-in nhân sự',
        message:
            _tracking.status ?? 'Bạn cần check-in nhân sự để bắt đầu làm việc.',
        icon: Icons.badge_outlined,
        color: AppColors.warning,
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _tracking.requesting
            ? null
            : () => _tracking.checkoutPending
                  ? _tracking.checkOut()
                  : _toggleCheckIn(true),
        icon: const Icon(Icons.qr_code_scanner),
        label: Text(
          _tracking.checkoutPending
              ? 'Thử tắt check-in lại'
              : 'Quét QR của BTC',
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _tracking.refreshDuty,
        icon: const Icon(Icons.refresh),
        label: const Text('Kiểm tra điểm danh'),
      ),
      const SizedBox(height: 16),
      const Text(
        'Mở QR tại Quản lý nhân sự trên màn hình của BTC. Điểm danh xong mới dùng được nghiệp vụ của giải.',
        style: TextStyle(color: AppColors.textSecondary),
      ),
    ],
  );
}
