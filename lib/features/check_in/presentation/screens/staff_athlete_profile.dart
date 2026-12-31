import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../data/datasources/check_in_remote_data_source.dart';
import '../../domain/check_in_models.dart';
import '../../domain/staff_athlete.dart';

Uri? staffPhoneUri(String? raw) {
  final phone = (raw ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
  return !RegExp(r'[0-9]').hasMatch(phone)
      ? null
      : Uri(scheme: 'tel', path: phone);
}

Uri? staffDocumentUri(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = Uri.tryParse(raw.trim());
  if (parsed == null) return null;
  final uri = Uri.parse(ApiEndpoints.baseUrl).resolveUri(parsed);
  return ['http', 'https'].contains(uri.scheme) ? uri : null;
}

class StaffAthleteProfile extends StatefulWidget {
  final StaffAthlete athlete;
  final String eventId;
  final CheckInRemoteDataSource remote;
  const StaffAthleteProfile({
    super.key,
    required this.athlete,
    required this.eventId,
    required this.remote,
  });
  @override
  State<StaffAthleteProfile> createState() => _StaffAthleteProfileState();
}

class _StaffAthleteProfileState extends State<StaffAthleteProfile> {
  late Future<Json>? future = widget.athlete.canLookup ? _load() : null;
  Future<Json> _load() =>
      widget.remote.athleteProfile(widget.eventId, widget.athlete);
  Future<void> _open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      /* Display a message when no app can open the link. */
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không mở được liên kết. Vui lòng thử lại.'),
        ),
      );
    }
  }

  String _date(dynamic raw, {bool time = false}) {
    final date = DateTime.tryParse(raw?.toString() ?? '');
    return date == null
        ? 'Chưa cập nhật'
        : time
        ? DateFormat('HH:mm · dd/MM/yyyy').format(date.toLocal())
        : DateFormat('dd/MM/yyyy').format(date);
  }

  Widget _field(String label, dynamic value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        SelectableText(
          value == null || value.toString().trim().isEmpty
              ? 'Chưa cập nhật'
              : value.toString(),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: future,
    builder: (context, snapshot) {
      final detail =
          snapshot.connectionState == ConnectionState.done && !snapshot.hasError
          ? snapshot.data
          : null;
      final profile = detail ?? widget.athlete.data;
      final codes = (profile['medicalCodes'] as List?)?.cast<String>();
      final conditions = codes?.where((c) => c != 'none').toList();
      final medical = const {
        'asthma': 'Hen suyễn',
        'allergy': 'Dị ứng',
        'cardiovascular': 'Bệnh lý tim mạch',
        'respiratory': 'Bệnh lý hô hấp',
        'cns': 'Bệnh lý hệ thần kinh trung ương',
        'injury': 'Chấn thương',
        'thermoregulation': 'Rối loạn thân nhiệt',
        'electrolyte': 'Rối loạn nước điện giải',
        'consciousness': 'Rối loạn tri giác',
        'seizure': 'Co giật',
        'pregnancy': 'Đang mang thai',
      };
      final document = staffDocumentUri(detail?['healthCertUrl'] as String?);
      final emergencyPhone = detail?['emergencyContactPhone'] as String?;
      final call = staffPhoneUri(emergencyPhone);
      final phone = staffPhoneUri(profile['phone'] as String?);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  detail?['runnerName'] as String? ?? widget.athlete.fullName,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  'BIB ${widget.athlete.bib.isEmpty ? "—" : widget.athlete.bib} · ${widget.athlete.distance}',
                ),
                StaffTag(
                  staffAthleteStatus(profile['status'] as String?),
                  color: AppColors.textSecondary,
                ),
              ],
            ),
            if (!widget.athlete.canLookup)
              const StatusPanel(
                message:
                    'Chỉ tra cứu hồ sơ chi tiết và liên hệ khẩn cấp khi VĐV có BIB và đã xác nhận hoặc hoàn thành giải.',
              ),
            if (widget.athlete.canLookup &&
                snapshot.connectionState != ConnectionState.done)
              const Padding(
                padding: EdgeInsets.all(16),
                child: LinearProgressIndicator(),
              ),
            if (snapshot.hasError)
              StatusPanel(
                icon: Icons.error_outline,
                color: AppColors.error,
                message: snapshot.error.toString(),
                action: TextButton(
                  onPressed: () {
                    final next = _load();
                    setState(() {
                      future = next;
                    });
                  },
                  child: const Text('Thử lại hồ sơ'),
                ),
              ),
            if (detail != null)
              StaffSection(
                title: 'Liên hệ khẩn cấp',
                children: [
                  _field('Người liên hệ', detail['emergencyContactName']),
                  _field('Quan hệ', detail['emergencyContactRelationship']),
                  _field('Số điện thoại khẩn cấp', emergencyPhone),
                  if (call != null)
                    FilledButton.icon(
                      onPressed: () => _open(call),
                      icon: const Icon(Icons.phone),
                      label: const Text('Gọi liên hệ khẩn cấp'),
                    ),
                ],
              ),
            StaffSection(
              title: 'Thông tin cá nhân',
              children: [
                _field('Điện thoại VĐV', profile['phone']),
                if (phone != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton.icon(
                      onPressed: () => _open(phone),
                      icon: const Icon(Icons.phone),
                      label: const Text('Gọi VĐV'),
                    ),
                  ),
                _field('Ngày sinh', _date(profile['dateOfBirth'])),
                _field(
                  'Giới tính',
                  const {
                        'male': 'Nam',
                        'female': 'Nữ',
                        'other': 'Khác',
                      }[profile['gender']?.toString().toLowerCase()] ??
                      profile['gender'],
                ),
                if (detail != null) ...[
                  _field('Email', detail['email']),
                  _field('CCCD / Hộ chiếu', detail['idNumber']),
                  _field(
                    'Hình thức đăng ký',
                    detail['isProxy'] == true ? 'Đăng ký hộ' : 'Tự đăng ký',
                  ),
                ],
              ],
            ),
            StaffSection(
              title: 'Sức khỏe',
              children: [
                _field(
                  'Bệnh lý đã khai',
                  conditions?.isNotEmpty == true
                      ? conditions!.map((c) => medical[c] ?? c).join(', ')
                      : codes?.contains('none') == true
                      ? 'Không có bệnh lý'
                      : null,
                ),
                _field('Nhóm máu', profile['bloodType']),
                if (detail != null)
                  _field('Giấy khám sức khỏe', detail['healthCertFileName']),
                if (document != null)
                  TextButton.icon(
                    onPressed: () => _open(document),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Mở giấy khám sức khỏe'),
                  ),
              ],
            ),
            StaffSection(
              title: 'Ngày đua',
              children: [
                _field(
                  'Check-in',
                  _date(profile['checkedInAtUtc'], time: true),
                ),
                _field(
                  'Nhận kit',
                  _date(widget.athlete.data['kitCollectedAtUtc'], time: true),
                ),
                _field(
                  'Trạng thái thi đấu',
                  staffAthleteStatus(profile['raceStatus'] as String?),
                ),
                _field(
                  'Xuất phát',
                  _date(widget.athlete.data['startedAtUtc'], time: true),
                ),
                _field('Về đích', _date(profile['finishedAtUtc'], time: true)),
              ],
            ),
            StaffSection(
              title: 'Áo thi đấu',
              children: [
                _field('Cỡ áo', profile['shirtSize']),
                _field('Loại áo', profile['shirtType']),
                _field('Màu áo', profile['shirtColor']),
              ],
            ),
            if (detail != null)
              StaffSection(
                title: 'Đăng ký và cam kết',
                children: [
                  _field('Mã đăng ký', detail['registrationId']),
                  _field(
                    'Miễn trừ trách nhiệm',
                    detail['waiverAccepted'] == true
                        ? 'Đã đồng ý'
                        : 'Chưa đồng ý',
                  ),
                  _field(
                    'Thời điểm đồng ý',
                    _date(detail['waiverAcceptedAtUtc'], time: true),
                  ),
                ],
              ),
          ],
        ),
      );
    },
  );
}
