import 'package:material_ui/material_ui.dart';
import '../../core/coordinate_pair_parser.dart';
import '../../core/municipios_michoacan.dart';
import '../../models/conduce_legalidad.dart';
import '../../services/auth_service.dart';
import '../../services/conduce_legalidad_service.dart';
import '../../services/geo_service.dart';
import '../../services/reverse_geocode_service.dart';
import '../../widgets/help_options_menu.dart';
import '../../widgets/municipio_autocomplete_field.dart';
import 'conduce_legalidad_module.dart';
import 'ayuda/conduce_legalidad_form_help_sheet.dart';

class ConduceLegalidadOperativoFormScreen extends StatefulWidget {
  final ConduceLegalidadOperativo? initialOperativo;
  final ConduceLegalidadModule module;

  const ConduceLegalidadOperativoFormScreen({
    super.key,
    this.initialOperativo,
    this.module = ConduceLegalidadModule.conduceLegalidad,
  });

  @override
  State<ConduceLegalidadOperativoFormScreen> createState() =>
      _ConduceLegalidadOperativoFormScreenState();
}

class _ConduceLegalidadOperativoFormScreenState
    extends State<ConduceLegalidadOperativoFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _municipioCtrl = TextEditingController(text: 'MORELIA');
  final _lugarCtrl = TextEditingController();
  final _numeroCtrl = TextEditingController();
  final _coloniaCtrl = TextEditingController();
  final _coordenadasCtrl = TextEditingController();
  final _firmanteNombresCtrl = TextEditingController();
  final _firmanteApellidoPaternoCtrl = TextEditingController();
  final _firmanteApellidoMaternoCtrl = TextEditingController();

  DateTime _fecha = DateTime.now();
  TimeOfDay _hora = TimeOfDay.now();
  bool _saving = false;
  bool _locating = false;
  bool _canSetSchedule = false;
  bool _canAssignScope = false;
  bool _canCreate = false;
  bool _isSuperadmin = false;
  bool _loadingAccess = true;
  String? _organizationError;
  List<ConduceLegalidadRef> _unidades = const <ConduceLegalidadRef>[];
  List<ConduceLegalidadRef> _delegaciones = const <ConduceLegalidadRef>[];
  int? _unidadId;
  int? _delegacionId;
  int? _destacamentoId;
  List<ConduceLegalidadRef> _destacamentos = const [];
  bool _canSelectDestacamento = false;

  bool get _showDestacamento =>
      _canSelectDestacamento &&
      _unidadId == AuthService.unidadProteccionCarreterasId;
  double? _lat;
  double? _lng;
  String _locationStatus = 'Aun no se han capturado coordenadas.';

  bool get _editing => widget.initialOperativo != null;

  @override
  void initState() {
    super.initState();
    _hydrateInitialOperativo();
    _loadAccess();
  }

  @override
  void dispose() {
    _municipioCtrl.dispose();
    _lugarCtrl.dispose();
    _numeroCtrl.dispose();
    _coloniaCtrl.dispose();
    _coordenadasCtrl.dispose();
    _firmanteNombresCtrl.dispose();
    _firmanteApellidoPaternoCtrl.dispose();
    _firmanteApellidoMaternoCtrl.dispose();
    super.dispose();
  }

  void _mostrarAyuda() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => HelpOptionsMenu(
        description: _editing
            ? 'Elige qué parte del operativo necesitas corregir.'
            : 'Elige qué parte necesitas completar para activar el operativo.',
        children: <Widget>[
          _operativoHelpOption(
            sheetContext: sheetContext,
            title: 'Datos del operativo',
            subtitle: widget.module.isAlcoholimetria
                ? 'Tipo, adscripción, fecha y hora disponibles.'
                : 'Tipo, adscripción, fecha, hora y firmante de los IPH.',
            icon: Icons.fact_check_outlined,
            color: const Color(0xFF2563EB),
            topic: ConduceLegalidadOperativoFormHelpTopic.datos,
          ),
          const Divider(),
          _operativoHelpOption(
            sheetContext: sheetContext,
            title: 'Ubicación y coordenadas',
            subtitle: 'Municipio, lugar, colonia y ubicación GPS.',
            icon: Icons.my_location_outlined,
            color: const Color(0xFF7C3AED),
            topic: ConduceLegalidadOperativoFormHelpTopic.ubicacion,
          ),
          const Divider(),
          _operativoHelpOption(
            sheetContext: sheetContext,
            title: _editing ? 'Guardar los cambios' : 'Activar el operativo',
            subtitle: _editing
                ? 'Revisión final y botón Guardar cambios.'
                : 'Revisión final y botón Activar operativo.',
            icon: _editing ? Icons.save_outlined : Icons.play_circle_outline,
            color: const Color(0xFF15803D),
            topic: ConduceLegalidadOperativoFormHelpTopic.guardado,
          ),
        ],
      ),
    );
  }

  Widget _operativoHelpOption({
    required BuildContext sheetContext,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required ConduceLegalidadOperativoFormHelpTopic topic,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: .12),
        child: Icon(icon, color: color),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        Navigator.of(sheetContext).pop();
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => ConduceLegalidadOperativoFormHelpSheet(
            topic: topic,
            operativoNombre: widget.module.operativoNombre,
            isEditing: _editing,
            canSetSchedule: _canSetSchedule,
            canAssignOrganization: _canAssignScope,
            isAlcoholimetria: widget.module.isAlcoholimetria,
          ),
        );
      },
    );
  }

  void _hydrateInitialOperativo() {
    final operativo = widget.initialOperativo;
    if (operativo == null) return;

    _municipioCtrl.text = operativo.municipio?.trim().isNotEmpty == true
        ? operativo.municipio!
        : 'MORELIA';
    _lugarCtrl.text = operativo.lugar ?? '';
    _numeroCtrl.text = operativo.numero ?? '';
    _coloniaCtrl.text = operativo.colonia ?? '';
    _firmanteNombresCtrl.text = operativo.firmanteIphNombres ?? '';
    _firmanteApellidoPaternoCtrl.text =
        operativo.firmanteIphApellidoPaterno ?? '';
    _firmanteApellidoMaternoCtrl.text =
        operativo.firmanteIphApellidoMaterno ?? '';
    _fecha = _parseDate(operativo.fecha) ?? DateTime.now();
    _hora = _parseTime(operativo.horaInicio) ?? TimeOfDay.now();
    _unidadId = operativo.unidadId;
    _delegacionId = operativo.delegacionId;
    _lat = operativo.lat;
    _lng = operativo.lng;
    _coordenadasCtrl.text =
        operativo.coordenadasTexto ??
        (_lat != null && _lng != null
            ? '${_formatCoord(_lat!)}, ${_formatCoord(_lng!)}'
            : '');
    if (_coordenadasCtrl.text.trim().isNotEmpty) {
      _locationStatus = 'Coordenadas cargadas del operativo.';
    }
  }

  Future<void> _loadAccess() async {
    if (mounted) {
      setState(() {
        _loadingAccess = true;
        _organizationError = null;
      });
    }

    final isSuperadmin = await AuthService.isSuperadmin();
    final canCreate =
        _editing ||
        await AuthService.canCreateConduceLegalidad(
          isAlcoholimetria: widget.module.isAlcoholimetria,
        );
    if (!canCreate) {
      if (!mounted) return;
      setState(() {
        _canCreate = false;
        _canSetSchedule = false;
        _canAssignScope = false;
        _isSuperadmin = isSuperadmin;
        _loadingAccess = false;
      });
      return;
    }

    final canSetSchedule = await AuthService.canSetConduceLegalidadSchedule(
      isAlcoholimetria: widget.module.isAlcoholimetria,
    );
    final canAssignScope = await AuthService.canAssignConduceLegalidadScope();
    final currentUnidadId = await AuthService.getUnidadId();
    final canSelectDestacamento =
        !_editing &&
        (isSuperadmin ||
            (!widget.module.isAlcoholimetria &&
                currentUnidadId == AuthService.unidadProteccionCarreterasId));
    if (!canAssignScope && !canSelectDestacamento) {
      if (!mounted) return;
      setState(() {
        _canCreate = canCreate;
        _canSetSchedule = canSetSchedule;
        _canAssignScope = false;
        _isSuperadmin = isSuperadmin;
        _loadingAccess = false;
      });
      return;
    }

    try {
      final results = await Future.wait<dynamic>([
        ConduceLegalidadService.fetchMeta(
          filterConduceLegalidadMotos: !widget.module.isAlcoholimetria,
        ),
        AuthService.getDelegacionId(),
        AuthService.getDestacamentoId(),
      ]);
      final meta = results[0] as ConduceLegalidadMeta;
      final currentDelegacionId = results[1] as int?;
      final currentDestacamentoId = results[2] as int?;
      if (!mounted) return;

      final unidadId = !canAssignScope
          ? currentUnidadId
          : _catalogContains(meta.unidades, _unidadId)
          ? _unidadId
          : (_catalogContains(meta.unidades, currentUnidadId)
                ? currentUnidadId
                : null);
      final delegacionId = unidadId == AuthService.unidadDelegacionesId
          ? (_catalogContains(meta.delegaciones, _delegacionId)
                ? _delegacionId
                : (_catalogContains(meta.delegaciones, currentDelegacionId)
                      ? currentDelegacionId
                      : null))
          : null;

      setState(() {
        _canCreate = canCreate;
        _canSetSchedule = canSetSchedule;
        _canAssignScope = canAssignScope;
        _canSelectDestacamento = canSelectDestacamento;
        _destacamentos = meta.destacamentos;
        _destacamentoId = _catalogContains(meta.destacamentos, _destacamentoId)
            ? _destacamentoId
            : (_catalogContains(meta.destacamentos, currentDestacamentoId)
                  ? currentDestacamentoId
                  : null);
        _isSuperadmin = isSuperadmin;
        _unidades = meta.unidades;
        _delegaciones = meta.delegaciones;
        _unidadId = unidadId;
        _delegacionId = delegacionId;
        _loadingAccess = false;
        _organizationError = canAssignScope && !meta.abilities.canAssignScope
            ? 'El servidor no autorizó la asignación de unidad.'
            : canAssignScope && meta.unidades.isEmpty
            ? 'No hay unidades activas disponibles.'
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _canCreate = canCreate;
        _canSetSchedule = canSetSchedule;
        _canAssignScope = canAssignScope;
        _canSelectDestacamento = canSelectDestacamento;
        _isSuperadmin = isSuperadmin;
        _loadingAccess = false;
        _organizationError =
            'No se pudieron cargar las unidades y delegaciones: $e';
      });
    }
  }

  bool _catalogContains(List<ConduceLegalidadRef> catalog, int? id) {
    return id != null && catalog.any((item) => item.id == id);
  }

  void _selectUnidad(int? unidadId) {
    setState(() {
      _unidadId = unidadId;
      if (unidadId != AuthService.unidadDelegacionesId) {
        _delegacionId = null;
      }
    });
  }

  Future<void> _pickFecha() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _fecha = picked);
    }
  }

  Future<void> _pickHora() async {
    final picked = await showTimePicker(context: context, initialTime: _hora);
    if (picked != null && mounted) {
      setState(() => _hora = picked);
    }
  }

  Future<void> _captureLocation() async {
    if (_saving || _locating) return;

    setState(() {
      _locating = true;
      _locationStatus = 'Obteniendo coordenadas...';
    });

    try {
      final geo = await GeoService.getCurrent();
      if (!mounted) return;

      final lat = geo.lat;
      final lng = geo.lng;
      if (lat == null || lng == null) {
        setState(() {
          _locationStatus =
              geo.notaGeo ?? 'No se pudieron obtener las coordenadas.';
        });
        return;
      }

      setState(() {
        _lat = lat;
        _lng = lng;
        _coordenadasCtrl.text = '${_formatCoord(lat)}, ${_formatCoord(lng)}';
        _locationStatus = '${geo.captureSummary} Resolviendo direccion...';
      });
      await _autofillAddressFromCoords(lat, lng, geo.captureSummary);
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationStatus = 'Error al obtener coordenadas: $e');
    } finally {
      if (mounted) {
        setState(() => _locating = false);
      }
    }
  }

  void _coordinatesChanged(String value) {
    final pair = CoordinatePairParser.parse(value);
    setState(() {
      _lat = pair?.latitude;
      _lng = pair?.longitude;
      _locationStatus = value.trim().isEmpty
          ? 'Aun no se han capturado coordenadas.'
          : pair == null
          ? 'Escribe latitud y longitud separadas por una coma.'
          : 'Coordenadas capturadas manualmente.';
    });
  }

  String? _validateCoordinates(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Captura las coordenadas del operativo.';
    if (CoordinatePairParser.parse(text) == null) {
      return 'Usa latitud, longitud; por ejemplo: 19.7023456, -101.1923456';
    }
    return null;
  }

  Future<void> _autofillAddressFromCoords(
    double lat,
    double lng,
    String baseStatus,
  ) async {
    try {
      final address = await ReverseGeocodeService.lookup(lat: lat, lng: lng);
      if (!mounted) return;

      setState(() {
        _setControllerIfUseful(
          _municipioCtrl,
          MunicipiosMichoacan.canonical(address.municipio),
        );
        _setControllerIfUseful(_lugarCtrl, address.calle, overwrite: false);
        _setControllerIfUseful(_numeroCtrl, address.numero, overwrite: false);
        _setControllerIfUseful(_coloniaCtrl, address.colonia);

        _locationStatus = '$baseStatus Direccion detectada.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _locationStatus =
            '$baseStatus No se pudo autocompletar la direccion.',
      );
    }
  }

  void _setControllerIfUseful(
    TextEditingController controller,
    String? value, {
    bool overwrite = true,
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return;
    if (!overwrite && controller.text.trim().isNotEmpty) return;
    controller.text = text;
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_editing) {
      final canCreate = await AuthService.canCreateConduceLegalidad(
        isAlcoholimetria: widget.module.isAlcoholimetria,
      );
      if (!mounted) return;
      if (!canCreate) {
        setState(() => _canCreate = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Tu rol puede alimentar operativos existentes, pero no activarlos.',
            ),
          ),
        );
        return;
      }
    }
    if (_isSuperadmin) {
      final manualCoordinates = CoordinatePairParser.parse(
        _coordenadasCtrl.text,
      );
      _lat = manualCoordinates?.latitude;
      _lng = manualCoordinates?.longitude;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final payload = {
        if (_canSetSchedule) 'fecha': _date(_fecha),
        if (_canSetSchedule) 'hora_inicio': _time(_hora),
        if (_canAssignScope) 'unidad_id': _unidadId,
        if (_canAssignScope && _unidadId == AuthService.unidadDelegacionesId)
          'delegacion_id': _delegacionId,
        if (_showDestacamento) 'destacamento_id': _destacamentoId,
        'municipio': MunicipiosMichoacan.canonical(_municipioCtrl.text),
        'lugar': _emptyToNull(_lugarCtrl.text),
        'numero': _emptyToNull(_numeroCtrl.text),
        'colonia': _emptyToNull(_coloniaCtrl.text),
        'lat': _lat,
        'lng': _lng,
        'coordenadas_texto': _emptyToNull(_coordenadasCtrl.text),
        if (!widget.module.isAlcoholimetria) ...{
          'firmante_iph_nombres': _emptyToNull(_firmanteNombresCtrl.text),
          'firmante_iph_apellido_paterno': _emptyToNull(
            _firmanteApellidoPaternoCtrl.text,
          ),
          'firmante_iph_apellido_materno': _emptyToNull(
            _firmanteApellidoMaternoCtrl.text,
          ),
        },
        ...widget.module.operativoPayloadFields(),
      };

      if (_editing) {
        await ConduceLegalidadService.updateOperativo(
          widget.initialOperativo!.id,
          payload,
        );
      } else {
        await ConduceLegalidadService.createOperativo({
          ...payload,
          'estado': 'activo',
        });
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _editing
                ? 'Operativo actualizado correctamente.'
                : 'Operativo activado correctamente.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final action = _editing ? 'actualizar' : 'activar';
      final message = _displayError(e);
      if (message.startsWith('Ya existe el operativo activo #')) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(
              Icons.location_off_outlined,
              color: Colors.red,
              size: 40,
            ),
            title: const Text('Operativo activo cercano'),
            content: Text(message),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Entendido'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al $action: $message')));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  String _displayError(Object error) {
    var message = error.toString().trim();
    const prefixes = <String>['Exception: ', 'Error: '];
    for (final prefix in prefixes) {
      if (message.startsWith(prefix)) {
        message = message.substring(prefix.length).trim();
      }
    }
    return message;
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingAccess) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_editing ? 'Editar operativo' : 'Activar operativo'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (!_editing && !_canCreate) {
      return Scaffold(
        appBar: AppBar(title: const Text('Acceso restringido')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 52,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Tu rol no puede activar operativos',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Puedes entrar a un operativo activo y alimentar sus capturas.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Volver a operativos'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Editar operativo' : 'Activar operativo'),
        actions: [
          IconButton(
            tooltip: 'Ayuda',
            onPressed: _mostrarAyuda,
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Operativo',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.fact_check_outlined),
              ),
              child: Text(
                widget.module.operativoNombre,
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),
            if (_canAssignScope || _canSelectDestacamento) ...[
              _buildOrganizationFields(),
              const SizedBox(height: 12),
            ],
            if (_canSetSchedule) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _pickFecha,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(_date(_fecha)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _pickHora,
                      icon: const Icon(Icons.schedule),
                      label: Text(_time(_hora)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (!widget.module.isAlcoholimetria) ...[
              _buildFirmanteIphFields(),
              const SizedBox(height: 12),
            ],
            MunicipioAutocompleteField(
              controller: _municipioCtrl,
              decoration: const InputDecoration(
                labelText: 'Municipio *',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.location_city),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Selecciona un municipio.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lugarCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Lugar *',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.place),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Captura el lugar.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _numeroCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Numero',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.tag),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _coloniaCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Colonia *',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.location_city_outlined),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Captura la colonia.' : null,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: (_saving || _locating) ? null : _captureLocation,
              icon: _locating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              label: Text(_locating ? 'Obteniendo...' : 'Obtener coordenadas'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _coordenadasCtrl,
              enabled: !_saving && !_locating,
              readOnly: !_isSuperadmin,
              keyboardType: TextInputType.text,
              autocorrect: false,
              enableInteractiveSelection: _isSuperadmin,
              onChanged: _isSuperadmin ? _coordinatesChanged : null,
              decoration: InputDecoration(
                labelText: 'Coordenadas *',
                hintText: '19.7023456, -101.1923456',
                helperText: _isSuperadmin
                    ? 'Superadmin: puedes corregirlas manualmente o usar el GPS.'
                    : 'Se capturan únicamente con el botón Obtener coordenadas.',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.pin_drop_outlined),
                suffixIcon: _isSuperadmin
                    ? const Icon(Icons.admin_panel_settings_outlined)
                    : const Icon(Icons.lock_outline),
              ),
              validator: _validateCoordinates,
            ),
            const SizedBox(height: 8),
            Text(_locationStatus, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed:
                  (_saving ||
                      _loadingAccess ||
                      ((_canAssignScope || _canSelectDestacamento) &&
                          _organizationError != null))
                  ? null
                  : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _editing
                          ? Icons.save_outlined
                          : Icons.play_circle_outline,
                    ),
              label: Text(
                _saving
                    ? 'Guardando...'
                    : (_editing ? 'Guardar cambios' : 'Activar operativo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrganizationFields() {
    if (_loadingAccess) {
      return const InputDecorator(
        decoration: InputDecoration(
          labelText: 'Adscripción del operativo',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.apartment),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Cargando adscripciones...')),
          ],
        ),
      );
    }

    if (_organizationError != null) {
      return InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Adscripción del operativo',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.error_outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_organizationError!),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _saving ? null : _loadAccess,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (_canAssignScope)
          DropdownButtonFormField<int>(
            initialValue: _unidadId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Unidad responsable *',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.apartment),
            ),
            items: _unidades
                .map(
                  (unidad) => DropdownMenuItem<int>(
                    value: unidad.id,
                    child: Text(unidad.nombre, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: _saving ? null : _selectUnidad,
            validator: (value) =>
                value == null ? 'Selecciona la unidad responsable.' : null,
          ),
        if (_canAssignScope &&
            _unidadId == AuthService.unidadDelegacionesId) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _delegacionId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Delegación específica *',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.location_city),
            ),
            items: _delegaciones
                .map(
                  (delegacion) => DropdownMenuItem<int>(
                    value: delegacion.id,
                    child: Text(
                      delegacion.nombre,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: _saving
                ? null
                : (value) => setState(() => _delegacionId = value),
            validator: (value) =>
                value == null ? 'Selecciona la delegación responsable.' : null,
          ),
        ],
        if (_showDestacamento) ...[
          if (_canAssignScope) const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _destacamentoId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Destacamento responsable *',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.location_city),
            ),
            items: _destacamentos.map((destacamento) {
              return DropdownMenuItem<int>(
                value: destacamento.id,
                child: Text(
                  destacamento.nombre,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _saving
                ? null
                : (value) => setState(() => _destacamentoId = value),
            validator: (value) => value == null
                ? 'Selecciona el destacamento responsable.'
                : null,
          ),
        ],
      ],
    );
  }

  Widget _buildFirmanteIphFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Persona que firmará los IPH',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Captura el nombre exactamente como debe aparecer en los documentos.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _firmanteNombresCtrl,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.givenName],
          maxLength: 120,
          decoration: const InputDecoration(
            labelText: 'Nombre(s) del firmante *',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.badge_outlined),
          ),
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'Captura el nombre de quien firmará los IPH.'
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _firmanteApellidoPaternoCtrl,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.familyName],
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: 'Apellido paterno del firmante *',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.person_outline),
          ),
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'Captura el apellido paterno de quien firmará los IPH.'
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _firmanteApellidoMaternoCtrl,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.familyName],
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: 'Apellido materno del firmante *',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.person_outline),
          ),
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'Captura el apellido materno de quien firmará los IPH.'
              : null,
        ),
      ],
    );
  }

  String? _emptyToNull(String value) {
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  DateTime? _parseDate(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  TimeOfDay? _parseTime(String? value) {
    final text = value?.trim();
    if (text == null || text.length < 5) return null;
    final hour = int.tryParse(text.substring(0, 2));
    final minute = int.tryParse(text.substring(3, 5));
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _date(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _time(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatCoord(double value) => value.toStringAsFixed(7);
}
