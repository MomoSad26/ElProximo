import 'package:flutter/material.dart';

import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../core/widgets/section_header.dart';
import '../../data/app_database.dart';
import '../../models/service.dart';
import '../dashboard/shell_controller.dart';

class CatalogPage extends StatelessWidget {
  const CatalogPage({
    super.key,
    required this.db,
    required this.controller,
    required this.dataVersion,
    this.fromAppointmentForm = false,
  });

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;

  /// Abierto desde el formulario de cita: muestra su propio Volver para regresar a él.
  final bool fromAppointmentForm;

  Widget _serviceList(List<Service> list, {required bool inactiveList}) {
    final accent = controller.accent;
    if (list.isEmpty) {
      return EmptyState(inactiveList ? 'No hay servicios inactivos' : 'Tu catálogo está vacío',
          action: inactiveList ? null : primaryButton('Agregar servicio', controller.openServiceForm));
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, index) {
        final service = list[index];
        return ListTile(
          onLongPress: () => service.active ? controller.deactivateService(service) : controller.reactivateService(service),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          leading: CircleAvatar(backgroundColor: accent.withValues(alpha: 0.12), foregroundColor: accent, child: const Icon(Icons.spa_rounded)),
          title: Text(service.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(controller.currency(service.price)),
          trailing: Wrap(spacing: 0, children: [
            IconButton(tooltip: 'Editar', onPressed: () => controller.openServiceForm(service: service), icon: const Icon(Icons.edit_outlined)),
            if (inactiveList)
              IconButton(tooltip: 'Reactivar', onPressed: () => controller.reactivateService(service), icon: Icon(Icons.restore_rounded, color: accent)),
            IconButton(tooltip: 'Eliminar', onPressed: () => controller.deleteService(service), icon: const Icon(Icons.delete_outline_rounded, color: Colors.red)),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DataLoader<List<Service>>(
      load: db.getServices,
      reloadKey: dataVersion,
      builder: (context, services) {
        final active = services.where((service) => service.active).toList();
        final inactive = services.where((service) => !service.active).toList();
        final catalogActions = Wrap(spacing: 6, children: [
          IconButton(tooltip: 'Compartir catálogo por WhatsApp', onPressed: controller.prepareCatalogMessage, icon: const Icon(Icons.share_rounded)),
          primaryButton('Agregar', controller.openServiceForm),
        ]);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (fromAppointmentForm) ...[PageHeader('Catálogo', onBack: controller.goBack), Align(alignment: Alignment.centerLeft, child: catalogActions)]
          else SectionHeader('Catálogo', subtitle: 'Servicios, precios y lista para compartir', trailing: catalogActions),
          Expanded(child: DefaultTabController(length: 2, child: Column(children: [
            const TabBar(tabs: [Tab(text: 'Activos'), Tab(text: 'Inactivos')]),
            Expanded(child: TabBarView(children: [_serviceList(active, inactiveList: false), _serviceList(inactive, inactiveList: true)])),
          ]))),
        ]);
      },
    );
  }
}
