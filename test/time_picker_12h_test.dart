import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/core/widgets/time_picker_12h.dart';

void main() {
  Future<void> pumpTimeField(
    WidgetTester tester, {
    required TimeOfDay initial,
    required ValueChanged<TimeOfDay> onChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TwelveHourTimePickerField(value: initial, onChanged: onChanged),
          ),
        ),
      ),
    );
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
    await tester.ensureVisible(minuteOption);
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
}
