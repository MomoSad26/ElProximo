import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/app_database.dart';
import '../../models/appointment.dart';
import '../../models/client.dart';
import '../../utils/date_utils_es.dart';
import '../dashboard/shell_controller.dart';

class ClientDetailPage extends StatelessWidget {
  const ClientDetailPage({
    super.key,
    required this.db,
    required this.controller,
    required this.dataVersion,
    required this.clientId,
  });

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;
  final int clientId;

  Future<(Client?, List<Appointment>)> _load() async =>
      (await db.getClient(clientId), await db.getAppointmentsByClient(clientId, limit: 10));

  @override
  Widget build(BuildContext context) {
    final accent = controller.accent;
    return DataLoader<(Client?, List<Appointment>)>(
      load: _load,
      reloadKey: dataVersion,
      builder: (context, data) {
        final (client, history) = data;
        if (client == null) {
          return Column(children: [
            PageHeader('Ficha de clienta', onBack: controller.goBack),
            const Expanded(child: Center(child: Text('Esta ficha ya no está disponible.'))),
          ]);
        }
        // A client with appointments is archived instead of deleted to keep the history intact.
        final removeLabel = history.isEmpty ? 'Eliminar' : 'Archivar';
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader('Ficha de clienta', onBack: controller.goBack, trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'edit') controller.openClientForm(client: client);
              if (value == 'delete') controller.deleteClient(client.id);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Editar')),
              if (client.active) PopupMenuItem(value: 'delete', child: Text(removeLabel)),
            ],
          )),
          Expanded(child: ListView(children: [
            BodyCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(radius: 25, backgroundColor: accent.withValues(alpha: 0.14), foregroundColor: accent,
                    child: Text(client.initial, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
                const SizedBox(width: 12),
                Expanded(child: Text(client.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800))),
                StatusChip(label: client.active ? 'Activa' : 'Archivada', color: client.active ? accent : AppColors.mutedText),
              ]),
              const SizedBox(height: 18),
              DetailLine(icon: Icons.phone_rounded, label: 'Teléfono', value: client.hasPhone ? client.phone! : 'Sin teléfono'),
              DetailLine(icon: Icons.notes_rounded, label: 'Nota', value: client.note?.isNotEmpty == true ? client.note! : 'Sin notas'),
              DetailLine(icon: Icons.event_available_rounded, label: 'Fecha de registro', value: formatDateLong(client.registeredAt)),
              if (client.hasPhone) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Notificar por WhatsApp'),
                  value: client.whatsappEnabled,
                  onChanged: (value) async {
                    await db.setClientWhatsAppEnabled(client.id, value);
                    await controller.refresh();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Notificar por SMS'),
                  value: client.smsEnabled,
                  onChanged: (value) async {
                    await db.setClientSmsEnabled(client.id, value);
                    await controller.refresh();
                  },
                ),
              ] else
                const Text('Agrega un teléfono para activar las notificaciones por WhatsApp o SMS.',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: 12)),
              if (!client.active) ...[
                const SizedBox(height: 6),
                const Text('Archivada: no aparece en la lista ni al crear citas. Actívala desde Editar para volver a usarla.',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: 12)),
              ],
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => controller.openClientForm(client: client), icon: const Icon(Icons.edit_rounded), label: const Text('Editar datos'))),
            ])),
            const SizedBox(height: 12),
            BodyCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardTitle('Acciones'),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (client.active) primaryButton('Agendar cita', () => controller.openAppointmentForm(clientId: client.id)),
                OutlinedButton.icon(onPressed: () => controller.prepareClientMessage(client.id), icon: const Icon(Icons.chat_rounded), label: const Text('Notificar por WhatsApp')),
                OutlinedButton.icon(onPressed: () => controller.prepareClientSmsMessage(client.id), icon: const Icon(Icons.sms_outlined), label: const Text('Notificar por SMS')),
                OutlinedButton.icon(onPressed: () => controller.openClientForm(client: client), icon: const Icon(Icons.edit_outlined), label: const Text('Editar')),
              ]),
              if ((!client.whatsappEnabled || !client.smsEnabled) && client.hasPhone) ...[
                const SizedBox(height: 8),
                const Text('Un canal de notificación puede estar desactivado; se solicitará confirmación si intentas usarlo.',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: 12)),
              ],
            ])),
            const SizedBox(height: 12),
            BodyCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardTitle('Últimas 10 citas'),
              const SizedBox(height: 6),
              if (history.isEmpty) const EmptyState('Esta clienta todavía no tiene citas')
              else ...history.map((appointment) => InkWell(
                onTap: () => controller.openAppointmentDetail(appointment.id),
                borderRadius: BorderRadius.circular(10),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)), child: Icon(Icons.event_note_rounded, color: accent)),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${formatDateCompact(appointment.dateTime)} · ${formatTime(appointment.dateTime)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${appointment.servicesText ?? 'Sin servicios'}${appointment.status.isOpen ? '' : ' · ${appointment.status.label}'}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                  ])),
                  const SizedBox(width: 6),
                  Text(controller.currency(appointment.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ])),
              )),
            ])),
            const SizedBox(height: 20),
          ])),
        ]);
      },
    );
  }
}
