import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiet_route/widgets/route_selection.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state_test.dart' show mockState;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'all route choices shown, manual selection recalculates and confirmation returns to planner',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final s = mockState();
      await tester.runAsync(() async {
        await s.load();
        await s.buildRoute();
      });
      tester.view.physicalSize = const Size(900, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool? confirmed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () async {
                  confirmed = await showRouteSelection(ctx, s);
                },
                child: const Text('Выбрать'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Выбрать'));
      await tester.pumpAndSettle();
      expect(find.text('Выберите свои остановки'), findsOneWidget);
      expect(find.textContaining('выбрано 0'), findsOneWidget);
      expect(find.text('1.0 км'), findsOneWidget);
      expect(find.text('1.5 км'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(Checkbox).first,
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(s.stops.length, 1);
      expect(find.text('Пересчитываем прогулку…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(s.walk, isNotNull);
      await tester.tap(find.text('Подтвердить и начать'));
      await tester.pumpAndSettle();
      expect(s.routeConfirmed, true);
      expect(confirmed, true);
      expect(find.text('Выберите свои остановки'), findsNothing);
      s.dispose();
    },
  );
}
