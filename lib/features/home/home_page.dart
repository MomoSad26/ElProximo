import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../data/app_database.dart';
import '../../models/appointment.dart';
import '../../utils/date_utils_es.dart';
import '../../utils/income_calculator.dart';
import '../appointments/appointment_list_tile.dart';
import '../dashboard/panel_route.dart';
import '../dashboard/shell_controller.dart';

class _HomeData {
  const _HomeData({required this.today, required this.thisWeek, required this.nextWeek, required this.hasServices});
  final List<Appointment> today;
  final int thisWeek;
  final int nextWeek;
  final bool hasServices;
}

/// Inicio: citas de hoy, accesos rápidos, resumen semanal e ingresos.
/// Cada bloque pide a SQLite solo lo que muestra, en lugar de cargar todas las citas.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.db, required this.controller, required this.dataVersion});

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  IncomePeriod _incomePeriod = IncomePeriod.hoy;

  Future<_HomeData> _load() async {
    final db = widget.db;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = DateTime(today.year, today.month, today.day - (today.weekday - DateTime.monday));
    final nextWeekStart = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
    final endNextWeek = DateTime(weekStart.year, weekStart.month, weekStart.day + 14);
    return _HomeData(
      today: await db.getAppointmentsBetween(today, DateTime(today.year, today.month, today.day + 1)),
      thisWeek: await db.countActiveAppointmentsBetween(weekStart, nextWeekStart),
      nextWeek: await db.countActiveAppointmentsBetween(nextWeekStart, endNextWeek),
      hasServices: await db.hasActiveServices(),
    );
  }

  Widget _counter(String label, int value) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceRaised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: AppColors.secondaryText, fontSize: 12)),
              const SizedBox(height: 4),
              Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      );

  Widget _incomeContent() {
    final period = _incomePeriod;
    final (start, end) = period.boundsFor(DateTime.now());
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Ingresos'),
          const SizedBox(height: 10),
          SegmentedButton<IncomePeriod>(
            segments: [
              for (final option in IncomePeriod.values) ButtonSegment<IncomePeriod>(value: option, label: Text(option.label)),
            ],
            selected: {period},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => setState(() => _incomePeriod = selection.first),
          ),
          const SizedBox(height: 14),
          DataLoader<double>(
            load: () => widget.db.getIncomeBetween(start, end),
            reloadKey: (widget.dataVersion, period, start),
            builder: (context, total) => Text(
              widget.controller.currency(total),
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Total de citas terminadas · cierre ${period.label.toLowerCase()}',
            style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
          ),
        ],
      );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final now = DateTime.now();
    return DataLoader<_HomeData>(
      load: _load,
      reloadKey: (widget.dataVersion, DateUtils.dateOnly(now)),
      builder: (context, data) {
        final greeting = controller.settings['nombre_duena'] ?? 'Dueña';
        final businessName = controller.settings['nombre_negocio'] ?? 'Mi negocio de uñas';
        final todays = data.today;
        return ListView(
          children: [
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset('assets/icon/nailstudio_icon.jpg', width: 48, height: 48, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(
                businessName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              )),
            ]),
            const SizedBox(height: 14),
            Text('Hola, $greeting', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(formatDateWithWeekday(now), style: const TextStyle(color: AppColors.secondaryText)),
            const SizedBox(height: 8),
            Text(
              'Hoy tienes ${todays.length} ${todays.length == 1 ? 'cita' : 'citas'}.',
              style: const TextStyle(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 16),
            BodyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CardTitle('Citas de hoy'),
                  const SizedBox(height: 8),
                  if (todays.isEmpty)
                    const EmptyState('No tienes citas hoy')
                  else
                    ...todays.map((appointment) => AppointmentListTile(
                          appointment: appointment,
                          accent: controller.accent,
                          currency: controller.currency,
                          compact: true,
                          onTap: () => controller.openAppointmentDetail(appointment.id),
                        )),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BodyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CardTitle('Accesos rápidos'),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: primaryButton('Agregar cita', () => controller.openAppointmentForm()),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: controller.openClientForm,
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Agregar clienta'),
                    ),
                  ),

                ],
              ),
            ),
            const SizedBox(height: 14),
            BodyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CardTitle('Resumen semanal'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _counter('Citas esta semana', data.thisWeek),
                      const SizedBox(width: 10),
                      _counter('Citas próxima semana', data.nextWeek),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Divider(height: 1),
                  ),
                  _incomeContent(),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (!data.hasServices) ...[
              const SizedBox(height: 14),
              BodyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded, color: controller.accent),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('Tu catálogo está vacío. Agrega servicios para poder agendar citas.'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: primaryButton('Abrir Catálogo', () => controller.openSection(AppSection.catalogo)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }
}
