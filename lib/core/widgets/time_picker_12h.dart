import 'package:flutter/material.dart';

/// A compact, accessible time field with three independently editable parts.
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

  Widget _part(
    BuildContext context, {
    required Key key,
    required String text,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          child: Text(
            text,
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: theme.colorScheme.primary.withValues(alpha: 0.65),
              decorationThickness: 1.2,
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
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        border: OutlineInputBorder(),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.max,
        children: [
          _part(
            context,
            key: const ValueKey('timePickerHour'),
            text: '$_hour12',
            tooltip: 'Cambiar hora',
            onTap: () => _chooseHour(context),
          ),
          const Text(':', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          _part(
            context,
            key: const ValueKey('timePickerMinute'),
            text: _minuteText,
            tooltip: 'Cambiar minutos',
            onTap: () => _chooseMinute(context),
          ),
          const SizedBox(width: 2),
          _part(
            context,
            key: const ValueKey('timePickerPeriod'),
            text: _periodText,
            tooltip: 'Cambiar AM o PM',
            onTap: () => _choosePeriod(context),
          ),
        ],
      ),
    );
  }
}
