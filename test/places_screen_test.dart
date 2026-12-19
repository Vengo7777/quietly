import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quiet_route/app_state.dart';
import 'package:quiet_route/screens/places_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('catalog search and empty saved state work', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await tester.runAsync(() => state.load());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlacesScreen(state: state)),
      ),
    );
    expect(find.text('Маленькие открытия'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Достоевского');
    await tester.pump();
    expect(find.text('Библиотека имени Достоевского'), findsOneWidget);
    final count = state.places
        .where(
          (p) =>
              '${p.name} ${p.address}'.toLowerCase().contains('достоевского'),
        )
        .length;
    expect(find.text('Найдено $count'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlacesScreen(
            key: const ValueKey('saved'),
            state: state,
            saved: true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.text('Сохраните понравившиеся места с помощью сердечка.'),
      findsOneWidget,
    );
    state.dispose();
  });
}
