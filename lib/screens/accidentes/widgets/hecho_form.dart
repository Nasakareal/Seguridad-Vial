import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/hechos/hechos_catalogos.dart';
import '../../../models/dictamen_item.dart';
import '../../../models/hecho_form_data.dart';
import '../../../services/auth_service.dart';
import '../../../services/hechos_form_service.dart';
import '../../../services/local_draft_service.dart';
import '../../../services/offline_sync_service.dart';
import '../../../services/photo_picker_service.dart';
import '../../../services/reverse_geocode_service.dart';
import '../../../widgets/municipio_autocomplete_field.dart';
import '../../../widgets/capture_draft_recovery_dialog.dart';
import 'ubicacion_card.dart';
import 'photo_card.dart';
import 'danos_patrimoniales_card.dart';
import 'dictamen_selector.dart';

enum HechoFormMode { create, edit }

class HechoForm extends StatefulWidget {
  final HechoFormMode mode;
  final HechoFormData data;
  final File? initialFotoLugar;
  final File? initialFotoLugar2;
  final File? initialFotoSituacion;
  final String? draftId;
  final VoidCallback? onDraftReady;
  final Future<OfflineActionResult> Function({
    required HechoFormData data,
    required DictamenItem? dictamenSelected,
    required File? fotoLugar,
    required File? fotoLugar2,
    required File? fotoSituacion,
  })
  onSubmit;
  final Future<void> Function(OfflineActionResult result, HechoFormData data)?
  onSubmitted;
  final Future<List<String>> Function()? siniestrosPatrolNumbersLoader;

  const HechoForm({
    super.key,
    required this.mode,
    required this.data,
    this.initialFotoLugar,
    this.initialFotoLugar2,
    this.initialFotoSituacion,
    this.draftId,
    this.onDraftReady,
    required this.onSubmit,
    this.onSubmitted,
    this.siniestrosPatrolNumbersLoader,
  });

  @override
  State<HechoForm> createState() => _HechoFormState();
}

class _HechoFormState extends State<HechoForm> {
  final _formKey = GlobalKey<FormState>();
  final _horaFieldKey = GlobalKey();
  final _fechaFieldKey = GlobalKey();
  final _fotoLugarKey = GlobalKey();
  final _fotoLugar2Key = GlobalKey();
  final _fotoSituacionKey = GlobalKey();
  final _danosKey = GlobalKey();
  final _folioFieldKey = GlobalKey();
  bool _submitting = false;
  bool _submitted = false;
  bool _isPerito = false;
  bool _loadingRoleFlags = true;
  bool _usesRelaxedHechosRules = false;
  bool _hideDelegacionesAdminFields = false;
  bool _canUseDictamenes = false;
  bool _canCaptureMpTurnado = false;
  bool _canUseAbanderamiento = false;
  bool _canEditCaptureTimestamp = false;
  bool _usesSiniestrosPatrolSelect = false;
  bool _loadingSiniestrosPatrols = false;
  String? _siniestrosPatrolsError;
  List<String> _siniestrosPatrolNumbers = const [];

  TimeOfDay? _hora;
  DateTime? _fecha;

  final _folioCtrl = TextEditingController();
  final _peritoCtrl = TextEditingController();
  final _authPracCtrl = TextEditingController();
  final _unidadCtrl = TextEditingController();

  final _calleCtrl = TextEditingController();
  final _coloniaCtrl = TextEditingController();
  final _entreCtrl = TextEditingController();
  final _municipioCtrl = TextEditingController();

  final _vehMpCtrl = TextEditingController();
  final _persMpCtrl = TextEditingController();

  final _propsCtrl = TextEditingController();
  final _montoCtrl = TextEditingController();

  final _picker = ImagePicker();
  File? _fotoLugar;
  File? _fotoLugar2;
  File? _fotoSituacion;

  DictamenItem? _dictamenSelected;
  LocalDraftAutosave? _draft;
  Future<void>? _draftRestoration;

  @override
  void initState() {
    super.initState();
    _syncFromData();
    _initDraft();
    unawaited(_finishInitialization());
  }

  Future<void> _finishInitialization() async {
    await _loadRoleFlags();
    await _draftRestoration;
    if (mounted) widget.onDraftReady?.call();
  }

