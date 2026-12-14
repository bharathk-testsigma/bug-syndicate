import 'package:bug_syndicate/ui/otp.dart';
import 'package:bug_syndicate/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(ValueNotifier<String> code, {bool paced = false}) => MaterialApp(
      theme: buildTheme(Palette.light),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: ValueListenableBuilder<String>(
            valueListenable: code,
            builder: (context, v, _) => OtpInput(value: v, onChanged: (x) => code.value = x, paced: paced),
          ),
        ),
      ),
    );

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
];

void main() {
  testWidgets('six key presses in a row fill all six boxes, none lost while focus moves', (tester) async {
    final code = ValueNotifier('');
    await tester.pumpWidget(_host(code));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(_digits[i], character: '${i + 1}');
    }
    await tester.pump();
    expect(code.value, '123456');
    for (var i = 0; i < 6; i++) {
      expect(find.descendant(of: find.byKey(ValueKey('otp-$i')), matching: find.text('${i + 1}')), findsOneWidget, reason: 'otp-$i');
    }
  });

  testWidgets('a whole code entered into the first box fills the code', (tester) async {
    final code = ValueNotifier('');
    await tester.pumpWidget(_host(code));
    await tester.pump();
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('otp-0')), matching: find.byType(TextField)), '654321');
    await tester.pump();
    expect(code.value, '654321');
  });

  testWidgets('backspace in an empty box clears the box before it', (tester) async {
    final code = ValueNotifier('');
    await tester.pumpWidget(_host(code));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7, character: '7');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit8, character: '8');
    await tester.pump();
    expect(code.value, '78');
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(code.value, '7');
  });
}
