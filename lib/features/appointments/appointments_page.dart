import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../core/widgets/section_header.dart';
import '../../data/app_database.dart';
import '../../models/appointment.dart';
import '../../models/appointment_status.dart';
import '../../utils/date_utils_es.dart';
import '../dashboard/panel_route.dart';
import '../dashboard/shell_controller.dart';
import 'appointment_list_tile.dart';

/// Sección Citas: Programadas y Pendientes por cerrar.
class AppointmentsPage extends StatefulWidget {
  const AppointmentsPage({super.key, required this.db, required this.controller, required this.dataVersion});

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;

  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  int _tab = 0;

  Future<void> _showQuickMenu(Appointment appointment) async {
    final controller = widget.controller;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Acciones rápidas'),
        content: Text('${appointment.clientName} · ${formatDateCompact(appointment.dateTime)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'Terminar'), child: const Text('Terminar')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'Cancelar'), child: const Text('Cancelar')),
          if (!appointment.clientDeleted) TextButton(onPressed: () => Navigator.pop(dialogContext, 'Reprogramar'), child: const Text('Reprogramar')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'Eliminar'), child: const Text('Eliminar', style: TextStyle(color: AppColors.danger))),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'No asistió'), child: const Text('No asistió')),
        ],
      ),
    );
    switch (action) {
      case 'Eliminar':
        await controller.deleteAppointment(appointment.id);
      case 'Reprogramar':
        controller.openAppointmentForm(id: appointment.id, reprogram: true);
      case 'Terminar':
        await controller.changeAppointmentStatus(appointment.id, AppointmentStatus.terminada);
      case 'Cancelar':
        await controller.changeAppointmentStatus(appointment.id, AppointmentStatus.cancelada);
      case 'No asistió':
        await controller.changeAppointmentStatus(appointment.id, AppointmentStatus.noAsistio);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return DataLoader<List<Appointment>>(
      load: widget.db.getOpenAppointments,
      reloadKey: widget.dataVersion,
      builder: (context, all) {
        final now = DateTime.now();
        final programadas = all
            .where((appointment) => appointment.status == AppointmentStatus.programada && appointment.dateTime.isAfter(now))
            .toList();
        final pendientes = all.where((appointment) => appointment.status == AppointmentStatus.pendienteDeCerrar).toList();
        final selected = _tab == 0 ? programadas : pendientes;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              'Citas',
              subtitle: 'Organiza, actualiza y consulta tus citas',
              trailing: primaryButton('Agregar cita', () => controller.openAppointmentForm()),
            ),
            SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  label: Text('Programadas\n(${programadas.length})', textAlign: TextAlign.center),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text('Pendientes por cerrar\n(${pendientes.length})', textAlign: TextAlign.center),
                ),
              ],
              selected: {_tab},
              showSelectedIcon: false,
              onSelectionChanged: (value) => setState(() => _tab = value.first),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => controller.push(PanelRoute(PanelKind.appointmentHistory)),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: const Text('Historial'),
              ),
            ),
            Expanded(
              child: selected.isEmpty
                  ? EmptyState(_tab == 1 ? 'No tienes citas pendientes de cerrar' : 'No hay citas programadas')
                  : ListView.separated(
                      itemCount: selected.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) => AppointmentListTile(
                        appointment: selected[index],
                        accent: controller.accent,
                        currency: controller.currency,
                        onTap: () => controller.openAppointmentDetail(selected[index].id),
                        onLongPress: () => _showQuickMenu(selected[index]),
                      ),
                    ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Mantén pulsada una cita durante medio segundo para abrir el menú rápido.',
              style: TextStyle(fontSize: 11, color: AppColors.hintText),
            ),
          ],
        );
      },
    );
  }
}
