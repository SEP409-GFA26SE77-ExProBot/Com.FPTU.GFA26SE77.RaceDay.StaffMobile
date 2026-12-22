import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../domain/check_in_models.dart';
import '../controller/check_in_controller.dart';
import 'qr_scanner_screen.dart';

enum EntryFilter {
  all('Tất cả'),
  checkedIn('Đã check-in'),
  waiting('Chưa check-in'),
  pending('Chờ đồng bộ');

  const EntryFilter(this.label);
  final String label;
}

class CheckInScreen extends StatefulWidget {
  final CheckInController controller;
  final ImagePicker? imagePicker;
  const CheckInScreen({super.key, required this.controller, this.imagePicker});
  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _bib = TextEditingController();
  final _search = TextEditingController();
  EntryFilter _filter = EntryFilter.all;
  double? _distanceKm;
  bool _scanning = false;
  bool _byIdNumber = false;
  final _scroll = ScrollController();
  final _lookupFocus = FocusNode();
  final _previewKey = GlobalKey();
  final _resultKey = GlobalKey();
  final _errorKey = GlobalKey();
  final _outsideWindowKey = GlobalKey();
  final _reason = TextEditingController();
  String? _qrLookupError;
  CheckInController get c => widget.controller;
  bool get _canScan =>
      c.selected != null && !c.busy && c.kitBusy == null && !_scanning;

