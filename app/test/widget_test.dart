import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_app/main.dart';

void main() {
  testWidgets('TravelApp shows Login screen when signed out', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const TravelApp());
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
  });

  testWidgets('TravelApp renders Home with bottom nav and opens Valley of Flowers', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const TravelApp(startSignedIn: true));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('HUI'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Valley of Flowers'), findsOneWidget);

    await tester.tap(find.text('Valley of Flowers'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Videos'), findsOneWidget);
    expect(find.text('Requests (1)'), findsOneWidget);
  });
}
