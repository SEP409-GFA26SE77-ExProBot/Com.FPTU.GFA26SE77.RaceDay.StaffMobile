import 'package:flutter/foundation.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../domain/check_in_input.dart';
import '../../domain/check_in_models.dart';
import '../../domain/check_in_repository.dart';
import '../../../staff/data/staff_event_selection_store.dart';
import '../../../staff/domain/staff_assignment_schedule.dart';

class CheckInController extends ChangeNotifier {
  final CheckInRepository repository;
  final StaffEventSelectionStore? selectionStore;
  CheckInController(this.repository, {this.selectionStore});
  bool _selectionRestored = false;
  List<StaffAssignment> assignments = [];
  List<CheckInEntry> entries = [];
  List<PendingCheckIn> pending = [];
  StaffAssignment? selected;
  CheckInResult? lastResult;
  CheckInPreview? preview;
  CheckInInput? _previewInput;
  String? groupId, groupError;
  List<CheckInEntry> groupMembers = [];
  bool groupLoading = false, groupOffline = false;
  int _groupVersion = 0;
  String? error;
  String? selectionNotice;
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
    if (busy || kitBusy != null || _disposed) return;
    busy = true;
    error = null;
    selectionNotice = null;
    notifyListeners();
    try {
      final loaded = await repository.assignments();
      if (_disposed) return;
      assignments = sortStaffAssignments(
        loaded.value
            .where(
              (a) =>
                  a.role == 'race-staff' && a.status.toLowerCase() == 'active',
            )
            .toList(),
      );
      offline = loaded.offline;
      final savedId = selectionStore?.eventId;
      final selectedId =
          selected?.eventId ?? (!_selectionRestored ? savedId : null);
      if (!offline &&
          savedId != null &&
          !assignments.any((a) => a.eventId == savedId)) {
        await selectionStore!.clear();
      }
      if (selectedId != null) {
        final matches = assignments.where((a) => a.eventId == selectedId);
        selected = matches.isEmpty ? null : matches.first;
        if (selected == null) {
          closeGroup();
          entries = [];
          lastResult = null;
          cancelPreview();
          selectionNotice = offline
              ? 'Chưa có phân công đã lưu cho giải đã chọn. Kết nối mạng để kiểm tra lại.'
              : 'Bạn không còn được phân công tại giải này. Vui lòng chọn lại.';
        }
      }
      _selectionRestored = !offline || selected != null;
      if (!offline) {
        offline = !await repository.synchronize(
          loaded.value.map((a) => a.eventId).toSet(),
        );
      }
      if (selected != null) await _loadEntries();
      if (selected != null && groupId != null) await loadGroup(groupId!);
    } catch (e) {
      error = e.toString();
      // Do not keep an operable event context after authorization/load failures.
      if (e is! NetworkException) {
        _selectionRestored = false;
        selected = null;
        closeGroup();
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
    closeGroup();
    entries = [];
    lastResult = null;
    error = null;
    cancelPreview();
  }

  Future<void> select(StaffAssignment assignment) async {
    if (busy || kitBusy != null || _disposed) return;
    final current = assignments
        .where((a) => a.eventId == assignment.eventId)
        .firstOrNull;
    if (current == null) return;
    selected = current;
    selectionNotice = null;
    closeGroup();
    cancelPreview();
    entries = [];
    lastResult = null;
    error = null;
    busy = true;
    notifyListeners();
    try {
      await selectionStore?.save(current.eventId);
      if (_disposed) return;
      _selectionRestored = true;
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

  void closeGroup() {
    _groupVersion++;
    groupId = null;
    groupMembers = [];
    groupError = null;
    groupLoading = false;
    groupOffline = false;
    notifyListeners();
  }

  Future<void> loadGroup(String id) async {
    final eventId = selected?.eventId;
    if (_disposed || eventId == null) return;
    final version = ++_groupVersion;
    if (groupId != id) groupMembers = [];
    groupId = id;
    groupError = null;
    groupLoading = true;
    notifyListeners();
    try {
      final loaded = await repository.groupMembers(eventId, id);
      if (_disposed ||
          version != _groupVersion ||
          selected?.eventId != eventId) {
        return;
      }
      groupMembers = loaded.value;
      groupOffline = loaded.offline;
    } catch (e) {
      if (_disposed || version != _groupVersion) return;
      groupError = e.toString();
      groupMembers = [];
    } finally {
      if (!_disposed && version == _groupVersion) {
        groupLoading = false;
        notifyListeners();
      }
    }
  }

  /// Lượt quét bị máy chủ chặn vì ngoài giờ nhận kit; màn hình hỏi lý do rồi gọi [submitOutsideWindow].
  CheckInInput? outsideWindowInput;
  String? outsideWindowMessage;

  Future<CheckInPreview?> submit(
    String value, {
    required bool fromQr,
    bool byIdNumber = false,
  }) async {
    if (busy || selected == null || _disposed) return null;
    cancelPreview();
    final eventId = selected!.eventId;
    final CheckInInput input;
    try {
      input = fromQr
          ? CheckInInput.qr(eventId, value)
          : byIdNumber
          ? CheckInInput.idNumber(eventId, value)
          : CheckInInput.manual(eventId, value);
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
      if (result.groupId case final id?) {
        await loadGroup(id);
      } else {
        closeGroup();
      }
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
    if (preview!.requiresTicketClaim && !preview!.canConfirmPresence) {
      error = 'VĐV cần nhận vé hợp lệ trước khi xác nhận có mặt.';
      notifyListeners();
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

  /// Xác nhận trao kit qua mạng sau khi check-in đã được máy chủ ghi nhận.
  Future<bool> confirmKit(
    String registrationId, {
    String? outsideWindowReason,
    List<int>? photo,
  }) async {
    final eventId = selected?.eventId;
    if (eventId == null || kitBusy != null || _disposed) return false;
    final runner = preview?.registrationId == registrationId
        ? preview
        : [...entries, ...groupMembers]
              .where((row) => row.registrationId == registrationId)
              .firstOrNull;
    if (runner == null || !runner.checkedIn || runner.status == 'pending_sync') {
      error = 'VĐV cần check-in và đồng bộ trước khi nhận kit.';
      notifyListeners();
      return false;
    }
    kitBusy = registrationId;
    error = null;
    notifyListeners();
    try {
      final reason = outsideWindowReason?.trim();
      final handover = <String, dynamic>{
        if (reason != null && reason.isNotEmpty) 'outsideWindowReason': reason,
        'photo': ?photo,
      };
      final at = await repository.confirmKit(
        eventId,
        registrationId,
        handover: handover,
      );
      if (_disposed) return false;
      final value = at.toUtc().toIso8601String();
      entries = [
        for (final e in entries)
          e.registrationId == registrationId
              ? CheckInEntry({...e.data, 'kitCollectedAtUtc': value})
              : e,
      ];
      groupMembers = [
        for (final e in groupMembers)
          e.registrationId == registrationId
              ? CheckInEntry({...e.data, 'kitCollectedAtUtc': value})
              : e,
      ];
      if (preview?.registrationId == registrationId) {
        preview = CheckInPreview({
          ...preview!.data,
          'kitCollectedAtUtc': value,
        });
      }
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
        groupMembers = [
          for (final e in groupMembers)
            e.registrationId == result.registrationId
                ? CheckInEntry({...e.data, ...updated.data})
                : e,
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
