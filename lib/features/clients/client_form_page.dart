import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_database.dart';
import '../../models/client.dart';
import '../../utils/date_utils_es.dart';

class ClientFormPage extends StatefulWidget {
  const ClientFormPage({super.key, required this.db, required this.onSave, required this.onBack, this.clientId});
  final AppDatabase db;
  final int? clientId;
  final VoidCallback onBack;
  final Future<void> Function(int id) onSave;

  @override
  State<ClientFormPage> createState() => _ClientFormPageState();
}

class _ClientFormPageState extends State<ClientFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _countryCode = TextEditingController(text: '+53');
  final _phone = TextEditingController();
  final _note = TextEditingController();
  bool _active = true;
  bool _notifyWhatsapp = false;
  bool _notifyWhatsappManuallySet = false;
  bool _notifySms = false;
  bool _notifySmsManuallySet = false;
  bool _phoneWasPresent = false;
  bool _loading = true;
  bool _saving = false;
  Client? _client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _pickPhoneContact() async {
    try {
      final contact = await const MethodChannel('elproximo/native').invokeMapMethod<String, dynamic>('contacts.pick');
      if (contact == null) return;
      final full = (contact['phone'] as String? ?? '').trim();
      final name = (contact['name'] as String? ?? '').trim();
      final normalized = full.replaceAll(' ', '');
      final match = RegExp(r'^\+(593|351|352|353|354|355|356|357|358|359|370|371|372|373|374|375|376|377|378|380|381|382|383|385|386|387|389|420|421|423|500|501|502|503|504|505|506|507|508|509|590|591|592|593|594|595|596|597|598|599|670|672|673|674|675|676|677|678|679|680|681|682|683|685|686|687|688|689|690|691|692|850|852|853|855|856|870|880|886|960|961|962|963|964|965|966|967|968|970|971|972|973|974|975|976|977|992|993|994|995|996|998|1|7|20|27|30|31|32|33|34|36|39|40|41|43|44|45|46|47|48|49|51|52|53|54|55|56|57|58|60|61|62|63|64|65|66|81|82|84|86|90|91|92|93|94|95|98|211|212|213|216|218|220|221|222|223|224|225|226|227|228|229|230|231|232|233|234|235|236|237|238|239|240|241|242|243|244|245|246|248|249|250|251|252|253|254|255|256|257|258|260|261|262|263|264|265|266|267|268|269|290|291|297|298|299|350|351|352|353|354|355|356|357|358|359)(.*)$').firstMatch(normalized);
      if (match != null) { _countryCode.text = '+${match.group(1)}'; _phone.text = match.group(2)!.replaceAll(RegExp(r'[^0-9]'), ''); }
      else if (normalized.startsWith('00')) { final parsed = RegExp(r'^00(593|351|352|353|354|355|356|357|358|359|370|371|372|373|374|375|376|377|378|380|381|382|383|385|386|387|389|420|421|423|500|501|502|503|504|505|506|507|508|509|590|591|592|593|594|595|596|597|598|599|670|672|673|674|675|676|677|678|679|680|681|682|683|685|686|687|688|689|690|691|692|850|852|853|855|856|870|880|886|960|961|962|963|964|965|966|967|968|970|971|972|973|974|975|976|977|992|993|994|995|996|998|1|7|20|27|30|31|32|33|34|36|39|40|41|43|44|45|46|47|48|49|51|52|53|54|55|56|57|58|60|61|62|63|64|65|66|81|82|84|86|90|91|92|93|94|95|98|211|212|213|216|218|220|221|222|223|224|225|226|227|228|229|230|231|232|233|234|235|236|237|238|239|240|241|242|243|244|245|246|248|249|250|251|252|253|254|255|256|257|258|260|261|262|263|264|265|266|267|268|269|290|291|297|298|299|350|351|352|353|354|355|356|357|358|359)(.*)$').firstMatch(normalized); if (parsed != null) { _countryCode.text = '+${parsed.group(1)}'; _phone.text = parsed.group(2)!.replaceAll(RegExp(r'[^0-9]'), ''); } }
      else { _countryCode.text = '+53'; _phone.text = normalized.replaceAll(RegExp(r'[^0-9]'), ''); }
      if (name.isNotEmpty) _name.text = name;
      setState(() { _phoneWasPresent = _phone.text.isNotEmpty; _notifyWhatsapp = _phoneWasPresent; _notifySms = _phoneWasPresent; });
    } on PlatformException catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message ?? 'No se pudieron leer los contactos.'))); }
  }

  Future<void> _load() async {
    final client = widget.clientId == null ? null : await widget.db.getClient(widget.clientId!);
    if (!mounted) return;
    if (client != null) {
      _client = client;
      _name.text = client.name;
      final hasSavedPhone = client.hasPhone;
      _phoneWasPresent = hasSavedPhone;
      _notifyWhatsappManuallySet = client.notifyWhatsappManual;
      _notifySmsManuallySet = client.notifySmsManual;
      _countryCode.text = hasSavedPhone ? client.countryCode : '+53';
      _phone.text = client.localPhone ?? '';
      // Compatibility fallback in case a database created by an earlier build lacks split fields.
      if (_phone.text.isEmpty && hasSavedPhone) {
        final full = client.phone!;
        final match = RegExp(r'^(\+593|\+351|\+352|\+353|\+354|\+355|\+356|\+357|\+358|\+359|\+370|\+371|\+372|\+373|\+374|\+375|\+376|\+377|\+378|\+380|\+381|\+382|\+383|\+385|\+386|\+387|\+389|\+420|\+421|\+423|\+500|\+501|\+502|\+503|\+504|\+505|\+506|\+507|\+508|\+509|\+590|\+591|\+592|\+593|\+594|\+595|\+596|\+597|\+598|\+599|\+670|\+672|\+673|\+674|\+675|\+676|\+677|\+678|\+679|\+680|\+681|\+682|\+683|\+685|\+686|\+687|\+688|\+689|\+690|\+691|\+692|\+850|\+852|\+853|\+855|\+856|\+870|\+880|\+886|\+960|\+961|\+962|\+963|\+964|\+965|\+966|\+967|\+968|\+970|\+971|\+972|\+973|\+974|\+975|\+976|\+977|\+992|\+993|\+994|\+995|\+996|\+998|\+1|\+7|\+20|\+27|\+30|\+31|\+32|\+33|\+34|\+36|\+39|\+40|\+41|\+43|\+44|\+45|\+46|\+47|\+48|\+49|\+51|\+52|\+53|\+54|\+55|\+56|\+57|\+58|\+60|\+61|\+62|\+63|\+64|\+65|\+66|\+81|\+82|\+84|\+86|\+90|\+91|\+92|\+93|\+94|\+95|\+98|\+211|\+212|\+213|\+216|\+218|\+220|\+221|\+222|\+223|\+224|\+225|\+226|\+227|\+228|\+229|\+230|\+231|\+232|\+233|\+234|\+235|\+236|\+237|\+238|\+239|\+240|\+241|\+242|\+243|\+244|\+245|\+246|\+248|\+249|\+250|\+251|\+252|\+253|\+254|\+255|\+256|\+257|\+258|\+260|\+261|\+262|\+263|\+264|\+265|\+266|\+267|\+268|\+269|\+290|\+291|\+297|\+298|\+299|\+350|\+351|\+352|\+353|\+354|\+355|\+356|\+357|\+358|\+359)\s*(.*)$').firstMatch(full);
        if (match != null) {
          _countryCode.text = match.group(1)!;
          _phone.text = match.group(2)!;
        } else {
          _phone.text = full;
        }
      }
      _note.text = client.note ?? '';
      _active = client.active;
      _notifyWhatsapp = client.whatsappEnabled;
      _notifySms = client.smsEnabled;
    }
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _countryCode.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final local = _phone.text.trim();
    final code = _countryCode.text.trim().isEmpty ? '+53' : _countryCode.text.trim();
    if (local.isNotEmpty && !RegExp(r'^\+[0-9]{1,4}$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Escribe el código de país con + y entre 1 y 4 dígitos.')));
      return;
    }
    final fullPhone = local.isEmpty ? null : '$code${local.replaceAll(RegExp(r'\s+'), '')}';
    final duplicate = await widget.db.isPhoneDuplicate(fullPhone, excludingId: widget.clientId);
    if (duplicate && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aviso: otra clienta tiene guardado ese número. Puedes continuar si es correcto.')));
    }
    setState(() => _saving = true);
    try {
      final id = await widget.db.saveClient(
        id: widget.clientId,
        nombre: _name.text,
        telefono: fullPhone,
        codigoPais: code,
        telefonoLocal: local,
        nota: _note.text,
        activa: _active,
        notificarWhatsapp: _notifyWhatsapp,
        notificarWhatsappManual: _notifyWhatsappManuallySet,
        notificarSms: _notifySms,
        notificarSmsManual: _notifySmsManuallySet,
      );
      await widget.onSave(id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar la clienta: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        OutlinedButton.icon(onPressed: widget.onBack, icon: const Icon(Icons.arrow_back_rounded, size: 18), label: const Text('Volver')),
        const SizedBox(width: 12),
        Expanded(child: Text(widget.clientId == null ? 'Agregar clienta' : 'Editar clienta', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
      ]),
      const SizedBox(height: 12),
      Expanded(child: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          TextFormField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nombre *', prefixIcon: Icon(Icons.person_outline_rounded)), validator: (value) => (value == null || value.trim().isEmpty) ? 'Escribe el nombre de la clienta.' : null),
          const SizedBox(height: 12),
          const Text('Teléfono (opcional)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 124, child: TextFormField(
              controller: _countryCode,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[+0-9]'))],
              decoration: InputDecoration(
                labelText: 'Código',
                hintText: '+53',
                suffixIcon: PopupMenuButton<String>(
                  tooltip: 'Seleccionar código de país',
                  icon: const Icon(Icons.arrow_drop_down_rounded),
                  onSelected: (value) => setState(() => _countryCode.text = value),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: '+53', child: Text('+53 · Cuba')),
                    PopupMenuItem(value: '+1', child: Text('+1 · EE. UU. / Canadá')),
                    PopupMenuItem(value: '+34', child: Text('+34 · España')),
                    PopupMenuItem(value: '+52', child: Text('+52 · México')),
                    PopupMenuItem(value: '+57', child: Text('+57 · Colombia')),
                    PopupMenuItem(value: '+58', child: Text('+58 · Venezuela')),
                    PopupMenuItem(value: '+54', child: Text('+54 · Argentina')),
                    PopupMenuItem(value: '+55', child: Text('+55 · Brasil')),
                    PopupMenuItem(value: '+56', child: Text('+56 · Chile')),
                    PopupMenuItem(value: '+51', child: Text('+51 · Perú')),
                    PopupMenuItem(value: '+593', child: Text('+593 · Ecuador')),
                    PopupMenuItem(value: '+44', child: Text('+44 · Reino Unido')),
                  ],
                ),
              ),
              validator: (value) => _phone.text.trim().isNotEmpty &&
                  (value == null || !RegExp(r'^\+[0-9]{1,4}$').hasMatch(value.trim()))
                  ? 'Ej. +53'
                  : null,
            )),
            const SizedBox(width: 8),
            Expanded(child: TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(hintText: 'Número de teléfono', suffixIcon: IconButton(tooltip: 'Elegir de contactos', icon: const Icon(Icons.person_search_outlined), onPressed: _pickPhoneContact)), onChanged: (value) => setState(() {
              final hasPhone = value.trim().isNotEmpty;
              if (!hasPhone) {
                _notifyWhatsapp = false;
                _notifyWhatsappManuallySet = false;
                _notifySms = false;
                _notifySmsManuallySet = false;
              } else if (!_phoneWasPresent) {
                _notifyWhatsapp = true;
                _notifyWhatsappManuallySet = false;
                _notifySms = true;
                _notifySmsManuallySet = false;
              }
              _phoneWasPresent = hasPhone;
            }))),
          ]),
          const SizedBox(height: 12),
          TextFormField(controller: _note, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'Nota', alignLabelWithHint: true, hintText: 'Preferencias, alergias a productos, observaciones…')),
          const SizedBox(height: 12),
          if (_client != null) _detailLineLocal(Icons.event_available_rounded, 'Fecha de registro', formatDateLong(_client!.registeredAt)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Clienta activa'), subtitle: const Text('Las archivadas no aparecen en la lista ni al crear citas; su historial se conserva.'), value: _active, onChanged: (value) => setState(() => _active = value)),
          if (_phone.text.trim().isNotEmpty) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notificar por WhatsApp'),
              subtitle: const Text('La app prepara el mensaje; el envío se confirma en WhatsApp.'),
              value: _notifyWhatsapp,
              onChanged: (value) => setState(() {
                _notifyWhatsapp = value;
                _notifyWhatsappManuallySet = true;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notificar por SMS'),
              subtitle: const Text('La app abre la aplicación de mensajes con el texto preparado.'),
              value: _notifySms,
              onChanged: (value) => setState(() {
                _notifySms = value;
                _notifySmsManuallySet = true;
              }),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _saving ? null : _submit, icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_rounded), label: Text(_saving ? 'Guardando…' : 'Guardar clienta')),
        ]),
      )),
    ]);
  }

  Widget _detailLineLocal(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 10), Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w600)), Expanded(child: Text(value))]),
      );
}
