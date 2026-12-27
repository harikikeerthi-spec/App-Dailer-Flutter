import 'package:flutter_test/flutter_test.dart';
import 'package:universal_dialer_app/main.dart';

void main() {
  testWidgets('DialerApp renders pairing-only login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const DialerApp());

    expect(find.text('Universal Dialer'), findsOneWidget);
    expect(find.text('6-Digit Pairing Code'), findsOneWidget);
    expect(find.text('Connect to Website'), findsOneWidget);
    expect(find.text('Email Login'), findsNothing);
    expect(find.text('Dialer API Server URL'), findsNothing);
  });
}
