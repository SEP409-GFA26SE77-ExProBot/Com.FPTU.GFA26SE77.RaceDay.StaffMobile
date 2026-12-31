import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/workspace_scaffold.dart';
import '../../../authentication/data/repositories/auth_repository_impl.dart';
import '../../../authentication/domain/entities/user_entity.dart';
import '../../../authentication/presentation/screens/login_screen.dart';
import '../../../check_in/domain/check_in_models.dart';
import '../../../staff/domain/staff_assignment_schedule.dart';
import '../../../staff/presentation/screens/staff_event_selection_screen.dart';
import '../../data/datasources/photo_analytics_remote_data_source.dart';
import '../../domain/photo_analytics.dart';

class PhotoAnalyticsScreen extends StatefulWidget {
  final UserEntity user;
  final PhotoAnalyticsRemoteDataSource remote;

  const PhotoAnalyticsScreen({
    super.key,
    required this.user,
    required this.remote,
  });

  @override
  State<PhotoAnalyticsScreen> createState() => _PhotoAnalyticsScreenState();
}

class _PhotoAnalyticsScreenState extends State<PhotoAnalyticsScreen>
    with WidgetsBindingObserver {
  List<StaffAssignment> _assignments = [];
  final _scaffold = GlobalKey<ScaffoldState>();
  StaffAssignment? _selected;
  PhotoAnalytics? _stats;
  bool _loading = false;
  String? _error;
  String? _selectionNotice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load({StaffAssignment? selection}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _stats = null;
      _selectionNotice = null;
      if (selection != null) _selected = selection;
    });
    var assignmentsLoaded = selection != null;
    try {
      if (selection == null) {
        final assignments = sortStaffAssignments(
          (await widget.remote.assignments()).where(
            (assignment) => staffAssignmentPhase(assignment) != 'past',
          ),
        );
        if (!mounted) return;
        assignmentsLoaded = true;
        final selectedId = _selected?.eventId;
        setState(() {
          _assignments = assignments;
          if (selectedId != null) {
            _selected = assignments
                .where((a) => a.eventId == selectedId)
                .firstOrNull;
            if (_selected == null) {
              _selectionNotice =
                  'Giải đã chọn đã kết thúc hoặc bạn không còn được phân công. Vui lòng chọn giải khác.';
            }
          }
        });
      }
      final eventId = _selected?.eventId;
      if (eventId != null) {
        _stats = await widget.remote.load(eventId);
      }
    } catch (error) {
      if (!assignmentsLoaded) {
        _selected = null;
        _assignments = [];
      }
      _error = error is AppException
          ? error.message
          : 'Không tải được thống kê ảnh.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _clearSelection() {
    if (_loading) return;
    setState(() {
      _selected = null;
      _stats = null;
      _error = null;
    });
  }

  Future<void> _logout() async {
    await AuthRepositoryImpl().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    void select(StaffAssignment assignment) => _load(selection: assignment);
    return PopScope(
      canPop: selected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Menu đang mở thì nút quay lại của điện thoại chỉ đóng menu.
        final scaffold = _scaffold.currentState;
        if (scaffold != null && scaffold.isDrawerOpen) {
          scaffold.closeDrawer();
        } else {
          _clearSelection();
        }
      },
      child: WorkspaceScaffold(
        scaffoldKey: _scaffold,
        title: 'Photographer',
        user: widget.user,
        assignments: _assignments,
        selectedEventId: selected?.eventId,
        onRefresh: _loading ? null : _load,
        onChooseEvent: selected == null || _loading ? null : _clearSelection,
        onLogout: _logout,
        body: selected == null
            ? StaffEventSelection(
                assignments: _assignments,
                busy: _loading,
                error: _error,
                selectionNotice: _selectionNotice,
                subtitle: 'Chọn giải để xem thống kê ảnh.',
                emptyMessage:
                    'Chưa có phân công Photographer. Liên hệ ban tổ chức để được phân công chụp ảnh.',
                buttonLabel: 'Xem thống kê',
                buttonIcon: Icons.photo_camera_outlined,
                onRefresh: _load,
                onRetry: _load,
                onSelect: select,
              )
            : _buildAnalytics(selected),
      ),
    );
  }

  Widget _buildAnalytics(StaffAssignment selected) {
    final stats = _stats;
    return StaffContent(
      children: [
        StaffHeader(
          icon: Icons.photo_camera_outlined,
          title: 'Thống kê ảnh',
          subtitle:
              '${selected.eventName}\n${staffAssignmentSchedule(selected)}',
        ),
        const SizedBox(height: 12),
        if (_loading)
          const LinearProgressIndicator()
        else if (_error != null)
          StatusPanel(
            message: _error!,
            color: AppColors.error,
            icon: Icons.error_outline,
            action: TextButton(onPressed: _load, child: const Text('Thử lại')),
          )
        else if (stats != null) ...[
          StaffSection(
            children: [
              const Text(
                'Tổng số ảnh',
                style: TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 2),
              Text(
                '${stats.total}',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _StatsCard(
            title: 'Trạng thái ảnh',
            rows: [
              for (final bucket in PhotoBucket.values)
                (bucket.label, '${stats.count(bucket)}', _bucketColor(bucket)),
            ],
          ),
          const SizedBox(height: 12),
          _StatsCard(
            title: 'Chất lượng OCR (ước lượng)',
            rows: [
              ('Số ảnh đã xử lý', '${stats.processed}', null),
              for (final bucket in [
                PhotoBucket.matched,
                PhotoBucket.review,
                PhotoBucket.discarded,
              ])
                (
                  bucket.label,
                  '${stats.ocrRate(bucket).toStringAsFixed(1)}%',
                  _bucketColor(bucket),
                ),
              (
                'Độ chính xác ước tính',
                '${stats.estimatedPrecision.toStringAsFixed(1)}%',
                null,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Color _bucketColor(PhotoBucket bucket) => switch (bucket) {
  PhotoBucket.pending => AppColors.textHint,
  PhotoBucket.queue => AppColors.dataAmber,
  PhotoBucket.matched => AppColors.dataBlue,
  PhotoBucket.ready => AppColors.dataPurple,
  PhotoBucket.published => AppColors.success,
  PhotoBucket.review => AppColors.dataPink,
  PhotoBucket.discarded => AppColors.error,
};

class _StatsCard extends StatelessWidget {
  final String title;
  final List<(String, String, Color?)> rows;

  const _StatsCard({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) => StaffSection(
    title: title,
    children: [
      for (final (index, (label, value, color)) in rows.indexed) ...[
        if (index > 0) const Divider(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              if (color != null) ...[
                StaffDot(color),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}
