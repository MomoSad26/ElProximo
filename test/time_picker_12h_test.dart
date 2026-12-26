import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/core/widgets/time_picker_12h.dart';

void main() {
  Future<void> pumpTimeField(
    WidgetTester tester, {
    required TimeOfDay initial,
    required ValueChanged<TimeOfDay> onChanged,
    double width = 354,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: TwelveHourTimePickerField(value: initial, onChanged: onChanged),
            ),
          ),
        ),
      ),
    );
  }

  const partKeys = [ValueKey('timePickerHour'), ValueKey('timePickerMinute'), ValueKey('timePickerPeriod')];

  void expectLargeSeparatedParts(WidgetTester tester, {required double minSize}) {
    final rects = [for (final key in partKeys) tester.getRect(find.byKey(key))];
    for (final rect in rects) {
      expect(rect.width, greaterThanOrEqualTo(minSize));
      expect(rect.height, greaterThanOrEqualTo(minSize));
    }
    // Touch areas never overlap and keep a visible gap between neighbours.
    expect(rects[1].left - rects[0].right, greaterThanOrEqualTo(10));
    expect(rects[2].left - rects[1].right, greaterThanOrEqualTo(10));
  }

  testWidgets('shows three independently touchable time parts', (tester) async {
    TimeOfDay current = const TimeOfDay(hour: 14, minute: 31);
    await pumpTimeField(tester, initial: current, onChanged: (value) => current = value);

    expect(find.byKey(const ValueKey('timePickerHour')), findsOneWidget);
    expect(find.byKey(const ValueKey('timePickerMinute')), findsOneWidget);
    expect(find.byKey(const ValueKey('timePickerPeriod')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('31'), findsOneWidget);
    expect(find.text('PM'), findsOneWidget);
  });

  testWidgets('hour part opens a 1–12 list and updates the time', (tester) async {
    TimeOfDay current = const TimeOfDay(hour: 14, minute: 31);
    await pumpTimeField(tester, initial: current, onChanged: (value) => current = value);

    await tester.tap(find.byKey(const ValueKey('timePickerHour')));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona la hora'), findsOneWidget);
    expect(find.byKey(const ValueKey('hourOption-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hourOption-3')));
    await tester.pumpAndSettle();
    expect(current.hour, 15);
    expect(current.minute, 31);
  });

  testWidgets('minute part opens a 0–59 list and updates only minutes', (tester) async {
    TimeOfDay current = const TimeOfDay(hour: 14, minute: 31);
    await pumpTimeField(tester, initial: current, onChanged: (value) => current = value);

    await tester.tap(find.byKey(const ValueKey('timePickerMinute')));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona los minutos'), findsOneWidget);

    final minuteOption = find.byKey(const ValueKey('minuteOption-05'));
    await tester.scrollUntilVisible(
      minuteOption,
      100,
      scrollable: find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(minuteOption);
    await tester.pumpAndSettle();
    expect(current.hour, 14);
    expect(current.minute, 5);
  });

  testWidgets('AM/PM part offers two exclusive choices', (tester) async {
    TimeOfDay current = const TimeOfDay(hour: 14, minute: 31);
    await pumpTimeField(tester, initial: current, onChanged: (value) => current = value);

    await tester.tap(find.byKey(const ValueKey('timePickerPeriod')));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona AM o PM'), findsOneWidget);
    expect(find.byKey(const ValueKey('periodOption-AM')), findsOneWidget);
    expect(find.byKey(const ValueKey('periodOption-PM')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('periodOption-AM')));
    await tester.pumpAndSettle();
    expect(current.hour, 2);
    expect(current.minute, 31);
  });

  testWidgets('cada parte mide al menos 56×56 dp, con letra grande y separación clara', (tester) async {
    await pumpTimeField(tester, initial: const TimeOfDay(hour: 14, minute: 31), onChanged: (_) {});

    expectLargeSeparatedParts(tester, minSize: 56);
    final hourText = tester.widget<Text>(find.text('2'));
    expect(hourText.style?.fontSize, greaterThanOrEqualTo(28), reason: 'antes era 15');
  });

  testWidgets('en pantallas estrechas reduce la escala sin bajar de 48×48 dp', (tester) async {
    await pumpTimeField(tester, initial: const TimeOfDay(hour: 11, minute: 45), onChanged: (_) {}, width: 260);

    expectLargeSeparatedParts(tester, minSize: 48);
    expect(tester.takeException(), isNull, reason: 'sin desbordes');
  });

  testWidgets('tocar el «:» o el espacio antes de AM/PM no abre ninguna lista', (tester) async {
    var changes = 0;
    await pumpTimeField(tester, initial: const TimeOfDay(hour: 14, minute: 31), onChanged: (_) => changes++);

    await tester.tap(find.byKey(const ValueKey('timePickerSeparator')), warnIfMissed: false);
    final minute = tester.getRect(find.byKey(const ValueKey('timePickerMinute')));
    final period = tester.getRect(find.byKey(const ValueKey('timePickerPeriod')));
    await tester.tapAt(Offset((minute.right + period.left) / 2, minute.center.dy));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(changes, 0);
  });

  testWidgets('la parte tocada se resalta mientras se pulsa', (tester) async {
    await pumpTimeField(tester, initial: const TimeOfDay(hour: 14, minute: 31), onChanged: (_) {});

    for (final key in partKeys) {
      final inkWell = tester.widget<InkWell>(find.byKey(key));
      expect(inkWell.highlightColor, isNotNull);
      expect(inkWell.highlightColor!.a, greaterThan(0));
    }
  });
}
