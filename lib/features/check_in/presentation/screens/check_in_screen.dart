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
  final _scroll = ScrollController();
  final _previewKey = GlobalKey();
  final _reason = TextEditingController();
  CheckInController get c => widget.controller;

  @override
  void dispose() {
    _bib.dispose();
    _search.dispose();
    _scroll.dispose();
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
      await c.submit(raw, fromQr: true);
    }
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _manual() async {
    FocusScope.of(context).unfocus();
    await c.submit(_bib.text, fromQr: false, byIdNumber: _byIdNumber);
  }

  Future<void> _verify() async {
    final result = await c.verify();
    if (mounted && result != null) {
      _bib.clear();
      _reason.clear();
    }
  }

  void _reveal(GlobalKey key) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && key.currentContext != null) {
          Scrollable.ensureVisible(
            key.currentContext!,
            alignment: 0.05,
            duration: const Duration(milliseconds: 250),
          );
        }
      });

  Future<void> _showGroup(String id) async {
    await c.loadGroup(id);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.85,
        child: ListenableBuilder(
          listenable: c,
          builder: (_, _) => SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: _groupPanel(
              {
                for (final p in c.pending.where(
                  (p) => p.eventId == c.selected?.eventId,
                ))
                  p.registrationId: p,
              },
              onClose: () => Navigator.pop(sheetContext),
              onLookup: (row) {
                Navigator.pop(sheetContext);
                _lookupMember(row);
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _lookupMember(CheckInEntry row) async {
    setState(() {
      _byIdNumber = false;
      _bib.text = row.bibNumber;
    });
    _reason.clear();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    await c.submit(row.bibNumber, fromQr: false);
    if (mounted && c.preview != null) _reveal(_previewKey);
  }

  Future<void> _submitOutsideWindow() async {
    FocusScope.of(context).unfocus();
    final result = await c.submitOutsideWindow(_reason.text);
    if (mounted && result != null) {
      _bib.clear();
      _reason.clear();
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
          controller: _scroll,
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
                if (c.lastResult case final result?) ...[
                  const SizedBox(height: 8),
                  _result(result),
                ],
                if (c.preview case final preview?) ...[
                  const SizedBox(height: 8),
                  Container(key: _previewKey, child: _preview(preview)),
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

  Future<void> _confirmKit(CheckInEntry row) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _KitConfirmationDialog(),
    );
    if (!mounted || reason == null) return;
    await c.confirmKit(row.registrationId, outsideWindowReason: reason);
  }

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
      const SizedBox(height: 8),
      _ticketType(preview),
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
      if (preview.requiresTicketClaim && !preview.canConfirmPresence)
        const StatusPanel(
          message: 'VĐV cần nhận vé hợp lệ trước khi xác nhận có mặt.',
          icon: Icons.info_outline,
        ),
      if (preview.requiresTicketClaim) _kitAction(preview, pendingSync: false),
      if (!preview.checkedIn &&
          preview.canConfirmPresence &&
          c.outsideWindowInput == null)
        FilledButton.icon(
          onPressed: c.busy ? null : _verify,
          icon: const Icon(Icons.verified_outlined),
          label: Text(
            preview.requiresTicketClaim
                ? 'Xác nhận VĐV có mặt'
                : 'Verify check-in',
          ),
        ),
      TextButton(
        onPressed: c.busy ? null : c.cancelPreview,
        child: Text(preview.checkedIn ? 'Đóng' : 'Huỷ'),
      ),
    ],
  );

  /// Vé mới nhận kit độc lập với có mặt; giữ bước nhận kit cũ cho vé legacy.
  Widget _kitAction(CheckInEntry row, {required bool pendingSync}) {
    if (pendingSync) {
      return const Text(
        'Xác nhận nhận kit sau khi đồng bộ.',
        style: TextStyle(fontSize: 12, color: AppColors.primaryDark),
      );
    }
    if (!row.requiresTicketClaim && !row.checkedIn) {
      return const SizedBox.shrink();
    }
    if (row.kitCollected) {
      return StaffTag(
        'Đã nhận kit · ${_time(row.kitCollectedAt)}',
        color: const Color(0xFF166534),
      );
    }
    if (row.status != 'confirmed') return Text(row.registrationStatusLabel);
    final busy = c.kitBusy == row.registrationId;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: c.kitBusy != null || c.busy
            ? null
            : () => row.requiresTicketClaim
                  ? _confirmKit(row)
                  : c.confirmKit(row.registrationId),
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.inventory_2_outlined),
        label: Text(
          row.requiresTicketClaim ? 'Phát kit cho VĐV' : 'Xác nhận đã nhận kit',
        ),
      ),
    );
  }

  Widget _result(CheckInResult result) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ticketType(result),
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
        '${!result.pendingSync && !result.requiresTicketClaim ? '\nPhát: BIB ${result.bibNumber}${result.shirtLine != null ? ' · ${result.shirtLine}' : ''}' : ''}'
        '${result.proxyName != null ? '\nNhận hộ: ${result.proxyName}${result.proxyIdNumberLast4 != null ? ' (CCCD …${result.proxyIdNumberLast4})' : ''}' : ''}'
        '${result.outsideWindow ? '\nNgoài giờ nhận kit${result.outsideWindowReason != null ? ': ${result.outsideWindowReason}' : ''}' : ''}',
  );

  Widget _ticketType(CheckInEntry row) => Wrap(
    spacing: 8,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      StaffTag(
        row.ticketLabel,
        color: row.groupId == null
            ? AppColors.textMuted
            : AppColors.primaryDark,
      ),
      if (row.groupId case final id?)
        TextButton.icon(
          onPressed: c.busy || c.groupLoading || c.kitBusy != null
              ? null
              : () => _showGroup(id),
          icon: const Icon(Icons.groups_outlined, size: 18),
          label: const Text('Xem thành viên'),
        ),
    ],
  );

  Widget _groupPanel(
    Map<String, PendingCheckIn> pending, {
    required VoidCallback onClose,
    required ValueChanged<CheckInEntry> onLookup,
  }) => StaffSection(
    title: 'Thành viên trong nhóm',
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              '${c.groupMembers.length} thành viên · ${c.groupMembers.where((m) => m.checkedIn).length} đã check-in · ${c.groupMembers.where((m) => m.kitCollected).length} đã nhận kit',
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
          IconButton(
            tooltip: 'Đóng danh sách nhóm',
            onPressed: c.groupLoading ? null : onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'Đối chiếu và xác nhận riêng từng người. Chọn người tiếp theo để tiếp tục xử lý.',
      ),
      if (c.groupLoading) const LinearProgressIndicator(),
      if (c.groupOffline)
        const StatusPanel(
          message:
              'Danh sách nhóm đã lưu trên máy. Trạng thái có thể chưa được cập nhật.',
          icon: Icons.wifi_off,
        ),
      if (c.groupError != null) ...[
        StatusPanel(
          message: c.groupError!,
          color: AppColors.error,
          icon: Icons.error_outline,
        ),
        TextButton(
          onPressed: c.groupLoading ? null : () => c.loadGroup(c.groupId!),
          child: const Text('Tải lại thành viên'),
        ),
      ] else if (!c.groupLoading && c.groupMembers.isEmpty)
        const Text('Không có thành viên trong nhóm tại giải này.'),
      for (final member in c.groupMembers)
        _entry(
          member,
          pending[member.registrationId],
          inGroup: true,
          onLookup: onLookup,
        ),
    ],
  );

  Widget _entry(
    CheckInEntry row,
    PendingCheckIn? pending, {
    bool inGroup = false,
    ValueChanged<CheckInEntry>? onLookup,
  }) {
    final color = pending?.error != null
        ? AppColors.error
        : row.checkedIn
        ? const Color(0xFF166534)
        : pending != null
        ? AppColors.primaryDark
        : AppColors.primaryDark;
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
              row.bibNumber.isEmpty ? 'Chưa cấp BIB' : 'BIB ${row.bibNumber}',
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
            if (!inGroup)
              _ticketType(row)
            else
              StaffTag(
                row.isProxy ? 'Đăng ký hộ' : 'Chính chủ',
                color: AppColors.primaryDark,
              ),
            const SizedBox(height: 4),
            Text(
              row.distanceLabel,
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 10),
            StaffTag(
              row.status == 'confirmed' ? label : row.registrationStatusLabel,
              color: color,
            ),
            if (inGroup &&
                row.status == 'confirmed' &&
                !row.checkedIn &&
                pending == null)
              OutlinedButton.icon(
                key: Key('group-check-in-${row.registrationId}'),
                onPressed: c.busy || c.kitBusy != null
                    ? null
                    : () => onLookup?.call(row),
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('Kiểm tra người này'),
              ),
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

class _KitConfirmationDialog extends StatefulWidget {
  const _KitConfirmationDialog();
  @override
  State<_KitConfirmationDialog> createState() => _KitConfirmationDialogState();
}

class _KitConfirmationDialogState extends State<_KitConfirmationDialog> {
  final reason = TextEditingController();

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Xác nhận phát kit'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Chỉ xác nhận khi đã trao kit trực tiếp cho VĐV. Check-in có mặt là thao tác riêng.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: reason,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Lý do phát ngoài giờ (nếu có)',
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, reason.text.trim()),
        child: const Text('Xác nhận phát kit'),
      ),
    ],
  );
}
