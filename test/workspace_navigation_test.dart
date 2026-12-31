import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_mobile/core/theme/app_theme.dart';
import 'package:staff_mobile/features/authentication/domain/entities/user_entity.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/staff/presentation/screens/staff_profile_screen.dart';
import 'package:staff_mobile/shared/widgets/workspace_scaffold.dart';
import 'duty_fixture.dart';

void main() {
  testWidgets('Another event cannot be chosen while loading', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: WorkspaceScaffold(
          title: 'Race-staff',
          user: const UserEntity(
            username: 'staff',
            role: 'Race-staff',
            token: 'test',
          ),
          selectedEventId: 'A',
          tracking: dutyTrackingFixture(),
          onLogout: null,
          body: const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mở menu RaceDay'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'Chọn giải khác'))
          .enabled,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  });

  for (final role in ['Race-staff', 'Photographer']) {
    for (final width in [320.0, 768.0]) {
      testWidgets('$role navigation at width $width', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final assignment = StaffAssignment({
          'eventId': 'A',
          'eventName': 'Giải A',
          'role': role.toLowerCase(),
          'status': 'active',
        });
        String? selectedId;
        var logouts = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: StatefulBuilder(
              builder: (context, setState) => WorkspaceScaffold(
                title: role,
                user: UserEntity(
                  username: 'staff',
                  fullName: 'Nguyễn An',
                  role: role,
                  token: 'test',
                ),
                assignments: [assignment],
                selectedEventId: selectedId,
                onChooseEvent: selectedId == null
                    ? null
                    : () => setState(() => selectedId = null),
                onLogout: () => logouts++,
                onRefresh: () {},
                body: Center(
                  child: FilledButton(
                    onPressed: () => setState(() => selectedId = 'A'),
                    child: const Text('Vào giải'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Mở menu RaceDay'), findsNothing);
        expect(find.byIcon(Icons.menu_rounded), findsNothing);
        expect(tester.widget<Scaffold>(find.byType(Scaffold)).drawer, isNull);
        expect(find.byTooltip('Báo cáo sự cố'), findsNothing);
        await tester.tap(find.byTooltip('Thông tin nhân sự'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<StaffProfileScreen>(find.byType(StaffProfileScreen))
              .assignment,
          isNull,
        );
        expect(find.text('Nguyễn An'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Đăng xuất'));
        expect(logouts, 1);

        await tester.tap(find.text('Vào giải'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Mở menu RaceDay'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(find.byTooltip('Báo cáo sự cố'), findsOneWidget);
        await tester.tap(find.byTooltip('Mở menu RaceDay'));
        await tester.pumpAndSettle();
        expect(find.text('Đổi giải'), findsNothing);
        expect(find.text('Giải A'), findsOneWidget);
        expect(find.byType(SwitchListTile), findsOneWidget);
        expect(find.text('Báo cáo'), findsOneWidget);
        await tester.tap(find.text('Thông tin nhân sự'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<StaffProfileScreen>(find.byType(StaffProfileScreen))
              .assignment
              ?.eventId,
          'A',
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Mở menu RaceDay'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chọn giải khác'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Mở menu RaceDay'), findsNothing);
        expect(tester.widget<Scaffold>(find.byType(Scaffold)).drawer, isNull);
        expect(find.byTooltip('Đăng xuất'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
