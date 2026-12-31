import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../domain/check_in_models.dart';
import '../../domain/identity_check.dart';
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

const _buttonSpinner = SizedBox.square(
  dimension: 18,
  child: CircularProgressIndicator(strokeWidth: 2),
);

/// Liên kết trong thẻ: canh lề trái với chữ phía trên.
final _linkStyle = TextButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 4),
);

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
  final _resultKitKey = GlobalKey();
  final _errorKey = GlobalKey();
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
        await c.submit(raw, fromQr: true);
        if (!mounted || c.selected?.eventId != assignment.eventId) return;
        if (c.error != null) {
          _qrLookupError = c.error;
          _reveal(_errorKey, alignment: 1);
        } else {
          _reveal(_previewKey);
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
    if (c.error != null) {
      // Lỗi nằm cuối màn hình để vẫn thấy ô nhập phía trên.
      _reveal(_errorKey, alignment: 1);
    } else {
      _reveal(_previewKey);
    }
  }

  void _closePreview() {
    c.cancelPreview();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _verify() async {
    final result = await c.verify();
    if (mounted && result != null) {
      _bib.clear();
      _reveal(
        _resultKey,
        alsoShow: _kitPending(result) ? _resultKitKey : null,
      );
    } else if (c.error != null) {
      _reveal(_errorKey);
    }
  }

  /// Đã check-in và còn phải trao kit.
  bool _kitPending(CheckInEntry row) =>
      row.checkedIn && !row.kitCollected && row.status == 'confirmed';

  /// Cuộn tới [key]. [alsoShow] vẫn phải thấy được khi thẻ dài hơn màn hình.
  void _reveal(GlobalKey key, {double alignment = 0.05, GlobalKey? alsoShow}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        const duration = Duration(milliseconds: 250);
        // Đang ở xa dưới danh sách thì thẻ runner ở đầu trang chưa được dựng.
        if (mounted && key.currentContext == null && _scroll.hasClients) {
          _scroll.jumpTo(0);
          await WidgetsBinding.instance.endOfFrame;
        }
        final target = key.currentContext;
        if (!mounted || target == null || !target.mounted) return;
        await Scrollable.ensureVisible(
          target,
          alignment: alignment,
          duration: duration,
        );
        final extra = alsoShow?.currentContext;
        if (!mounted || extra == null || !extra.mounted) return;
        await Scrollable.ensureVisible(
          extra,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: duration,
        );
      });

  Future<void> _showGroup(String id) {
    unawaited(c.loadGroup(id));
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.85,
        child: ListenableBuilder(
          listenable: c,
          builder: (_, _) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.paddingOf(sheetContext).bottom,
            ),
            child: _groupPanel({
              for (final p in c.pending.where(
                (p) => p.eventId == c.selected?.eventId,
              ))
                p.registrationId: p,
            }, onClose: () => Navigator.pop(sheetContext)),
          ),
        ),
      ),
    );
  }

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
      final preview = c.preview;
      final enabled = _canScan && preview == null;
      final queued = byId[preview?.registrationId];
      final pendingSync =
          preview != null &&
          !preview.checkedIn &&
          queued != null &&
          queued.error == null;
      final canConfirm =
          preview != null &&
          !preview.checkedIn &&
          !(pendingSync && preview.fromCache) &&
          preview.canConfirmPresence;
      final content = RefreshIndicator(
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
            if (c.offline)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: StatusPanel(
                  message:
                      'Mất kết nối. Chỉ đối chiếu được runner trong danh sách đã tải; lượt mới sẽ chờ máy chủ xác nhận.',
                  icon: Icons.wifi_off,
                  color: AppColors.warning,
                ),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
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
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('BIB')),
                        ButtonSegment(value: true, label: Text('CCCD')),
                      ],
                      selected: {_byIdNumber},
                      onSelectionChanged: enabled
                          ? (value) => setState(() {
                              _byIdNumber = value.single;
                              _bib.clear();
                            })
                          : null,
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
                  ],
                ),
                if (c.lastResult case final result?)
                  KeyedSubtree(key: _resultKey, child: _result(result)),
                if (preview != null)
                  KeyedSubtree(
                    key: _previewKey,
                    child: _preview(
                      preview,
                      pendingSync: pendingSync,
                      canConfirm: canConfirm,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _stat(
                        'Đã xác nhận',
                        '$confirmed',
                        AppColors.success,
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: _stat(
                        'Chưa check-in',
                        '${c.entries.where((e) => !e.checkedIn && !byId.containsKey(e.registrationId)).length}',
                        AppColors.textHint,
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: _stat(
                        'Chờ đồng bộ',
                        '${pending.length}',
                        AppColors.dataAmber,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            StaffSection(
              title: 'Danh sách runner (${entries.length}/${c.entries.length})',
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Tìm theo tên hoặc BIB',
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
      return Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                content,
                // Nằm đè lên trên để danh sách không bị đẩy xuống mỗi lần tải.
                if (c.busy)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
          if (canConfirm) _confirmBar(preview, pendingSync: pendingSync),
        ],
      );
    },
  );

  Widget _stat(String title, String value, Color color) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            StaffDot(color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          title,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ],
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
        submit: (photo) async {
          if (c.selected?.eventId != eventId) {
            return 'Giải đang chọn đã thay đổi.';
          }
          final confirmed = await c.confirmKit(
            row.registrationId,
            photo: photo,
          );
          return confirmed ? null : c.error ?? 'Chưa xác nhận được nhận kit.';
        },
      ),
    );
  }

  Future<void> _viewKitPhoto(CheckInEntry row) {
    late final image = c.repository.kitPhotoBytes(row.registrationId);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ảnh xác nhận trao kit'),
        content: SizedBox(
          width: 450,
          height: MediaQuery.sizeOf(context).height * 0.5,
          child: _photo(
            image,
            label: 'Ảnh xác nhận trao kit cho ${row.fullName}',
            missing: 'Ảnh xác nhận không có hoặc đã hết thời gian lưu trữ.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  Widget _photo(
    Future<Uint8List> image, {
    required String label,
    required String missing,
  }) => FutureBuilder<Uint8List>(
    future: image,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        final error = snapshot.error;
        return Center(
          child: Text(
            error is AppException && error.statusCode == 404
                ? missing
                : error is AppException
                ? error.message
                : 'Không tải được ảnh. Hãy đóng rồi thử lại.',
          ),
        );
      }
      if (snapshot.data case final bytes?) {
        return InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              semanticLabel: label,
              errorBuilder: (_, _, _) => const Text('Không mở được ảnh.'),
            ),
          ),
        );
      }
      return const Center(child: CircularProgressIndicator());
    },
  );

  Future<void> _viewIdentityPhoto(CheckInPreview row) async {
    final title =
        'Ảnh ${row.isPassport ? 'hộ chiếu' : 'CCCD'} của ${row.fullName}';
    late final image = c.repository.identityPhotoBytes(row.registrationId);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.all(12),
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        title: Text(title),
        content: SizedBox(
          width: 600,
          height: MediaQuery.sizeOf(context).height * 0.6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                [
                  row.birthAndGender,
                  row.idNumber ?? '',
                ].where((part) => part.isNotEmpty).join(' · '),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _photo(
                  image,
                  label: title,
                  missing: 'Không có ảnh giấy tờ để xem. Hãy xem giấy tờ thật.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
    // Đóng là bỏ ảnh giấy tờ khỏi bộ nhớ đệm.
    image.then((bytes) => MemoryImage(bytes).evict()).ignore();
  }

  Widget _preview(
    CheckInPreview preview, {
    required bool pendingSync,
    required bool canConfirm,
  }) {
    final recorded = preview.checkedIn || pendingSync;
    final identity = preview.canConfirmPresence
        ? IdentityCheck.of(preview)
        : null;
    return StaffSection(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'BIB ${preview.bibNumber} · ${preview.fullName}',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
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
                color: AppColors.warning,
              ),
            _ticketType(preview),
            _detail(Icons.directions_run_outlined, null, preview.distanceLabel),
            if (preview.birthAndGender.isNotEmpty)
              _detail(Icons.cake_outlined, 'Ngày sinh', preview.birthAndGender),
            _detail(
              Icons.credit_card_outlined,
              preview.isPassport ? 'Hộ chiếu' : 'CCCD',
              preview.idNumber?.isNotEmpty == true
                  ? preview.idNumber!
                  : preview.fromCache
                  ? 'Cần kết nối mạng để xem'
                  : 'Chưa cung cấp',
            ),
            if (identity != null)
              StatusPanel(
                title: recorded ? null : 'Xác minh thông tin runner',
                message: identity.text,
                icon: switch (identity.tone) {
                  IdentityTone.match => Icons.check_circle_outline,
                  IdentityTone.warning => Icons.warning_amber_outlined,
                  IdentityTone.look => Icons.assignment_ind_outlined,
                },
                color: switch (identity.tone) {
                  IdentityTone.match => AppColors.success,
                  IdentityTone.warning => AppColors.warning,
                  IdentityTone.look => AppColors.textSecondary,
                },
                action: identity.photoLabel == null
                    ? null
                    : SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _canScan
                              ? () => _viewIdentityPhoto(preview)
                              : null,
                          icon: const Icon(Icons.badge_outlined),
                          label: Text(identity.photoLabel!),
                        ),
                      ),
              ),
            if (preview.requiresTicketClaim && !preview.canConfirmPresence)
              const StatusPanel(
                message: 'VĐV cần nhận vé hợp lệ trước khi xác nhận có mặt.',
                icon: Icons.info_outline,
              ),
            if (recorded) ...[
              _kitAction(preview, pendingSync: pendingSync, primary: true),
              _scanNext(primary: !canConfirm && !_kitPending(preview)),
            ],
            if (!canConfirm)
              TextButton(
                onPressed: _canScan ? _closePreview : null,
                child: const Text('Đóng'),
              ),
          ],
        ),
      ],
    );
  }

  /// Nhãn nhạt, giá trị đậm để so nhanh với giấy tờ.
  Widget _detail(IconData icon, String? label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 20, color: AppColors.textMuted),
      const SizedBox(width: 10),
      Expanded(
        child: Text.rich(
          TextSpan(
            children: [
              if (label != null)
                TextSpan(
                  text: '$label: ',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              TextSpan(
                text: value,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          style: const TextStyle(fontSize: 16),
        ),
      ),
    ],
  );

  /// Luôn nằm cuối màn hình, kể cả khi đang cuộn xuống danh sách.
  Widget _confirmBar(CheckInPreview preview, {required bool pendingSync}) =>
      StaffActionBar(
        children: [
          Text(
            'Đang đối chiếu BIB ${preview.bibNumber}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton(
                onPressed: _canScan ? _closePreview : null,
                child: Text(pendingSync ? 'Đóng' : 'Huỷ'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _canScan ? _verify : null,
                  icon: c.busy
                      ? _buttonSpinner
                      : const Icon(Icons.verified_outlined),
                  label: const Text('Xác nhận check-in'),
                ),
              ),
            ],
          ),
        ],
      );

  Widget _scanNext({required bool primary}) {
    final onPressed = _canScan ? _scan : null;
    const icon = Icon(Icons.qr_code_scanner);
    const label = Text('Quét vé tiếp theo');
    return primary
        ? FilledButton.icon(onPressed: onPressed, icon: icon, label: label)
        : OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label);
  }

  /// Phát kit sau khi check-in đã được máy chủ ghi nhận. [primary]: việc chính
  /// kế tiếp ở thẻ runner; trong danh sách thì không.
  Widget _kitAction(
    CheckInEntry row, {
    required bool pendingSync,
    bool primary = false,
  }) {
    if (pendingSync) {
      return const Text(
        'Xác nhận nhận kit sau khi đồng bộ.',
        style: TextStyle(color: AppColors.warning),
      );
    }
    if (!row.checkedIn) {
      return const SizedBox.shrink();
    }
    if (row.kitCollected) {
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StaffTag(
            'Đã nhận kit · ${_time(row.kitCollectedAt)}',
            color: AppColors.success,
          ),
          TextButton.icon(
            onPressed: () => _viewKitPhoto(row),
            style: _linkStyle,
            icon: const Icon(Icons.photo_outlined, size: 18),
            label: const Text('Xem ảnh xác nhận'),
          ),
        ],
      );
    }
    if (row.status != 'confirmed') return Text(row.registrationStatusLabel);
    final onPressed = _canScan ? () => _confirmKit(row) : null;
    final icon = c.kitBusy == row.registrationId
        ? _buttonSpinner
        : const Icon(Icons.inventory_2_outlined);
    const label = Text('Xác nhận đã nhận kit');
    return SizedBox(
      width: double.infinity,
      child: primary
          ? FilledButton.icon(onPressed: onPressed, icon: icon, label: label)
          : OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label),
    );
  }

  Widget _result(CheckInResult result) => StaffSection(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _resultPanel(result),
          _ticketType(result),
          if (!result.pendingSync && !result.requiresTicketClaim)
            _detail(
              Icons.checkroom_outlined,
              'Phát',
              [
                'BIB ${result.bibNumber}',
                ?result.shirtLine,
              ].join(' · '),
            ),
          KeyedSubtree(
            key: _resultKitKey,
            child: _kitAction(
              result,
              pendingSync: result.pendingSync,
              primary: true,
            ),
          ),
          if (!result.pendingSync && !result.kitCollected)
            const Text(
              'Trao BIB/áo xong thì bấm xác nhận. Chưa xác nhận nhận kit thì runner không được chuyển sang «Đang chạy» lúc xuất phát.',
              style: TextStyle(color: AppColors.textMuted),
            ),
          _scanNext(primary: !_kitPending(result)),
        ],
      ),
    ],
  );

  Widget _resultPanel(CheckInResult result) => StatusPanel(
    color: result.pendingSync
        ? AppColors.warning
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
        '${result.data['idNumber'] != null ? '\nCCCD: ${result.data['idNumber']}' : ''}'
        '${!result.pendingSync && result.checkedInAt != null ? '\nGiờ ghi nhận: ${_time(result.checkedInAt)}' : ''}'
        '${result.proxyName != null ? '\nNhận hộ: ${result.proxyName}${result.proxyIdNumberLast4 != null ? ' (CCCD …${result.proxyIdNumberLast4})' : ''}' : ''}',
  );

  Widget _ticketType(CheckInEntry row, {Widget? extra}) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      StaffTag(
        row.ticketLabel,
        color: row.groupId == null
            ? AppColors.textMuted
            : AppColors.textPrimary,
      ),
      ?extra,
      if (row.groupId case final id?)
        TextButton.icon(
          onPressed: c.busy || c.groupLoading || c.kitBusy != null
              ? null
              : () => _showGroup(id),
          style: _linkStyle,
          icon: const Icon(Icons.groups_outlined, size: 18),
          label: const Text('Xem thành viên'),
        ),
    ],
  );

  Widget _groupPanel(
    Map<String, PendingCheckIn> pending, {
    required VoidCallback onClose,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Thành viên trong nhóm',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Đóng danh sách nhóm',
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (c.groupLoading) const LinearProgressIndicator(),
          if (c.groupMembers.isNotEmpty)
            Text(
              '${c.groupMembers.length} thành viên · ${c.groupMembers.where((m) => m.checkedIn).length} đã check-in · ${c.groupMembers.where((m) => m.kitCollected).length} đã nhận kit',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          const Text(
            'Để check-in từng thành viên, hãy quét QR hoặc nhập BIB / CCCD trên màn hình chính.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          if (c.groupOffline)
            const StatusPanel(
              message:
                  'Danh sách nhóm đã lưu trên máy. Trạng thái có thể chưa được cập nhật.',
              icon: Icons.wifi_off,
              color: AppColors.warning,
            ),
          if (c.groupError case final error?)
            StatusPanel(
              message: error,
              color: AppColors.error,
              icon: Icons.error_outline,
              action: OutlinedButton(
                onPressed: c.groupLoading
                    ? null
                    : () => c.loadGroup(c.groupId!),
                child: const Text('Tải lại thành viên'),
              ),
            )
          else if (!c.groupLoading && c.groupMembers.isEmpty)
            const Text('Không có thành viên trong nhóm tại giải này.'),
        ],
      ),
      const SizedBox(height: 12),
      for (final member in c.groupMembers)
        _entry(
          member,
          pending[member.registrationId],
          inGroup: true,
        ),
    ],
  );

  Widget _entry(
    CheckInEntry row,
    PendingCheckIn? pending, {
    bool inGroup = false,
  }) {
    final color = pending?.error != null
        ? AppColors.error
        : row.checkedIn
        ? AppColors.success
        : pending != null
        ? AppColors.warning
        : AppColors.textSecondary;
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    row.fullName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: StaffTag(
                    row.status == 'confirmed'
                        ? label
                        : row.registrationStatusLabel,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  row.bibNumber.isEmpty
                      ? 'Chưa cấp BIB'
                      : 'BIB ${row.bibNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  row.distanceLabel,
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!inGroup)
              _ticketType(
                row,
                extra: row.status == 'confirmed' && !row.kitCollected
                    ? const StaffTag(
                        'Chưa nhận kit',
                        color: AppColors.textSecondary,
                      )
                    : null,
              )
            else
              StaffTag(
                row.isProxy ? 'Đăng ký hộ' : 'Chính chủ',
                color: AppColors.textMuted,
              ),
            if (row.checkedInAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Check-in lúc ${_time(row.checkedInAt)}',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ),
            if (pending?.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  pending!.error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            if (row.kitNotReceivedReportedAt != null && row.data['kitSupportResolvedAtUtc'] == null) ...[
              const SizedBox(height: 8),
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
  final Future<String?> Function(Uint8List photo) submit;

  const _KitConfirmationDialog({
    required this.runner,
    required this.picker,
    required this.submit,
  });
  @override
  State<_KitConfirmationDialog> createState() => _KitConfirmationDialogState();
}

class _KitConfirmationDialogState extends State<_KitConfirmationDialog> {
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
    final error = await widget.submit(photo);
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
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: AlertDialog(
      title: const Text('Xác nhận phát kit'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'BIB ${widget.runner.bibNumber} · ${widget.runner.fullName}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const Text(
              'Chỉ xác nhận khi đã trao kit trực tiếp cho VĐV. Check-in có mặt là thao tác riêng.',
            ),
            const Text('Chụp kit và BIB. Tránh chụp CCCD hoặc mã QR của vé.'),
            if (_photo case final photo?)
              Image.memory(photo, height: 140, fit: BoxFit.contain),
            OutlinedButton.icon(
              onPressed: _capturing || _submitting ? null : _capture,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(_photo == null ? 'Chụp ảnh' : 'Chụp lại'),
            ),
            if (_error case final error?)
              StatusPanel(
                message: error,
                icon: Icons.error_outline,
                color: AppColors.error,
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
