import 'package:flutter/material.dart';

import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../data/app_database.dart';
import '../../models/appointment.dart';
import '../../utils/date_utils_es.dart';
import '../appointments/appointment_list_tile.dart';
import '../dashboard/shell_controller.dart';

class AgendaDayPage extends StatelessWidget {
  const AgendaDayPage({super.key, required this.db, required this.controller, required this.dataVersion, required this.day});

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final start = DateTime(day.year, day.month, day.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isPast = start.isBefore(today);
    final end = DateTime(day.year, day.month, day.day + 1);
    return DataLoader<List<Appointment>>(
      load: () => db.getAppointmentsBetween(start, end),
      reloadKey: dataVersion,
      builder: (context, appointments) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader(
          formatDateLong(day),
          onBack: controller.goBack,
          // El histórico sigue visible, pero nunca se crean citas en días pasados.
          trailing: isPast
              ? null
              : primaryButton('Agregar cita', () => controller.openAppointmentForm(date: start)),
        ),
        Expanded(child: appointments.isEmpty
            ? const EmptyState('No hay citas para este día')
            : ListView.separated(
                itemCount: appointments.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, index) => AppointmentListTile(
                  appointment: appointments[index],
                  accent: controller.accent,
                  currency: controller.currency,
                  onTap: () => controller.openAppointmentDetail(appointments[index].id),
                ),
              )),
      ]),
    );
  }
}
