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
  final bool Function()? canUseOperations;
  CheckInController(
    this.repository, {
    this.selectionStore,
    this.canUseOperations,
  });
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
  bool get canOperate => canUseOperations?.call() ?? true;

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
                  a.role == 'race-staff' &&
                  a.status.toLowerCase() == 'active' &&
                  staffAssignmentPhase(a) != 'past',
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
      if (!offline && (canUseOperations?.call() ?? true)) {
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
    if (!(canUseOperations?.call() ?? true)) {
      clearDutyData();
      return;
    }
    final eventId = selected!.eventId;
    final loaded = await repository.entries(eventId);
    if (_disposed || !canOperate || selected?.eventId != eventId) return;
    entries = loaded.value;
    offline = offline || loaded.offline;
  }

  void clearDutyData() {
    entries = [];
    lastResult = null;
    closeGroup();
    cancelPreview();
    notifyListeners();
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
    if (_disposed || eventId == null || !canOperate) return;
    final version = ++_groupVersion;
    if (groupId != id) groupMembers = [];
    groupId = id;
    groupError = null;
    groupLoading = true;
    notifyListeners();
    try {
      final loaded = await repository.groupMembers(eventId, id);
      if (_disposed ||
          !canOperate ||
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

  Future<CheckInPreview?> submit(
    String value, {
    required bool fromQr,
    bool byIdNumber = false,
  }) async {
    if (busy || selected == null || _disposed || !canOperate) return null;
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
      if (_disposed || !canOperate) return null;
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

  /// Quét QR vé là check-in luôn, staff không phải bấm xác nhận. Vẫn dừng ở bước đối chiếu khi
  /// QR chỉ chứa số BIB, vé đã check-in / đang chờ đồng bộ, hoặc máy chủ từ chối.
  Future<void> scan(String raw) async {
    final runner = await submit(raw, fromQr: true);
    if (runner == null ||
        runner.checkedIn ||
        !runner.canConfirmPresence ||
        _previewInput?.qrPayload == null ||
        pending.any(
          (p) =>
              p.eventId == runner.eventId &&
              p.registrationId == runner.registrationId,
        )) {
      return;
    }
    await verify();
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
    notifyListeners();
  }

  /// registrationId đang gửi «Xác nhận đã nhận kit».
  String? kitBusy;

  /// Xác nhận trao kit qua mạng sau khi check-in đã được máy chủ ghi nhận.
  Future<bool> confirmKit(String registrationId, {List<int>? photo}) async {
    final eventId = selected?.eventId;
    if (eventId == null || kitBusy != null || _disposed || !canOperate) {
      return false;
    }
    final runner = preview?.registrationId == registrationId
        ? preview
        : [
            ...entries,
            ...groupMembers,
          ].where((row) => row.registrationId == registrationId).firstOrNull;
    if (runner == null ||
        !runner.checkedIn ||
        runner.status == 'pending_sync') {
      error = 'VĐV cần check-in và đồng bộ trước khi nhận kit.';
      notifyListeners();
      return false;
    }
    kitBusy = registrationId;
    error = null;
    notifyListeners();
    try {
      final handover = <String, dynamic>{'photo': ?photo};
      final at = await repository.confirmKit(
        eventId,
        registrationId,
        handover: handover,
      );
      if (_disposed || !canOperate) return false;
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
    if (busy || _disposed || !canOperate) return null;
    busy = true;
    error = null;
    lastResult = null;
    // Chỉ giữ trong bộ nhớ để staff đối chiếu khi trao kit, không lưu CCCD xuống máy.
    final idNumber = preview?.idNumber;
    notifyListeners();
    try {
      final result = await repository.checkIn(input);
      if (_disposed || !canOperate) return null;
      lastResult = CheckInResult({...result.data, 'idNumber': ?idNumber});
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
      error = e.message;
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
