import 'package:flutter/material.dart';

/// Large, accessible time field with three independently tappable parts (min. 56×56 dp each).
/// Tapping a part opens a plain list; no clock face or 24-hour dial is shown.
class TwelveHourTimePickerField extends StatelessWidget {
  const TwelveHourTimePickerField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  int get _hour12 => value.hourOfPeriod == 0 ? 12 : value.hourOfPeriod;
  String get _minuteText => value.minute.toString().padLeft(2, '0');
  String get _periodText => value.period == DayPeriod.am ? 'AM' : 'PM';

  TimeOfDay _withHour(int hour12) => TimeOfDay(
        hour: (hour12 % 12) + (value.period == DayPeriod.pm ? 12 : 0),
        minute: value.minute,
      );

  TimeOfDay _withMinute(int minute) =>
      TimeOfDay(hour: value.hour, minute: minute);

  TimeOfDay _withPeriod(DayPeriod period) => TimeOfDay(
        hour: ((value.hourOfPeriod == 0 ? 12 : value.hourOfPeriod) % 12) +
            (period == DayPeriod.pm ? 12 : 0),
        minute: value.minute,
      );

  Future<void> _chooseHour(BuildContext context) async {
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Selecciona la hora'),
        content: SizedBox(
          width: 240,
          height: 320,
          child: ListView.builder(
            itemCount: 12,
            itemBuilder: (context, index) {
              final hour = index + 1;
              final selectedHour = hour == _hour12;
              return ListTile(
                key: ValueKey('hourOption-$hour'),
                dense: true,
                title: Text('$hour'),
                selected: selectedHour,
                trailing: selectedHour ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(dialogContext).pop(hour),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (selected != null) onChanged(_withHour(selected));
  }

  Future<void> _chooseMinute(BuildContext context) async {
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Selecciona los minutos'),
        content: SizedBox(
          width: 240,
          height: 320,
          child: ListView.builder(
            itemCount: 60,
            itemBuilder: (context, minute) {
              final selectedMinute = minute == value.minute;
              return ListTile(
                key: ValueKey('minuteOption-${minute.toString().padLeft(2, '0')}'),
                dense: true,
                title: Text(minute.toString().padLeft(2, '0')),
                selected: selectedMinute,
                trailing: selectedMinute ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(dialogContext).pop(minute),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (selected != null) onChanged(_withMinute(selected));
  }

  Future<void> _choosePeriod(BuildContext context) async {
    final selected = await showDialog<DayPeriod>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Selecciona AM o PM'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final period in DayPeriod.values)
              ListTile(
                key: ValueKey('periodOption-${period == DayPeriod.am ? 'AM' : 'PM'}'),
                title: Text(period == DayPeriod.am ? 'AM' : 'PM'),
                selected: value.period == period,
                leading: Icon(
                  value.period == period
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                ),
                onTap: () => Navigator.of(dialogContext).pop(period),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (selected != null) onChanged(_withPeriod(selected));
  }

  /// Ancho disponible por debajo del cual se usa la escala compacta (teléfonos de 320 dp).
  static const _compactBreakpoint = 280.0;

  Widget _part(
    BuildContext context, {
    required Key key,
    required String text,
    required String tooltip,
    required VoidCallback onTap,
    required _TimePickerScale scale,
    double extraWidth = 0,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: primary.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: primary.withValues(alpha: 0.45)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          // Brief highlight while pressed confirms which part was touched.
          highlightColor: primary.withValues(alpha: 0.28),
          splashColor: primary.withValues(alpha: 0.34),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: scale.partSize + extraWidth, minHeight: scale.partSize),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: scale.horizontalPadding),
              child: Center(
                widthFactor: 1,
                child: Text(
                  text,
                  style: TextStyle(color: primary, fontSize: scale.fontSize, fontWeight: FontWeight.w800, height: 1),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Hora',
        contentPadding: EdgeInsets.fromLTRB(10, 14, 10, 10),
        border: OutlineInputBorder(),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final scale = constraints.maxWidth < _compactBreakpoint ? _TimePickerScale.compact : _TimePickerScale.large;
        // The ":" and the gaps are plain, non-interactive widgets: taps there do nothing.
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _part(
              context,
              key: const ValueKey('timePickerHour'),
              text: '$_hour12',
              tooltip: 'Cambiar hora',
              onTap: () => _chooseHour(context),
              scale: scale,
            ),
            SizedBox(
              key: const ValueKey('timePickerSeparator'),
              width: scale.colonGap,
              child: Text(':', textAlign: TextAlign.center, style: TextStyle(fontSize: scale.fontSize, fontWeight: FontWeight.w800)),
            ),
            _part(
              context,
              key: const ValueKey('timePickerMinute'),
              text: _minuteText,
              tooltip: 'Cambiar minutos',
              onTap: () => _chooseMinute(context),
              scale: scale,
            ),
            SizedBox(width: scale.periodGap),
            _part(
              context,
              key: const ValueKey('timePickerPeriod'),
              text: _periodText,
              tooltip: 'Cambiar AM o PM',
              onTap: () => _choosePeriod(context),
              scale: scale,
              extraWidth: 8,
            ),
          ],
        );
      }),
    );
  }
}

/// Tamaños del selector. Ambas escalas dan a cada parte al menos 56×56 dp (el mínimo exigido es 48×48).
enum _TimePickerScale {
  large(fontSize: 30, partSize: 64, horizontalPadding: 12, colonGap: 22, periodGap: 16),
  compact(fontSize: 24, partSize: 56, horizontalPadding: 6, colonGap: 12, periodGap: 10);

  const _TimePickerScale({
    required this.fontSize,
    required this.partSize,
    required this.horizontalPadding,
    required this.colonGap,
    required this.periodGap,
  });

  final double fontSize;
  final double partSize;
  final double horizontalPadding;
  final double colonGap;
  final double periodGap;
}
