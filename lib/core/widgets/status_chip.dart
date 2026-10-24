import 'package:flutter/material.dart';

import '../../models/appointment_status.dart';

/// Etiqueta pequeña de estado (de una cita o de una clienta).
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.color});

  factory StatusChip.appointment(AppointmentStatus status, {required Color accentColor}) => StatusChip(
        label: status == AppointmentStatus.pendienteDeCerrar ? 'Pendiente' : status.label,
        color: switch (status) {
          AppointmentStatus.terminada => Colors.green.shade300,
          AppointmentStatus.cancelada => Colors.red.shade300,
          AppointmentStatus.noAsistio => Colors.deepOrange.shade200,
          AppointmentStatus.pendienteDeCerrar => Colors.amber.shade300,
          AppointmentStatus.programada => accentColor,
        },
      );

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
