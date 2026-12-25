import 'package:flutter/services.dart';

import 'package:flutter/material.dart';

import '../../core/widgets/data_loader.dart';
import '../../core/widgets/panel_widgets.dart';
import '../../core/widgets/section_header.dart';
import '../../data/app_database.dart';
import '../../models/client.dart';
import '../../utils/text_normalizer.dart';
import '../dashboard/shell_controller.dart';

/// Sección Clientes. Las archivadas (inactivas) se ocultan salvo que se pidan.
class ClientsPage extends StatefulWidget {
  const ClientsPage({super.key, required this.db, required this.controller, required this.dataVersion});

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;

  @override
  State<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends State<ClientsPage> {
  String _search = '';
  bool _showInactive = false;

  String _countryAndLocal(String input) {
    final value = input.trim().replaceAll(RegExp(r'[\s().-]'), '');
    if (value.startsWith('+')) { final match = RegExp(r'^(\+593|\+1|\+53|\+34|\+52|\+57|\+58|\+54|\+55|\+56|\+51|\+44)(.*)$').firstMatch(value); if (match != null) return '${match.group(1)}|${match.group(2)}'; }
    if (value.startsWith('00')) { final match = RegExp(r'^00(593|1|53|34|52|57|58|54|55|56|51|44)(.*)$').firstMatch(value); if (match != null) return '+${match.group(1)}|${match.group(2)}'; }
    return '+53|${value.replaceAll(RegExp(r'[^0-9]'), '')}';
  }

  Future<void> _importContacts() async {
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Importar contactos'),
      content: const Text('¿Está seguro que desea importar todos los contactos a la aplicación? Se omitirán los contactos sin teléfono y los que ya estén registrados.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Aceptar'))],
    ));
    if (confirmed != true) return;
    try {
      final rows = await const MethodChannel('elproximo/native').invokeListMethod<dynamic>('contacts.importAll') ?? [];
      var added = 0;
      for (final item in rows) {
        if (item is! Map) continue;
        final name = (item['name'] as String? ?? '').trim(); final phone = (item['phone'] as String? ?? '').trim();
        if (name.isEmpty || phone.isEmpty) continue;
        final split = _countryAndLocal(phone).split('|'); final country = split[0]; final local = split.length > 1 ? split[1] : '';
        final full = '$country$local';
        if (local.isEmpty || await widget.db.isPhoneDuplicate(full)) continue;
        await widget.db.saveClient(nombre: name, telefono: full, codigoPais: country, telefonoLocal: local);
        added++;
      }
      await widget.controller.refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Se importaron $added contactos.')));
    } on PlatformException catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message ?? 'No se pudieron importar los contactos.'))); }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final accent = controller.accent;
    return DataLoader<List<Client>>(
      load: widget.db.getClients,
      reloadKey: widget.dataVersion,
      builder: (context, all) {
        final inactiveCount = all.where((client) => !client.active).length;
        final query = normalizeSearch(_search);
        final clients = all
            .where((client) => _showInactive || client.active)
            .where((client) => query.isEmpty || normalizeSearch('${client.name} ${client.phone ?? ''}').contains(query))
            .toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader('Clientes', subtitle: 'Ficha, contacto e historial de citas', trailing: Wrap(spacing: 6, children: [OutlinedButton.icon(onPressed: _importContacts, icon: const Icon(Icons.contacts_outlined), label: const Text('Importar contactos')), primaryButton('Agregar clienta', controller.openClientForm)])),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), labelText: 'Buscar por nombre o teléfono', hintText: 'Admite tildes y mayúsculas diferentes'),
            onChanged: (value) => setState(() => _search = value),
          ),
          if (inactiveCount > 0) ...[
            const SizedBox(height: 8),
            FilterChip(
              label: Text('Mostrar archivadas ($inactiveCount)'),
              selected: _showInactive,
              onSelected: (value) => setState(() => _showInactive = value),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(child: clients.isEmpty
              ? EmptyState(query.isEmpty ? 'Todavía no hay clientas' : 'No se encontraron coincidencias',
                  action: query.isEmpty ? primaryButton('Agregar clienta', controller.openClientForm) : null)
              : ListView.separated(
                  itemCount: clients.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final client = clients[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                      leading: CircleAvatar(backgroundColor: accent.withValues(alpha: 0.12), foregroundColor: accent, child: Text(client.initial)),
                      title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(client.hasPhone ? client.phone! : 'Sin teléfono'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (!client.active) const Chip(label: Text('Archivada')),
                        const Icon(Icons.chevron_right_rounded),
                      ]),
                      onTap: () => controller.openClientDetail(client.id),
                    );
                  },
                )),
        ]);
      },
    );
  }
}
