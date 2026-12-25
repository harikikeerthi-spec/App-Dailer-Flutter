import 'package:flutter_test/flutter_test.dart';
import 'package:universal_dialer_app/main.dart';

void main() {
  testWidgets('DialerApp renders Pair Website login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const DialerApp());

    expect(find.text('Universal Dialer'), findsOneWidget);
    expect(find.text('Pair Website'), findsOneWidget);
    expect(find.text('Email Login'), findsOneWidget);
    expect(find.text('6-Digit Pairing Code'), findsOneWidget);
    expect(find.text('Connect to Website'), findsOneWidget);
  });
}
