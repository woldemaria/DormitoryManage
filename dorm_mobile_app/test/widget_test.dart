import 'package:flutter_test/flutter_test.dart';
import 'package:dorm_mobile_app/main.dart';

void main() {
  testWidgets('DormApp renders AllocationView', (WidgetTester tester) async {
    await tester.pumpWidget(const DormApp());
    expect(find.text('Student Room Allocation'), findsOneWidget);
  });
}