  @override
  void didUpdateWidget(covariant HechoForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.data, widget.data)) {
      _syncFromData();
    }
  }

  void _syncFromData() {
    final d = widget.data;
    if (!_isTurnadoValue(d.situacion)) {
      d.vehiculosMp = '0';
      d.personasMp = '0';
      d.dictamenId = null;
      d.puestaDisposicionId = null;
    }

    _hora = d.hora;
    _fecha = d.fecha;

    _folioCtrl.text = d.folioC5i;
    _peritoCtrl.text = d.perito;
    _authPracCtrl.text = d.autorizacionPractico;
    _unidadCtrl.text = d.unidad;

    _calleCtrl.text = d.calle;
    _coloniaCtrl.text = d.colonia;
    _entreCtrl.text = d.entreCalles;
    _municipioCtrl.text = d.municipio;

    _vehMpCtrl.text = d.vehiculosMp;
    _persMpCtrl.text = d.personasMp;

    _propsCtrl.text = d.propiedadesAfectadas;
    _montoCtrl.text = d.montoDanos;

    _fotoLugar ??= widget.initialFotoLugar;
    _fotoLugar2 ??= widget.initialFotoLugar2;
    _fotoSituacion ??= widget.initialFotoSituacion;
  }

  static bool _isTurnadoValue(String? value) {
    return (value ?? '').trim().toUpperCase() == 'TURNADO';
  }

  bool _shouldCaptureMpTurnado() {
    return _canCaptureMpTurnado && _isTurnadoValue(widget.data.situacion);
  }

  Future<void> _loadRoleFlags() async {
    final isPerito = await AuthService.isPerito();
    final usesRelaxedHechosRules =
        await AuthService.isHechosCaptureRelaxedUser();
    final hideDelegacionesAdminFields =
        await AuthService.hideDelegacionesHechoAdminFields();
    final isDelegaciones = await AuthService.isDelegacionesUser();
    final canUseDictamenes =
        !isDelegaciones && await AuthService.isSiniestrosUser();
    final canCaptureMpTurnado = canUseDictamenes || isDelegaciones;
    final canEditCaptureTimestamp = await AuthService.canEditCaptureTimestamp();
    final usesSiniestrosPatrolSelect = await AuthService.isSiniestrosUnitUser();
    if (!mounted) return;

    setState(() {
      _isPerito = isPerito;
      _loadingRoleFlags = false;
      _usesRelaxedHechosRules = usesRelaxedHechosRules;
      _hideDelegacionesAdminFields = hideDelegacionesAdminFields;
      _canUseDictamenes = canUseDictamenes;
      _canCaptureMpTurnado = canCaptureMpTurnado;
      _canUseAbanderamiento = isDelegaciones;
      _canEditCaptureTimestamp = canEditCaptureTimestamp;
      _usesSiniestrosPatrolSelect = usesSiniestrosPatrolSelect;
      if (_usesRelaxedHechosRules) {
        widget.data.sector = null;
      }
      if (_isPerito) {
        _hora ??= HechosFormService.currentTime();
        widget.data.hora = _hora;
      }
      if (_hideDelegacionesAdminFields) {
        _ensureReadOnlyCaptureTimestamp();
      }
      if (!_canEditCaptureTimestamp) {
        _ensureReadOnlyCaptureTimestamp();
      }
      if (!_canUseDictamenes) {
        widget.data.dictamenId = null;
        _dictamenSelected = null;
      }
      widget.data.puestaDisposicionId = null;
      if (!_canCaptureMpTurnado) {
        _resetMpFields();
      }
    });

    if (usesSiniestrosPatrolSelect) {
      await _loadSiniestrosPatrolNumbers();
    }
  }

  Future<void> _loadSiniestrosPatrolNumbers() async {
    if (!mounted) return;
    setState(() {
      _loadingSiniestrosPatrols = true;
      _siniestrosPatrolsError = null;
    });

    try {
      final loader =
          widget.siniestrosPatrolNumbersLoader ??
          HechosFormService.fetchSiniestrosPatrolNumbers;
      final loaded = await loader();
      final numbers = loaded
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList();
      if (!mounted) return;

      final current = _unidadCtrl.text.trim();
      if (widget.mode == HechoFormMode.create &&
          current.isNotEmpty &&
          !numbers.contains(current)) {
        _setControllerText(_unidadCtrl, '');
        widget.data.unidad = '';
      }

      setState(() {
        _siniestrosPatrolNumbers = numbers;
        _loadingSiniestrosPatrols = false;
      });
      _markDraftChanged();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingSiniestrosPatrols = false;
        _siniestrosPatrolsError = HechosFormService.cleanExceptionMessage(
          error,
        );
      });
    }
  }

  void _ensureReadOnlyCaptureTimestamp() {
    _hora ??= widget.data.hora ?? HechosFormService.currentTime();
    _fecha ??= widget.data.fecha ?? DateTime.now();
    widget.data.hora = _hora;
    widget.data.fecha = _fecha;
  }

  @override
  void dispose() {
    _draft?.dispose();
    _folioCtrl.dispose();
    _peritoCtrl.dispose();
    _authPracCtrl.dispose();
    _unidadCtrl.dispose();
    _calleCtrl.dispose();
    _coloniaCtrl.dispose();
    _entreCtrl.dispose();
    _municipioCtrl.dispose();
    _vehMpCtrl.dispose();
    _persMpCtrl.dispose();
    _propsCtrl.dispose();
    _montoCtrl.dispose();
    super.dispose();
  }

  void _initDraft() {
    final draftId = widget.draftId;
    if (draftId == null || draftId.trim().isEmpty) return;
    _draft = LocalDraftAutosave(draftId: draftId, collect: _draftValues)
      ..attachTextControllers({
        'folio_c5i': _folioCtrl,
        'perito': _peritoCtrl,
        'autorizacion_practico': _authPracCtrl,
        'unidad': _unidadCtrl,
        'calle': _calleCtrl,
        'colonia': _coloniaCtrl,
        'entre_calles': _entreCtrl,
        'municipio': _municipioCtrl,
        'vehiculos_mp': _vehMpCtrl,
        'personas_mp': _persMpCtrl,
        'propiedades_afectadas': _propsCtrl,
        'monto_danos': _montoCtrl,
      });
    _draftRestoration = _restoreLocalDraft();
  }

  Future<void> _restoreLocalDraft() async {
    final restored =
        await _draft?.restore(
          _applyLocalDraft,
          shouldRestore: widget.mode == HechoFormMode.create
              ? (values) async =>
                    mounted &&
                    await confirmCaptureDraftRecovery(
                      context,
                      values: values,
                      newLabel: 'Nuevo hecho',
                    )
              : null,
        ) ??
        false;
    if (!mounted || !restored) return;
    setState(() {});
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Borrador local recuperado.')));
  }

  void _applyLocalDraft(Map<String, dynamic> draft) {
    final d = widget.data;
    d.clientUuid = _blankToNull(draft['client_uuid']);
    d.folioC5i = _str(draft['folio_c5i']);
    d.perito = _str(draft['perito']);
    d.autorizacionPractico = _str(draft['autorizacion_practico']);
    d.unidad = _str(draft['unidad']);
    d.unidadOrgId = _str(draft['unidad_org_id']);
    d.hora = _parseTime(draft['hora']);
    d.fecha = DateTime.tryParse(_str(draft['fecha']));
    d.sector = _blankToNull(draft['sector']);
    d.calle = _str(draft['calle']);
    d.colonia = _str(draft['colonia']);
    d.entreCalles = _str(draft['entre_calles']);
    d.municipio = _str(draft['municipio']);
    d.tipoHecho = _blankToNull(draft['tipo_hecho']);
    d.superficieVia = _blankToNull(draft['superficie_via']);
    d.tiempo = _blankToNull(draft['tiempo']);
    d.clima = _blankToNull(draft['clima']);
    d.condiciones = _blankToNull(draft['condiciones']);
    d.controlTransito = _blankToNull(draft['control_transito']);
    d.checaronAntecedentes = _boolValue(draft['checaron_antecedentes']);
    d.causa = _blankToNull(draft['causas']);
    d.responsable = _str(draft['responsable']);
    d.colisionCamino = _blankToNull(draft['colision_camino']);
    d.situacion = _blankToNull(draft['situacion']);
    d.vehiculosMp = _str(draft['vehiculos_mp'], fallback: '0');
    d.personasMp = _str(draft['personas_mp'], fallback: '0');
    if (!_isTurnadoValue(d.situacion)) {
      d.vehiculosMp = '0';
      d.personasMp = '0';
      d.dictamenId = null;
      d.puestaDisposicionId = null;
    }
    d.vehiculosEsperados = _str(
      draft['vehiculos_esperados'],
      fallback: d.vehiculosEsperados,
    );
    d.conductoresEsperados = _str(
      draft['conductores_esperados'],
      fallback: d.conductoresEsperados,
    );
    d.lesionadosEsperados = _str(
      draft['lesionados_esperados'],
      fallback: d.lesionadosEsperados,
    );
    d.danosPatrimoniales = _boolValue(draft['danos_patrimoniales']);
    d.propiedadesAfectadas = _str(draft['propiedades_afectadas']);
    d.montoDanos = _str(draft['monto_danos']);
    d.lat = _doubleValue(draft['lat']);
    d.lng = _doubleValue(draft['lng']);
    d.ubicacionEditada = _boolValue(draft['ubicacion_editada']);
    d.calidadGeo = _blankToNull(draft['calidad_geo']);
    d.notaGeo = _blankToNull(draft['nota_geo']);
    d.fuenteUbicacion = _blankToNull(draft['fuente_ubicacion']);
    d.ubicacionFormateada = _blankToNull(draft['ubicacion_formateada']);
    d.placeId = _blankToNull(draft['place_id']);
    d.dictamenId = _intValue(draft['dictamen_id']);
    d.puestaDisposicionId = null;
    if (!_isTurnadoValue(d.situacion)) {
      d.vehiculosMp = '0';
      d.personasMp = '0';
      d.dictamenId = null;
      d.puestaDisposicionId = null;
    }

    final fotoLugarPath = _blankToNull(draft['foto_lugar_path']);
    if (fotoLugarPath != null) {
      final file = File(fotoLugarPath);
      if (file.existsSync()) _fotoLugar = file;
    }
    final fotoLugar2Path = _blankToNull(draft['foto_lugar_2_path']);
    if (fotoLugar2Path != null) {
      final file = File(fotoLugar2Path);
      if (file.existsSync()) _fotoLugar2 = file;
    }
    final fotoSituacionPath = _blankToNull(draft['foto_situacion_path']);
    if (fotoSituacionPath != null) {
      final file = File(fotoSituacionPath);
      if (file.existsSync()) _fotoSituacion = file;
    }

    _syncFromData();
  }

  Map<String, dynamic> _draftValues() {
    final d = widget.data;
    final shouldStoreMp = _isTurnadoValue(d.situacion);
    return <String, dynamic>{
      'client_uuid': d.clientUuid,
      'folio_c5i': _folioCtrl.text,
      'perito': _peritoCtrl.text,
      'autorizacion_practico': _authPracCtrl.text,
      'unidad': _unidadCtrl.text,
      'unidad_org_id': d.unidadOrgId,
      'hora': _hora == null ? null : HechosFormService.horaStr(_hora!),
      'fecha': _fecha == null ? null : HechosFormService.ymd(_fecha!),
      'sector': d.sector,
      'calle': _calleCtrl.text,
      'colonia': _coloniaCtrl.text,
      'entre_calles': _entreCtrl.text,
      'municipio': _municipioCtrl.text,
      'tipo_hecho': d.tipoHecho,
      'superficie_via': d.superficieVia,
      'tiempo': d.tiempo,
      'clima': d.clima,
      'condiciones': d.condiciones,
      'control_transito': d.controlTransito,
      'checaron_antecedentes': d.checaronAntecedentes,
      'causas': d.causa,
      'responsable': d.responsable,
      'colision_camino': d.colisionCamino,
      'situacion': d.situacion,
      'vehiculos_mp': shouldStoreMp ? _vehMpCtrl.text : '0',
      'personas_mp': shouldStoreMp ? _persMpCtrl.text : '0',
      'vehiculos_esperados': d.vehiculosEsperados,
      'conductores_esperados': d.conductoresEsperados,
      'lesionados_esperados': d.lesionadosEsperados,
      'danos_patrimoniales': d.danosPatrimoniales,
      'propiedades_afectadas': _propsCtrl.text,
      'monto_danos': _montoCtrl.text,
      'lat': d.lat,
      'lng': d.lng,
      'ubicacion_editada': d.ubicacionEditada,
      'calidad_geo': d.calidadGeo,
      'nota_geo': d.notaGeo,
      'fuente_ubicacion': d.fuenteUbicacion,
      'ubicacion_formateada': d.ubicacionFormateada,
      'place_id': d.placeId,
      'dictamen_id': d.dictamenId,
      'foto_lugar_path': _fotoLugar?.path,
      'foto_lugar_2_path': _fotoLugar2?.path,
      'foto_situacion_path': _fotoSituacion?.path,
    };
  }

  String _str(dynamic value, {String fallback = ''}) {
    final text = (value ?? '').toString();
    return text.trim().isEmpty ? fallback : text;
  }

  String? _blankToNull(dynamic value) {
    final text = (value ?? '').toString().trim();
    return text.isEmpty ? null : text;
  }

  TimeOfDay? _parseTime(dynamic value) {
    final parts = (value ?? '').toString().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  bool _boolValue(dynamic value) {
    if (value is bool) return value;
    final raw = (value ?? '').toString().trim().toLowerCase();
    return raw == '1' || raw == 'true' || raw == 'si' || raw == 'sí';
  }

  double? _doubleValue(dynamic value) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return double.tryParse((value ?? '').toString().trim());
  }

  int? _intValue(dynamic value) {
    if (value is int) return value;
    return int.tryParse((value ?? '').toString().trim());
  }

  void _markDraftChanged() {
    _draft?.notifyChanged();
  }

  InputDecoration _dec(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());

  String? _safeDropdownValue(String? value, List<String> options) {
    if (value == null) return null;
    final clean = value.trim();
    if (options.contains(clean)) return clean;

    final normalized = HechosCatalogos.removeAccents(clean);
    for (final option in options) {
      if (HechosCatalogos.removeAccents(option) == normalized) return option;
    }

    return null;
  }

  String? _requiredValidator(String? value) {
    return (value == null || value.trim().isEmpty) ? 'Requerido' : null;
  }

  String? _requiredMaxValidator(String? value, int max, String label) {
    final required = _requiredValidator(value);
    if (required != null) return required;
    if (value!.trim().length > max) {
      return 'Máximo $max caracteres en $label';
    }
    return null;
  }

  String? _maxLengthValidator(String? value, int max, String label) {
    if (value == null || value.trim().isEmpty) return null;
    if (value.trim().length > max) {
      return 'Máximo $max caracteres en $label';
    }
    return null;
  }

  String? _nonNegativeIntValidator(
    String? value, {
    required String label,
    bool required = false,
    int min = 0,
  }) {
    final txt = (value ?? '').trim();
    if (txt.isEmpty) return required ? 'Requerido' : null;

    final parsed = int.tryParse(txt);
    if (parsed == null) return '$label inválido';
    if (parsed < 0) return '$label no puede ser negativo';
    if (required && parsed < min) return '$label debe ser mayor que cero';
    return null;
  }

  Future<void> _scrollToContext(BuildContext targetContext) {
    return Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: 0.12,
    );
  }

  Future<void> _scrollToKey(GlobalKey key) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted) return;
    final targetContext = key.currentContext;
    if (targetContext == null) return;
    if (!targetContext.mounted) return;
    await _scrollToContext(targetContext);
  }

  Future<void> _scrollToFirstInvalidField(
    Iterable<FormFieldState<Object?>> invalidFields,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted) return;
    final firstInvalid = invalidFields.isEmpty ? null : invalidFields.first;
    final targetContext = firstInvalid?.context;
    if (targetContext == null) return;
    if (!targetContext.mounted) return;

    await _scrollToContext(targetContext);
  }

  GlobalKey? _keyForBusinessRuleMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('foto de situación') ||
        lower.contains('foto de situacion')) {
      return _fotoSituacionKey;
    }
    if (lower.contains('foto 2 del lugar')) return _fotoLugar2Key;
    if (lower.contains('foto del lugar')) return _fotoLugarKey;
    if (lower.contains('folio')) return _folioFieldKey;
    if (lower.contains('daños patrimoniales') ||
        lower.contains('propiedades afectadas') ||
        lower.contains('monto')) {
      return _danosKey;
    }
    return null;
  }

  Future<void> _pickHora() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _hora ?? widget.data.hora ?? TimeOfDay.now(),
    );

    if (picked == null || !mounted) return;

    setState(() {
      _hora = picked;
      widget.data.hora = picked;
    });
    _markDraftChanged();
  }

  Future<void> _pickFecha() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fecha ?? widget.data.fecha ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (picked == null || !mounted) return;

    setState(() {
      _fecha = picked;
      widget.data.fecha = picked;
    });
    _markDraftChanged();
  }

  Future<void> _pickPhoto({
    required bool cropLandscape,
    int? lugarIndex,
  }) async {
    final f = await PhotoPickerService.pickAndCropImage(
      context,
      _picker,
      source: ImageSource.gallery,
      cropLandscape: cropLandscape,
    );
    if (f == null) return;
    if (!mounted) return;

    setState(() {
      if (lugarIndex == 1) {
        _fotoLugar = f;
      } else if (lugarIndex == 2) {
        _fotoLugar2 = f;
      } else {
        _fotoSituacion = f;
      }
    });
    _markDraftChanged();
  }

  void _setControllerText(TextEditingController controller, String value) {
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _resetMpFields() {
    widget.data.vehiculosMp = '0';
    widget.data.personasMp = '0';
    _setControllerText(_vehMpCtrl, '0');
    _setControllerText(_persMpCtrl, '0');
  }

  Future<String?> _autofillAddressFromCoords() async {
    final lat = widget.data.lat;
    final lng = widget.data.lng;
    if (lat == null || lng == null) return null;

    try {
      final result = await ReverseGeocodeService.lookup(lat: lat, lng: lng);
      if (!mounted) return null;

      var changed = false;

      final municipio = result.municipio == null
          ? null
          : HechosFormService.normalizeMunicipio(result.municipio!);
      if (municipio != null && municipio.trim().isNotEmpty) {
        widget.data.municipio = municipio;
        _setControllerText(_municipioCtrl, municipio);
        changed = true;
      }

      final calle = result.calle?.trim();
      if (calle != null && calle.isNotEmpty) {
        widget.data.calle = calle;
        _setControllerText(_calleCtrl, calle);
        changed = true;
      }

      final colonia = result.colonia?.trim();
      if (colonia != null && colonia.isNotEmpty) {
        widget.data.colonia = colonia;
        _setControllerText(_coloniaCtrl, colonia);
        changed = true;
      }

      widget.data.ubicacionFormateada = result.ubicacionFormateada;
      widget.data.placeId = result.placeId;

      if (changed) {
        setState(() {});
        return 'Ubicación lista y dirección autocompletada.';
      }

      return 'Ubicación lista. No se encontró una dirección útil para autocompletar.';
    } catch (_) {
      return 'Ubicación lista, pero no se pudo autocompletar la dirección.';
    }
  }

  Future<bool> _validateBusinessRules() async {
    final d = widget.data;

    if (_isPerito) {
      _hora = HechosFormService.currentTime();
      d.hora = _hora;
    }

    if (_hideDelegacionesAdminFields || !_canEditCaptureTimestamp) {
      _ensureReadOnlyCaptureTimestamp();
    }

    if (_hora == null) {
      await _scrollToKey(_horaFieldKey);
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Selecciona la hora.')));
      return false;
    }

    if (_fecha == null) {
      await _scrollToKey(_fechaFieldKey);
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Selecciona la fecha.')));
      return false;
    }

    if ((!_usesRelaxedHechosRules && d.sector == null) ||
        d.tipoHecho == null ||
        d.superficieVia == null ||
        d.tiempo == null ||
        d.clima == null ||
        d.condiciones == null ||
        d.controlTransito == null ||
        d.causa == null ||
        d.colisionCamino == null ||
        d.situacion == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Completa todos los campos obligatorios')),
      );
      return false;
    }

    final offlineError = await HechosFormService.validateBeforeSubmit(
      data: d,
      dictamenSelected: _dictamenSelected,
      fotoLugar: _fotoLugar,
      fotoLugar2: _fotoLugar2,
      fotoSituacion: _fotoSituacion,
      requireCoords: widget.mode == HechoFormMode.create,
    );
    if (offlineError != null) {
      final targetKey = _keyForBusinessRuleMessage(offlineError);
      if (targetKey != null) {
        await _scrollToKey(targetKey);
      }
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(offlineError)));
      return false;
    }

    return true;
  }

  void _syncToData() {
    final d = widget.data;

    d.folioC5i = _folioCtrl.text;
    d.perito = _peritoCtrl.text;
    d.autorizacionPractico = _authPracCtrl.text;
    d.unidad = _unidadCtrl.text;

    d.calle = _calleCtrl.text;
    d.colonia = _coloniaCtrl.text;
    d.entreCalles = _entreCtrl.text;
    d.municipio = HechosFormService.normalizeMunicipio(_municipioCtrl.text);

    if (_shouldCaptureMpTurnado()) {
      d.vehiculosMp = _vehMpCtrl.text;
      d.personasMp = _persMpCtrl.text;
      if (!_canUseDictamenes) {
        d.dictamenId = null;
        _dictamenSelected = null;
      }
      d.puestaDisposicionId = null;
    } else {
      d.dictamenId = null;
      _dictamenSelected = null;
      d.puestaDisposicionId = null;
      d.vehiculosMp = '0';
      d.personasMp = '0';
    }

    d.responsable =
        _safeDropdownValue(d.responsable, HechosCatalogos.responsablesUi) ??
        d.responsable;
    d.propiedadesAfectadas = _propsCtrl.text;
    d.montoDanos = _montoCtrl.text;

    if (!_canEditCaptureTimestamp) {
      _ensureReadOnlyCaptureTimestamp();
    }

    d.hora = _hora;
    d.fecha = _fecha;
  }

  Widget _unidadField() {
    final catalogError = _siniestrosPatrolsError;
    if (!_usesSiniestrosPatrolSelect || catalogError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            key: const Key('hecho-unidad-text'),
            controller: _unidadCtrl,
            decoration: _dec('Unidad *').copyWith(
              helperText: catalogError == null
                  ? null
                  : 'Catálogo no disponible; puedes capturar la unidad manualmente.',
            ),
            validator: (v) => _requiredMaxValidator(v, 50, 'Unidad'),
          ),
          if (catalogError != null)
            TextButton.icon(
              onPressed: _submitting ? null : _loadSiniestrosPatrolNumbers,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar catálogo de patrullas'),
            ),
        ],
      );
    }

    final current = _unidadCtrl.text.trim();
    final options = <String>[
      ..._siniestrosPatrolNumbers,
      if (widget.mode == HechoFormMode.edit &&
          current.isNotEmpty &&
          !_siniestrosPatrolNumbers.contains(current))
        current,
    ];
    final selected = options.contains(current) ? current : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: const Key('hecho-unidad-select'),
          isExpanded: true,
          initialValue: selected,
          decoration: _dec('Unidad *').copyWith(
            helperText: _loadingSiniestrosPatrols
                ? 'Cargando números económicos…'
                : 'Selecciona el número económico de la patrulla.',
            suffixIcon: _loadingSiniestrosPatrols
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          items: options
              .map(
                (number) => DropdownMenuItem<String>(
                  value: number,
                  child: Text(number, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (_submitting || _loadingSiniestrosPatrols)
              ? null
              : (value) {
                  final number = value ?? '';
                  setState(() {
                    _setControllerText(_unidadCtrl, number);
                    widget.data.unidad = number;
                  });
                  _markDraftChanged();
                },
          validator: (value) => _requiredMaxValidator(value, 50, 'Unidad'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_submitting || _submitted) return;
    setState(() => _submitting = true);

    try {
      _syncToData();

      final invalidFields =
          _formKey.currentState?.validateGranularly() ??
          const <FormFieldState<Object?>>{};
      if (invalidFields.isNotEmpty) {
        await _scrollToFirstInvalidField(invalidFields);
        return;
      }

      if (!await _validateBusinessRules()) return;

      // Persist the identity before the first network attempt. A retry or an
      // interrupted capture must refer to the same event, even after restart.
      if (widget.mode == HechoFormMode.create) {
        widget.data.clientUuid ??= OfflineSyncService.newClientUuid();
      }
      await _draft?.flush();

      final result = await widget.onSubmit(
        data: widget.data,
        dictamenSelected: _dictamenSelected,
        fotoLugar: _fotoLugar,
        fotoLugar2: _fotoLugar2,
        fotoSituacion: _fotoSituacion,
      );

      _submitted = true;
      await _draft?.discard(stopAutosave: true);
      if (!mounted) return;
      if (widget.onSubmitted != null) {
        await widget.onSubmitted!(result, widget.data);
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final message = HechosFormService.cleanExceptionMessage(e);
      final targetKey = _keyForBusinessRuleMessage(message);
      if (targetKey != null) {
        await _scrollToKey(targetKey);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final showDelegacionesAdminFields = !_hideDelegacionesAdminFields;
    final showCaptureTimestampFields =
        showDelegacionesAdminFields || !_canEditCaptureTimestamp;

    if (_loadingRoleFlags) {
      return const Padding(
        padding: EdgeInsets.only(top: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final sectorValue = _safeDropdownValue(
      d.sector,
      HechosCatalogos.sectoresUi,
    );
    final tipoHechoValue = _safeDropdownValue(
      d.tipoHecho,
      HechosCatalogos.tiposHecho,
    );
    final superficieViaValue = _safeDropdownValue(
      d.superficieVia,
      HechosCatalogos.superficiesViaUi,
    );
    final tiempoValue = _safeDropdownValue(d.tiempo, HechosCatalogos.tiemposUi);
    final climaValue = _safeDropdownValue(d.clima, HechosCatalogos.climasUi);
    final condicionesValue = _safeDropdownValue(
      d.condiciones,
      HechosCatalogos.condicionesUi,
    );
    final controlTransitoValue = _safeDropdownValue(
      d.controlTransito,
      HechosCatalogos.controlesTransitoUi,
    );
    final causaValue = _safeDropdownValue(d.causa, HechosCatalogos.causasUi);
    final colisionCaminoValue = _safeDropdownValue(
      d.colisionCamino,
      HechosCatalogos.colisionCaminoUi,
    );
    final responsableValue = _safeDropdownValue(
      d.responsable,
      HechosCatalogos.responsablesUi,
    );
    final situaciones = _canUseAbanderamiento
        ? HechosCatalogos.situacionesDelegaciones
        : HechosCatalogos.situaciones;
    final situacionValue = _safeDropdownValue(d.situacion, situaciones);

    return Form(
      key: _formKey,
      child: Column(
        children: [
          UbicacionCard(
            data: d,
            disabled: _submitting,
            onChanged: () {
              setState(() {});
              _markDraftChanged();
            },
            onLocationCaptured: () async {
              final message = await _autofillAddressFromCoords();
              _markDraftChanged();
              return message;
            },
          ),
          const SizedBox(height: 12),

          DanosPatrimonialesCard(
            key: _danosKey,
            data: d,
            disabled: _submitting,
            propsCtrl: _propsCtrl,
            montoCtrl: _montoCtrl,
            onChanged: () {
              setState(() {});
              _markDraftChanged();
            },
          ),
          const SizedBox(height: 12),

          PhotoCard(
            key: _fotoLugarKey,
            title: 'Foto 1 del hecho (opcional)',
            file: _fotoLugar,
            disabled: _submitting,
            onPick: () => _pickPhoto(cropLandscape: true, lugarIndex: 1),
            onClear: () {
              setState(() => _fotoLugar = null);
              _markDraftChanged();
            },
          ),
          PhotoCard(
            key: _fotoLugar2Key,
            title: 'Foto 2 del hecho (opcional)',
            file: _fotoLugar2,
            disabled: _submitting,
            onPick: () => _pickPhoto(cropLandscape: true, lugarIndex: 2),
            onClear: () {
              setState(() => _fotoLugar2 = null);
              _markDraftChanged();
            },
          ),
          PhotoCard(
            key: _fotoSituacionKey,
            title: 'Foto de la situación (opcional)',
            file: _fotoSituacion,
            disabled: _submitting,
            onPick: () => _pickPhoto(cropLandscape: false),
            onClear: () {
              setState(() => _fotoSituacion = null);
              _markDraftChanged();
            },
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: _folioFieldKey,
                  controller: _folioCtrl,
                  decoration: _dec('Folio C5i'),
                  validator: (v) => _maxLengthValidator(v, 20, 'Folio C5i'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _peritoCtrl,
                  decoration: _dec('Agente vial o nombre *'),
                  validator: (v) =>
                      _requiredMaxValidator(v, 255, 'Agente vial o nombre'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          if (showDelegacionesAdminFields)
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _authPracCtrl,
                    decoration: _dec('Autorización Práctico'),
                    validator: (v) =>
                        _maxLengthValidator(v, 255, 'Autorización Práctico'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: _unidadField()),
              ],
            )
          else
            _unidadField(),

          if (showCaptureTimestampFields) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  key: _horaFieldKey,
                  child: InkWell(
                    onTap:
                        (_submitting || _isPerito || !_canEditCaptureTimestamp)
                        ? null
                        : _pickHora,
                    child: InputDecorator(
                      decoration:
                          _dec(
                            (!_canEditCaptureTimestamp || _isPerito)
                                ? 'Hora (servidor)'
                                : 'Hora *',
                          ).copyWith(
                            helperText: !_canEditCaptureTimestamp
                                ? 'El servidor conserva o fija la hora al guardar.'
                                : (_isPerito
                                      ? 'Para perito se usa la hora actual del servidor.'
                                      : null),
                          ),
                      child: Text(
                        _hora != null
                            ? HechosFormService.horaStr(_hora!)
                            : 'Seleccionar',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  key: _fechaFieldKey,
                  child: InkWell(
                    onTap: (_submitting || !_canEditCaptureTimestamp)
                        ? null
                        : _pickFecha,
                    child: InputDecorator(
                      decoration:
                          _dec(
                            _canEditCaptureTimestamp
                                ? 'Fecha *'
                                : 'Fecha (servidor)',
                          ).copyWith(
                            helperText: !_canEditCaptureTimestamp
                                ? 'Solo Administrador y Superadmin pueden cambiarla.'
                                : null,
                          ),
                      child: Text(
                        _fecha != null
                            ? HechosFormService.ymd(_fecha!)
                            : 'Seleccionar',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (!_usesRelaxedHechosRules) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: _dec('Sector *'),
              initialValue: sectorValue,
              items: HechosCatalogos.sectoresUi
                  .map(
                    (v) => DropdownMenuItem(
                      value: v,
                      child: Text(v, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: _submitting
                  ? null
                  : (v) {
                      setState(() => d.sector = v);
                      _markDraftChanged();
                    },
              validator: (v) => v == null ? 'Requerido' : null,
            ),
          ],

          const SizedBox(height: 12),
          TextFormField(
            controller: _calleCtrl,
            decoration: _dec('Lugar *'),
            validator: (v) => _requiredMaxValidator(v, 255, 'Lugar'),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _coloniaCtrl,
            decoration: _dec('Colonia *'),
            validator: (v) => _requiredMaxValidator(v, 255, 'Colonia'),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _entreCtrl,
            decoration: _dec('Entre calles'),
            validator: (v) => _maxLengthValidator(v, 255, 'Entre calles'),
          ),
          const SizedBox(height: 8),
          MunicipioAutocompleteField(
            controller: _municipioCtrl,
            decoration: _dec('Municipio *'),
            enabled: !_submitting,
            onChanged: (_) => _markDraftChanged(),
            validator: (v) => _requiredMaxValidator(v, 100, 'Municipio'),
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Tipo Hecho *'),
            initialValue: tipoHechoValue,
            items: HechosCatalogos.tiposHecho
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.tipoHecho = v);
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Superficie vía *'),
            initialValue: superficieViaValue,
            items: HechosCatalogos.superficiesViaUi
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.superficieVia = v);
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: _dec('Tiempo *'),
                  initialValue: tiempoValue,
                  items: HechosCatalogos.tiemposUi
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(v, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting
                      ? null
                      : (v) {
                          setState(() => d.tiempo = v);
                          _markDraftChanged();
                        },
                  validator: (v) => v == null ? 'Requerido' : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: _dec('Clima *'),
                  initialValue: climaValue,
                  items: HechosCatalogos.climasUi
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(v, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting
                      ? null
                      : (v) {
                          setState(() => d.clima = v);
                          _markDraftChanged();
                        },
                  validator: (v) => v == null ? 'Requerido' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Condiciones *'),
            initialValue: condicionesValue,
            items: HechosCatalogos.condicionesUi
                .map(
                  (v) => DropdownMenuItem(
                    value: v,
                    child: Text(v, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.condiciones = v);
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Control tránsito *'),
            initialValue: controlTransitoValue,
            items: HechosCatalogos.controlesTransitoUi
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.controlTransito = v);
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.amber.shade100,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.shade800, width: 2),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: CheckboxListTile(
                activeColor: Colors.amber.shade900,
                checkColor: Colors.white,
                secondary: Icon(
                  Icons.fact_check_rounded,
                  color: Colors.amber.shade900,
                ),
                title: Text(
                  '¿Se checaron antecedentes?',
                  style: TextStyle(
                    color: Colors.amber.shade900,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                subtitle: Text(
                  'Confirma si ya se revisaron antecedentes.',
                  style: TextStyle(
                    color: Colors.amber.shade900,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                value: d.checaronAntecedentes,
                onChanged: _submitting
                    ? null
                    : (v) {
                        setState(() => d.checaronAntecedentes = v ?? false);
                        _markDraftChanged();
                      },
              ),
            ),
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Causas *'),
            initialValue: causaValue,
            items: HechosCatalogos.causasUi
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.causa = v);
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Responsable *'),
            initialValue: responsableValue,
            items: HechosCatalogos.responsablesUi
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.responsable = v ?? '');
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Colisión camino *'),
            initialValue: colisionCaminoValue,
            items: HechosCatalogos.colisionCaminoUi
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() => d.colisionCamino = v);
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: _dec('Situación *'),
            initialValue: situacionValue,
            items: situaciones
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    setState(() {
                      d.situacion = v;
                      if (!_isTurnadoValue(d.situacion)) {
                        d.dictamenId = null;
                        _dictamenSelected = null;
                        d.puestaDisposicionId = null;
                        _resetMpFields();
                      } else if (!_canUseDictamenes) {
                        d.dictamenId = null;
                        _dictamenSelected = null;
                      }
                      d.puestaDisposicionId = null;
                    });
                    _markDraftChanged();
                  },
            validator: (v) => v == null ? 'Requerido' : null,
          ),

          if (_canUseDictamenes)
            DictamenSelector(
              data: d,
              disabled: _submitting,
              onSelected: (sel) {
                _dictamenSelected = sel;
                _markDraftChanged();
              },
            ),

          if (_shouldCaptureMpTurnado()) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _vehMpCtrl,
                    decoration: _dec('Vehículos MP *'),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (!_shouldCaptureMpTurnado()) return null;
                      return _nonNegativeIntValidator(
                        v,
                        label: 'Vehículos MP',
                        required: true,
                        min: 1,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _persMpCtrl,
                    decoration: _dec('Personas MP *'),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (!_shouldCaptureMpTurnado()) return null;
                      return _nonNegativeIntValidator(
                        v,
                        label: 'Personas MP',
                        required: true,
                      );
                    },
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (_submitting || _submitted) ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      widget.mode == HechoFormMode.create
                          ? 'Registrar Hecho'
                          : 'Guardar cambios',
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
