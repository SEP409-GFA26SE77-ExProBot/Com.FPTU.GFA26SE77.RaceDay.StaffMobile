import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../domain/check_in_models.dart';
import '../controller/check_in_controller.dart';
import 'qr_scanner_screen.dart';

enum EntryFilter { all, checkedIn, waiting, noKit, pending }

class CheckInScreen extends StatefulWidget {
  final CheckInController controller;
  const CheckInScreen({super.key, required this.controller});
  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _bib = TextEditingController();
  final _search = TextEditingController();
  EntryFilter _filter = EntryFilter.all;
  bool _scanning = false;
  bool _byIdNumber = false;
  bool _proxy = false;
  final _proxyName = TextEditingController();
  final _proxyId = TextEditingController();
  final _reason = TextEditingController();
  CheckInController get c => widget.controller;

  @override
  void dispose() {
    _bib.dispose();
    _search.dispose();
    _proxyName.dispose();
    _proxyId.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final assignment = c.selected;
    if (assignment == null || c.busy || _scanning) return;
    setState(() => _scanning = true);
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => QrScannerScreen(eventName: assignment.eventName),
      ),
    );
    if (!mounted) return;
    // A camera permission dialog can trigger a concurrent resume refresh.
    while (c.busy && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    if (raw != null && c.selected?.eventId == assignment.eventId) {
      await c.submit(
        raw,
        fromQr: true,
        proxyName: _proxy ? _proxyName.text : null,
        proxyIdNumber: _proxy ? _proxyId.text : null,
      );
    }
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _manual() async {
    FocusScope.of(context).unfocus();
    await c.submit(
      _bib.text,
      fromQr: false,
      byIdNumber: _byIdNumber,
      proxyName: _proxy ? _proxyName.text : null,
      proxyIdNumber: _proxy ? _proxyId.text : null,
    );
  }

  Future<void> _verify() async {
    final result = await c.verify();
    if (mounted && result != null) {
      _bib.clear();
      _clearProxy();
    }
  }

  void _clearProxy() => setState(() {
    _proxy = false;
    _proxyName.clear();
    _proxyId.clear();
    _reason.clear();
  });

  Future<void> _submitOutsideWindow() async {
    FocusScope.of(context).unfocus();
    final result = await c.submitOutsideWindow(_reason.text);
    if (mounted && result != null) {
      _bib.clear();
      _clearProxy();
    }
  }

  Widget _outsideWindowCard(String message) => StaffSection(
    title: 'Phát kit ngoài giờ',
    children: [
      StatusPanel(message: message, icon: Icons.warning_amber_outlined),
      const SizedBox(height: 10),
      TextField(
        controller: _reason,
        enabled: !c.busy,
        maxLength: 500,
        minLines: 2,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Lý do phát kit ngoài giờ',
          hintText: 'VD: Runner ở tỉnh xa, BTC đồng ý phát sớm',
        ),
      ),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        children: [
          TextButton(
            onPressed: c.busy
                ? null
                : () {
                    _reason.clear();
                    c.cancelOutsideWindow();
                  },
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: c.busy ? null : _submitOutsideWindow,
            child: const Text('Vẫn phát kit'),
          ),
        ],
      ),
    ],
  );

  String _time(DateTime? date) => date == null
      ? '—'
      : DateFormat('HH:mm · dd/MM/yyyy').format(date.toLocal());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final assignment = c.selected;
      final pending = c.pending
          .where((p) => p.eventId == assignment?.eventId)
          .toList();
      final byId = {for (final p in pending) p.registrationId: p};
      final confirmed = c.entries.where((e) => e.checkedIn).length;
      final query = _search.text.trim().toLowerCase();
      final entries = c.entries.where((row) {
        final queued = byId[row.registrationId];
        final matchesFilter = switch (_filter) {
          EntryFilter.all => true,
          EntryFilter.checkedIn => row.checkedIn,
          EntryFilter.waiting => !row.checkedIn && queued == null,
          EntryFilter.noKit => !row.kitCollected,
          EntryFilter.pending => queued != null,
        };
        return matchesFilter &&
            ('${row.fullName} ${row.bibNumber}'.toLowerCase().contains(query));
      }).toList();
      final enabled =
          assignment != null && !c.busy && !_scanning && c.preview == null;
      return RefreshIndicator(
        onRefresh: c.refresh,
        child: StaffContent(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            StaffHeader(
              icon: Icons.assignment_ind_outlined,
              title: assignment?.eventName ?? 'Phân công không còn khả dụng',
              subtitle: assignment == null
                  ? null
                  : '${assignment.roleLabel} · ${assignment.stationLabel ?? 'Chưa gán quầy / trạm'}',
            ),
            const SizedBox(height: 12),
            if (c.busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: LinearProgressIndicator(),
              ),
            if (c.offline)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: StatusPanel(
                  message:
                      'Mất kết nối. Chỉ đối chiếu được runner trong danh sách đã tải; lượt mới sẽ chờ máy chủ xác nhận.',
                  icon: Icons.wifi_off,
                ),
              ),
            if (c.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: StatusPanel(
                  message: c.error!,
                  color: AppColors.error,
                  icon: Icons.error_outline,
                ),
              ),
            if (c.outsideWindowMessage case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _outsideWindowCard(message),
              ),
            StaffSection(
              title: 'Phát kit cho runner',
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                  onPressed: enabled ? _scan : null,
                  icon: const Icon(Icons.qr_code_scanner, size: 28),
                  label: const Text(
                    'Quét QR vé runner',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Hoặc nhập BIB / số CCCD khi QR không đọc được.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('BIB'),
                      selected: !_byIdNumber,
                      onSelected: enabled
                          ? (_) => setState(() {
                              _byIdNumber = false;
                              _bib.clear();
                            })
                          : null,
                    ),
                    ChoiceChip(
                      label: const Text('CCCD'),
                      selected: _byIdNumber,
                      onSelected: enabled
                          ? (_) => setState(() {
                              _byIdNumber = true;
                              _bib.clear();
                            })
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _bib,
                        enabled: enabled,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _manual(),
                        keyboardType: _byIdNumber
                            ? TextInputType.text
                            : TextInputType.number,
                        decoration: InputDecoration(
                          labelText: _byIdNumber
                              ? 'Số CCCD của runner'
                              : 'Số BIB',
                          hintText: _byIdNumber
                              ? 'CCCD khai khi đăng ký (12 số)'
                              : 'Ví dụ: 000123',
                          prefixIcon: Icon(
                            _byIdNumber
                                ? Icons.credit_card_outlined
                                : Icons.badge_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        onPressed: enabled ? _manual : null,
                        child: const Text('Tra cứu'),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  value: _proxy,
                  onChanged: enabled
                      ? (value) => setState(() => _proxy = value ?? false)
                      : null,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Người khác nhận hộ'),
                  subtitle: const Text(
                    'Cần nhập họ tên, CCCD và có kết nối mạng.',
                  ),
                ),
                if (c.lastResult case final result?) ...[
                  const SizedBox(height: 8),
                  _result(result),
                ],
                if (c.preview case final preview?) ...[
                  const SizedBox(height: 8),
                  _preview(preview),
                ],
                if (_proxy) ...[
                  TextField(
                    controller: _proxyName,
                    enabled: enabled,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Họ tên người nhận hộ',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _proxyId,
                    enabled: enabled,
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'Số CCCD người nhận hộ',
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _stat(
                    'Đã xác nhận',
                    '$confirmed',
                    const Color(0xFF166534),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _stat(
                    'Chưa check-in',
                    '${c.entries.where((e) => !e.checkedIn && !byId.containsKey(e.registrationId)).length}',
                    AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _stat(
                    'Chờ đồng bộ',
                    '${pending.length}',
                    AppColors.primaryDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            StaffSection(
              title: 'Danh sách runner (${c.entries.length})',
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Tìm theo tên hoặc BIB',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final filter in EntryFilter.values)
                      ChoiceChip(
                        label: Text(switch (filter) {
                          EntryFilter.all => 'Tất cả',
                          EntryFilter.checkedIn => 'Đã check-in',
                          EntryFilter.waiting => 'Chưa check-in',
                          EntryFilter.noKit => 'Chưa nhận kit',
                          EntryFilter.pending => 'Chờ đồng bộ',
                        }),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!c.busy && entries.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Không có runner phù hợp.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            ...entries.map((row) => _entry(row, byId[row.registrationId])),
          ],
        ),
      );
    },
  );

  Widget _stat(String title, String value, Color color) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _preview(CheckInPreview preview) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 24),
      StatusPanel(
        icon: preview.checkedIn
            ? Icons.check_circle_outline
            : Icons.assignment_ind_outlined,
        color: preview.checkedIn ? AppColors.success : AppColors.primaryDark,
        title: preview.checkedIn
            ? 'Đã check-in trước đó'
            : 'Xác minh thông tin runner',
        message: preview.checkedIn
            ? _time(preview.checkedInAt)
            : 'Chưa ghi nhận check-in. Kiểm tra thông tin trước khi xác nhận.',
      ),
      const SizedBox(height: 16),
      Text(
        preview.fullName,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
      for (final detail in [
        (Icons.badge_outlined, 'BIB: ${preview.bibNumber}'),
        (
          Icons.credit_card_outlined,
          'CCCD: ${preview.idNumber?.isNotEmpty == true
              ? preview.idNumber
              : preview.fromCache
              ? 'Cần kết nối mạng để xem'
              : 'Chưa cung cấp'}',
        ),
        (Icons.directions_run_outlined, preview.distanceLabel),
      ])
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(detail.$1, size: 20, color: AppColors.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  detail.$2,
                  style: const TextStyle(color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      if (!preview.checkedIn && c.outsideWindowInput == null)
        FilledButton.icon(
          onPressed: c.busy ? null : _verify,
          icon: const Icon(Icons.verified_outlined),
          label: const Text('Verify check-in'),
        ),
      TextButton(
        onPressed: c.busy ? null : c.cancelPreview,
        child: Text(preview.checkedIn ? 'Đóng' : 'Huỷ'),
      ),
    ],
  );

  /// Bước 2 sau check-in, giống web: nút «Xác nhận đã nhận kit» hoặc mốc đã nhận.
  Widget _kitAction(CheckInEntry row, {required bool pendingSync}) {
    if (pendingSync) {
      return const Text(
        'Xác nhận nhận kit sau khi đồng bộ.',
        style: TextStyle(fontSize: 12, color: AppColors.primaryDark),
      );
    }
    if (!row.checkedIn) return const SizedBox.shrink();
    if (row.kitCollected) {
      return StaffTag(
        'Đã nhận kit · ${_time(row.kitCollectedAt)}',
        color: const Color(0xFF166534),
      );
    }
    final busy = c.kitBusy == row.registrationId;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: c.kitBusy != null || c.busy
            ? null
            : () => c.confirmKit(row.registrationId),
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.inventory_2_outlined),
        label: const Text('Xác nhận đã nhận kit'),
      ),
    );
  }

  Widget _result(CheckInResult result) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _resultPanel(result),
      if (!result.pendingSync && !result.kitCollected)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Trao BIB/áo xong thì bấm xác nhận. Chưa xác nhận nhận kit thì runner không được chuyển sang «Đang chạy» lúc xuất phát.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ),
      const SizedBox(height: 8),
      _kitAction(result, pendingSync: result.pendingSync),
    ],
  );

  Widget _resultPanel(CheckInResult result) => StatusPanel(
    color: result.alreadyCheckedIn
        ? AppColors.error
        : result.pendingSync
        ? AppColors.primaryDark
        : AppColors.success,
    icon: result.alreadyCheckedIn
        ? Icons.error_outline
        : result.pendingSync
        ? Icons.cloud_upload_outlined
        : Icons.check_circle_outline,
    title: result.pendingSync
        ? (result.alreadyCheckedIn
              ? 'Đã lưu trước đó · chờ đồng bộ'
              : 'Đã lưu trên máy · chờ đồng bộ')
        : result.alreadyCheckedIn
        ? 'Đã check-in trước đó'
        : 'Check-in thành công',
    message:
        'BIB ${result.bibNumber} · ${result.fullName}\n'
        '${result.distanceLabel}\n${_time(result.checkedInAt)}'
        '${!result.pendingSync ? '\nPhát: BIB ${result.bibNumber}${result.shirtLine != null ? ' · ${result.shirtLine}' : ''}' : ''}'
        '${result.proxyName != null ? '\nNhận hộ: ${result.proxyName}${result.proxyIdNumberLast4 != null ? ' (CCCD …${result.proxyIdNumberLast4})' : ''}' : ''}'
        '${result.outsideWindow ? '\nNgoài giờ nhận kit${result.outsideWindowReason != null ? ': ${result.outsideWindowReason}' : ''}' : ''}',
  );

  Widget _entry(CheckInEntry row, PendingCheckIn? pending) {
    final color = pending?.error != null
        ? AppColors.error
        : row.checkedIn
        ? const Color(0xFF166534)
        : pending != null
        ? AppColors.primaryDark
        : AppColors.textMuted;
    final label = pending?.error != null
        ? 'Đồng bộ bị từ chối'
        : row.checkedIn
        ? 'Đã check-in'
        : pending != null
        ? 'Chờ đồng bộ'
        : 'Chưa check-in';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BIB ${row.bibNumber}',
              style: const TextStyle(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              row.fullName,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              row.distanceLabel,
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 10),
            StaffTag(label, color: color),
            if (row.checkedInAt != null)
              Text(
                _time(row.checkedInAt),
                style: const TextStyle(fontSize: 12),
              ),
            if (pending?.error != null)
              Text(
                pending!.error!,
                style: const TextStyle(color: AppColors.error),
              ),
            if (row.kitNotReceivedReportedAt != null) ...[
              const SizedBox(height: 6),
              StaffTag(
                'VĐV báo chưa nhận kit · ${_time(row.kitNotReceivedReportedAt)}',
                color: AppColors.error,
              ),
            ],
            if (row.checkedIn || pending != null) ...[
              const SizedBox(height: 8),
              _kitAction(row, pendingSync: pending != null && !row.checkedIn),
            ],
          ],
        ),
      ),
    );
  }
}
