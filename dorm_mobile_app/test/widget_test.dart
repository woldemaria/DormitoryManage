import 'package:flutter_test/flutter_test.dart';
import 'package:dorm_mobile_app/main.dart';
import 'package:dorm_mobile_app/modules/auth/views/login_view.dart';

void main() {
  testWidgets('DormApp displays login screen when unauthenticated', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const DormApp());
    await tester.pump();

    expect(find.byType(RootGate), findsOneWidget);
    expect(find.byType(LoginView), findsOneWidget);
    expect(find.text('Student Room Allocation'), findsNothing);
  });
}