  @override
  void dispose() {
    _bib.dispose();
    _search.dispose();
    _scroll.dispose();
    _lookupFocus.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    if (!_canScan) return;
    final assignment = c.selected!;
    var manualLookup = false;
    FocusScope.of(context).unfocus();
    setState(() => _scanning = true);
    try {
      final raw = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => QrScannerScreen(
            eventName: assignment.eventName,
            onManualLookup: () => manualLookup = true,
          ),
        ),
      );
      if (raw == null && !manualLookup) return;
      // A camera permission dialog can trigger a concurrent resume refresh.
      while (mounted && c.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (!mounted || c.selected?.eventId != assignment.eventId) return;
      if (manualLookup) {
        c.cancelPreview();
        if (_scroll.hasClients) _scroll.jumpTo(0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _canScan) _lookupFocus.requestFocus();
        });
      } else if (raw != null) {
        _qrLookupError = null;
        _reason.clear();
        final preview = await c.submit(raw, fromQr: true);
        if (!mounted || c.selected?.eventId != assignment.eventId) return;
        if (preview != null) {
          _reveal(_previewKey);
        } else if (c.error != null) {
          _qrLookupError = c.error;
          _reveal(_errorKey);
        }
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _manual() async {
    FocusScope.of(context).unfocus();
    _qrLookupError = null;
    await c.submit(_bib.text, fromQr: false, byIdNumber: _byIdNumber);
  }

  void _closePreview() {
    c.cancelPreview();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _verify() async {
    final result = await c.verify();
    if (mounted && result != null) {
      _bib.clear();
      _reason.clear();
      _reveal(_resultKey);
    } else if (c.outsideWindowMessage != null) {
      _reveal(_outsideWindowKey);
    } else if (c.error != null) {
      _reveal(_errorKey);
    }
  }

  void _reveal(GlobalKey key) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = key.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(
            target,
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
    _qrLookupError = null;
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
      _reveal(_resultKey);
    } else if (c.error != null) {
      _reveal(_errorKey);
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
      final distances =
          c.entries.map((row) => row.distanceKm).nonNulls.toSet().toList()
            ..sort();
      final distance = distances.contains(_distanceKm) ? _distanceKm : null;
      final query = _search.text.trim().toLowerCase();
      final entries = c.entries.where((row) {
        final queued = byId[row.registrationId];
        final matchesFilter = switch (_filter) {
          EntryFilter.all => true,
          EntryFilter.checkedIn => row.checkedIn,
          EntryFilter.waiting => !row.checkedIn && queued == null,
          EntryFilter.pending => !row.checkedIn && queued != null,
        };
        return matchesFilter &&
            (distance == null || row.distanceKm == distance) &&
            ('${row.fullName} ${row.bibNumber}'.toLowerCase().contains(query));
      }).toList();
      final enabled = _canScan && c.preview == null;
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
                        focusNode: _lookupFocus,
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
                if (c.error case final error?) ...[
                  const SizedBox(height: 12),
                  StatusPanel(
                    key: _errorKey,
                    message: error,
                    color: AppColors.error,
                    icon: Icons.warning_amber_outlined,
                    action: error == _qrLookupError
                        ? OutlinedButton.icon(
                            onPressed: _canScan ? _scan : null,
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text('Quét lại'),
                          )
                        : null,
                  ),
                ],
                if (c.outsideWindowMessage case final message?)
                  KeyedSubtree(
                    key: _outsideWindowKey,
                    child: _outsideWindowCard(message),
                  ),
                if (c.lastResult case final result?) ...[
                  const SizedBox(height: 8),
                  KeyedSubtree(key: _resultKey, child: _result(result)),
                ],
                if (c.preview case final preview?) ...[
                  const SizedBox(height: 8),
                  KeyedSubtree(
                    key: _previewKey,
                    child: _preview(
                      preview,
                      pending: byId[preview.registrationId],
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
              title: 'Danh sách runner (${entries.length}/${c.entries.length})',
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
                DropdownButtonFormField<EntryFilter>(
                  initialValue: _filter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Trạng thái check-in',
                  ),
                  items: [
                    for (final filter in EntryFilter.values)
                      DropdownMenuItem(
                        value: filter,
                        child: Text(filter.label),
                      ),
                  ],
                  onChanged: (filter) =>
                      setState(() => _filter = filter ?? EntryFilter.all),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                  initialValue: distance,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Cự ly'),
                  hint: const Text('Tất cả cự ly'),
                  items: [
                    const DropdownMenuItem(child: Text('Tất cả cự ly')),
                    for (final km in distances)
                      DropdownMenuItem(
                        value: km,
                        child: Text(
                          '${NumberFormat('0.###', 'vi').format(km)} km',
                        ),
                      ),
                  ],
                  onChanged: (km) => setState(() => _distanceKm = km),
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
    final eventId = c.selected?.eventId;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _KitConfirmationDialog(
        runner: row,
        picker: widget.imagePicker ?? ImagePicker(),
        submit: (photo, reason) async {
          if (c.selected?.eventId != eventId) {
            return 'Giải đang chọn đã thay đổi.';
          }
          final confirmed = await c.confirmKit(
            row.registrationId,
            outsideWindowReason: reason,
            photo: photo,
          );
          return confirmed ? null : c.error ?? 'Chưa xác nhận được nhận kit.';
        },
      ),
    );
  }

  Widget _preview(CheckInPreview preview, {required PendingCheckIn? pending}) {
    final pendingSync =
        !preview.checkedIn && pending != null && pending.error == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Text(
          'BIB ${preview.bibNumber} · ${preview.fullName}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        _ticketType(preview),
        for (final detail in [
          (Icons.directions_run_outlined, preview.distanceLabel),
          (
            Icons.credit_card_outlined,
            'CCCD: ${preview.idNumber?.isNotEmpty == true
                ? preview.idNumber
                : preview.fromCache
                ? 'Cần kết nối mạng để xem'
                : 'Chưa cung cấp'}',
          ),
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
        if (preview.checkedIn)
          StatusPanel(
            title: 'Đã check-in trước đó',
            message: preview.checkedInAt == null
                ? 'Vé này đã được ghi nhận.'
                : 'Giờ ghi nhận: ${_time(preview.checkedInAt)}',
            icon: Icons.info_outline,
            color: AppColors.textSecondary,
          )
        else if (pendingSync)
          const StatusPanel(
            title: 'Đã lưu trước đó · Chờ đồng bộ',
            message: 'Lượt này đang chờ máy chủ xác nhận.',
            icon: Icons.cloud_upload_outlined,
          )
        else
          const StatusPanel(
            title: 'Xác minh thông tin runner',
            message: 'Kiểm tra thông tin trước khi xác nhận check-in.',
            icon: Icons.assignment_ind_outlined,
          ),
        const SizedBox(height: 8),
        if (preview.requiresTicketClaim && !preview.canConfirmPresence)
          const StatusPanel(
            message: 'VĐV cần nhận vé hợp lệ trước khi xác nhận có mặt.',
            icon: Icons.info_outline,
          ),
        if (preview.requiresTicketClaim || preview.checkedIn || pendingSync)
          _kitAction(preview, pendingSync: pendingSync),
        if (!preview.checkedIn &&
            !(pendingSync && preview.fromCache) &&
            preview.canConfirmPresence &&
            c.outsideWindowInput == null)
          FilledButton.icon(
            onPressed: _canScan ? _verify : null,
            icon: const Icon(Icons.verified_outlined),
            label: Text(
              preview.requiresTicketClaim
                  ? 'Xác nhận VĐV có mặt'
                  : 'Xác nhận check-in',
            ),
          ),
        if (preview.checkedIn || pendingSync) _scanNext(),
        TextButton(
          onPressed: _canScan ? _closePreview : null,
          child: Text(preview.checkedIn || pendingSync ? 'Đóng' : 'Huỷ'),
        ),
      ],
    );
  }

  Widget _scanNext() => OutlinedButton.icon(
    onPressed: _canScan ? _scan : null,
    icon: const Icon(Icons.qr_code_scanner),
    label: const Text('Quét vé tiếp theo'),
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
        onPressed: _canScan ? () => _confirmKit(row) : null,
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
      _resultPanel(result),
      _ticketType(result),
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
      const SizedBox(height: 8),
      _scanNext(),
    ],
  );

  Widget _resultPanel(CheckInResult result) => StatusPanel(
    color: result.pendingSync
        ? AppColors.primaryDark
        : result.alreadyCheckedIn
        ? AppColors.textSecondary
        : AppColors.success,
    icon: result.pendingSync
        ? Icons.cloud_upload_outlined
        : result.alreadyCheckedIn
        ? Icons.info_outline
        : Icons.check_circle_outline,
    title: result.pendingSync
        ? (result.alreadyCheckedIn
              ? 'Đã lưu trước đó · Chờ đồng bộ'
              : 'Đã lưu trên máy · Chờ đồng bộ')
        : result.alreadyCheckedIn
        ? 'Đã check-in trước đó'
        : 'Check-in thành công',
    message:
        'BIB ${result.bibNumber} · ${result.fullName}\n'
        '${result.distanceLabel}'
        '${!result.pendingSync && result.checkedInAt != null ? '\n${_time(result.checkedInAt)}' : ''}'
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
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                StaffTag(
                  row.status == 'confirmed'
                      ? label
                      : row.registrationStatusLabel,
                  color: color,
                ),
                if (!inGroup && row.status == 'confirmed' && !row.kitCollected)
                  const StaffTag(
                    'Chưa nhận kit',
                    color: AppColors.textSecondary,
                  ),
              ],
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
  final CheckInEntry runner;
  final ImagePicker picker;
  final Future<String?> Function(Uint8List photo, String reason) submit;

  const _KitConfirmationDialog({
    required this.runner,
    required this.picker,
    required this.submit,
  });
  @override
  State<_KitConfirmationDialog> createState() => _KitConfirmationDialogState();
}

class _KitConfirmationDialogState extends State<_KitConfirmationDialog> {
  final reason = TextEditingController();
  Uint8List? _photo;
  String? _error;
  bool _capturing = false;
  bool _submitting = false;

  Future<void> _capture() async {
    setState(() {
      _capturing = true;
      _error = null;
    });
    try {
      final file = await widget.picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        if (bytes.isEmpty || bytes.length > 2 * 1024 * 1024) {
          _error = 'Ảnh phải có dung lượng tối đa 2 MB. Hãy chụp lại.';
        } else {
          _photo = bytes;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Không mở được camera. Kiểm tra quyền camera và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _send() async {
    final photo = _photo;
    if (photo == null || _capturing || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final error = await widget.submit(photo, reason.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _submitting = false;
        _error = error;
      });
    }
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: AlertDialog(
      title: const Text('Xác nhận phát kit'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('BIB ${widget.runner.bibNumber} · ${widget.runner.fullName}'),
            const SizedBox(height: 8),
            const Text(
              'Chỉ xác nhận khi đã trao kit trực tiếp cho VĐV. Check-in có mặt là thao tác riêng.',
            ),
            const SizedBox(height: 8),
            const Text('Chụp kit và BIB. Tránh chụp CCCD hoặc mã QR của vé.'),
            if (_photo case final photo?)
              Image.memory(photo, height: 140, fit: BoxFit.contain),
            OutlinedButton.icon(
              onPressed: _capturing || _submitting ? null : _capture,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(_photo == null ? 'Chụp ảnh' : 'Chụp lại'),
            ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: reason,
              enabled: !_submitting,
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
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _photo == null || _capturing || _submitting ? null : _send,
          child: Text(_submitting ? 'Đang gửi…' : 'Xác nhận phát kit'),
        ),
      ],
    ),
  );
}
