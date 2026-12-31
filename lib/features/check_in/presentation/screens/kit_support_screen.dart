import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../data/datasources/check_in_remote_data_source.dart';
import '../../domain/check_in_input.dart';
import '../../domain/check_in_models.dart';
import '../controller/check_in_controller.dart';
import 'qr_scanner_screen.dart';

const kitSupportOutcomes = {
  'supplemented': 'Đã trao bổ sung kit',
  'verified': 'Đã nhận đủ kit',
  'other': 'Kết quả khác',
};

String _time(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  return date == null
      ? '—'
      : DateFormat('HH:mm · dd/MM/yyyy').format(date.toLocal());
}

Future<void> _viewPhoto(
  BuildContext context,
  Future<Uint8List> Function() load,
  String title,
) {
  late final image = load();
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 450,
        height: MediaQuery.sizeOf(context).height * .5,
        child: FutureBuilder<Uint8List>(
          future: image,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text('Không tải được ảnh. Hãy đóng rồi thử lại.'),
              );
            }
            if (snapshot.data case final bytes?) {
              return InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    semanticLabel: title,
                    errorBuilder: (_, _, _) => const Text('Không mở được ảnh.'),
                  ),
                ),
              );
            }
            return const Center(child: CircularProgressIndicator());
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}

class KitSupportScreen extends StatefulWidget {
  final StaffAssignment assignment;
  final CheckInController controller;
  final CheckInRemoteDataSource? remote;
  final ImagePicker? imagePicker;
  const KitSupportScreen({
    super.key,
    required this.assignment,
    required this.controller,
    this.remote,
    this.imagePicker,
  });
  @override
  State<KitSupportScreen> createState() => _KitSupportScreenState();
}

class _KitSupportScreenState extends State<KitSupportScreen> {
  late final remote = widget.remote ?? CheckInRemoteDataSource();
  final search = TextEditingController();
  List<Json> rows = [];
  bool resolved = false, loading = false, refreshing = false;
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
    search.dispose();
    super.dispose();
  }

  void _contextChanged() {
    if (!valid) {
      setState(() => rows = []);
    } else if (widget.controller.busy) {
      refreshing = true;
    } else if (refreshing) {
      refreshing = false;
      _load();
    }
  }

  Future<void> _load() async {
    if (loading || !valid) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await remote.kitSupport(widget.assignment.eventId);
      if (mounted && valid) setState(() => rows = result);
    } catch (e) {
      if (mounted) {
        setState(() {
          rows = [];
          error = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => QrScannerScreen(
          eventName: widget.assignment.eventName,
          onManualLookup: () {},
        ),
      ),
    );
    if (raw == null || !mounted || !valid) return;
    try {
      final bib = CheckInInput.qr(widget.assignment.eventId, raw).offlineBib;
      if (bib == null) {
        throw AppException(
          'QR không có BIB. Vui lòng nhập BIB để tìm yêu cầu.',
        );
      }
      final matches = rows.where((row) => row['bibNumber'] == bib).toList();
      if (matches.length != 1) {
        throw AppException(
          'Không tìm thấy yêu cầu duy nhất cho BIB $bib. Hãy làm mới danh sách hoặc nhập BIB.',
        );
      }
      await _open(matches.single);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _open(Json row) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _KitSupportDialog(
        row: row,
        remote: remote,
        eventId: widget.assignment.eventId,
        valid: () => valid,
        picker: widget.imagePicker ?? ImagePicker(),
      ),
    );
    if (done == true && mounted && valid) {
      await _load();
      await widget.controller.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = rows.where((r) => r['status'] == 'pending').length;
    final query = search.text.trim().toLowerCase();
    final visible = rows
        .where(
          (r) =>
              (r['status'] == 'resolved') == resolved &&
              '${r['bibNumber']} ${r['fullName']}'.toLowerCase().contains(
                query,
              ),
        )
        .toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: StaffContent(
        children: [
          StaffHeader(
            icon: Icons.inventory_2_outlined,
            title: 'Hỗ trợ kit',
            subtitle: widget.assignment.eventName,
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text('Chờ xử lý ($pending)')),
              ButtonSegment(
                value: true,
                label: Text('Đã xử lý (${rows.length - pending})'),
              ),
            ],
            selected: {resolved},
            onSelectionChanged: (value) =>
                setState(() => resolved = value.single),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Tìm theo BIB hoặc tên',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: loading || !valid ? null : _scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Quét QR tìm yêu cầu'),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: StatusPanel(
                message: error!,
                icon: Icons.error_outline,
                color: AppColors.error,
                action: TextButton(
                  onPressed: loading ? null : _load,
                  child: const Text('Tải lại'),
                ),
              ),
            ),
          if (!loading && error == null && visible.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Không có yêu cầu phù hợp. Kéo xuống để làm mới.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted),
              ),
            ),
          for (final row in visible)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                isThreeLine: true,
                title: Text(
                  'BIB ${row['bibNumber']} · ${row['fullName']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${row['distanceLabel'] ?? ''}\nGửi lúc ${_time(row['reportedAtUtc'])}\n${row['note'] ?? 'Không có ghi chú'}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: loading || !valid ? null : () => _open(row),
              ),
            ),
        ],
      ),
    );
  }
}

