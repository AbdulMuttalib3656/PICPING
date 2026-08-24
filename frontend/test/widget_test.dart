import 'package:flutter_test/flutter_test.dart';
import 'package:facelinkai/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const FaceLinkAIApp());
    expect(find.byType(FaceLinkAIApp), findsOneWidget);
    // Advance fake async timer past the 1800ms splash delay
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 1000));
  });
}
