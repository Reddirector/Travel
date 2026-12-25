import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_app/main.dart';

void main() {
  testWidgets('TravelApp renders Home and opens Spiti Valley folder', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: TravelApp()));
    await tester.pumpAndSettle();

    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Spiti Valley'), findsOneWidget);
    expect(find.text('South Goa'), findsOneWidget);

    await tester.tap(find.text('Spiti Valley'));
    await tester.pumpAndSettle();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Videos'), findsOneWidget);
  });
}
