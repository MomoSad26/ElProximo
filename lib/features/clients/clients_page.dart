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
    if (value.startsWith('+')) { final match = RegExp(r'^(\+593|\+351|\+352|\+353|\+354|\+355|\+356|\+357|\+358|\+359|\+370|\+371|\+372|\+373|\+374|\+375|\+376|\+377|\+378|\+380|\+381|\+382|\+383|\+385|\+386|\+387|\+389|\+420|\+421|\+423|\+500|\+501|\+502|\+503|\+504|\+505|\+506|\+507|\+508|\+509|\+590|\+591|\+592|\+593|\+594|\+595|\+596|\+597|\+598|\+599|\+670|\+672|\+673|\+674|\+675|\+676|\+677|\+678|\+679|\+680|\+681|\+682|\+683|\+685|\+686|\+687|\+688|\+689|\+690|\+691|\+692|\+850|\+852|\+853|\+855|\+856|\+870|\+880|\+886|\+960|\+961|\+962|\+963|\+964|\+965|\+966|\+967|\+968|\+970|\+971|\+972|\+973|\+974|\+975|\+976|\+977|\+992|\+993|\+994|\+995|\+996|\+998|\+1|\+7|\+20|\+27|\+30|\+31|\+32|\+33|\+34|\+36|\+39|\+40|\+41|\+43|\+44|\+45|\+46|\+47|\+48|\+49|\+51|\+52|\+53|\+54|\+55|\+56|\+57|\+58|\+60|\+61|\+62|\+63|\+64|\+65|\+66|\+81|\+82|\+84|\+86|\+90|\+91|\+92|\+93|\+94|\+95|\+98|\+211|\+212|\+213|\+216|\+218|\+220|\+221|\+222|\+223|\+224|\+225|\+226|\+227|\+228|\+229|\+230|\+231|\+232|\+233|\+234|\+235|\+236|\+237|\+238|\+239|\+240|\+241|\+242|\+243|\+244|\+245|\+246|\+248|\+249|\+250|\+251|\+252|\+253|\+254|\+255|\+256|\+257|\+258|\+260|\+261|\+262|\+263|\+264|\+265|\+266|\+267|\+268|\+269|\+290|\+291|\+297|\+298|\+299|\+350|\+351|\+352|\+353|\+354|\+355|\+356|\+357|\+358|\+359)(.*)$').firstMatch(value); if (match != null) return '${match.group(1)}|${match.group(2)}'; }
    if (value.startsWith('00')) { final match = RegExp(r'^00(593|351|352|353|354|355|356|357|358|359|370|371|372|373|374|375|376|377|378|380|381|382|383|385|386|387|389|420|421|423|500|501|502|503|504|505|506|507|508|509|590|591|592|593|594|595|596|597|598|599|670|672|673|674|675|676|677|678|679|680|681|682|683|685|686|687|688|689|690|691|692|850|852|853|855|856|870|880|886|960|961|962|963|964|965|966|967|968|970|971|972|973|974|975|976|977|992|993|994|995|996|998|1|7|20|27|30|31|32|33|34|36|39|40|41|43|44|45|46|47|48|49|51|52|53|54|55|56|57|58|60|61|62|63|64|65|66|81|82|84|86|90|91|92|93|94|95|98|211|212|213|216|218|220|221|222|223|224|225|226|227|228|229|230|231|232|233|234|235|236|237|238|239|240|241|242|243|244|245|246|248|249|250|251|252|253|254|255|256|257|258|260|261|262|263|264|265|266|267|268|269|290|291|297|298|299|350|351|352|353|354|355|356|357|358|359)(.*)$').firstMatch(value); if (match != null) return '+${match.group(1)}|${match.group(2)}'; }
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
