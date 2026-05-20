import 'package:flutter_test/flutter_test.dart';
import 'package:my_utilities/main.dart';

void main() {
  testWidgets('App builds', (WidgetTester tester) async {
    await tester.pumpWidget(const MyUtilitiesApp());
    expect(find.byType(MyUtilitiesApp), findsOneWidget);
  });
}
