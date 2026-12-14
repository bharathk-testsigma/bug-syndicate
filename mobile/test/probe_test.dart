import 'package:flutter_test/flutter_test.dart';
import 'package:bug_syndicate/main.dart';

void main() {
  testWidgets('probe app renders', (tester) async {
    await tester.pumpWidget(const ProbeApp());
    expect(find.text('Probe'), findsOneWidget);
  });
}
