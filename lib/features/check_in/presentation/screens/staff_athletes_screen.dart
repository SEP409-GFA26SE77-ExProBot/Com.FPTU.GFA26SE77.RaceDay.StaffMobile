import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../data/datasources/check_in_remote_data_source.dart';
import '../../domain/check_in_models.dart';
import '../../domain/staff_athlete.dart';
import '../controller/check_in_controller.dart';
import 'staff_athlete_profile.dart';

class StaffAthletesScreen extends StatefulWidget {
  final StaffAssignment assignment;
  final CheckInController controller;
  final CheckInRemoteDataSource? remote;
  const StaffAthletesScreen({
    super.key,
    required this.assignment,
    required this.controller,
    this.remote,
  });
  @override
  State<StaffAthletesScreen> createState() => _StaffAthletesScreenState();
}

class _StaffAthletesScreenState extends State<StaffAthletesScreen> {
  static const pageSize = 20;
  late final remote = widget.remote ?? CheckInRemoteDataSource();
  final query = TextEditingController(), scroll = ScrollController();
  List<StaffAthlete> rows = [];
  String distance = '', checkIn = 'all';
  int page = 1;
  bool loading = false, wasRefreshing = false;
  String? error;
  bool get valid =>
      widget.controller.canOperate &&
      widget.controller.selected?.eventId == widget.assignment.eventId;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_contextChanged);
    _load();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_contextChanged);
    query.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _contextChanged() {
    if (!valid) {
      setState(() => rows = []);
    } else if (widget.controller.busy) {
      wasRefreshing = true;
    } else if (wasRefreshing) {
      wasRefreshing = false;
      _load();
    }
  }

  Future<void> _load() async {
    if (loading || !valid) return;
    setState(() {
      loading = true;
      error = null;
      rows = [];
    });
    try {
      final result = await remote.athletes(widget.assignment.eventId);
      if (!mounted || !valid) return;
      setState(() {
        rows = result;
        if (!rows.any((r) => r.distanceId == distance)) distance = '';
      });
    } catch (e) {
      if (mounted && valid) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _go(int next) {
    setState(() => page = next);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void _profile(StaffAthlete athlete) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 640,
          height: MediaQuery.sizeOf(context).height * .85,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Hồ sơ VĐV',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng hồ sơ',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (_, _) => valid
                      ? StaffAthleteProfile(
                          athlete: athlete,
                          eventId: widget.assignment.eventId,
                          remote: remote,
                        )
                      : const Padding(
                          padding: EdgeInsets.all(16),
                          child: StatusPanel(
                            message:
                                'Phân công hoặc giải đang chọn đã thay đổi. Vui lòng đóng hồ sơ.',
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!valid) {
      return const StatusPanel(
        message: 'Chọn lại giải được phân công để xem danh sách VĐV.',
      );
    }
    final distances = {for (final r in rows) r.distanceId: r.distance};
    final filtered = filterStaffAthletes(
      rows,
      query: query.text,
      distanceId: distance,
      checkIn: checkIn,
    );
    final pages = (filtered.length / pageSize).ceil();
    final current = pages == 0 ? 1 : page.clamp(1, pages);
    final shown = filtered.skip((current - 1) * pageSize).take(pageSize);
    return RefreshIndicator(
      onRefresh: _load,
      child: StaffContent(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          StaffHeader(
            icon: Icons.groups_outlined,
            title: 'Danh sách VĐV',
            subtitle: widget.assignment.eventName,
          ),
          const SizedBox(height: 12),
          StaffSection(
            title: 'Tra cứu vận động viên',
            children: [
              TextField(
                controller: query,
                onChanged: (_) => setState(() => page = 1),
                decoration: const InputDecoration(
                  labelText: 'Tìm theo BIB hoặc họ tên',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey((distance, loading)),
                initialValue: distances.containsKey(distance) ? distance : '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Cự ly'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Tất cả cự ly'),
                  ),
                  for (final d in distances.entries)
                    DropdownMenuItem(value: d.key, child: Text(d.value)),
                ],
                onChanged: (v) => setState(() {
                  distance = v ?? '';
                  page = 1;
                }),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final entry in const {
                    'all': 'Tất cả',
                    'in': 'Đã check-in',
                    'out': 'Chưa check-in',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: checkIn == entry.key,
                      onSelected: (_) => setState(() {
                        checkIn = entry.key;
                        page = 1;
                      }),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: loading ? null : _load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Làm mới danh sách'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      query.clear();
                      distance = '';
                      checkIn = 'all';
                      page = 1;
                    }),
                    child: const Text('Xóa bộ lọc'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            StatusPanel(
              message: error!,
              icon: Icons.error_outline,
              color: AppColors.error,
              action: TextButton(
                onPressed: _load,
                child: const Text('Thử lại'),
              ),
            ),
          if (!loading && error == null) ...[
            Text(
              '${filtered.length} / ${rows.length} VĐV',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Không có VĐV phù hợp.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            for (final athlete in shown)
              Card(
                margin: const EdgeInsets.only(top: 8),
                child: ListTile(
                  key: ValueKey('athlete:${athlete.id}'),
                  title: Row(
                    spacing: 10,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 82),
                        child: StaffBib(athlete.bib),
                      ),
                      Expanded(
                        child: Text(
                          athlete.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(athlete.distance),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          StaffTag(
                            staffAthleteStatus(athlete.status),
                            color: AppColors.textSecondary,
                          ),
                          StaffTag(
                            athlete.checkedIn ? 'Đã check-in' : 'Chưa check-in',
                            color: athlete.checkedIn
                                ? AppColors.success
                                : AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ],
                  ),
                  onTap: () => _profile(athlete),
                  trailing: IconButton(
                    tooltip: 'Hồ sơ và liên hệ khẩn cấp',
                    icon: const Icon(Icons.contact_emergency_outlined),
                    onPressed: athlete.canLookup
                        ? () => _profile(athlete)
                        : null,
                  ),
                ),
              ),
            if (filtered.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Trang trước',
                    onPressed: current > 1 ? () => _go(current - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Trang $current / $pages'),
                  IconButton(
                    tooltip: 'Trang sau',
                    onPressed: current < pages ? () => _go(current + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
