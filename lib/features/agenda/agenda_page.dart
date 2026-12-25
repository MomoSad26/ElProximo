import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../core/widgets/section_header.dart';
import '../../data/app_database.dart';
import '../../utils/date_utils_es.dart';
import '../dashboard/panel_route.dart';
import '../dashboard/shell_controller.dart';

/// Calendario mensual con el número de citas abiertas por día.
class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key, required this.db, required this.controller, required this.dataVersion});

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _openDay(DateTime date) => widget.controller.push(PanelRoute(PanelKind.agendaDay, date: date));

  @override
  Widget build(BuildContext context) {
    final accent = widget.controller.accent;
    final month = _month;
    return DataLoader<Map<String, int>>(
      load: () => widget.db.getMonthAppointmentCounts(month),
      reloadKey: (widget.dataVersion, month),
      builder: (context, counts) {
        final firstWeekday = DateTime(month.year, month.month, 1).weekday; // Monday = 1
        final days = DateUtils.getDaysInMonth(month.year, month.month);
        final cellCount = ((firstWeekday - 1 + days) / 7).ceil() * 7;
        final monthTitle = DateFormat('MMMM y', 'es').format(month);
        return ListView(children: [
          const SectionHeader('Agenda', subtitle: 'Consulta las citas por día'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: () => widget.controller.prepareShiftAvailability(nextWeek: false), icon: const Icon(Icons.share_outlined), label: const Text('Compartir turnos · Esta semana')),
            OutlinedButton.icon(onPressed: () => widget.controller.prepareShiftAvailability(nextWeek: true), icon: const Icon(Icons.share_outlined), label: const Text('Próxima semana')),
          ]),
          const SizedBox(height: 10),
          BodyCard(child: Column(children: [
            Row(children: [
              IconButton(tooltip: 'Mes anterior', onPressed: () => setState(() => _month = DateTime(month.year, month.month - 1)), icon: const Icon(Icons.chevron_left_rounded)),
              Expanded(child: Text(toBeginningOfSentenceCase(monthTitle), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              IconButton(tooltip: 'Mes siguiente', onPressed: () => setState(() => _month = DateTime(month.year, month.month + 1)), icon: const Icon(Icons.chevron_right_rounded)),
              IconButton(tooltip: 'Volver al mes actual', onPressed: () => setState(() => _month = DateTime(DateTime.now().year, DateTime.now().month)), icon: const Icon(Icons.today_rounded)),
            ]),
            const SizedBox(height: 10),
            const Row(children: [
              _WeekdayLabel('L'), _WeekdayLabel('M'), _WeekdayLabel('X'), _WeekdayLabel('J'), _WeekdayLabel('V'), _WeekdayLabel('S'), _WeekdayLabel('D'),
            ]),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cellCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 6, crossAxisSpacing: 4, childAspectRatio: 0.83),
              itemBuilder: (context, index) {
                final dayNumber = index - (firstWeekday - 1) + 1;
                if (dayNumber < 1 || dayNumber > days) return const SizedBox.shrink();
                final date = DateTime(month.year, month.month, dayNumber);
                final count = counts[dateKey(date)] ?? 0;
                final today = DateUtils.isSameDay(date, DateTime.now());
                return InkWell(
                  onTap: () => _openDay(date),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: today ? accent.withValues(alpha: 0.12) : AppColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: today ? accent : AppColors.surfaceBorder, width: today ? 1.5 : 1),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('$dayNumber', style: TextStyle(fontWeight: today ? FontWeight.w800 : FontWeight.w500, color: today ? accent : AppColors.lightText)),
                      const SizedBox(height: 3),
                      if (count > 0)
                        Container(
                          key: ValueKey('agenda-count-${dateKey(date)}'),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(12)),
                          // All accent options are light colors: navy text keeps the number readable.
                          child: Text('$count', style: const TextStyle(color: AppColors.onAccent, fontSize: 10, fontWeight: FontWeight.w800)),
                        )
                      else
                        const SizedBox(height: 14),
                    ]),
                  ),
                );
              },
            ),
          ])),
          const SizedBox(height: 14),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => _openDay(DateTime.now()), icon: const Icon(Icons.today_rounded), label: const Text('Ver hoy'))),
        ]);
      },
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  const _WeekdayLabel(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(child: Center(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.hintText))));
}
