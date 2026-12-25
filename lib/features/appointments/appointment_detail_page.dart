import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/app_database.dart';
import '../../models/appointment.dart';
import '../../models/appointment_status.dart';
import '../../utils/date_utils_es.dart';
import '../dashboard/shell_controller.dart';

class AppointmentDetailPage extends StatelessWidget {
  const AppointmentDetailPage({
    super.key,
    required this.db,
    required this.controller,
    required this.dataVersion,
    required this.appointmentId,
  });

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;
  final int appointmentId;

  List<Widget> _actions(Appointment appointment) {
    final id = appointment.id;
    final status = appointment.status;
    final phone = appointment.clientPhone?.trim() ?? '';
    final actions = <Widget>[];
    // A deleted client can no longer be contacted or rebooked; her pending appointments can only be closed.
    final canContact = !appointment.clientDeleted;
    if (status == AppointmentStatus.programada && canContact) {
      actions.add(primaryButton('Editar cita', () => controller.openAppointmentForm(id: id), icon: Icons.edit_rounded));
      actions.add(OutlinedButton.icon(
        onPressed: () => controller.prepareAppointmentMessage(id),
        icon: const Icon(Icons.chat_rounded),
        label: const Text('Notificar por WhatsApp'),
      ));
      actions.add(OutlinedButton.icon(
        onPressed: () => controller.prepareAppointmentSmsMessage(id),
        icon: const Icon(Icons.sms_outlined),
        label: const Text('Notificar por SMS'),
      ));
    }
    if (status.isOpen && phone.isNotEmpty && canContact) {
      actions.add(OutlinedButton.icon(
        onPressed: () => controller.callPhone(phone),
        icon: const Icon(Icons.call_rounded),
        label: const Text('Llamar'),
      ));
    }
    if (status.isOpen) {
      if (canContact) {
        actions.add(OutlinedButton.icon(
          onPressed: () => controller.openAppointmentForm(id: id, reprogram: true),
          icon: const Icon(Icons.event_repeat_rounded),
          label: const Text('Reprogramar'),
        ));
      }
      actions.add(OutlinedButton.icon(
        onPressed: () => controller.changeAppointmentStatus(id, AppointmentStatus.cancelada),
        icon: const Icon(Icons.event_busy_rounded),
        label: const Text('Cancelar'),
      ));
    }
    actions.add(OutlinedButton.icon(
      onPressed: () => controller.deleteAppointment(id),
      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      label: const Text('Eliminar'),
    ));
    if (status == AppointmentStatus.pendienteDeCerrar) {
      actions.add(OutlinedButton.icon(
        onPressed: () => controller.changeAppointmentStatus(id, AppointmentStatus.noAsistio),
        icon: const Icon(Icons.person_off_rounded),
        label: const Text('No asistió'),
      ));
    }
    if (status.isOpen) {
      actions.add(primaryButton(
        'Terminar',
        () => controller.changeAppointmentStatus(id, AppointmentStatus.terminada),
        icon: Icons.check_circle_outline_rounded,
      ));
    }
    return actions;
  }

  @override
  Widget build(BuildContext context) {
    return DataLoader<Appointment?>(
      load: () => db.getAppointment(appointmentId),
      reloadKey: dataVersion,
      builder: (context, appointment) {
        if (appointment == null) {
          return Column(children: [
            PageHeader('Detalle de cita', onBack: controller.goBack),
            const Expanded(child: Center(child: Text('La cita ya no está disponible.'))),
          ]);
        }
        final date = appointment.dateTime;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeader('Detalle de cita', onBack: controller.goBack),
            Expanded(
              child: ListView(children: [
                BodyCard(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(child: Text(appointment.clientName,
                        style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: appointment.clientDeleted ? AppColors.hintText : null))),
                      StatusChip.appointment(appointment.status, accentColor: controller.accent),
                    ]),
                    const SizedBox(height: 14),
                    DetailLine(icon: Icons.calendar_today_rounded, label: 'Fecha', value: formatDateLongWithWeekday(date)),
                    DetailLine(icon: Icons.schedule_rounded, label: 'Hora', value: formatTime(date)),
                    DetailLine(icon: Icons.payments_outlined, label: 'Precio total', value: controller.currency(appointment.total)),
                    DetailLine(icon: Icons.notes_rounded, label: 'Nota',
                      value: appointment.note?.isNotEmpty == true ? appointment.note! : 'Sin notas'),
                    const Divider(height: 24),
                    const Text('Servicios', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    if (appointment.services.isEmpty) const Text('No hay servicios registrados')
                    else ...appointment.services.map((service) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(child: Text(service.name)),
                        Text(controller.currency(service.price), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    )),
                  ],
                )),
                const SizedBox(height: 12),
                BodyCard(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CardTitle('Acciones'),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: _actions(appointment)),
                  ],
                )),
                const SizedBox(height: 20),
              ]),
            ),
          ],
        );
      },
    );
  }
}
