import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shows a three-step time selector: 1–12 hour dial, separate minute wheel,
/// and an explicit AM/PM choice.
Future<TimeOfDay?> showTwelveHourTimePicker(BuildContext context) {
  return showDialog<TimeOfDay>(
    context: context,
    builder: (_) => _TwelveHourTimePickerDialog(initialTime: TimeOfDay.now()),
  );
}

class _TwelveHourTimePickerDialog extends StatefulWidget {
  const _TwelveHourTimePickerDialog({required this.initialTime});
  final TimeOfDay initialTime;

  @override
  State<_TwelveHourTimePickerDialog> createState() => _TwelveHourTimePickerDialogState();
}

class _TwelveHourTimePickerDialogState extends State<_TwelveHourTimePickerDialog> {
  late int _hour12;
  late int _minute;
  late String _period;
  late final FixedExtentScrollController _minuteController;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    final current = widget.initialTime;
    _hour12 = current.hourOfPeriod == 0 ? 12 : current.hourOfPeriod;
    _minute = current.minute;
    _period = current.period == DayPeriod.am ? 'AM' : 'PM';
    _minuteController = FixedExtentScrollController(initialItem: _minute);
  }

  @override
  void dispose() {
    _minuteController.dispose();
    super.dispose();
  }

  TimeOfDay get _result => TimeOfDay(hour: (_hour12 % 12) + (_period == 'PM' ? 12 : 0), minute: _minute);
  String get _preview => '$_hour12:${_minute.toString().padLeft(2, '0')} $_period';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const headings = ['Selecciona la hora', 'Selecciona los minutos', 'Selecciona AM o PM'];
    return AlertDialog(
      title: Text(headings[_step]),
      content: SizedBox(
        width: 292,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_preview, style: theme.textTheme.headlineSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (_step == 0) _buildHourDial(theme),
          if (_step == 1) _buildMinuteWheel(theme),
          if (_step == 2) _buildPeriodSelector(),
        ]),
      ),
      actions: [
        if (_step > 0) TextButton(onPressed: () => setState(() => _step -= 1), child: const Text('Atrás')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _step == 2 ? () => Navigator.of(context).pop(_result) : () => setState(() => _step += 1),
          child: Text(_step == 2 ? 'Guardar hora' : 'Continuar'),
        ),
      ],
    );
  }

  Widget _buildHourDial(ThemeData theme) {
    return SizedBox(
      width: 276,
      height: 276,
      child: LayoutBuilder(builder: (context, constraints) {
        final size = constraints.biggest.shortestSide;
        final center = size / 2;
        final radius = size * 0.39;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: CustomPaint(painter: _HourDialPainter(
            selectedHour: _hour12,
            accent: theme.colorScheme.primary,
            ring: theme.colorScheme.outline.withValues(alpha: 0.55),
          ))),
          for (final hour in List<int>.generate(12, (index) => index + 1))
            Builder(builder: (context) {
              final angle = (hour % 12) * math.pi / 6 - math.pi / 2;
              final left = center + math.cos(angle) * radius - 20;
              final top = center + math.sin(angle) * radius - 20;
              final selected = hour == _hour12;
              return Positioned(left: left, top: top, width: 40, height: 40, child: Semantics(
                button: true, selected: selected, label: 'Hora $hour',
                child: Material(
                  color: selected ? theme.colorScheme.primary : theme.colorScheme.surface,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() { _hour12 = hour; _step = 1; }),
                    child: Center(child: Text('$hour', style: TextStyle(
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
                    ))),
                  ),
                ),
              ));
            }),
        ]);
      }),
    );
  }

  Widget _buildMinuteWheel(ThemeData theme) {
    return SizedBox(
      height: 240,
      width: 220,
      child: ListWheelScrollView.useDelegate(
        controller: _minuteController,
        itemExtent: 44,
        diameterRatio: 1.45,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: (value) { if (_minute != value) setState(() => _minute = value); },
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: 60,
          builder: (context, index) {
            if (index < 0 || index >= 60) return null;
            final selected = index == _minute;
            return Center(child: Text(index.toString().padLeft(2, '0'), style: TextStyle(
              fontSize: selected ? 28 : 19,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w400,
              color: selected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withValues(alpha: 0.72),
            )));
          },
        ),
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 34),
      child: SizedBox(width: double.infinity, child: SegmentedButton<String>(
        segments: const [
          ButtonSegment<String>(value: 'AM', label: Text('AM')),
          ButtonSegment<String>(value: 'PM', label: Text('PM')),
        ],
        selected: {_period},
        showSelectedIcon: false,
        onSelectionChanged: (selection) => setState(() => _period = selection.first),
      )),
    );
  }
}

class _HourDialPainter extends CustomPainter {
  const _HourDialPainter({required this.selectedHour, required this.accent, required this.ring});
  final int selectedHour;
  final Color accent;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.39;
    canvas.drawCircle(center, radius, Paint()..color = ring..style = PaintingStyle.stroke..strokeWidth = 1.2);
    final angle = (selectedHour % 12) * math.pi / 6 - math.pi / 2;
    final end = center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.76);
    canvas.drawLine(center, end, Paint()..color = accent.withValues(alpha: 0.75)..strokeWidth = 2.5..strokeCap = StrokeCap.round);
    canvas.drawCircle(center, 4, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(covariant _HourDialPainter oldDelegate) =>
      oldDelegate.selectedHour != selectedHour || oldDelegate.accent != accent || oldDelegate.ring != ring;
}
