import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../features/authentication/domain/entities/user_entity.dart';
import '../../features/check_in/domain/check_in_models.dart';
import '../../features/check_in/domain/staff_assignment_order.dart';
import '../../features/staff/domain/staff_assignment_schedule.dart'
    show staffAssignmentSchedule;
import '../../features/staff/presentation/screens/staff_profile_screen.dart';
import '../../features/positioning/presentation/position_tracking.dart';
import '../../features/positioning/presentation/staff_check_in_scan_screen.dart';
import '../../features/positioning/presentation/staff_report_screen.dart';
import 'brand_logo.dart';
import 'staff_layout.dart';
import 'status_panel.dart';

class WorkspaceScaffold extends StatefulWidget {
  final String title;
  final UserEntity user;
  final List<StaffAssignment> assignments;
  final String? selectedEventId;
  final ValueChanged<StaffAssignment>? onSelect;
  final VoidCallback? onRefresh;
  final VoidCallback? onChooseEvent;
  final VoidCallback? onOpenAthletes, onOpenRunnerCheckIn;
  final VoidCallback? onLogout;
  final List<Widget> drawerNotices;
  final Widget body;

  const WorkspaceScaffold({
    super.key,
    required this.title,
    required this.user,
    required this.body,
    required this.onLogout,
    this.assignments = const [],
    this.selectedEventId,
    this.onSelect,
    this.onRefresh,
    this.onChooseEvent,
    this.onOpenAthletes,
    this.onOpenRunnerCheckIn,
    this.drawerNotices = const [],
  });

  @override
  State<WorkspaceScaffold> createState() => _WorkspaceScaffoldState();
}

class _WorkspaceScaffoldState extends State<WorkspaceScaffold>
    with WidgetsBindingObserver {
  late final PositionTracking _tracking;

  @override
  void initState() {
    super.initState();
    _tracking = PositionTracking(widget.user.token);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null) _tracking.lifecycle(lifecycle);
    _selectTrackingEvent();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(WorkspaceScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selectTrackingEvent();
  }

  /// A user can hold several assignments at one event; GPS is shared when any
  /// of them is a photographer or the broom wagon.
  void _selectTrackingEvent() => _tracking.selectEvent(
    widget.selectedEventId,
    sendsGps: widget.assignments.any(
      (assignment) =>
          assignment.eventId == widget.selectedEventId && assignment.sendsGps,
    ),
  );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _tracking.lifecycle(state);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tracking.dispose();
    super.dispose();
  }

  StaffAssignment? get _selected => widget.assignments
      .where((assignment) => assignment.eventId == widget.selectedEventId)
      .firstOrNull;

  /// Giải được nhóm theo Đang diễn ra → Sắp tới → Đã qua (đã sắp xếp sẵn khi tải).
  List<({StaffAssignmentPhase phase, List<StaffAssignment> items})>
  _phaseGroups() {
    final today = vietnamToday();
    final assignments = sortStaffAssignments(widget.assignments, today);
    return [
      for (final phase in StaffAssignmentPhase.values)
        (
          phase: phase,
          items: assignments
              .where((a) => assignmentPhase(a, today) == phase)
              .toList(),
        ),
    ].where((group) => group.items.isNotEmpty).toList();
  }

  static Widget? _assignmentSubtitle(StaffAssignment assignment) {
    final parts = [
      staffAssignmentSchedule(assignment),
      assignment.stationLabel?.trim() ?? '',
    ].where((part) => part.isNotEmpty);
    return parts.isEmpty ? null : Text(parts.join(' · '));
  }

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
                    color: const Color(0xFF166534),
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
      borderRadius: BorderRadius.circular(16),
      child: StatusPanel(message: message, icon: icon, color: color),
    ),
  );

  /// Turning Check-in on opens the QR scanner; GPS starts only after the
  /// organizer's code is accepted.
  Future<void> _toggleCheckIn(bool enabled) async {
    if (!enabled) {
      _tracking.checkOut();
      return;
    }
    final eventId = widget.selectedEventId;
    if (eventId == null) return;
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
    if (widget.selectedEventId == null) return;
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      leading: widget.onChooseEvent == null
          ? null
          : IconButton(
              tooltip: 'Chọn giải',
              onPressed: widget.onChooseEvent,
              icon: const Icon(Icons.arrow_back),
            ),
      centerTitle: false,
      titleSpacing: 8,
      title: Builder(
        builder: (context) => Tooltip(
          message: 'Mở menu RaceDay',
          child: TextButton(
            onPressed: Scaffold.of(context).openDrawer,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_rounded, color: AppColors.textSecondary),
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
        IconButton(
          tooltip: 'Báo cáo sự cố',
          onPressed: widget.selectedEventId == null ? null : _openReport,
          icon: const Icon(Icons.report_outlined),
        ),
        IconButton(
          tooltip: 'Làm mới',
          onPressed: widget.onRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    drawer: Drawer(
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
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Thông tin nhân sự'),
                  subtitle: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.user.fullName ?? widget.user.username),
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
              if (widget.assignments.isNotEmpty)
                StaffSection(
                  title: 'Đổi giải',
                  children: [
                    for (final group in _phaseGroups()) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                        child: Text(
                          '${group.phase.label} (${group.items.length})',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      for (final assignment in group.items)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          leading: Icon(
                            assignment.eventId == widget.selectedEventId
                                ? Icons.check_circle_outline
                                : Icons.event_outlined,
                          ),
                          title: Text(assignment.eventName),
                          subtitle: _assignmentSubtitle(assignment),
                          selected:
                              assignment.eventId == widget.selectedEventId,
                          selectedTileColor: AppColors.primaryLight,
                          onTap: widget.onSelect == null
                              ? null
                              : () {
                                  Scaffold.of(context).closeDrawer();
                                  if (assignment.eventId !=
                                      widget.selectedEventId) {
                                    widget.onSelect!(assignment);
                                  }
                                },
                        ),
                    ],
                  ],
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
                        title: const Text('Danh sách VĐV'),
                        enabled: widget.selectedEventId != null,
                        onTap: widget.selectedEventId == null
                            ? null
                            : () {
                                Scaffold.of(context).closeDrawer();
                                widget.onOpenAthletes!();
                              },
                      ),
                      ListTile(
                        leading: const Icon(Icons.qr_code_scanner),
                        title: const Text('Check-in runner'),
                        enabled:
                            widget.selectedEventId != null &&
                            widget.onOpenRunnerCheckIn != null,
                        onTap: widget.selectedEventId == null
                            ? null
                            : () {
                                Scaffold.of(context).closeDrawer();
                                widget.onOpenRunnerCheckIn?.call();
                              },
                      ),
                    ],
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
                        value: _tracking.enabled,
                        onChanged:
                            widget.selectedEventId == null ||
                                _tracking.requesting
                            ? null
                            : (enabled) => _toggleCheckIn(enabled),
                      ),
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.report_outlined),
                      title: const Text('Báo cáo'),
                      subtitle: const Text('Gửi sự cố tới Ban tổ chức.'),
                      enabled: widget.selectedEventId != null,
                      onTap: () {
                        Scaffold.of(context).closeDrawer();
                        _openReport();
                      },
                    ),
                  ],
                ),
              ),
              for (final notice in widget.drawerNotices)
                Padding(padding: const EdgeInsets.only(top: 12), child: notice),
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
        Positioned.fill(child: widget.body),
        Positioned(top: 0, left: 0, right: 0, child: _trackingNotices()),
      ],
    ),
  );
}
