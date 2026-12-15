import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/workspace_scaffold.dart';
import '../../../authentication/data/repositories/auth_repository_impl.dart';
import '../../../authentication/domain/entities/user_entity.dart';
import '../../../authentication/presentation/screens/login_screen.dart';
import '../../../check_in/domain/check_in_models.dart';
import '../../../staff/data/staff_event_selection_store.dart';
import '../../../staff/domain/staff_assignment_schedule.dart';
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
  StaffAssignment? _selected;
  PhotoAnalytics? _stats;
  bool _loading = false;
  String? _error;
  String? _selectionNotice;
  StaffEventSelectionStore? _selectionStore;
  bool _selectionLoaded = false;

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
      if (selection != null) _selected = selection;
    });
    var assignmentsLoaded = selection != null;
    try {
      _selectionStore ??= StaffEventSelectionStore(
        await SharedPreferences.getInstance(),
        widget.user.id ?? widget.user.username,
      );
      if (!mounted) return;
      if (selection == null) {
        final assignments = sortStaffAssignments(
          await widget.remote.assignments(),
        );
        if (!mounted) return;
        assignmentsLoaded = true;
        final selectedId =
            _selected?.eventId ??
            (!_selectionLoaded ? _selectionStore!.eventId : null);
        setState(() {
          _assignments = assignments;
          _selected = selectedId == null
              ? (!_selectionLoaded ? assignments.firstOrNull : null)
              : assignments.where((a) => a.eventId == selectedId).firstOrNull;
          _selectionNotice = selectedId != null && _selected == null
              ? 'Giải đã chọn không còn được phân công. Vui lòng chọn lại trong menu.'
              : null;
        });
        _selectionLoaded = true;
        if (selectedId != null && _selected == null) {
          await _selectionStore!.clear();
        }
      }
      final eventId = _selected?.eventId;
      if (eventId != null) {
        _selectionNotice = null;
        await _selectionStore!.save(eventId);
        if (!mounted) return;
        _stats = await widget.remote.load(eventId);
      }
    } catch (error) {
      if (!assignmentsLoaded) {
        _selected = null;
        _assignments = [];
        _selectionLoaded = false;
      }
      _error = error is AppException
          ? error.message
          : 'Không tải được thống kê ảnh.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
    final stats = _stats;
    final selected = _selected;
    return WorkspaceScaffold(
      title: 'Photographer',
      accountName: widget.user.fullName ?? widget.user.username,
      positioningToken: widget.user.token,
      assignments: _assignments,
      selectedEventId: selected?.eventId,
      onRefresh: _loading ? null : _load,
      onSelect: _loading ? null : (assignment) => _load(selection: assignment),
      onLogout: _logout,
      body: StaffContent(
        children: [
          StaffHeader(
            icon: Icons.photo_camera_outlined,
            title: 'Thống kê ảnh',
            subtitle: selected == null
                ? null
                : '${selected.eventName}\n${staffAssignmentSchedule(selected)}',
          ),
          const SizedBox(height: 12),
          if (_loading)
            const LinearProgressIndicator()
          else if (_error != null)
            StatusPanel(
              message: _error!,
              color: AppColors.error,
              icon: Icons.error_outline,
              action: TextButton(
                onPressed: _load,
                child: const Text('Thử lại'),
              ),
            )
          else if (selected == null)
            StatusPanel(
              message:
                  _selectionNotice ??
                  (_assignments.isNotEmpty
                      ? 'Chọn giải được phân công trong menu để xem thống kê.'
                      : 'Chưa có phân công Photographer. Liên hệ ban tổ chức để được phân công chụp ảnh.'),
              icon: Icons.photo_camera_outlined,
            )
          else if (stats != null) ...[
            StaffSection(
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: AppColors.primaryLight,
                      foregroundColor: AppColors.primaryDark,
                      child: Icon(Icons.photo_library_outlined),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Tổng số ảnh',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${stats.total}',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _StatsCard(
              title: 'Trạng thái ảnh',
              rows: [
                for (final bucket in PhotoBucket.values)
                  (bucket.label, '${stats.count(bucket)}'),
              ],
            ),
            const SizedBox(height: 12),
            _StatsCard(
              title: 'Chất lượng OCR (ước lượng)',
              rows: [
                ('Số ảnh đã xử lý', '${stats.processed}'),
                for (final bucket in [
                  PhotoBucket.matched,
                  PhotoBucket.review,
                  PhotoBucket.discarded,
                ])
                  (
                    bucket.label,
                    '${stats.ocrRate(bucket).toStringAsFixed(1)}%',
                  ),
                (
                  'Độ chính xác ước tính',
                  '${stats.estimatedPrecision.toStringAsFixed(1)}%',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  final String title;
  final List<(String, String)> rows;

  const _StatsCard({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) => StaffSection(
    title: title,
    children: [
      for (final (index, (label, value)) in rows.indexed) ...[
        if (index > 0) const Divider(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(width: 12),
              StaffTag(value, color: AppColors.textPrimary),
            ],
          ),
        ),
      ],
    ],
  );
}
