import 'package:flutter/foundation.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../domain/check_in_input.dart';
import '../../domain/check_in_models.dart';
import '../../domain/check_in_repository.dart';

class CheckInController extends ChangeNotifier {
  final CheckInRepository repository;
  CheckInController(this.repository);
  List<StaffAssignment> assignments = [];
  List<CheckInEntry> entries = [];
  List<PendingCheckIn> pending = [];
  StaffAssignment? selected;
  CheckInResult? lastResult;
  CheckInPreview? preview;
  CheckInInput? _previewInput;
  String? error;
  bool busy = false;
  bool offline = false;
  bool initialized = false;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> refresh() async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final loaded = await repository.assignments();
      if (_disposed) return;
      assignments = loaded.value
          .where(
            (a) => a.role == 'race-staff' && a.status.toLowerCase() == 'active',
          )
          .toList();
      offline = loaded.offline;
      final selectedId = selected?.eventId;
      if (selectedId != null) {
        final matches = assignments.where((a) => a.eventId == selectedId);
        selected = matches.isEmpty ? null : matches.first;
        if (selected == null) {
          entries = [];
          lastResult = null;
          cancelPreview();
          error = 'Bạn không còn được phân công tại giải này.';
        }
      } else if (assignments.isNotEmpty) {
        // Danh sách đã sắp: giải đang diễn ra hôm nay → giải sắp tới gần nhất → giải đã qua.
        selected = assignments.first;
        lastResult = null;
      }
      if (!offline) {
        offline = !await repository.synchronize(
          loaded.value.map((a) => a.eventId).toSet(),
        );
      }
      if (selected != null) await _loadEntries();
    } catch (e) {
      error = e.toString();
      // Do not keep an operable event context after authorization/load failures.
      if (e is! NetworkException) {
        selected = null;
        entries = [];
        cancelPreview();
      }
    } finally {
      if (!_disposed) {
        pending = await repository.pending();
        final last = lastResult;
        if (last != null &&
            last.pendingSync &&
            !pending.any(
              (p) =>
                  p.eventId == last.eventId &&
                  p.registrationId == last.registrationId,
            )) {
          final matches = entries.where(
            (e) => e.registrationId == last.registrationId && e.checkedIn,
          );
          if (matches.isNotEmpty) {
            lastResult = CheckInResult({
              ...matches.first.data,
              'eventId': last.eventId,
              'alreadyCheckedIn': false,
            });
          }
        }
        initialized = true;
        busy = false;
        notifyListeners();
      }
    }
  }

  void clearSelection() {
    if (busy || kitBusy != null || _disposed) return;
    selected = null;
    entries = [];
    lastResult = null;
    error = null;
    cancelPreview();
  }

  Future<void> select(StaffAssignment assignment) async {
    if (busy || _disposed) return;
    selected = assignment;
    cancelPreview();
    entries = [];
    lastResult = null;
    error = null;
    busy = true;
    notifyListeners();
    try {
      await _loadEntries();
      pending = await repository.pending();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _loadEntries() async {
    final loaded = await repository.entries(selected!.eventId);
    if (_disposed) return;
    entries = loaded.value;
    offline = offline || loaded.offline;
  }

  /// Lượt quét bị máy chủ chặn vì ngoài giờ nhận kit; màn hình hỏi lý do rồi gọi [submitOutsideWindow].
  CheckInInput? outsideWindowInput;
  String? outsideWindowMessage;

  Future<CheckInPreview?> submit(
    String value, {
    required bool fromQr,
    bool byIdNumber = false,
    String? proxyName,
    String? proxyIdNumber,
  }) async {
    if (busy || selected == null || _disposed) return null;
    cancelPreview();
    final eventId = selected!.eventId;
    final CheckInInput input;
    try {
      input =
          (fromQr
                  ? CheckInInput.qr(eventId, value)
                  : byIdNumber
                  ? CheckInInput.idNumber(eventId, value)
                  : CheckInInput.manual(eventId, value))
              .withHandover(proxyName: proxyName, proxyIdNumber: proxyIdNumber);
    } catch (e) {
      error = e.toString();
      lastResult = null;
      notifyListeners();
      return null;
    }
    busy = true;
    error = null;
    lastResult = null;
    notifyListeners();
    try {
      final result = await repository.preview(input);
      if (_disposed) return null;
      preview = result;
      _previewInput = input;
      offline = result.fromCache;
      return result;
    } catch (e) {
      error = e.toString();
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<CheckInResult?> verify() async {
    final input = _previewInput;
    if (input == null ||
        preview == null ||
        preview!.checkedIn ||
        selected?.eventId != input.eventId) {
      return null;
    }
    return _send(input);
  }

  void cancelPreview() {
    preview = null;
    _previewInput = null;
    outsideWindowInput = null;
    outsideWindowMessage = null;
    notifyListeners();
  }

  /// Gửi lại lượt quét vừa bị chặn, kèm lý do phát kit ngoài giờ.
  Future<CheckInResult?> submitOutsideWindow(String reason) async {
    final input = outsideWindowInput;
    if (input == null) return null;
    if (reason.trim().isEmpty) {
      error = 'Nhập lý do phát kit ngoài giờ.';
      notifyListeners();
      return null;
    }
    return _send(input.withHandover(outsideWindowReason: reason));
  }

  void cancelOutsideWindow() {
    outsideWindowInput = null;
    outsideWindowMessage = null;
    notifyListeners();
  }

  /// registrationId đang gửi «Xác nhận đã nhận kit».
  String? kitBusy;

  /// Bước 2 sau check-in (giống web): staff xác nhận đã trao kit. Cần mạng.
  /// Chưa xác nhận thì runner không được chuyển Running lúc xuất phát và không thấy nút «Chưa nhận kit».
  Future<bool> confirmKit(String registrationId) async {
    final eventId = selected?.eventId;
    if (eventId == null || kitBusy != null || _disposed) return false;
    kitBusy = registrationId;
    error = null;
    notifyListeners();
    try {
      final at = await repository.confirmKit(eventId, registrationId);
      if (_disposed) return false;
      final value = at.toUtc().toIso8601String();
      entries = [
        for (final e in entries)
          e.registrationId == registrationId
              ? CheckInEntry({...e.data, 'kitCollectedAtUtc': value})
              : e,
      ];
      final last = lastResult;
      if (last != null && last.registrationId == registrationId) {
        lastResult = CheckInResult({...last.data, 'kitCollectedAtUtc': value});
      }
      return true;
    } catch (e) {
      error = e is AppException ? e.message : e.toString();
      return false;
    } finally {
      kitBusy = null;
      notifyListeners();
    }
  }

  Future<CheckInResult?> _send(CheckInInput input) async {
    if (busy || _disposed) return null;
    busy = true;
    error = null;
    lastResult = null;
    outsideWindowInput = null;
    outsideWindowMessage = null;
    notifyListeners();
    try {
      final result = await repository.checkIn(input);
      if (_disposed) return null;
      lastResult = result;
      cancelPreview();
      offline = result.fromCache;
      pending = await repository.pending();
      if (!result.pendingSync) {
        // Reflect the committed result even if refreshing the full list fails later.
        // Giữ cờ «VĐV báo chưa nhận kit» của dòng cũ: kết quả check-in không trả trường này.
        final previous = entries.where(
          (e) => e.registrationId == result.registrationId,
        );
        final updated = CheckInEntry({
          if (previous.isNotEmpty) ...previous.first.data,
          ...result.data,
          'checkedIn': true,
        });
        entries = [
          updated,
          ...entries.where((e) => e.registrationId != result.registrationId),
        ];
      }
      return result;
    } on AppException catch (e) {
      if (e.code == CheckInInput.outsideWindowCode) {
        outsideWindowInput = input;
        outsideWindowMessage = e.message;
      } else {
        error = e.toString();
      }
      return null;
    } catch (e) {
      error = e.toString();
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
