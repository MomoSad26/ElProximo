import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/appointment.dart';
import '../../utils/date_utils_es.dart';

class AppointmentListTile extends StatelessWidget {
  const AppointmentListTile({
    super.key,
    required this.appointment,
    required this.accent,
    required this.currency,
    required this.onTap,
    this.onLongPress,
    this.compact = false,
  });

  final Appointment appointment;
  final Color accent;
  final String Function(num amount) currency;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final date = appointment.dateTime;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 98,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!compact)
                    Text(
                      formatDateForAppointmentList(date),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                    ),
                  Text(
                    formatTime(date),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(appointment.clientName, style: TextStyle(fontWeight: FontWeight.w700, color: appointment.clientDeleted ? AppColors.hintText : null)),
                  if (!compact)
                    Text(
                      '${appointment.servicesText ?? 'Sin servicios'} · ${currency(appointment.total)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip.appointment(appointment.status, accentColor: accent),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.hintText),
          ],
        ),
      ),
    );
  }
}