class _KitSupportDialog extends StatefulWidget {
  final Json row;
  final String eventId;
  final CheckInRemoteDataSource remote;
  final bool Function() valid;
  final ImagePicker picker;
  const _KitSupportDialog({
    required this.row,
    required this.eventId,
    required this.remote,
    required this.valid,
    required this.picker,
  });
  @override
  State<_KitSupportDialog> createState() => _KitSupportDialogState();
}

class _KitSupportDialogState extends State<_KitSupportDialog> {
  final note = TextEditingController();
  String outcome = 'verified';
  Uint8List? photo;
  String? error;
  bool sending = false, capturing = false;
  bool get resolved => widget.row['status'] == 'resolved';
  String get id => widget.row['registrationId'] as String;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    setState(() {
      capturing = true;
      error = null;
    });
    try {
      final file = await widget.picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 75,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        throw AppException('Ảnh tối đa 2 MB. Vui lòng chụp lại.');
      }
      if (mounted) setState(() => photo = bytes);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Không chụp được ảnh hợp lệ. Kiểm tra quyền camera và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => capturing = false);
    }
  }

  Future<void> _send() async {
    if (!widget.valid()) {
      setState(() => error = 'Phân công hoặc giải đang chọn đã thay đổi.');
      return;
    }
    if (outcome == 'other' && note.text.trim().isEmpty) {
      setState(() => error = 'Vui lòng ghi rõ kết quả xử lý.');
      return;
    }
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await widget.remote.resolveKitSupport(
        widget.eventId,
        id,
        outcome,
        note.text.trim(),
        photo: outcome == 'supplemented' ? photo : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          sending = false;
          error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !sending,
    child: AlertDialog(
      title: Text(resolved ? 'Yêu cầu đã xử lý' : 'Xử lý hỗ trợ kit'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'BIB ${widget.row['bibNumber']} · ${widget.row['fullName']}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text('Gửi lúc ${_time(widget.row['reportedAtUtc'])}'),
              Text('Runner báo: ${widget.row['note'] ?? 'Chưa nhận được kit'}'),
              const SizedBox(height: 12),
              Text(
                'Lần trao kit ban đầu: ${_time(widget.row['kitCollectedAtUtc'])}',
              ),
              if (widget.row['hasKitPhoto'] == true) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: sending
                      ? null
                      : () => _viewPhoto(
                          context,
                          () => widget.remote.kitPhoto(id),
                          'Ảnh trao kit ban đầu',
                        ),
                  icon: const Icon(Icons.photo_outlined),
                  label: const Text('Xem ảnh xác nhận'),
                ),
              ],
              if (resolved) ...[
                Text(kitSupportOutcomes[widget.row['outcome']] ?? 'Đã xử lý'),
                Text(widget.row['resolutionNote'] as String? ?? ''),
                Text('Hoàn tất: ${_time(widget.row['resolvedAtUtc'])}'),
                Text(
                  'Nhân sự xử lý: ${widget.row['resolvedByName'] ?? 'Ban tổ chức'}',
                ),
                if (widget.row['hasResolutionPhoto'] == true)
                  TextButton(
                    onPressed: () => _viewPhoto(
                      context,
                      () => widget.remote.kitResolutionPhoto(id),
                      'Ảnh trao bổ sung kit',
                    ),
                    child: const Text('Xem ảnh trao bổ sung'),
                  ),
              ] else ...[
                const SizedBox(height: 12),
                const Text(
                  'Đối chiếu vé, BIB và ảnh với runner tại quầy trước khi hoàn tất.',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: outcome,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kết quả xử lý'),
                  items: [
                    for (final item in kitSupportOutcomes.entries)
                      DropdownMenuItem(
                        value: item.key,
                        child: Text(
                          item.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: sending || capturing
                      ? null
                      : (value) => setState(() {
                          outcome = value!;
                          error = null;
                        }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  maxLength: 500,
                  maxLines: 3,
                  enabled: !sending,
                  decoration: InputDecoration(
                    labelText: outcome == 'other'
                        ? 'Ghi chú kết quả (bắt buộc)'
                        : 'Ghi chú kết quả',
                  ),
                ),
                if (outcome == 'supplemented') ...[
                  const Text(
                    'Chụp kit/vật phẩm bổ sung và BIB; tránh chụp CCCD hoặc mã QR. Ảnh mới được lưu cùng lịch sử, tối đa 2 MB.',
                  ),
                  const SizedBox(height: 12),
                  if (photo != null) ...[
                    Image.memory(photo!, height: 140, fit: BoxFit.contain),
                    const SizedBox(height: 12),
                  ],
                  OutlinedButton.icon(
                    onPressed: sending || capturing ? null : _capture,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(
                      capturing
                          ? 'Đang chụp…'
                          : photo == null
                          ? 'Chụp ảnh bổ sung'
                          : 'Chụp lại',
                    ),
                  ),
                ],
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: StatusPanel(
                    message: error!,
                    icon: Icons.error_outline,
                    color: AppColors.error,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: sending ? null : () => Navigator.pop(context),
          child: Text(resolved ? 'Đóng' : 'Hủy'),
        ),
        if (!resolved)
          FilledButton(
            onPressed:
                sending ||
                    capturing ||
                    (outcome == 'supplemented' && photo == null)
                ? null
                : _send,
            child: Text(sending ? 'Đang gửi…' : 'Hoàn tất xử lý'),
          ),
      ],
    ),
  );
}
