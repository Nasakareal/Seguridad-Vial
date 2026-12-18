import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/vehiculos/aseguradoras_vehiculo.dart';
import '../../core/vehiculos/colores_vehiculo.dart';
import '../../core/vehiculos/estados_republica.dart';
import '../../core/vehiculos/marcas_vehiculo.dart';
import '../../core/vehiculos/vehiculo_taxonomia.dart';
import '../../core/licencias/licencia_barcode_payload.dart';
import '../../models/conduce_legalidad.dart';
import '../../services/auth_service.dart';
import '../../services/conduce_legalidad_fundamento_catalog_service.dart';
import '../../services/conduce_legalidad_persona_descriptor.dart';
import '../../services/conduce_legalidad_narrativa_service.dart';
import '../../services/conduce_legalidad_service.dart';
import '../../services/gruas_catalog_service.dart';
import '../../services/local_draft_service.dart';
import '../../services/offline_sync_service.dart';
import '../../services/photo_picker_service.dart';
import '../../services/vehiculo_form_service.dart';
import '../../widgets/marca_vehiculo_dropdown.dart';
import '../../widgets/help_options_menu.dart';
import '../../widgets/capture_draft_recovery_dialog.dart';
import '../../widgets/safe_network_image.dart';
import '../../widgets/tarjeta_circulacion_scanner_screen.dart';
import 'ayuda/conduce_legalidad_form_help_sheet.dart';
import 'conduce_legalidad_module.dart';

class ConduceLegalidadCapturaScreen extends StatefulWidget {
  final int operativoId;
  final ConduceLegalidadCaptura? initialCaptura;
  final ConduceLegalidadModule module;

  const ConduceLegalidadCapturaScreen({
    super.key,
    required this.operativoId,
    this.initialCaptura,
    this.module = ConduceLegalidadModule.conduceLegalidad,
  });

  @override
  State<ConduceLegalidadCapturaScreen> createState() =>
      _ConduceLegalidadCapturaScreenState();
}

class _ConduceLegalidadCapturaScreenState
    extends State<ConduceLegalidadCapturaScreen> {
  final _formKey = GlobalKey<FormState>();
  final _contentErrorKey = GlobalKey();
  final _formScrollCtrl = ScrollController();
  final _agenteBusquedaCtrl = TextEditingController();
  final _agenteBusquedaFocus = FocusNode();
  final _agenteNombresCtrl = TextEditingController();
  final _agenteApellidoPaternoCtrl = TextEditingController();
  final _agenteApellidoMaternoCtrl = TextEditingController();
  final _agentePlacaCtrl = TextEditingController();
  final _narrativaCtrl = TextEditingController();
  final _observacionesCtrl = TextEditingController();
  late final LocalDraftAutosave _draft;

  bool _loadingMeta = true;
  bool _saving = false;
  String? _metaError;
  String? _contentError;
  String? _clientUuid;
  String? _reservedFolio;
  String? _reservedInventoryFolio;
  bool _reservingFolio = false;
  bool _reservingInventoryFolio = false;
  String? _ultimaNarrativaAutomatica;
  bool _narrativaEditadaPorUsuario = false;
  ConduceLegalidadMeta? _meta;
  ConduceLegalidadFundamento? _fundamento;
  final List<ConduceLegalidadFundamento?> _fundamentosAdicionales = [];
  bool _fundamentoLegacyNoDisponible = false;
  ConduceLegalidadOperativo? _operativo;
  bool _isSuperadmin = false;
  Timer? _feedingClosureTimer;
  final List<ConduceLegalidadVehiculo> _vehiculos = [];
  final List<ConduceLegalidadPersona> _personas = [];
  final List<ConduceLegalidadFoto> _fotosExistentes = [];
  final List<File> _fotos = [];
  final ImagePicker _picker = ImagePicker();

  bool get _editing => widget.initialCaptura != null;

  String get _agenteAdscripcion {
    final operativo = _operativo;
    if (operativo == null) {
      return widget.initialCaptura?.agenteAdscripcion ??
          'Adscripción del operativo';
    }

    final unidad = switch (operativo.unidadId) {
      1 => 'Unidad de Atención a Siniestros',
      2 => 'Unidad de Delegaciones',
      3 => 'Unidad de Seguridad Vial',
      4 => 'Unidad de Protección a Carreteras',
      5 => 'Unidad de Protección en Vialidades Urbanas',
      _ => 'Unidad operativa',
    };
    final delegacion = operativo.delegacion?.nombre.trim() ?? '';
    if (operativo.unidadId == AuthService.unidadDelegacionesId &&
        delegacion.isNotEmpty) {
      return '$unidad · Delegación de $delegacion';
    }
    return unidad;
  }

  void _showHelp() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => HelpOptionsMenu(
        description:
            'Elige la parte del formulario que estás llenando en este momento.',
        children: [
          _helpOption(
            sheetContext: sheetContext,
            title: 'Fundamento y datos de la intervención',
            subtitle:
                'Fundamentos y narrativa; usa la ubicación general del operativo.',
            icon: Icons.gavel_outlined,
            color: const Color(0xFF6D28D9),
            topic: ConduceLegalidadCaptureFormHelpTopic.intervencion,
          ),
          const Divider(),
          _helpOption(
            sheetContext: sheetContext,
            title: widget.module.isAlcoholimetria
                ? 'Vehículo y escaneo de tarjeta'
                : 'Motocicleta y escaneo de tarjeta',
            subtitle:
                'Tipo, carrocería, marca, placas, serie, grúa y corralón.',
            icon: widget.module.isAlcoholimetria
                ? Icons.directions_car_outlined
                : Icons.two_wheeler_outlined,
            color: const Color(0xFF0F766E),
            topic: ConduceLegalidadCaptureFormHelpTopic.vehiculo,
          ),
          const Divider(),
          _helpOption(
            sheetContext: sheetContext,
            title: 'Persona y escaneo de licencia',
            subtitle:
                'Datos personales, licencia, vigencia y revisión antes de agregar.',
            icon: Icons.badge_outlined,
            color: const Color(0xFF0369A1),
            topic: ConduceLegalidadCaptureFormHelpTopic.persona,
          ),
          const Divider(),
          _helpOption(
            sheetContext: sheetContext,
            title: 'Fotos, observaciones y guardado',
            subtitle:
                'Adjuntar evidencias, revisar la captura y guardarla correctamente.',
            icon: Icons.save_outlined,
            color: const Color(0xFF15803D),
            topic: ConduceLegalidadCaptureFormHelpTopic.guardado,
          ),
        ],
      ),
    );
  }

  Widget _helpOption({
    required BuildContext sheetContext,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required ConduceLegalidadCaptureFormHelpTopic topic,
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
          builder: (_) => ConduceLegalidadCaptureFormHelpSheet(
            topic: topic,
            isEditing: _editing,
            isAlcoholimetria: widget.module.isAlcoholimetria,
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _hydrateInitialCaptura();
    _draft = LocalDraftAutosave(draftId: _draftId(), collect: _draftValues)
      ..attachTextControllers({
        'agente_nombres': _agenteNombresCtrl,
        'agente_apellido_paterno': _agenteApellidoPaternoCtrl,
        'agente_apellido_materno': _agenteApellidoMaternoCtrl,
        'agente_numero_placa': _agentePlacaCtrl,
        'narrativa': _narrativaCtrl,
        'observaciones': _observacionesCtrl,
      });
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    await _restoreLocalDraft();
    if (!mounted) return;
    if (!_editing) {
      _clientUuid ??= OfflineSyncService.newClientUuid();
      _draft.notifyChanged();
      unawaited(_reserveFolio());
    }
    unawaited(_loadMeta());
  }

  @override
  void dispose() {
    _feedingClosureTimer?.cancel();
    _draft.dispose();
    _agenteBusquedaCtrl.dispose();
    _agenteBusquedaFocus.dispose();
    _agenteNombresCtrl.dispose();
    _agenteApellidoPaternoCtrl.dispose();
    _agenteApellidoMaternoCtrl.dispose();
    _agentePlacaCtrl.dispose();
    _narrativaCtrl.dispose();
    _observacionesCtrl.dispose();
    _formScrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToContentError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_formScrollCtrl.hasClients) return;
      unawaited(
        _formScrollCtrl
            .animateTo(
              _formScrollCtrl.position.minScrollExtent,
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
            )
            .then((_) {
              if (!mounted) return;
              final target = _contentErrorKey.currentContext;
              if (target == null || !target.mounted) return;
              Scrollable.ensureVisible(
                target,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: 0.08,
              );
            }),
      );
    });
  }

  void _hydrateInitialCaptura() {
    final captura = widget.initialCaptura;
    if (captura == null) return;

    final partesAgente = _partesAgenteInicial(captura);
    _agenteNombresCtrl.text = partesAgente[0];
    _agenteApellidoPaternoCtrl.text = partesAgente[1];
    _agenteApellidoMaternoCtrl.text = partesAgente[2];
    _agentePlacaCtrl.text =
        captura.agenteNumeroPlaca ?? captura.creador?.placa ?? '';
    _narrativaCtrl.text = captura.narrativa ?? '';
    _observacionesCtrl.text = captura.observaciones ?? '';
    final fundamentos = captura.fundamentos;
    _fundamento = fundamentos.isNotEmpty
        ? fundamentos.first
        : captura.fundamentoEfectivo;
    _fundamentosAdicionales
      ..clear()
      ..addAll(fundamentos.skip(1));
    _vehiculos
      ..clear()
      ..addAll(captura.vehiculos);
    _personas
      ..clear()
      ..addAll(captura.personas);
    _fotosExistentes
      ..clear()
      ..addAll(captura.fotos);

    final generada = ConduceLegalidadNarrativaService.build(
      _fundamentosSeleccionados,
    );
    if (generada.isNotEmpty && _narrativaCtrl.text.trim() == generada) {
      _ultimaNarrativaAutomatica = generada;
    } else {
      _narrativaEditadaPorUsuario = _narrativaCtrl.text.trim().isNotEmpty;
    }
  }

  String _draftId() {
    if (_editing) {
      return '${widget.module.id}:captura:${widget.operativoId}:edit:${widget.initialCaptura!.id}';
    }
    return '${widget.module.id}:captura:${widget.operativoId}:create';
  }

  Future<void> _restoreLocalDraft() async {
    final restored = await _draft.restore(
      _applyLocalDraft,
      shouldRestore: _editing
          ? null
          : (values) async =>
                mounted &&
                await confirmCaptureDraftRecovery(
                  context,
                  values: values,
                  newLabel: 'Nueva captura',
                ),
    );
    if (!mounted || !restored) return;
    setState(() {});
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Borrador local recuperado.')));
  }

  void _applyLocalDraft(Map<String, dynamic> draft) {
    _clientUuid = _stringValue(draft['client_uuid']) ?? _clientUuid;
    _reservedFolio = _stringValue(draft['folio_reservado']);
    _reservedInventoryFolio = _stringValue(draft['folio_inventario_reservado']);
    _agenteNombresCtrl.text =
        _stringValue(draft['agente_nombres']) ?? _agenteNombresCtrl.text;
    _agenteApellidoPaternoCtrl.text =
        _stringValue(draft['agente_apellido_paterno']) ??
        _agenteApellidoPaternoCtrl.text;
    _agenteApellidoMaternoCtrl.text =
        _stringValue(draft['agente_apellido_materno']) ??
        _agenteApellidoMaternoCtrl.text;
    _agentePlacaCtrl.text =
        _stringValue(draft['agente_numero_placa']) ?? _agentePlacaCtrl.text;
    _narrativaCtrl.text =
        _stringValue(draft['narrativa']) ?? _narrativaCtrl.text;
    _observacionesCtrl.text =
        _stringValue(draft['observaciones']) ?? _observacionesCtrl.text;
    if (draft['fundamentos'] is List) {
      final fundamentos = (draft['fundamentos'] as List)
          .whereType<Map>()
          .map(
            (item) => ConduceLegalidadFundamento.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();
      _fundamento = fundamentos.isEmpty ? null : fundamentos.first;
      _fundamentosAdicionales
        ..clear()
        ..addAll(fundamentos.skip(1));
    } else if (draft['fundamento'] is Map) {
      _fundamento = ConduceLegalidadFundamento.fromJson(
        Map<String, dynamic>.from(draft['fundamento'] as Map),
      );
    } else if (draft.containsKey('licencia_punto_infraccion_id')) {
      _fundamento = null;
    }

    if (draft.containsKey('vehiculos') ||
        draft.containsKey('vehiculos_count')) {
      _vehiculos
        ..clear()
        ..addAll(_vehiculosFromDraft(draft['vehiculos']));
    }
    if (draft.containsKey('personas') || draft.containsKey('personas_count')) {
      _personas
        ..clear()
        ..addAll(_personasFromDraft(draft['personas']));
    }
    if (draft.containsKey('fotos') || draft.containsKey('fotos_count')) {
      _fotos
        ..clear()
        ..addAll(_filesFromDraft(draft['fotos']));
    }

    final narrativaAutomatica = _stringValue(draft['narrativa_automatica']);
    final actual = _narrativaCtrl.text.trim();
    _ultimaNarrativaAutomatica =
        narrativaAutomatica != null && actual == narrativaAutomatica
        ? narrativaAutomatica
        : null;
    _narrativaEditadaPorUsuario =
        draft['narrativa_editada_por_usuario'] == true ||
        (actual.isNotEmpty && _ultimaNarrativaAutomatica == null);
  }

  Map<String, dynamic> _draftValues() {
    return <String, dynamic>{
      'client_uuid': _clientUuid,
      'folio_reservado': _reservedFolio,
      'folio_inventario_reservado': _reservedInventoryFolio,
      'fecha': _dateForPayload(),
      'hora': _timeForPayload(),
      'agente_nombres': _agenteNombresCtrl.text,
      'agente_apellido_paterno': _agenteApellidoPaternoCtrl.text,
      'agente_apellido_materno': _agenteApellidoMaternoCtrl.text,
      'agente_numero_placa': _agentePlacaCtrl.text,
      'narrativa': _narrativaCtrl.text,
      'narrativa_automatica': _ultimaNarrativaAutomatica,
      'narrativa_editada_por_usuario': _narrativaEditadaPorUsuario,
      'observaciones': _observacionesCtrl.text,
      'licencia_punto_infraccion_id': _fundamento?.id,
      'fundamento': _fundamento?.toJson(),
      'fundamentos': _fundamentosSeleccionados
          .map((item) => item.toJson())
          .toList(),
      'vehiculos': _vehiculos.map(_vehiculoDraftJson).toList(),
      'vehiculos_count': _vehiculos.length,
      'personas': _personas.map(_personaDraftJson).toList(),
      'personas_count': _personas.length,
      'fotos': _fotos.map((file) => file.path).toList(),
      'fotos_count': _fotos.length,
    };
  }

  Future<void> _reserveFolio() async {
    if (_editing || _reservingFolio) return;
    final clientUuid = _clientUuid?.trim() ?? '';
    if (clientUuid.isEmpty) return;
    setState(() => _reservingFolio = true);
    try {
      final reservation = await ConduceLegalidadService.reserveCapturaFolio(
        operativoId: widget.operativoId,
        clientUuid: clientUuid,
      );
      if (!mounted || _clientUuid != clientUuid) return;
      setState(() => _reservedFolio = reservation.folio);
      _draft.notifyChanged();
    } catch (_) {
      if (!mounted || _clientUuid != clientUuid) return;
      setState(() => _reservedFolio = null);
    } finally {
      if (mounted && _clientUuid == clientUuid) {
        setState(() => _reservingFolio = false);
      }
    }
  }

  Future<String?> _reserveInventoryFolio() async {
    if (_editing || widget.module.isAlcoholimetria) return null;
    final existing = _reservedInventoryFolio?.trim() ?? '';
    if (existing.isNotEmpty) return existing;
    if (_reservingInventoryFolio) return null;
    final clientUuid = _clientUuid?.trim() ?? '';
    if (clientUuid.isEmpty) return null;
    setState(() => _reservingInventoryFolio = true);
    try {
      final reservation = await ConduceLegalidadService.reserveInventoryFolio(
        operativoId: widget.operativoId,
        clientUuid: clientUuid,
      );
      if (!mounted || _clientUuid != clientUuid) return null;
      setState(() => _reservedInventoryFolio = reservation.folio);
      _draft.notifyChanged();
      return reservation.folio;
    } catch (_) {
      return null;
    } finally {
      if (mounted && _clientUuid == clientUuid) {
        setState(() => _reservingInventoryFolio = false);
      }
    }
  }

  Future<void> _startCleanCapture() async {
    if (_editing || _saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Crear nueva captura'),
        content: const Text(
          'Se limpiará el formulario y el borrador local de este equipo. '
          'No se borra ninguna captura ya enviada ni pendiente de sincronizar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Crear nueva'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _draft.discard();
    if (!mounted) return;
    _formKey.currentState?.reset();
    setState(() {
      _clientUuid = OfflineSyncService.newClientUuid();
      _reservedFolio = null;
      _reservedInventoryFolio = null;
      _reservingFolio = false;
      _reservingInventoryFolio = false;
      _contentError = null;
      _fundamento = null;
      _fundamentosAdicionales.clear();
      _fundamentoLegacyNoDisponible = false;
      _vehiculos.clear();
      _personas.clear();
      _fotosExistentes.clear();
      _fotos.clear();
      _agenteBusquedaCtrl.clear();
      _agenteNombresCtrl.clear();
      _agenteApellidoPaternoCtrl.clear();
      _agenteApellidoMaternoCtrl.clear();
      _agentePlacaCtrl.clear();
      _narrativaCtrl.clear();
      _observacionesCtrl.clear();
      _ultimaNarrativaAutomatica = null;
      _narrativaEditadaPorUsuario = false;
    });
    _draft.notifyChanged();
    unawaited(_reserveFolio());
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Formulario local limpio.')));
  }

  String _normalizeAgentSearch(String value) {
    return value
        .trim()
        .toUpperCase()
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('Ü', 'U')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  void _selectAgente(ConduceLegalidadAgente agente) {
    setState(() {
      _agenteNombresCtrl.text = agente.nombres;
      _agenteApellidoPaternoCtrl.text = agente.apellidoPaterno;
      _agenteApellidoMaternoCtrl.text = agente.apellidoMaterno;
      _agentePlacaCtrl.text = agente.numeroPlaca;
    });
    _draft.notifyChanged();
  }

  Widget _agenteAutocomplete() {
    final agentes = _meta?.agentes ?? const <ConduceLegalidadAgente>[];
    return RawAutocomplete<ConduceLegalidadAgente>(
      textEditingController: _agenteBusquedaCtrl,
      focusNode: _agenteBusquedaFocus,
      displayStringForOption: (agente) => agente.nombreCompleto,
      optionsBuilder: (value) {
        final query = _normalizeAgentSearch(value.text);
        if (query.isEmpty) return const <ConduceLegalidadAgente>[];
        return agentes
            .where((agente) {
              final searchable = _normalizeAgentSearch(
                '${agente.nombreCompleto} ${agente.numeroPlaca}',
              );
              return searchable.contains(query);
            })
            .take(8);
      },
      onSelected: _selectAgente,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          key: const Key('agente-autocomplete'),
          controller: controller,
          focusNode: focusNode,
          enabled: !_saving && agentes.isNotEmpty,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Buscar agente existente (opcional)',
            hintText: 'Nombre, apellido o número de placa',
            helperText: agentes.isEmpty
                ? 'Sin catálogo disponible; captura los datos manualmente.'
                : 'Selecciona una sugerencia para autocompletar los datos.',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.person_search_outlined),
          ),
          onFieldSubmitted: (_) => onFieldSubmitted(),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        final matches = options.toList(growable: false);
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, maxWidth: 560),
              child: ListView.separated(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: matches.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final agente = matches[index];
                  return ListTile(
                    key: Key('agente-suggestion-${agente.id}'),
                    leading: const Icon(Icons.badge_outlined),
                    title: Text(agente.nombreCompleto),
                    subtitle: Text('Placa ${agente.numeroPlaca}'),
                    onTap: () => onSelected(agente),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Map<String, dynamic> _vehiculoDraftJson(ConduceLegalidadVehiculo vehiculo) {
    final json = vehiculo.toJson();
    json['retencion_vehiculo'] = vehiculo.retencionVehiculo;
    if (vehiculo.infraccionCodigo != null) {
      json['infraccion_codigo'] = vehiculo.infraccionCodigo;
    }
    if (vehiculo.fundamentoLegal != null) {
      json['fundamento_legal'] = vehiculo.fundamentoLegal;
    }
    if (vehiculo.infraccion != null) {
      json['infraccion'] = vehiculo.infraccion!.toJson();
    }
    return json;
  }

  Map<String, dynamic> _personaDraftJson(ConduceLegalidadPersona persona) {
    final json = persona.toJson();
    if (persona.infraccionCodigo != null) {
      json['infraccion_codigo'] = persona.infraccionCodigo;
    }
    if (persona.fundamentoLegal != null) {
      json['fundamento_legal'] = persona.fundamentoLegal;
    }
    if (persona.infraccion != null) {
      json['infraccion'] = persona.infraccion!.toJson();
    }
    return json;
  }

  List<ConduceLegalidadVehiculo> _vehiculosFromDraft(dynamic raw) {
    if (raw is! List) return const <ConduceLegalidadVehiculo>[];
    return raw
        .whereType<Map>()
        .map(
          (item) => ConduceLegalidadVehiculo.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();
  }

  List<ConduceLegalidadPersona> _personasFromDraft(dynamic raw) {
    if (raw is! List) return const <ConduceLegalidadPersona>[];
    return raw
        .whereType<Map>()
        .map(
          (item) =>
              ConduceLegalidadPersona.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList();
  }

  List<File> _filesFromDraft(dynamic raw) {
    if (raw is! List) return const <File>[];
    return raw
        .map((item) => (item ?? '').toString().trim())
        .where((path) => path.isNotEmpty)
        .map(File.new)
        .where((file) => file.existsSync())
        .toList();
  }

  String? _stringValue(dynamic value) {
    final text = (value ?? '').toString().trim();
    return text.isEmpty ? null : text;
  }

  List<String> _partesAgenteInicial(ConduceLegalidadCaptura captura) {
    final nombres = (captura.agenteNombres ?? '').trim();
    final paterno = (captura.agenteApellidoPaterno ?? '').trim();
    final materno = (captura.agenteApellidoMaterno ?? '').trim();
    if (nombres.isNotEmpty || paterno.isNotEmpty || materno.isNotEmpty) {
      return [nombres, paterno, materno];
    }

    final completo = (captura.agenteNombre ?? captura.creador?.nombre ?? '')
        .trim();
    final tokens = completo
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.length >= 3) {
      return [
        tokens.sublist(0, tokens.length - 2).join(' '),
        tokens[tokens.length - 2],
        tokens.last,
      ];
    }
    if (tokens.length == 2) return [tokens.first, tokens.last, ''];
    return [completo, '', ''];
  }

  String get _agenteNombreCompleto => [
    _agenteNombresCtrl.text.trim(),
    _agenteApellidoPaternoCtrl.text.trim(),
    _agenteApellidoMaternoCtrl.text.trim(),
  ].where((value) => value.isNotEmpty).join(' ');

  ConduceLegalidadFundamento? _canonicalFundamento(
    ConduceLegalidadFundamento? current,
    List<ConduceLegalidadFundamento> available,
  ) {
    if (current == null) return null;

    for (final item in available) {
      if (item.id == current.id &&
          item.codigo == current.codigo &&
          item.display == current.display) {
        return item;
      }
    }
    for (final item in available) {
      if (item.id == current.id && item.codigo == current.codigo) return item;
    }
    for (final item in available) {
      if ((current.codigo ?? '').isNotEmpty &&
          item.codigo == current.codigo &&
          item.display == current.display) {
        return item;
      }
    }
    for (final item in available) {
      if ((current.codigo ?? '').isNotEmpty && item.codigo == current.codigo) {
        return item;
      }
    }
    for (final item in available) {
      if (item.id == current.id) return item;
    }
    return null;
  }

  List<ConduceLegalidadFundamento> get _fundamentosSeleccionados => [
    ?_fundamento,
    ..._fundamentosAdicionales.whereType<ConduceLegalidadFundamento>(),
  ];

  String _fundamentoSelectionKey(ConduceLegalidadFundamento fundamento) {
    return '${fundamento.id}|${fundamento.codigo ?? ''}';
  }

  Map<String, dynamic> _vehiculoPayloadJson(ConduceLegalidadVehiculo vehiculo) {
    final json = vehiculo.toJson();
    if (!_fundamentoLegacyNoDisponible) {
      json.remove('licencia_punto_infraccion_id');
    }
    return json;
  }

  Map<String, dynamic> _personaPayloadJson(ConduceLegalidadPersona persona) {
    final json = persona.toJson();
    if (!_fundamentoLegacyNoDisponible) {
      json.remove('licencia_punto_infraccion_id');
    }
    return json;
  }

  String? _fundamentosVehiculoError() {
    for (final fundamento in _fundamentosSeleccionados) {
      for (final vehiculo in _vehiculos) {
        if (!fundamento.aplicaParaTipoGeneral(vehiculo.tipoGeneral)) {
          return 'El fundamento “${fundamento.display}” no aplica para el '
              'tipo de vehículo ${vehiculo.tipoGeneral ?? 'capturado'}. '
              'Cambia el fundamento o el vehículo.';
        }
      }
    }
    return null;
  }

  Future<void> _loadMeta() async {
    setState(() {
      _loadingMeta = true;
      _metaError = null;
    });
    try {
      final isSuperadmin = await AuthService.isSuperadmin();
      final meta = widget.module.applyMeta(
        await ConduceLegalidadService.fetchMeta(
          filterConduceLegalidadMotos: !widget.module.isAlcoholimetria,
        ),
      );
      final operativo = await ConduceLegalidadService.fetchOperativo(
        widget.operativoId,
      );
      if (!mounted) return;
      final fundamentos = widget.module.fundamentosCaptura(meta);
      final canonical = _canonicalFundamento(_fundamento, fundamentos);
      final adicionales = _fundamentosAdicionales
          .map((item) => _canonicalFundamento(item, fundamentos) ?? item)
          .toList();
      setState(() {
        _meta = meta;
        _fundamentoLegacyNoDisponible =
            (_fundamento != null && canonical == null) ||
            adicionales.any(
              (item) =>
                  item != null &&
                  _canonicalFundamento(item, fundamentos) == null,
            );
        _fundamento = canonical ?? _fundamento;
        _fundamentosAdicionales
          ..clear()
          ..addAll(adicionales);
        _operativo = operativo;
        _isSuperadmin = isSuperadmin;
        _loadingMeta = false;
      });
      _scheduleFeedingClosure(operativo);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _metaError = e.toString();
        _loadingMeta = false;
      });
    }
  }

  Future<void> _addVehiculo() async {
    if (!ConduceLegalidadCapturaLimits.canAddVehiculo(_vehiculos.length)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cada alimentación admite únicamente un vehículo.'),
        ),
      );
      return;
    }

    _clientUuid ??= OfflineSyncService.newClientUuid();
    String? inventoryFolio;
    if (!widget.module.isAlcoholimetria) {
      inventoryFolio = _reservedInventoryFolio?.trim();
      if ((inventoryFolio ?? '').isEmpty) {
        inventoryFolio = await _reserveInventoryFolio();
      }
      if ((inventoryFolio ?? '').isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo asignar el folio de inventario. Verifica tu conexión e inténtalo de nuevo.',
            ),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    final vehiculo = await showConduceLegalidadVehiculoModal(
      context,
      fundamentos: _fundamentosSeleccionados,
      onlyMotorcycles: !widget.module.isAlcoholimetria,
      initialTipoGeneral: widget.module.isAlcoholimetria
          ? 'automovil'
          : 'motocicleta',
      inventoryFolio: inventoryFolio,
      gruasLoader: _cargarGruasDelOperativo,
    );
    if (vehiculo == null || !mounted) return;
    setState(() {
      _vehiculos.add(vehiculo);
    });
    _draft.notifyChanged();
  }

  Future<void> _editVehiculo(int index) async {
    final vehiculo = await showConduceLegalidadVehiculoModal(
      context,
      fundamentos: _fundamentosSeleccionados,
      onlyMotorcycles: !widget.module.isAlcoholimetria,
      initialTipoGeneral:
          _vehiculos[index].tipoGeneral ??
          (widget.module.isAlcoholimetria ? 'automovil' : 'motocicleta'),
      initialVehiculo: _vehiculos[index],
      gruasLoader: _cargarGruasDelOperativo,
    );
    if (vehiculo == null || !mounted) return;
    setState(() => _vehiculos[index] = vehiculo);
    _draft.notifyChanged();
  }

  Future<List<Map<String, dynamic>>> _cargarGruasDelOperativo({
    bool forceRefresh = false,
  }) {
    final operativo = _operativo;
    if (operativo == null || operativo.unidadId == null) {
      return Future.value(const <Map<String, dynamic>>[]);
    }

    return GruasCatalogService.fetchOperativoGruas(
      operativoId: operativo.id,
      unidadId: operativo.unidadId!,
      delegacionId: operativo.delegacionId,
      forceRefresh: forceRefresh,
    );
  }

  void _setFundamento(ConduceLegalidadFundamento? fundamento) {
    setState(() {
      _fundamento = fundamento;
      _fundamentoLegacyNoDisponible = false;
    });
    _sincronizarNarrativaAutomatica();
    _draft.notifyChanged();
  }

  void _addFundamento() {
    if (_fundamento == null ||
        _fundamentosAdicionales.any((item) => item == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selecciona el fundamento pendiente antes de añadir otro.',
          ),
        ),
      );
      return;
    }
    setState(() => _fundamentosAdicionales.add(null));
    _draft.notifyChanged();
  }

  void _setFundamentoAdicional(
    int index,
    ConduceLegalidadFundamento? fundamento,
  ) {
    setState(() => _fundamentosAdicionales[index] = fundamento);
    _sincronizarNarrativaAutomatica();
    _draft.notifyChanged();
  }

  void _removeFundamentoAdicional(int index) {
    setState(() => _fundamentosAdicionales.removeAt(index));
    _sincronizarNarrativaAutomatica();
    _draft.notifyChanged();
  }

  List<ConduceLegalidadFundamento> _opcionesFundamento(
    List<ConduceLegalidadFundamento> catalogo,
    ConduceLegalidadFundamento? actual,
    int posicion,
  ) {
    final seleccionados = _fundamentosSeleccionados
        .where(
          (item) =>
              actual == null ||
              _fundamentoSelectionKey(item) != _fundamentoSelectionKey(actual),
        )
        .map(_fundamentoSelectionKey)
        .toSet();
    final disponibles = catalogo
        .where((item) => !seleccionados.contains(_fundamentoSelectionKey(item)))
        .toList();
    if (widget.module.isAlcoholimetria) return disponibles;

    if (posicion == 0) {
      final visibles = ConduceLegalidadFundamentoCatalogService.causasVisibles(
        disponibles,
      );
      if (actual != null &&
          !visibles.any(
            (item) =>
                _fundamentoSelectionKey(item) ==
                _fundamentoSelectionKey(actual),
          )) {
        visibles.insert(0, actual);
      }
      return visibles;
    }

    return ConduceLegalidadFundamentoCatalogService.fundamentosAdicionales(
      disponibles,
    );
  }

  void _sincronizarNarrativaAutomatica({bool forzar = false}) {
    final narrativa = ConduceLegalidadNarrativaService.build(
      _fundamentosSeleccionados,
    );
    final actual = _narrativaCtrl.text.trim();
    final anterior = (_ultimaNarrativaAutomatica ?? '').trim();
    final puedeReemplazar =
        forzar ||
        !_narrativaEditadaPorUsuario &&
            (actual.isEmpty || (anterior.isNotEmpty && actual == anterior));

    if (!puedeReemplazar) return;

    _narrativaCtrl.text = narrativa;
    _ultimaNarrativaAutomatica = narrativa.isEmpty ? null : narrativa;
    _narrativaEditadaPorUsuario = false;
    _draft.notifyChanged();
  }

  void _narrativaCambio(String value) {
    final actual = value.trim();
    final automatica = (_ultimaNarrativaAutomatica ?? '').trim();

    if (actual.isEmpty) {
      _ultimaNarrativaAutomatica = null;
      _narrativaEditadaPorUsuario = false;
      return;
    }

    _narrativaEditadaPorUsuario = automatica.isEmpty || actual != automatica;
    if (_narrativaEditadaPorUsuario) _ultimaNarrativaAutomatica = null;
  }

  Future<void> _addPersona() async {
    final persona = await showConduceLegalidadPersonaModal(
      context,
      isAlcoholimetria: widget.module.isAlcoholimetria,
    );
    if (persona == null || !mounted) return;
    setState(() => _personas.add(persona));
    _draft.notifyChanged();
  }

  Future<void> _editPersona(int index) async {
    final persona = await showConduceLegalidadPersonaModal(
      context,
      isAlcoholimetria: widget.module.isAlcoholimetria,
      initialPersona: _personas[index],
    );
    if (persona == null || !mounted) return;
    setState(() => _personas[index] = persona);
    _draft.notifyChanged();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_canFeedNow) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El operativo cumplio 8 horas. Solo Superadmin puede guardar cambios.',
          ),
        ),
      );
      return;
    }
    setState(() => _contentError = null);
    final valid = _formKey.currentState!.validate();
    if (!valid) {
      _scrollToFirstFormError(
        _formKey,
        fallbackScrollController: _formScrollCtrl,
      );
      return;
    }

    if (!widget.module.isAlcoholimetria &&
        !ConduceLegalidadFundamentoCatalogService.seleccionAmeritaResguardo(
          _fundamentosSeleccionados,
        )) {
      setState(() {
        _contentError =
            ConduceLegalidadFundamentoCatalogService.resguardoRequeridoMensaje;
      });
      _scrollToContentError();
      return;
    }

    final vehiculoError = ConduceLegalidadCapturaRequirements.vehiculoError(
      isAlcoholimetria: widget.module.isAlcoholimetria,
      vehiculos: _vehiculos,
    );
    if (vehiculoError != null) {
      setState(() => _contentError = vehiculoError);
      _scrollToContentError();
      return;
    }

    final fundamentosError = _fundamentosVehiculoError();
    if (fundamentosError != null) {
      setState(() => _contentError = fundamentosError);
      _scrollToContentError();
      return;
    }

    final hasNarrativa = _narrativaCtrl.text.trim().isNotEmpty;
    if (!hasNarrativa &&
        _vehiculos.isEmpty &&
        _personas.isEmpty &&
        _fotosExistentes.isEmpty &&
        _fotos.isEmpty) {
      setState(() {
        _contentError =
            'Captura una narrativa o agrega vehiculos, personas o fotos.';
      });
      _scrollToContentError();
      return;
    }

    if (_vehiculos.length > ConduceLegalidadCapturaLimits.maxVehiculos) {
      setState(() {
        _contentError =
            'Cada alimentación admite únicamente un vehículo. '
            'Quita los vehículos adicionales antes de guardar.';
      });
      _scrollToContentError();
      return;
    }

    setState(() => _saving = true);
    try {
      final fundamentos = _fundamentosSeleccionados;
      final fundamentoPrincipal = fundamentos.isEmpty
          ? null
          : fundamentos.first;
      final payload = {
        if (!_editing && (_clientUuid ?? '').trim().isNotEmpty)
          'client_uuid': _clientUuid,
        'fecha': _dateForPayload(),
        'hora': _timeForPayload(),
        'agente_nombre': _agenteNombreCompleto,
        'agente_nombres': _agenteNombresCtrl.text.trim(),
        'agente_apellido_paterno': _agenteApellidoPaternoCtrl.text.trim(),
        'agente_apellido_materno': _agenteApellidoMaternoCtrl.text.trim(),
        'agente_numero_placa': _agentePlacaCtrl.text.trim(),
        'agente_adscripcion': _agenteAdscripcion,
        'narrativa': _emptyToNull(_narrativaCtrl.text),
        'observaciones': _emptyToNull(_observacionesCtrl.text),
        if (!_fundamentoLegacyNoDisponible) ...{
          'fundamentos': fundamentos
              .map(
                (item) => {
                  if (item.id > 0) 'licencia_punto_infraccion_id': item.id,
                  'infraccion_codigo': item.codigo,
                  'fundamento_legal': item.fundamentoLegal,
                },
              )
              .toList(),
          'licencia_punto_infraccion_id': (fundamentoPrincipal?.id ?? 0) > 0
              ? fundamentoPrincipal!.id
              : null,
          'infraccion_codigo': fundamentoPrincipal?.codigo,
          'fundamento_legal': fundamentoPrincipal?.fundamentoLegal,
        },
        'vehiculos': _vehiculos.map(_vehiculoPayloadJson).toList(),
        'personas': _personas.map(_personaPayloadJson).toList(),
      };

      final result = _editing
          ? await ConduceLegalidadService.updateCaptura(
              operativoId: widget.operativoId,
              capturaId: widget.initialCaptura!.id,
              payload: payload,
              fotos: List<File>.from(_fotos),
            )
          : await ConduceLegalidadService.storeCaptura(
              operativoId: widget.operativoId,
              payload: payload,
              fotos: List<File>.from(_fotos),
            );

      await _draft.discard();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error al guardar: $e')));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _pickFromGallery() async {
    final files = await PhotoPickerService.pickAndCropMultiImage(
      context,
      _picker,
    );
    if (files.isEmpty || !mounted) return;

    setState(() {
      for (final file in files) {
        if (!_fotos.any((current) => current.path == file.path)) {
          _fotos.add(file);
        }
      }
    });
    _draft.notifyChanged();
  }

  Future<void> _pickFromCamera() async {
    final file = await PhotoPickerService.pickAndCropImage(
      context,
      _picker,
      source: ImageSource.camera,
    );
    if (file == null || !mounted) return;

    setState(() {
      if (!_fotos.any((current) => current.path == file.path)) {
        _fotos.add(file);
      }
    });
    _draft.notifyChanged();
  }

  bool get _canFeedNow {
    final operativo = _operativo;
    return operativo != null &&
        operativo.canFeedAt(DateTime.now(), isSuperadmin: _isSuperadmin);
  }

  void _scheduleFeedingClosure(ConduceLegalidadOperativo operativo) {
    _feedingClosureTimer?.cancel();
    if (_isSuperadmin || !operativo.isAlcoholimetria) return;
    final closesAt = operativo.effectiveFeedingClosesAt;
    if (closesAt == null) return;
    final delay = closesAt.difference(DateTime.now());
    if (delay <= Duration.zero) return;
    _feedingClosureTimer = Timer(delay, () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final fundamentosCatalogo = widget.module.fundamentosCaptura(_meta);
    final idsCatalogo = fundamentosCatalogo.map((item) => item.id).toSet();
    final fundamentosCaptura = [
      ...fundamentosCatalogo,
      ..._fundamentosSeleccionados.where(
        (item) => !idsCatalogo.contains(item.id),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? 'Editar captura ${widget.module.title}'
              : 'Agregar captura ${widget.module.title}',
        ),
        actions: [
          if (!_editing)
            IconButton(
              tooltip: 'Crear nueva captura',
              onPressed: _saving ? null : _startCleanCapture,
              icon: const Icon(Icons.add_circle_outline),
            ),
          IconButton(
            tooltip: 'Ayuda para llenar y escanear',
            onPressed: _showHelp,
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: _loadingMeta
          ? const Center(child: CircularProgressIndicator())
          : _operativo != null && !_canFeedNow && _operativo!.isAlcoholimetria
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.lock_clock_outlined, color: Color(0xFF92400E)),
                      SizedBox(height: 10),
                      Text(
                        'Operativo cerrado para captura',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Ya transcurrieron 8 horas exactas desde su creacion. Solo un usuario Superadmin puede continuar alimentandolo.',
                      ),
                    ],
                  ),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: ListView(
                controller: _formScrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
                children: [
                  if (!_editing) ...[
                    _FolioReservationPanel(
                      folio: _reservedFolio,
                      loading: _reservingFolio,
                      onRetry: _reserveFolio,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_metaError != null)
                    _WarningPanel(text: _metaError!, onRetry: _loadMeta),
                  if (_metaError != null) const SizedBox(height: 12),
                  if (_contentError != null) ...[
                    _FormErrorPanel(
                      key: _contentErrorKey,
                      text: _contentError!,
                    ),
                    const SizedBox(height: 12),
                  ],
                  const _FormSectionLabel('AGENTE ACTUANTE'),
                  _agenteAutocomplete(),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('agente-nombres'),
                    controller: _agenteNombresCtrl,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nombre(s) del agente *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Captura el nombre o nombres del agente'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('agente-apellido-paterno'),
                    controller: _agenteApellidoPaternoCtrl,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Apellido paterno *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Captura el apellido paterno'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('agente-apellido-materno'),
                    controller: _agenteApellidoMaternoCtrl,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Apellido materno (opcional)',
                      helperText:
                          'Los campos se enviarán separados al ticket y al IPH.',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('agente-numero-placa'),
                    controller: _agentePlacaCtrl,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Número de placa *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.pin_outlined),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Captura el número de placa del agente'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Adscripción',
                      helperText: 'Se asigna automáticamente.',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.account_balance_outlined),
                    ),
                    child: Text(_agenteAdscripcion),
                  ),
                  const SizedBox(height: 20),
                  _FundamentoPickerFormField(
                    key: const Key('fundamento-principal'),
                    value: _fundamento,
                    opciones: _opcionesFundamento(
                      fundamentosCaptura,
                      _fundamento,
                      0,
                    ),
                    enabled: !_saving,
                    label: widget.module.isAlcoholimetria
                        ? 'Fundamento del operativo *'
                        : 'Primera causa visible *',
                    helper: widget.module.isAlcoholimetria
                        ? 'Toca y escribe para buscar por conducta, artículo o palabra clave.'
                        : 'Elige lo que observaste a simple vista: casco, menor conduciendo, menor de 12 años, etc.',
                    onChanged: _setFundamento,
                    validator: (value) => value == null
                        ? 'Selecciona al menos un fundamento'
                        : null,
                  ),
                  if (_fundamento != null) ...[
                    const SizedBox(height: 8),
                    _AttentionPanel(
                      text:
                          '${_fundamentoLegacyNoDisponible ? 'Fundamento guardado previamente; se conservará sin ofrecerlo en capturas nuevas.\n' : ''}'
                          '${_fundamento!.fundamentoLegal ?? _fundamento!.display}\nSanción: ${_fundamento!.sancionResumen}',
                    ),
                  ],
                  ..._fundamentosAdicionales.asMap().entries.expand((entry) {
                    final index = entry.key;
                    final fundamento = entry.value;
                    final opciones = _opcionesFundamento(
                      fundamentosCaptura,
                      fundamento,
                      index + 1,
                    );
                    return <Widget>[
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _FundamentoPickerFormField(
                              key: Key('fundamento-adicional-$index'),
                              value: fundamento,
                              opciones: opciones,
                              enabled: !_saving,
                              label:
                                  !widget.module.isAlcoholimetria && index == 0
                                  ? 'Segundo fundamento (documental)'
                                  : 'Fundamento adicional ${index + 1}',
                              helper: !widget.module.isAlcoholimetria
                                  ? 'Licencia, documentos y demás causas agrupadas.'
                                  : 'Toca y escribe para buscar.',
                              groupBuilder: widget.module.isAlcoholimetria
                                  ? null
                                  : ConduceLegalidadFundamentoCatalogService
                                        .grupo,
                              onChanged: (value) =>
                                  _setFundamentoAdicional(index, value),
                              validator: (value) => value == null
                                  ? 'Selecciona el fundamento'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Quitar fundamento',
                            onPressed: _saving
                                ? null
                                : () => _removeFundamentoAdicional(index),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                          ),
                        ],
                      ),
                      if (fundamento != null) ...[
                        const SizedBox(height: 8),
                        _AttentionPanel(
                          text:
                              '${fundamento.fundamentoLegal ?? fundamento.display}\n'
                              'Sanción: ${fundamento.sancionResumen}',
                        ),
                      ],
                    ];
                  }),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed:
                          _saving ||
                              _fundamentosSeleccionados.length >=
                                  fundamentosCaptura.length
                          ? null
                          : _addFundamento,
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir otro fundamento'),
                    ),
                  ),
                  if (!widget.module.isAlcoholimetria &&
                      _fundamentosSeleccionados.isNotEmpty &&
                      !ConduceLegalidadFundamentoCatalogService.seleccionAmeritaResguardo(
                        _fundamentosSeleccionados,
                      )) ...[
                    const SizedBox(height: 10),
                    const _AttentionPanel(
                      text: ConduceLegalidadFundamentoCatalogService
                          .resguardoRequeridoMensaje,
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _narrativaCtrl,
                    minLines: 5,
                    maxLines: 12,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: _narrativaCambio,
                    decoration: const InputDecoration(
                      labelText: 'Narrativa',
                      helperText:
                          'Se genera al elegir fundamentos. Puedes corregirla.',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                      prefixIcon: Icon(Icons.notes),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _saving || _fundamentosSeleccionados.isEmpty
                          ? null
                          : () => _sincronizarNarrativaAutomatica(forzar: true),
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('Restaurar narrativa automática'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if ((_operativo?.direccionCompleta ?? '').isNotEmpty)
                    _AttentionPanel(
                      text:
                          'Ubicación general: ${_operativo!.direccionCompleta}\n'
                          'Se usará automáticamente en el IPH y el ticket; no necesitas capturar otra ubicación.',
                    ),
                  const SizedBox(height: 16),
                  _SectionTitle(
                    title: 'Vehículos',
                    trailing: TextButton.icon(
                      onPressed:
                          _saving ||
                              !ConduceLegalidadCapturaLimits.canAddVehiculo(
                                _vehiculos.length,
                              )
                          ? null
                          : _addVehiculo,
                      icon: const Icon(Icons.add),
                      label: Text(_vehiculos.isEmpty ? 'Agregar' : 'Máximo 1'),
                    ),
                  ),
                  if (_vehiculos.isEmpty)
                    const _EmptyLine(text: 'Sin vehículos agregados.')
                  else
                    ..._vehiculos.asMap().entries.map(
                      (entry) => _VehicleTile(
                        vehiculo: entry.value,
                        onEdit: () => _editVehiculo(entry.key),
                        onRemove: () {
                          setState(() => _vehiculos.removeAt(entry.key));
                          _draft.notifyChanged();
                        },
                      ),
                    ),
                  const SizedBox(height: 16),
                  _SectionTitle(
                    title: 'Personas',
                    trailing: TextButton.icon(
                      onPressed: _saving ? null : _addPersona,
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar'),
                    ),
                  ),
                  if (_personas.isEmpty)
                    const _EmptyLine(text: 'Sin personas agregadas.')
                  else
                    ..._personas.asMap().entries.map(
                      (entry) => _PersonTile(
                        persona: entry.value,
                        onEdit: () => _editPersona(entry.key),
                        onRemove: () {
                          setState(() => _personas.removeAt(entry.key));
                          _draft.notifyChanged();
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  _SectionTitle(
                    title: 'Fotos',
                    trailing: Text(
                      '${_fotosExistentes.length + _fotos.length}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (_fotosExistentes.isNotEmpty) ...[
                    _ExistingFotosPanel(fotos: _fotosExistentes),
                    const SizedBox(height: 10),
                  ],
                  _FotosPickerPanel(
                    fotos: _fotos,
                    saving: _saving,
                    emptyText: _fotosExistentes.isEmpty
                        ? 'Sin fotos'
                        : 'Sin fotos nuevas',
                    onGallery: _pickFromGallery,
                    onCamera: _pickFromCamera,
                    onRemove: (index) => setState(() {
                      _fotos.removeAt(index);
                      _draft.notifyChanged();
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _observacionesCtrl,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Observaciones',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                      prefixIcon: Icon(Icons.info_outline),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save),
                    label: Text(
                      _saving
                          ? 'Guardando...'
                          : (_editing
                                ? 'Actualizar captura'
                                : 'Guardar captura'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  String? _emptyToNull(String value) {
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  String _dateForPayload() {
    final existing = widget.initialCaptura?.fecha?.trim();
    if (_editing && existing != null && existing.isNotEmpty) return existing;
    return _date(DateTime.now());
  }

  String _timeForPayload() {
    final existing = widget.initialCaptura?.hora?.trim();
    if (_editing && existing != null && existing.length >= 5) {
      return existing.substring(0, 5);
    }
    return _time(TimeOfDay.now());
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
}

Future<ConduceLegalidadVehiculo?> showConduceLegalidadVehiculoModal(
  BuildContext context, {
  required List<ConduceLegalidadFundamento> fundamentos,
  required String initialTipoGeneral,
  bool onlyMotorcycles = false,
  ConduceLegalidadVehiculo? initialVehiculo,
  String? inventoryFolio,
  @visibleForTesting
  Future<List<Map<String, dynamic>>> Function({bool forceRefresh})? gruasLoader,
}) {
  return showModalBottomSheet<ConduceLegalidadVehiculo>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _VehiculoModal(
      fundamentos: fundamentos,
      initialTipoGeneral: initialTipoGeneral,
      onlyMotorcycles: onlyMotorcycles,
      initialVehiculo: initialVehiculo,
      inventoryFolio: inventoryFolio,
      gruasLoader: gruasLoader,
    ),
  );
}

class _VehiculoModal extends StatefulWidget {
  final List<ConduceLegalidadFundamento> fundamentos;
  final String initialTipoGeneral;
  final bool onlyMotorcycles;
  final ConduceLegalidadVehiculo? initialVehiculo;
  final String? inventoryFolio;
  final Future<List<Map<String, dynamic>>> Function({bool forceRefresh})?
  gruasLoader;

  const _VehiculoModal({
    required this.fundamentos,
    required this.initialTipoGeneral,
    this.onlyMotorcycles = false,
    this.initialVehiculo,
    this.inventoryFolio,
    this.gruasLoader,
  });

  @override
  State<_VehiculoModal> createState() => _VehiculoModalState();
}

class _VehiculoModalState extends State<_VehiculoModal> {
  final _formKey = GlobalKey<FormState>();
  final _marcaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _lineaCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _placasCtrl = TextEditingController();
  final _serieCtrl = TextEditingController();
  final _numeroInventarioCtrl = TextEditingController();
  final _capacidadCtrl = TextEditingController(text: '2');
  final _tipoServicioCtrl = TextEditingController(text: 'PARTICULAR');
  final _tarjetaCtrl = TextEditingController();
  final _aseguradoraCtrl = TextEditingController();
  final _partesDanadasCtrl = TextEditingController();
  final _motivoCtrl = TextEditingController();
  final _observacionesCtrl = TextEditingController();

  late String? _tipoGeneralSeleccionado;
  String? _tipoCarroceriaSeleccionada;
  String? _estadoPlacasSeleccionado;
  bool _cargandoGruas = true;
  bool _sincronizandoGruas = false;
  List<Map<String, dynamic>> _gruas = [];
  int? _gruaIdSeleccionada;
  int? _corralonGruaIdSeleccionada;
  bool _antecedenteVehiculo = false;
  String? _rawTarjeta;
  bool _validationAttempted = false;
  String? _validationSummary;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialVehiculo;
    _tipoGeneralSeleccionado = widget.onlyMotorcycles
        ? 'motocicleta'
        : initial?.tipoGeneral ?? widget.initialTipoGeneral;
    _tipoCarroceriaSeleccionada = initial?.tipo;
    _marcaCtrl.text = initial?.marca ?? '';
    _modeloCtrl.text = initial?.modelo ?? '';
    _lineaCtrl.text = initial?.linea ?? '';
    _colorCtrl.text = initial?.color ?? '';
    _placasCtrl.text = initial?.placas ?? '';
    _estadoPlacasSeleccionado = initial?.estadoPlacas;
    _serieCtrl.text = initial?.serie ?? '';
    _numeroInventarioCtrl.text =
        initial?.numeroInventario ?? widget.inventoryFolio ?? '';
    _capacidadCtrl.text = initial == null
        ? '2'
        : initial.capacidadPersonas.toString();
    _tipoServicioCtrl.text = initial?.tipoServicio ?? 'PARTICULAR';
    _tarjetaCtrl.text = initial?.tarjetaCirculacionNombre ?? '';
    _gruaIdSeleccionada = initial?.gruaId;
    _corralonGruaIdSeleccionada = initial?.corralonId;
    _aseguradoraCtrl.text = initial?.aseguradora ?? '';
    _partesDanadasCtrl.text = initial?.partesDanadas ?? '';
    _antecedenteVehiculo = initial?.antecedenteVehiculo ?? false;
    _rawTarjeta = initial?.rawTarjetaQr;
    _observacionesCtrl.text = initial?.observaciones ?? '';
    final motivoGuardado = (initial?.motivoRetencion ?? '').trim();
    if (motivoGuardado.isNotEmpty) {
      _motivoCtrl.text = motivoGuardado;
    } else if (_fundamentosRetienenVehiculo(widget.fundamentos)) {
      _motivoCtrl.text = _motivosRetencionTexto(widget.fundamentos);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargarGruas());
  }

  @override
  void dispose() {
    _marcaCtrl.dispose();
    _modeloCtrl.dispose();
    _lineaCtrl.dispose();
    _colorCtrl.dispose();
    _placasCtrl.dispose();
    _serieCtrl.dispose();
    _numeroInventarioCtrl.dispose();
    _capacidadCtrl.dispose();
    _tipoServicioCtrl.dispose();
    _tarjetaCtrl.dispose();
    _aseguradoraCtrl.dispose();
    _partesDanadasCtrl.dispose();
    _motivoCtrl.dispose();
    _observacionesCtrl.dispose();
    super.dispose();
  }

  String _t(TextEditingController controller) => controller.text.trim();

  List<String> _carroceriasDeTipoGeneral(String? tipoGeneral) {
    return VehiculoTaxonomia.carroceriasDeTipoGeneral(tipoGeneral);
  }

  String _marcaParaGuardar() {
    return MarcasVehiculo.valueFromAny(
          _t(_marcaCtrl),
          tipoGeneral: _tipoGeneralSeleccionado,
          carroceria: _tipoCarroceriaSeleccionada,
        ) ??
        _t(_marcaCtrl);
  }

  void _syncMarcaConTipoYCarroceria() {
    final value = MarcasVehiculo.valueFromAny(
      _marcaCtrl.text,
      tipoGeneral: _tipoGeneralSeleccionado,
      carroceria: _tipoCarroceriaSeleccionada,
    );
    _marcaCtrl.text = value ?? '';
  }

  String _colorDropdownValue() {
    return ColoresVehiculo.normalizeUnknown(_t(_colorCtrl));
  }

  void _setColor(String? value) {
    _colorCtrl.text = value ?? '';
  }

  String _aseguradoraDropdownValue() {
    return AseguradorasVehiculo.valueFromAny(_t(_aseguradoraCtrl)) ?? '';
  }

  void _setAseguradora(String? value) {
    _aseguradoraCtrl.text = value ?? '';
  }

  Future<void> _cargarGruas({bool forceRefresh = false}) async {
    if (_sincronizandoGruas || (forceRefresh && _cargandoGruas)) return;
    if (forceRefresh && mounted) {
      setState(() => _sincronizandoGruas = true);
    }

    try {
      final loader =
          widget.gruasLoader ?? GruasCatalogService.fetchSiniestrosGruas;
      final gruas = await loader(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _gruas = gruas;
        if (!GruasCatalogService.containsId(_gruas, _gruaIdSeleccionada)) {
          _gruaIdSeleccionada = null;
        }
        if (!GruasCatalogService.containsId(
          _gruas,
          _corralonGruaIdSeleccionada,
        )) {
          _corralonGruaIdSeleccionada = null;
        }
        _cargandoGruas = false;
        _sincronizandoGruas = false;
      });
      if (forceRefresh) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Catálogo actualizado: ${gruas.length} grúas y corralones disponibles.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargandoGruas = false;
        _sincronizandoGruas = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            forceRefresh
                ? 'No se pudo sincronizar el catálogo. Se conservaron los datos guardados: $e'
                : 'No se pudieron cargar grúas y corralones: $e',
          ),
        ),
      );
    }
  }

  String? _nombreGruaById(int? id) {
    return GruasCatalogService.findNameById(_gruas, id);
  }

  int? _toIntOrNull(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  String? _tipoGeneralValidator(String? value) {
    if ((value ?? '').trim().isEmpty) {
      return 'Selecciona el tipo de vehículo.';
    }
    if (widget.onlyMotorcycles && value != 'motocicleta') {
      return 'Este operativo es exclusivo para motocicletas';
    }
    return null;
  }

  String? _tipoCarroceriaValidator(String? value) {
    if ((value ?? '').trim().isEmpty) {
      return 'Selecciona la carrocería.';
    }
    return null;
  }

  bool _isTipoGeneralDisponible(String? value) {
    final clean = (value ?? '').trim();
    return clean.isNotEmpty && VehiculoTaxonomia.carrocerias.containsKey(clean);
  }

  bool _isCarroceriaDisponible(String? tipoGeneral, String? carroceria) {
    final clean = (carroceria ?? '').trim();
    if (clean.isEmpty) return false;
    return _carroceriasDeTipoGeneral(tipoGeneral).contains(clean);
  }

  String? _inferirTipoGeneralPorCarroceria(String? carroceria) {
    final clean = (carroceria ?? '').trim();
    if (clean.isEmpty) return null;

    for (final entry in VehiculoTaxonomia.carrocerias.entries) {
      if (entry.value.contains(clean)) return entry.key;
    }

    return null;
  }

  Future<void> _scanTarjeta() async {
    final raw = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const TarjetaCirculacionScannerScreen(),
      ),
    );
    final text = raw?.trim() ?? '';
    if (text.isEmpty || !mounted) return;

    final parsed = VehiculoFormService.parseTarjetaCirculacionQr(text);
    var applied = 0;

    bool setText(TextEditingController controller, String? value) {
      final clean = (value ?? '').trim();
      if (clean.isEmpty || controller.text.trim() == clean) return false;
      controller.text = clean;
      return true;
    }

    setState(() {
      _rawTarjeta = parsed.rawText;
      final tipoGeneral =
          parsed.tipoGeneral ??
          _inferirTipoGeneralPorCarroceria(parsed.tipoCarroceria);
      if ((!widget.onlyMotorcycles || tipoGeneral == 'motocicleta') &&
          _isTipoGeneralDisponible(tipoGeneral) &&
          _tipoGeneralSeleccionado != tipoGeneral) {
        _tipoGeneralSeleccionado = tipoGeneral;
        _tipoCarroceriaSeleccionada = null;
        applied += 1;
      }

      final tipoCarroceria = parsed.tipoCarroceria;
      if (_isCarroceriaDisponible(_tipoGeneralSeleccionado, tipoCarroceria) &&
          _tipoCarroceriaSeleccionada != tipoCarroceria) {
        _tipoCarroceriaSeleccionada = tipoCarroceria;
        applied += 1;
      }

      final marca = MarcasVehiculo.valueFromAny(
        parsed.marca,
        tipoGeneral: _tipoGeneralSeleccionado,
        carroceria: _tipoCarroceriaSeleccionada,
      );
      if (setText(_marcaCtrl, marca ?? parsed.marca)) applied += 1;
      if (setText(_lineaCtrl, parsed.linea)) applied += 1;
      if (setText(_modeloCtrl, parsed.modelo)) applied += 1;
      if (setText(
        _colorCtrl,
        ColoresVehiculo.normalizeUnknown(parsed.color ?? ''),
      )) {
        applied += 1;
      }
      if (setText(
        _placasCtrl,
        VehiculoFormService.normalizePlacas(parsed.placas ?? ''),
      )) {
        applied += 1;
      }
      if (setText(
        _serieCtrl,
        VehiculoFormService.normalizeSerie(parsed.serie ?? ''),
      )) {
        applied += 1;
      }
      final tipoServicio = VehiculoFormService.normalizeTipoServicioPlaca(
        parsed.tipoServicio,
      );
      if (setText(_tipoServicioCtrl, tipoServicio)) applied += 1;
      if (VehiculoFormService.isTipoServicioPublicoFederal(
        _tipoServicioCtrl.text,
      )) {
        if (_estadoPlacasSeleccionado != null) {
          _estadoPlacasSeleccionado = null;
          applied += 1;
        }
      } else {
        final estado = EstadosRepublica.valueFromAny(parsed.estadoPlacas);
        if ((estado ?? '').trim().isNotEmpty &&
            _estadoPlacasSeleccionado != estado) {
          _estadoPlacasSeleccionado = estado;
          applied += 1;
        }
      }
      if (setText(_tarjetaCtrl, parsed.tarjetaCirculacionNombre)) {
        applied += 1;
      }
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('QR leido. Campos llenados: $applied.')),
    );
  }

  String? _motivoRetencionTexto(ConduceLegalidadFundamento? fundamento) {
    if (fundamento == null) return null;

    final referencia = (fundamento.referenciaLegalCorta ?? '').trim();
    final motivo = fundamento.display.trim();
    if (referencia.isNotEmpty && motivo.isNotEmpty) {
      return '$referencia - $motivo';
    }
    if (referencia.isNotEmpty) return referencia;
    if (motivo.isNotEmpty) return motivo;

    final fundamentoLegal = (fundamento.fundamentoLegal ?? '').trim();
    return fundamentoLegal.isEmpty ? null : fundamentoLegal;
  }

  bool _fundamentoRetieneVehiculo(ConduceLegalidadFundamento? fundamento) {
    return fundamento?.retencionVehiculo == true ||
        fundamento?.depositoSiSinPersonaHabilitada == true ||
        fundamento?.arrestoPersona == true;
  }

  bool _fundamentosRetienenVehiculo(
    Iterable<ConduceLegalidadFundamento> fundamentos,
  ) {
    return fundamentos.any(_fundamentoRetieneVehiculo);
  }

  String _motivosRetencionTexto(
    Iterable<ConduceLegalidadFundamento> fundamentos,
  ) {
    return fundamentos
        .where(_fundamentoRetieneVehiculo)
        .map(_motivoRetencionTexto)
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .join('; ');
  }

  void _submit() {
    setState(() {
      _validationAttempted = true;
      _validationSummary = null;
    });
    if (!_formKey.currentState!.validate()) {
      _revealFirstValidationError();
      return;
    }

    final tipoServicio = VehiculoFormService.tipoServicioPlacaValue(
      _t(_tipoServicioCtrl),
    );
    final marca = _marcaParaGuardar();
    final validationError = VehiculoFormService.validateVehiculoBeforeSubmit(
      marca: marca,
      linea: _t(_lineaCtrl),
      color: _t(_colorCtrl),
      tipoServicio: tipoServicio,
      partesDanadas: _t(_partesDanadasCtrl),
      tipoGeneral: _tipoGeneralSeleccionado,
      tipoCarroceria: _tipoCarroceriaSeleccionada,
      placas: _t(_placasCtrl),
      estadoPlacas: _estadoPlacasSeleccionado,
      serie: _t(_serieCtrl),
      capacidad: _t(_capacidadCtrl),
      montoDanos: '',
      modelo: _t(_modeloCtrl),
      tarjetaCirculacionNombre: _t(_tarjetaCtrl),
      aseguradora: _t(_aseguradoraCtrl),
      requireMontoDanos: false,
      requirePartesDanadas: false,
    );
    if (validationError != null) {
      _showValidationSummary(validationError);
      return;
    }

    for (final fundamento in widget.fundamentos) {
      if (!fundamento.aplicaParaTipoGeneral(_tipoGeneralSeleccionado)) {
        _showValidationSummary(
          'El fundamento “${fundamento.display}” no aplica para este tipo '
          'de vehículo. Cambia el tipo o el fundamento en la pantalla '
          'principal.',
        );
        return;
      }
    }

    final hasIdentity = [
      _marcaCtrl.text,
      _lineaCtrl.text,
      _placasCtrl.text,
      _serieCtrl.text,
    ].any((value) => value.trim().isNotEmpty);
    if (!hasIdentity) {
      _showValidationSummary(
        'Captura placas, serie, marca o línea del vehículo.',
      );
      return;
    }

    final placasClean = VehiculoFormService.normalizePlacas(_t(_placasCtrl));
    final estadoPlacasPayload = VehiculoFormService.estadoPlacasParaPayload(
      placas: placasClean,
      tipoServicio: tipoServicio,
      estadoPlacas: _estadoPlacasSeleccionado,
    );
    final gruaNombre = _nombreGruaById(_gruaIdSeleccionada);
    final corralonNombre = _nombreGruaById(_corralonGruaIdSeleccionada);
    final corralonCatalogoId =
        _corralonGruaIdSeleccionada ?? _gruaIdSeleccionada;
    final corralonDireccion = GruasCatalogService.findCorralonDireccionById(
      _gruas,
      corralonCatalogoId,
    );
    final corralonTelefono = GruasCatalogService.findTelefonoById(
      _gruas,
      corralonCatalogoId,
    );

    Navigator.pop(
      context,
      ConduceLegalidadVehiculo(
        id: widget.initialVehiculo?.id,
        marca: _empty(marca),
        modelo: _empty(_t(_modeloCtrl)),
        tipoGeneral: _tipoGeneralSeleccionado,
        tipo: _tipoCarroceriaSeleccionada,
        linea: _empty(_t(_lineaCtrl)),
        color: _empty(_t(_colorCtrl)),
        placas: _empty(placasClean),
        estadoPlacas: _empty(estadoPlacasPayload),
        serie: _empty(VehiculoFormService.normalizeSerie(_t(_serieCtrl)) ?? ''),
        numeroInventario: _empty(_t(_numeroInventarioCtrl)),
        capacidadPersonas: _toIntOrNull(_t(_capacidadCtrl)) ?? 0,
        tipoServicio: _empty(tipoServicio),
        tarjetaCirculacionNombre: _empty(_t(_tarjetaCtrl)),
        gruaId: _gruaIdSeleccionada,
        corralonId: _corralonGruaIdSeleccionada,
        grua: _empty(gruaNombre),
        corralon: _empty(corralonNombre),
        corralonDireccion: _empty(corralonDireccion ?? ''),
        corralonTelefono: _empty(corralonTelefono ?? ''),
        aseguradora: _empty(_t(_aseguradoraCtrl)),
        montoDanos: widget.initialVehiculo?.montoDanos,
        partesDanadas: _empty(_t(_partesDanadasCtrl)),
        antecedenteVehiculo: _antecedenteVehiculo,
        rawTarjetaQr: _rawTarjeta,
        licenciaPuntoInfraccionId:
            widget.initialVehiculo?.licenciaPuntoInfraccionId,
        infraccionCodigo: widget.initialVehiculo?.infraccionCodigo,
        fundamentoLegal: widget.initialVehiculo?.fundamentoLegal,
        retencionVehiculo: _fundamentosRetienenVehiculo(widget.fundamentos),
        motivoRetencion: _empty(_motivoCtrl.text),
        observaciones: _empty(_observacionesCtrl.text),
        infraccion: widget.initialVehiculo?.infraccion,
      ),
    );
  }

  void _revealFirstValidationError() {
    final issue = _firstFormValidationError(_formKey);
    final message = issue?.message ?? 'Revisa los campos marcados en rojo.';
    setState(() => _validationSummary = message);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final refreshedIssue = _firstFormValidationError(_formKey);
      if (refreshedIssue != null) {
        Scrollable.ensureVisible(
          refreshedIssue.context,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: 0.08,
        );
      }
    });
  }

  void _showValidationSummary(String message) {
    if (!mounted) return;
    setState(() => _validationSummary = message);
  }

  @override
  Widget build(BuildContext context) {
    final carroceriasDisponibles = _carroceriasDeTipoGeneral(
      _tipoGeneralSeleccionado,
    );
    final tipoServicioSeleccionado = VehiculoFormService.tipoServicioPlacaValue(
      _tipoServicioCtrl.text,
    );
    final esServicioPublicoFederal =
        VehiculoFormService.isTipoServicioPublicoFederal(
          tipoServicioSeleccionado,
        );
    final tienePlacas = VehiculoFormService.normalizePlacas(
      _t(_placasCtrl),
    ).isNotEmpty;
    final requiereEstadoPlacas = tienePlacas && !esServicioPublicoFederal;
    final colorSeleccionado = _colorDropdownValue();
    final coloresDisponibles = ColoresVehiculo.opcionesConActual(
      colorSeleccionado,
    );
    final aseguradoraSeleccionada = _aseguradoraDropdownValue();
    if ((!tienePlacas || esServicioPublicoFederal) &&
        _estadoPlacasSeleccionado != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _estadoPlacasSeleccionado = null);
      });
    }

    return FractionallySizedBox(
      heightFactor: .92,
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Form(
          key: _formKey,
          autovalidateMode: _validationAttempted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            children: [
              _ModalHeader(
                title: widget.initialVehiculo == null
                    ? 'Agregar vehículo'
                    : 'Editar vehículo',
                onClose: () => Navigator.pop(context),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: _validationSummary == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Semantics(
                          liveRegion: true,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _validationSummary!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _scanTarjeta,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Escanear tarjeta'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _tipoGeneralSeleccionado,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de vehiculo *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.directions_car),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('-- Seleccione --'),
                        ),
                        ...VehiculoTaxonomia.tiposGenerales
                            .where(
                              (item) =>
                                  !widget.onlyMotorcycles ||
                                  item['value'] == 'motocicleta',
                            )
                            .map((item) {
                              return DropdownMenuItem<String>(
                                value: item['value'],
                                child: Text(item['label'] ?? ''),
                              );
                            }),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _tipoGeneralSeleccionado = value;
                          _tipoCarroceriaSeleccionada = null;
                          _syncMarcaConTipoYCarroceria();
                        });
                      },
                      validator: _tipoGeneralValidator,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _tipoCarroceriaSeleccionada,
                      decoration: const InputDecoration(
                        labelText: 'Carroceria *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.merge_type),
                      ),
                      items: carroceriasDisponibles.isEmpty
                          ? const [
                              DropdownMenuItem<String>(
                                value: null,
                                child: Text('-- Seleccione tipo primero --'),
                              ),
                            ]
                          : [
                              const DropdownMenuItem<String>(
                                value: null,
                                child: Text('-- Seleccione --'),
                              ),
                              ...carroceriasDisponibles.map((carroceria) {
                                return DropdownMenuItem<String>(
                                  value: carroceria,
                                  child: Text(carroceria),
                                );
                              }),
                            ],
                      onChanged: carroceriasDisponibles.isEmpty
                          ? null
                          : (value) {
                              setState(() {
                                _tipoCarroceriaSeleccionada = value;
                                _syncMarcaConTipoYCarroceria();
                              });
                            },
                      validator: (value) {
                        if ((_tipoGeneralSeleccionado ?? '').isEmpty) {
                          return null;
                        }
                        return _tipoCarroceriaValidator(value);
                      },
                    ),
                    const SizedBox(height: 10),
                    MarcaVehiculoDropdown(
                      controller: _marcaCtrl,
                      tipoGeneral: _tipoGeneralSeleccionado,
                      carroceria: _tipoCarroceriaSeleccionada,
                      decoration: const InputDecoration(
                        labelText: 'Marca *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.local_offer),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _text(
                      _lineaCtrl,
                      'Linea *',
                      Icons.text_fields,
                      validator: (value) {
                        final error = VehiculoFormService.validateRequiredText(
                          value,
                          max: 50,
                          label: 'Línea',
                        );
                        return error == 'Requerido'
                            ? 'Captura la línea del vehículo.'
                            : error;
                      },
                    ),
                    _text(
                      _modeloCtrl,
                      'Modelo',
                      Icons.calendar_month,
                      validator: (value) =>
                          VehiculoFormService.validateOptionalText(
                            value,
                            max: 10,
                            label: 'Modelo',
                          ),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: colorSeleccionado.isEmpty
                          ? null
                          : colorSeleccionado,
                      decoration: const InputDecoration(
                        labelText: 'Color *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.color_lens),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('-- Seleccione --'),
                        ),
                        ...coloresDisponibles.map((color) {
                          return DropdownMenuItem<String>(
                            value: color,
                            child: Text(color),
                          );
                        }),
                      ],
                      onChanged: (value) => setState(() => _setColor(value)),
                      validator: (value) {
                        final error = VehiculoFormService.validateRequiredText(
                          value,
                          max: 30,
                          label: 'Color',
                        );
                        return error == 'Requerido'
                            ? 'Selecciona el color del vehículo.'
                            : error;
                      },
                    ),
                    const SizedBox(height: 10),
                    _text(
                      _placasCtrl,
                      'Placas',
                      Icons.credit_card,
                      validator: VehiculoFormService.validatePlacas,
                      onChanged: (_) => setState(() {}),
                    ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: tipoServicioSeleccionado,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de servicio de placa *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.miscellaneous_services),
                      ),
                      items: VehiculoFormService.tiposServicioPlaca.map((
                        value,
                      ) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(value),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _tipoServicioCtrl.text = value;
                          if (VehiculoFormService.isTipoServicioPublicoFederal(
                            value,
                          )) {
                            _estadoPlacasSeleccionado = null;
                          }
                        });
                      },
                      validator: VehiculoFormService.validateTipoServicioPlaca,
                    ),
                    if (requiereEstadoPlacas) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: _estadoPlacasSeleccionado,
                        decoration: const InputDecoration(
                          labelText: 'Estado de placas *',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.map),
                        ),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('-- Seleccione --'),
                          ),
                          ...EstadosRepublica.estados.map((estado) {
                            return DropdownMenuItem<String>(
                              value: estado['value'],
                              child: Text(estado['label'] ?? ''),
                            );
                          }),
                        ],
                        onChanged: (value) {
                          setState(() => _estadoPlacasSeleccionado = value);
                        },
                        validator: (value) {
                          if (!requiereEstadoPlacas) return null;
                          if ((value ?? '').trim().isEmpty) {
                            return 'Requerido si capturas placas';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    _text(
                      _serieCtrl,
                      'Serie/NIV',
                      Icons.confirmation_number,
                      validator: VehiculoFormService.validateSerie,
                    ),
                    _text(
                      _numeroInventarioCtrl,
                      widget.onlyMotorcycles
                          ? (widget.initialVehiculo != null &&
                                    (widget.initialVehiculo!.numeroInventario ??
                                            '')
                                        .trim()
                                        .isEmpty
                                ? 'Folio de inventario'
                                : 'Folio de inventario automático *')
                          : 'Número de inventario',
                      Icons.inventory_2_outlined,
                      helperText: widget.onlyMotorcycles
                          ? (widget.initialVehiculo != null &&
                                    (widget.initialVehiculo!.numeroInventario ??
                                            '')
                                        .trim()
                                        .isEmpty
                                ? 'Registro anterior al inicio de la serie digital; se conserva sin folio.'
                                : 'Asignado por el sistema; no puede modificarse ni repetirse.')
                          : 'Se mostrará en la boleta.',
                      readOnly: widget.onlyMotorcycles,
                      validator: (value) {
                        if (widget.onlyMotorcycles &&
                            widget.initialVehiculo == null &&
                            (value ?? '').trim().isEmpty) {
                          return 'Captura el número de inventario';
                        }
                        return VehiculoFormService.validateOptionalText(
                          value,
                          max: 100,
                          label: 'Número de inventario',
                        );
                      },
                    ),
                    _text(
                      _capacidadCtrl,
                      'Capacidad de personas *',
                      Icons.people,
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        final error = VehiculoFormService.validateCapacidad(
                          value,
                        );
                        return error == 'Requerido'
                            ? 'Captura la capacidad de personas.'
                            : error;
                      },
                    ),
                    _text(_tarjetaCtrl, 'Nombre en tarjeta', Icons.badge),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.storage_outlined),
                      title: const Text(
                        'Grúas y corralones',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        _cargandoGruas
                            ? 'Abriendo el catálogo guardado...'
                            : '${_gruas.length} disponibles en este teléfono',
                      ),
                      trailing: IconButton(
                        tooltip: 'Sincronizar grúas y corralones',
                        onPressed: _cargandoGruas || _sincronizandoGruas
                            ? null
                            : () => _cargarGruas(forceRefresh: true),
                        icon: _sincronizandoGruas
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync),
                      ),
                    ),
                    _cargandoGruas
                        ? const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              title: Text('Cargando gruas...'),
                            ),
                          )
                        : DropdownButtonFormField<int?>(
                            initialValue: _gruaIdSeleccionada,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Grua (empresa)',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.local_shipping),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('SIN GRUA / N/A'),
                              ),
                              ..._gruas
                                  .where(
                                    (g) => GruasCatalogService.idOf(g) != null,
                                  )
                                  .map((g) {
                                    final id = GruasCatalogService.idOf(g)!;
                                    return DropdownMenuItem<int?>(
                                      value: id,
                                      child: Text(
                                        GruasCatalogService.displayName(g),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }),
                            ],
                            onChanged: (value) {
                              setState(() => _gruaIdSeleccionada = value);
                            },
                          ),
                    const SizedBox(height: 10),
                    _cargandoGruas
                        ? const SizedBox.shrink()
                        : DropdownButtonFormField<int?>(
                            initialValue: _corralonGruaIdSeleccionada,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: widget.onlyMotorcycles
                                  ? 'Corralón de destino *'
                                  : 'Corralón de destino',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.warehouse),
                            ),
                            items: [
                              DropdownMenuItem<int?>(
                                value: null,
                                child: Text(
                                  widget.onlyMotorcycles
                                      ? '-- Selecciona corralón --'
                                      : 'SIN CORRALÓN / N/A',
                                ),
                              ),
                              ..._gruas
                                  .where(
                                    (g) => GruasCatalogService.idOf(g) != null,
                                  )
                                  .map((g) {
                                    final id = GruasCatalogService.idOf(g)!;
                                    return DropdownMenuItem<int?>(
                                      value: id,
                                      child: Text(
                                        GruasCatalogService.displayName(
                                          g,
                                          fallbackPrefix: 'CORRALON',
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }),
                            ],
                            onChanged: (value) {
                              setState(
                                () => _corralonGruaIdSeleccionada = value,
                              );
                            },
                            validator: (value) =>
                                widget.onlyMotorcycles && value == null
                                ? 'Selecciona el corralón de destino'
                                : null,
                          ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: aseguradoraSeleccionada.isEmpty
                          ? null
                          : aseguradoraSeleccionada,
                      decoration: const InputDecoration(
                        labelText: 'Aseguradora',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.policy),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('-- Sin aseguradora --'),
                        ),
                        ...AseguradorasVehiculo.opciones.map((aseguradora) {
                          return DropdownMenuItem<String>(
                            value: aseguradora,
                            child: Text(aseguradora),
                          );
                        }),
                      ],
                      onChanged: (value) =>
                          setState(() => _setAseguradora(value)),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      title: const Text('Antecedente del vehiculo'),
                      value: _antecedenteVehiculo,
                      onChanged: (value) =>
                          setState(() => _antecedenteVehiculo = value),
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 8),
                    _text(
                      _partesDanadasCtrl,
                      'Daños o partes afectadas',
                      Icons.car_crash_outlined,
                      helperText:
                          'Describe golpes, rayones, faltantes o escribe SIN DAÑOS APARENTES.',
                      maxLines: 3,
                      validator: (value) =>
                          VehiculoFormService.validateOptionalText(
                            value,
                            max: 2000,
                            label: 'Daños o partes afectadas',
                          ),
                    ),
                    _text(
                      _motivoCtrl,
                      'Motivo de retencion',
                      Icons.report_problem_outlined,
                      maxLines: 3,
                    ),
                    _text(
                      _observacionesCtrl,
                      'Observaciones del inventario',
                      Icons.info_outline,
                      helperText:
                          'Anota el estado visible, accesorios, objetos u otra condición relevante.',
                      maxLines: 3,
                      validator: (value) =>
                          VehiculoFormService.validateOptionalText(
                            value,
                            max: 2000,
                            label: 'Observaciones del inventario',
                          ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _submit,
                      icon: Icon(
                        widget.initialVehiculo == null
                            ? Icons.add
                            : Icons.save_outlined,
                      ),
                      label: Text(
                        widget.initialVehiculo == null
                            ? 'Agregar vehículo'
                            : 'Guardar cambios',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _text(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    String? helperText,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    bool readOnly = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.characters,
        readOnly: readOnly,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(icon),
          helperText: helperText,
          helperMaxLines: 2,
          alignLabelWithHint: maxLines > 1,
        ),
        validator: validator,
        onChanged: onChanged,
      ),
    );
  }
}

Future<ConduceLegalidadPersona?> showConduceLegalidadPersonaModal(
  BuildContext context, {
  required bool isAlcoholimetria,
  ConduceLegalidadPersona? initialPersona,
}) {
  return showModalBottomSheet<ConduceLegalidadPersona>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PersonaModal(
      isAlcoholimetria: isAlcoholimetria,
      initialPersona: initialPersona,
    ),
  );
}

class _PersonaModal extends StatefulWidget {
  final bool isAlcoholimetria;
  final ConduceLegalidadPersona? initialPersona;

  const _PersonaModal({required this.isAlcoholimetria, this.initialPersona});

  @override
  State<_PersonaModal> createState() => _PersonaModalState();
}

class _PersonaModalState extends State<_PersonaModal> {
  final _formKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _nombresCtrl = TextEditingController();
  final _apellidoPaternoCtrl = TextEditingController();
  final _apellidoMaternoCtrl = TextEditingController();
  final _edadLibreCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _domicilioCtrl = TextEditingController();
  final _ocupacionCtrl = TextEditingController();
  final _tipoLicenciaCtrl = TextEditingController();
  final _estadoLicenciaCtrl = TextEditingController();
  final _numeroLicenciaCtrl = TextEditingController();

  String? _sexo;
  String? _complexion;
  String? _estatura;
  String? _tez;
  String? _cabello;
  String? _prendaSuperior;
  String? _colorSuperior;
  String? _prendaInferior;
  String? _colorInferior;
  String? _calzado;
  String? _colorCalzado;
  final Set<String> _rasgos = <String>{};
  DateTime? _vigencia;
  bool _permanente = false;
  String? _rawLicencia;
  String? _nacionalidad;
  String? _estadoCivil;

  bool get _editing => widget.initialPersona != null;

  @override
  void initState() {
    super.initState();
    final persona = widget.initialPersona;
    if (persona == null) return;

    _nombreCtrl.text = persona.nombreCompleto ?? '';
    _nombresCtrl.text = persona.nombres ?? persona.nombre ?? '';
    _apellidoPaternoCtrl.text = persona.apellidoPaterno ?? '';
    _apellidoMaternoCtrl.text = persona.apellidoMaterno ?? '';
    _edadLibreCtrl.text = widget.isAlcoholimetria
        ? persona.edadTexto ?? persona.edad?.toString() ?? ''
        : persona.edad?.toString() ?? '';
    _telefonoCtrl.text = persona.telefono ?? '';
    _domicilioCtrl.text = persona.domicilio ?? '';
    _ocupacionCtrl.text = persona.ocupacion ?? '';
    _tipoLicenciaCtrl.text = persona.tipoLicencia ?? '';
    _estadoLicenciaCtrl.text = persona.estadoLicencia ?? '';
    _numeroLicenciaCtrl.text = persona.numeroLicencia ?? '';
    _sexo = persona.sexo;
    _complexion = persona.complexion;
    _estatura = persona.estatura;
    _tez = persona.tez;
    _cabello = persona.cabello;
    _prendaSuperior = persona.prendaSuperior;
    _colorSuperior = persona.colorSuperior;
    _prendaInferior = persona.prendaInferior;
    _colorInferior = persona.colorInferior;
    _calzado = persona.calzado;
    _colorCalzado = persona.colorCalzado;
    _rasgos.addAll(persona.rasgosVisibles);
    _vigencia = DateTime.tryParse(persona.vigenciaLicencia ?? '');
    _permanente = persona.permanente;
    _rawLicencia = persona.rawLicenciaQr;
    _nacionalidad = persona.nacionalidad;
    _estadoCivil = persona.estadoCivil;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _nombresCtrl.dispose();
    _apellidoPaternoCtrl.dispose();
    _apellidoMaternoCtrl.dispose();
    _edadLibreCtrl.dispose();
    _telefonoCtrl.dispose();
    _domicilioCtrl.dispose();
    _ocupacionCtrl.dispose();
    _tipoLicenciaCtrl.dispose();
    _estadoLicenciaCtrl.dispose();
    _numeroLicenciaCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanLicencia() async {
    final raw = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _LicenciaScannerScreen()),
    );
    final text = raw?.trim() ?? '';
    if (text.isEmpty || !mounted) return;

    final parsed = VehiculoFormService.parseLicenciaConducirQr(text);
    var applied = 0;

    bool setText(TextEditingController controller, String? value) {
      final clean = (value ?? '').trim();
      if (clean.isEmpty || controller.text.trim() == clean) return false;
      controller.text = clean;
      return true;
    }

    setState(() {
      _rawLicencia = parsed.rawText;
      if (setText(_numeroLicenciaCtrl, parsed.numeroLicencia)) applied += 1;
      final edad = _edadDesdeFecha(parsed.fechaNacimiento);
      if (widget.isAlcoholimetria) {
        if (setText(_nombresCtrl, parsed.nombre)) applied += 1;
      } else if (setText(_nombreCtrl, parsed.nombre)) {
        applied += 1;
      }
      if (edad != null && setText(_edadLibreCtrl, edad.toString())) {
        applied += 1;
      }
      if (setText(_tipoLicenciaCtrl, parsed.tipoLicencia)) applied += 1;
      if (parsed.permanente) {
        _permanente = true;
        _vigencia = null;
        applied += 1;
      } else if (parsed.vigencia != null) {
        _permanente = false;
        _vigencia = parsed.vigencia;
        applied += 1;
      }
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Licencia leida. Campos llenados: $applied.')),
    );
  }

  Future<void> _pickVigencia() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _vigencia ?? now,
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _vigencia = picked);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      _scrollToFirstFormError(_formKey);
      return;
    }

    final descripcion = _descripcionPersona();
    final nombreCompleto = _nombreCompletoCapturado();
    final hasIdentity =
        nombreCompleto.isNotEmpty || _numeroLicenciaCtrl.text.trim().isNotEmpty;
    if (!hasIdentity && descripcion == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Captura nombre, numero de licencia o descripcion.'),
        ),
      );
      return;
    }

    Navigator.pop(
      context,
      ConduceLegalidadPersona(
        id: widget.initialPersona?.id,
        nombre: _empty(nombreCompleto),
        nombres: widget.isAlcoholimetria ? _empty(_nombresCtrl.text) : null,
        apellidoPaterno: widget.isAlcoholimetria
            ? _empty(_apellidoPaternoCtrl.text)
            : null,
        apellidoMaterno: widget.isAlcoholimetria
            ? _empty(_apellidoMaternoCtrl.text)
            : null,
        telefono: _empty(_telefonoCtrl.text),
        domicilio: _empty(_domicilioCtrl.text),
        sexo: _sexo,
        nacionalidad: _nacionalidad,
        ocupacion: _empty(_ocupacionCtrl.text),
        edad: _edadNumerica(_edadLibreCtrl.text),
        edadTexto: widget.isAlcoholimetria ? _empty(_edadLibreCtrl.text) : null,
        estadoCivil: widget.isAlcoholimetria ? _estadoCivil : null,
        tipoLicencia: _empty(_tipoLicenciaCtrl.text),
        estadoLicencia: _empty(_estadoLicenciaCtrl.text),
        numeroLicencia: _empty(_numeroLicenciaCtrl.text),
        vigenciaLicencia: _permanente || _vigencia == null
            ? null
            : _date(_vigencia!),
        permanente: _permanente,
        rawLicenciaQr: _rawLicencia,
        licenciaPuntoInfraccionId:
            widget.initialPersona?.licenciaPuntoInfraccionId,
        infraccionCodigo: widget.initialPersona?.infraccionCodigo,
        fundamentoLegal: widget.initialPersona?.fundamentoLegal,
        infraccion: widget.initialPersona?.infraccion,
        edadAproximada: widget.initialPersona?.edadAproximada,
        complexion: _complexion,
        estatura: _estatura,
        tez: _tez,
        cabello: _cabello,
        prendaSuperior: _prendaSuperior,
        colorSuperior: _colorSuperior,
        prendaInferior: _prendaInferior,
        colorInferior: _colorInferior,
        calzado: _calzado,
        colorCalzado: _colorCalzado,
        rasgosVisibles: _rasgos.toList(),
        observaciones: widget.initialPersona?.observaciones,
      ),
    );
  }

  String? _descripcionPersona() {
    if (!widget.isAlcoholimetria) return null;
    return ConduceLegalidadPersonaDescriptor.buildDescription(
      edadAproximada: null,
      complexion: _complexion,
      estatura: _estatura,
      tez: _tez,
      cabello: _cabello,
      prendaSuperior: _prendaSuperior,
      colorSuperior: _colorSuperior,
      prendaInferior: _prendaInferior,
      colorInferior: _colorInferior,
      calzado: _calzado,
      colorCalzado: _colorCalzado,
      rasgos: _rasgos,
    );
  }

  String _nombreCompletoCapturado() {
    if (!widget.isAlcoholimetria) return _nombreCtrl.text.trim();
    return <String>[
      _nombresCtrl.text.trim(),
      _apellidoPaternoCtrl.text.trim(),
      _apellidoMaternoCtrl.text.trim(),
    ].where((value) => value.isNotEmpty).join(' ');
  }

  int? _edadNumerica(String value) {
    final match = RegExp(r'\d{1,3}').firstMatch(value);
    final edad = match == null ? null : int.tryParse(match.group(0)!);
    if (edad == null || edad < 0 || edad > 120) return null;
    return edad;
  }

  int? _edadDesdeFecha(DateTime? fechaNacimiento) {
    if (fechaNacimiento == null) return null;
    final now = DateTime.now();
    var edad = now.year - fechaNacimiento.year;
    if (now.month < fechaNacimiento.month ||
        (now.month == fechaNacimiento.month && now.day < fechaNacimiento.day)) {
      edad -= 1;
    }
    return edad >= 0 && edad <= 120 ? edad : null;
  }

  String? _requiredText(String? value) {
    return (value ?? '').trim().isEmpty ? 'Captura este dato.' : null;
  }

  String? _telefonoValidator(String? value) {
    if (!widget.isAlcoholimetria && (value ?? '').trim().isEmpty) {
      return 'Captura el telefono para enviar la boleta por WhatsApp.';
    }
    return VehiculoFormService.validateTelefono(value);
  }

  @override
  Widget build(BuildContext context) {
    final licenciaWarning = _licenciaWarningText();

    return FractionallySizedBox(
      heightFactor: .92,
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              _ModalHeader(
                title: _editing ? 'Editar persona' : 'Agregar persona',
                onClose: () => Navigator.pop(context),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _scanLicencia,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Escanear licencia'),
                ),
              ),
              const SizedBox(height: 12),
              if (widget.isAlcoholimetria) ...[
                const _FormSectionLabel('Datos solicitados por Salud'),
                _text(
                  _nombresCtrl,
                  'Nombre(s) *',
                  Icons.person,
                  validator: _requiredText,
                ),
                _text(
                  _apellidoPaternoCtrl,
                  'Apellido paterno *',
                  Icons.person_outline,
                  validator: _requiredText,
                ),
                _text(
                  _apellidoMaternoCtrl,
                  'Apellido materno',
                  Icons.person_outline,
                ),
              ] else
                _text(_nombreCtrl, 'Nombre', Icons.person),
              _text(
                _telefonoCtrl,
                widget.isAlcoholimetria
                    ? 'Telefono'
                    : 'Telefono para WhatsApp *',
                Icons.phone,
                keyboardType: TextInputType.phone,
                formatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                validator: _telefonoValidator,
              ),
              _text(_domicilioCtrl, 'Domicilio', Icons.home),
              if (widget.isAlcoholimetria) ...[
                _select(
                  label: 'Nacionalidad',
                  icon: Icons.public_outlined,
                  value: _nacionalidad,
                  options:
                      ConduceLegalidadPersonaDescriptor.nacionalidadOptions,
                  isRequired: true,
                  onChanged: (value) => setState(() => _nacionalidad = value),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _sexo,
                  decoration: const InputDecoration(
                    labelText: 'Sexo',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.badge),
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Sin dato')),
                    DropdownMenuItem(
                      value: 'MASCULINO',
                      child: Text('MASCULINO'),
                    ),
                    DropdownMenuItem(
                      value: 'FEMENINO',
                      child: Text('FEMENINO'),
                    ),
                  ],
                  onChanged: (value) => setState(() => _sexo = value),
                ),
                const SizedBox(height: 10),
                _select(
                  label: 'Estado civil *',
                  icon: Icons.people_outline,
                  value: _estadoCivil,
                  options: const <String>[
                    'SOLTERO(A)',
                    'CASADO(A)',
                    'VIUDO(A)',
                    'DIVORCIADO(A)',
                  ],
                  isRequired: true,
                  onChanged: (value) => setState(() => _estadoCivil = value),
                ),
                _text(_ocupacionCtrl, 'Ocupacion', Icons.work_outline),
              ],
              if (widget.isAlcoholimetria)
                _text(
                  _edadLibreCtrl,
                  'Edad *',
                  Icons.cake_outlined,
                  keyboardType: TextInputType.text,
                  validator: _requiredText,
                )
              else
                _text(
                  _edadLibreCtrl,
                  'Edad',
                  Icons.cake_outlined,
                  keyboardType: TextInputType.number,
                  formatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  validator: VehiculoFormService.validateEdad,
                ),
              if (widget.isAlcoholimetria) _descripcionFisicaSection(),
              SwitchListTile(
                title: const Text('Licencia permanente'),
                value: _permanente,
                onChanged: (value) => setState(() {
                  _permanente = value;
                  if (value) _vigencia = null;
                }),
              ),
              if (!_permanente)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vigencia de licencia'),
                  subtitle: Text(
                    _vigencia == null ? 'Sin fecha' : _date(_vigencia!),
                  ),
                  trailing: IconButton(
                    tooltip: 'Seleccionar fecha',
                    onPressed: _pickVigencia,
                    icon: const Icon(Icons.date_range),
                  ),
                ),
              _text(_tipoLicenciaCtrl, 'Tipo de licencia', Icons.badge),
              _text(
                _estadoLicenciaCtrl,
                'Estado de licencia',
                Icons.map_outlined,
                onChanged: (_) => setState(() {}),
              ),
              _text(
                _numeroLicenciaCtrl,
                'Numero de licencia',
                Icons.confirmation_number_outlined,
              ),
              if (licenciaWarning != null) ...[
                _AttentionPanel(text: licenciaWarning),
                const SizedBox(height: 10),
              ],
              if (widget.isAlcoholimetria) _descripcionPreview(),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _submit,
                icon: Icon(_editing ? Icons.save_outlined : Icons.add),
                label: Text(_editing ? 'Guardar cambios' : 'Agregar persona'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _descripcionFisicaSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FormSectionLabel('Vestimenta'),
        _select(
          label: 'Prenda superior',
          icon: Icons.checkroom_outlined,
          value: _prendaSuperior,
          options: ConduceLegalidadPersonaDescriptor.prendaSuperiorOptions,
          isRequired: true,
          onChanged: (value) => setState(() => _prendaSuperior = value),
        ),
        _select(
          label: 'Color superior',
          icon: Icons.palette_outlined,
          value: _colorSuperior,
          options: ConduceLegalidadPersonaDescriptor.colorOptions,
          isRequired: true,
          onChanged: (value) => setState(() => _colorSuperior = value),
        ),
        _select(
          label: 'Prenda inferior',
          icon: Icons.checkroom_outlined,
          value: _prendaInferior,
          options: ConduceLegalidadPersonaDescriptor.prendaInferiorOptions,
          isRequired: true,
          onChanged: (value) => setState(() => _prendaInferior = value),
        ),
        _select(
          label: 'Color inferior',
          icon: Icons.palette_outlined,
          value: _colorInferior,
          options: ConduceLegalidadPersonaDescriptor.colorOptions,
          isRequired: true,
          onChanged: (value) => setState(() => _colorInferior = value),
        ),
        _select(
          label: 'Calzado',
          icon: Icons.directions_walk_outlined,
          value: _calzado,
          options: ConduceLegalidadPersonaDescriptor.calzadoOptions,
          isRequired: true,
          onChanged: (value) => setState(() => _calzado = value),
        ),
        _select(
          label: 'Color calzado',
          icon: Icons.palette_outlined,
          value: _colorCalzado,
          options: ConduceLegalidadPersonaDescriptor.colorOptions,
          isRequired: true,
          onChanged: (value) => setState(() => _colorCalzado = value),
        ),
        const _FormSectionLabel('Rasgos visibles'),
        _rasgosSelector(),
        const _FormSectionLabel('Media filiacion'),
        _select(
          label: 'Complexion',
          icon: Icons.accessibility_new_outlined,
          value: _complexion,
          options: ConduceLegalidadPersonaDescriptor.complexionOptions,
          onChanged: (value) => setState(() => _complexion = value),
        ),
        _select(
          label: 'Estatura',
          icon: Icons.height_outlined,
          value: _estatura,
          options: ConduceLegalidadPersonaDescriptor.estaturaOptions,
          onChanged: (value) => setState(() => _estatura = value),
        ),
        _select(
          label: 'Tez',
          icon: Icons.face_retouching_natural_outlined,
          value: _tez,
          options: ConduceLegalidadPersonaDescriptor.tezOptions,
          onChanged: (value) => setState(() => _tez = value),
        ),
        _select(
          label: 'Cabello',
          icon: Icons.face_outlined,
          value: _cabello,
          options: ConduceLegalidadPersonaDescriptor.cabelloOptions,
          onChanged: (value) => setState(() => _cabello = value),
        ),
      ],
    );
  }

  Widget _select({
    required String label,
    required IconData icon,
    required String? value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
    bool isRequired = false,
  }) {
    final availableOptions = <String>[
      if ((value ?? '').trim().isNotEmpty && !options.contains(value)) value!,
      ...options,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(icon),
        ),
        items: [
          const DropdownMenuItem<String>(
            value: null,
            child: Text('Seleccionar'),
          ),
          ...availableOptions.map(
            (option) => DropdownMenuItem<String>(
              value: option,
              child: Text(option, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
        validator: isRequired
            ? (selected) {
                final text = (selected ?? '').trim();
                return text.isEmpty ? 'Selecciona una opcion.' : null;
              }
            : null,
        onChanged: onChanged,
      ),
    );
  }

  Widget _rasgosSelector() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FormField<Set<String>>(
        initialValue: _rasgos,
        validator: (_) =>
            _rasgos.isEmpty ? 'Selecciona al menos una opcion.' : null,
        builder: (field) {
          return InputDecorator(
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.visibility_outlined),
              errorText: field.errorText,
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ConduceLegalidadPersonaDescriptor.rasgosOptions.map((
                option,
              ) {
                final selected = _rasgos.contains(option);
                return FilterChip(
                  label: Text(option),
                  selected: selected,
                  onSelected: (_) {
                    setState(() => _toggleRasgo(option));
                    field.didChange(Set<String>.from(_rasgos));
                  },
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }

  void _toggleRasgo(String option) {
    const exclusive = <String>{
      ConduceLegalidadPersonaDescriptor.rasgoSinRasgos,
      ConduceLegalidadPersonaDescriptor.rasgoNoApreciable,
    };

    if (exclusive.contains(option)) {
      _rasgos
        ..clear()
        ..add(option);
      return;
    }

    _rasgos.removeAll(exclusive);
    if (!_rasgos.add(option)) {
      _rasgos.remove(option);
    }
  }

  Widget _descripcionPreview() {
    final descripcion = _descripcionPersona() ?? 'Descripcion pendiente.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Descripcion generada',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(descripcion),
        ],
      ),
    );
  }

  String? _licenciaWarningText() {
    final estado = _estadoLicenciaCtrl.text.trim().toUpperCase();
    final suspendidaOCancelada =
        estado.contains('SUSPEND') || estado.contains('CANCEL');
    if (suspendidaOCancelada) {
      return 'Licencia suspendida o cancelada: registra el motivo de corralon Art. 328 fr. II en el vehiculo y no permitas que continue conduciendo.';
    }

    final estadoNoVigente =
        estado.contains('NO VIGENTE') ||
        estado.contains('VENCID') ||
        estado.contains('EXPIR') ||
        estado.contains('NO VALID') ||
        estado.contains('NO VALIDA');
    if (estadoNoVigente) {
      return 'Licencia no vigente: no permitas que continue conduciendo; debe presentarse una persona con licencia vigente.';
    }

    if (!_permanente && _vigencia != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final vigencia = DateTime(
        _vigencia!.year,
        _vigencia!.month,
        _vigencia!.day,
      );
      if (vigencia.isBefore(today)) {
        return 'Licencia vencida: no permitas que continue conduciendo; debe presentarse una persona con licencia vigente.';
      }
    }

    return null;
  }

  Widget _text(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        inputFormatters: formatters,
        textCapitalization: TextCapitalization.words,
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(icon),
          alignLabelWithHint: maxLines > 1,
        ),
        validator: validator,
      ),
    );
  }
}

class _FolioReservationPanel extends StatelessWidget {
  final String? folio;
  final bool loading;
  final VoidCallback onRetry;

  const _FolioReservationPanel({
    required this.folio,
    required this.loading,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final assigned = (folio ?? '').trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: assigned.isNotEmpty
            ? const Color(0xFFECFDF5)
            : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: assigned.isNotEmpty
              ? const Color(0xFF10B981)
              : const Color(0xFFF59E0B),
        ),
      ),
      child: Row(
        children: [
          Icon(
            assigned.isNotEmpty
                ? Icons.confirmation_number_outlined
                : Icons.sync_problem_outlined,
            color: assigned.isNotEmpty
                ? const Color(0xFF047857)
                : const Color(0xFF92400E),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FOLIO DE ESTA CAPTURA',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  assigned.isNotEmpty
                      ? assigned
                      : loading
                      ? 'Reservando folio…'
                      : 'Sin conexión: toca para reintentar',
                  style: TextStyle(
                    fontSize: assigned.isNotEmpty ? 24 : 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (assigned.isNotEmpty)
                  const Text('Este mismo folio saldrá en la boleta y el IPH.'),
              ],
            ),
          ),
          if (loading)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (assigned.isEmpty)
            IconButton(
              tooltip: 'Reintentar folio',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
    );
  }
}

class _FormSectionLabel extends StatelessWidget {
  final String text;

  const _FormSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900)),
    );
  }
}

class _LicenciaScannerScreen extends StatefulWidget {
  const _LicenciaScannerScreen();

  @override
  State<_LicenciaScannerScreen> createState() => _LicenciaScannerScreenState();
}

class _LicenciaScannerScreenState extends State<_LicenciaScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
    autoZoom: true,
  );

  bool _handled = false;

  void _handleDetect(BarcodeCapture capture) {
    if (_handled) return;

    for (final barcode in capture.barcodes) {
      final raw = LicenciaBarcodePayload.fromBarcode(barcode)?.trim() ?? '';
      if (raw.isEmpty) continue;

      _handled = true;
      unawaited(_controller.stop());
      if (!mounted) return;
      Navigator.pop(context, raw);
      return;
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Escanear licencia'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Linterna',
            icon: const Icon(Icons.flashlight_on),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Cambiar camara',
            icon: const Icon(Icons.cameraswitch),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _handleDetect,
            errorBuilder: (context, error) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No se pudo iniciar la camara.\n\n$error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              );
            },
          ),
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: Colors.black.withValues(alpha: 0.72),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: const Text(
                'Apunta al QR de la licencia. Se llenaran los campos reconocibles.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final Widget trailing;

  const _SectionTitle({required this.title, required this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
        ),
        trailing,
      ],
    );
  }
}

class _FundamentoPickerFormField extends FormField<ConduceLegalidadFundamento> {
  _FundamentoPickerFormField({
    super.key,
    required ConduceLegalidadFundamento? value,
    required List<ConduceLegalidadFundamento> opciones,
    required bool enabled,
    required String label,
    required String helper,
    String Function(ConduceLegalidadFundamento)? groupBuilder,
    required ValueChanged<ConduceLegalidadFundamento?> onChanged,
    required FormFieldValidator<ConduceLegalidadFundamento> validator,
  }) : super(
         initialValue: value,
         validator: validator,
         builder: (state) {
           Future<void> select() async {
             if (!enabled) return;
             final selected =
                 await showModalBottomSheet<ConduceLegalidadFundamento>(
                   context: state.context,
                   isScrollControlled: true,
                   useSafeArea: true,
                   builder: (_) => _FundamentoPickerSheet(
                     opciones: opciones,
                     seleccionado: state.value,
                     groupBuilder: groupBuilder,
                   ),
                 );
             if (selected == null) return;
             state.didChange(selected);
             onChanged(selected);
           }

           return InkWell(
             onTap: enabled ? select : null,
             borderRadius: BorderRadius.circular(4),
             child: InputDecorator(
               // El campo siempre muestra contenido: la selección actual o el
               // llamado a buscar. Mantenerlo como no vacío evita que la
               // etiqueta se dibuje encima de ese texto.
               isEmpty: false,
               decoration: InputDecoration(
                 labelText: label,
                 floatingLabelBehavior: FloatingLabelBehavior.always,
                 helperText: helper,
                 errorText: state.errorText,
                 border: const OutlineInputBorder(),
                 prefixIcon: const Icon(Icons.gavel_outlined),
                 suffixIcon: const Icon(Icons.search),
                 enabled: enabled,
               ),
               child: Text(
                 state.value?.display ?? 'Toca para buscar y seleccionar',
                 maxLines: 3,
                 overflow: TextOverflow.ellipsis,
                 style: state.value == null
                     ? TextStyle(color: Colors.grey.shade700)
                     : null,
               ),
             ),
           );
         },
       );
}

class _FundamentoPickerSheet extends StatefulWidget {
  final List<ConduceLegalidadFundamento> opciones;
  final ConduceLegalidadFundamento? seleccionado;
  final String Function(ConduceLegalidadFundamento)? groupBuilder;

  const _FundamentoPickerSheet({
    required this.opciones,
    required this.seleccionado,
    this.groupBuilder,
  });

  @override
  State<_FundamentoPickerSheet> createState() => _FundamentoPickerSheetState();
}

class _FundamentoPickerSheetState extends State<_FundamentoPickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_actualizarBusqueda);
  }

  void _actualizarBusqueda() {
    _actualizarBusquedaDesdeTexto(_searchCtrl.text);
  }

  void _actualizarBusquedaDesdeTexto(String value) {
    if (!mounted || value == _query) return;
    setState(() => _query = value);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_actualizarBusqueda);
    _searchCtrl.dispose();
    super.dispose();
  }

  String _normalize(String value) {
    var text = value.toUpperCase().trim();
    text = text
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('Ü', 'U')
        .replaceAll('Ñ', 'N');
    return text.replaceAll(RegExp(r'[^A-Z0-9]+'), ' ').trim();
  }

  List<ConduceLegalidadFundamento> get _filtered {
    final query = _normalize(_query);
    if (query.isEmpty) return widget.opciones;

    final tokens = query.split(' ');
    return widget.opciones.where((item) {
      final text = _normalize(
        <String?>[
          item.display,
          item.nombre,
          item.codigo,
          item.articulo,
          item.fraccion,
          item.inciso,
          item.descripcion,
          item.referenciaLegalCorta,
          item.etiquetaOperativa,
          item.textoOperativo,
          item.ambitoVehiculoTexto,
        ].whereType<String>().join(' '),
      );
      return tokens.every(text.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _filtered;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Buscar fundamento',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                key: const Key('buscar-fundamento'),
                controller: _searchCtrl,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Escribe: licencia, casco, placas, 440…',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: _actualizarBusquedaDesdeTexto,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${results.length} ${results.length == 1 ? 'coincidencia' : 'coincidencias'}',
                  key: const Key('fundamento-resultados'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? const Center(
                      child: Text('No hay fundamentos que coincidan.'),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final item = results[index];
                        final group = widget.groupBuilder?.call(item);
                        final previousGroup = index == 0
                            ? null
                            : widget.groupBuilder?.call(results[index - 1]);
                        final showGroup =
                            group != null &&
                            group.isNotEmpty &&
                            group != previousGroup;
                        final selected =
                            widget.seleccionado?.codigo == item.codigo &&
                            widget.seleccionado?.id == item.id;
                        final reference = <String>[
                          if ((item.articulo ?? '').isNotEmpty)
                            'Art. ${item.articulo}',
                          if ((item.fraccion ?? '').isNotEmpty)
                            'fr. ${item.fraccion}',
                          item.sancionResumen,
                        ].join(' · ');
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (showGroup)
                              Container(
                                color: const Color(0xFFF1F5F9),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  8,
                                ),
                                child: Text(
                                  group,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ListTile(
                              key: Key(
                                'fundamento-opcion-${item.codigo ?? item.id}',
                              ),
                              leading: Icon(
                                selected
                                    ? Icons.check_circle
                                    : Icons.gavel_outlined,
                              ),
                              title: Text(item.display),
                              subtitle: Text(reference),
                              selected: selected,
                              onTap: () => Navigator.pop(context, item),
                            ),
                            const Divider(height: 1),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleTile extends StatelessWidget {
  final ConduceLegalidadVehiculo vehiculo;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const _VehicleTile({
    required this.vehiculo,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final title = [
      vehiculo.marca,
      vehiculo.linea,
      vehiculo.modelo,
    ].whereType<String>().where((v) => v.trim().isNotEmpty).join(' ');

    return _CaptureTile(
      icon: Icons.directions_car,
      title: title.trim().isEmpty ? 'Vehiculo' : title,
      subtitle: [
        vehiculo.placas,
        vehiculo.serie,
        vehiculo.numeroInventario == null
            ? null
            : 'Inventario: ${vehiculo.numeroInventario}',
        vehiculo.grua == null ? null : 'Grua: ${vehiculo.grua}',
        vehiculo.corralon == null ? null : 'Corralon: ${vehiculo.corralon}',
      ].whereType<String>().where((v) => v.trim().isNotEmpty).join(' | '),
      onEdit: onEdit,
      onRemove: onRemove,
    );
  }
}

class _ExistingFotosPanel extends StatelessWidget {
  final List<ConduceLegalidadFoto> fotos;

  const _ExistingFotosPanel({required this.fotos});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: fotos.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.15,
      ),
      itemBuilder: (context, index) {
        final url = fotos[index].previewUrl ?? '';
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            color: Colors.grey.shade100,
            child: SafeNetworkImage(
              url,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return const Center(child: Icon(Icons.broken_image_outlined));
              },
            ),
          ),
        );
      },
    );
  }
}

class _FotosPickerPanel extends StatelessWidget {
  final List<File> fotos;
  final bool saving;
  final String emptyText;
  final VoidCallback onGallery;
  final VoidCallback onCamera;
  final ValueChanged<int> onRemove;

  const _FotosPickerPanel({
    required this.fotos,
    required this.saving,
    required this.emptyText,
    required this.onGallery,
    required this.onCamera,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fotos.isEmpty)
          Container(
            height: 138,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Center(
              child: Text(
                emptyText,
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: fotos.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.15,
            ),
            itemBuilder: (context, index) {
              final foto = fotos[index];
              return Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(foto, fit: BoxFit.cover),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: InkWell(
                      onTap: saving ? null : () => onRemove(index),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .62),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: saving ? null : onGallery,
                icon: const Icon(Icons.photo_library),
                label: const Text('Galeria'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: saving ? null : onCamera,
                icon: const Icon(Icons.camera_alt),
                label: const Text('Camara'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PersonTile extends StatelessWidget {
  final ConduceLegalidadPersona persona;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const _PersonTile({
    required this.persona,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final detalles = <String>[
      if ((persona.edadTexto ?? '').trim().isNotEmpty)
        '${persona.edadTexto} años'
      else if ((persona.edadAproximada ?? '').trim().isNotEmpty)
        persona.edadAproximada!
      else if (persona.edad != null)
        '${persona.edad} anos',
      if ((persona.estadoCivil ?? '').trim().isNotEmpty) persona.estadoCivil!,
      if ((persona.numeroLicencia ?? '').trim().isNotEmpty)
        'Lic. ${persona.numeroLicencia}',
      if ((persona.tipoLicencia ?? '').trim().isNotEmpty) persona.tipoLicencia!,
      if (persona.hasDescripcionFisica) 'Descripcion fisica capturada',
    ];

    return _CaptureTile(
      icon: Icons.badge_outlined,
      title: persona.nombreCompleto ?? 'Persona',
      subtitle: detalles.join(' - '),
      onEdit: onEdit,
      onRemove: onRemove,
    );
  }
}

class _CaptureTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onEdit;
  final VoidCallback onRemove;

  const _CaptureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: subtitle.trim().isEmpty ? null : Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onEdit != null)
              IconButton(
                tooltip: 'Editar',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
            IconButton(
              tooltip: 'Quitar',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline, color: Colors.red),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String text;

  const _EmptyLine({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Text(text, style: TextStyle(color: Colors.grey.shade700)),
    );
  }
}

class _AttentionPanel extends StatelessWidget {
  final String text;

  const _AttentionPanel({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber, color: Color(0xFF92400E)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormErrorPanel extends StatelessWidget {
  final String text;

  const _FormErrorPanel({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDC2626)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB91C1C)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFF7F1D1D),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WarningPanel extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;

  const _WarningPanel({required this.text, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Color(0xFF92400E)),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
          IconButton(
            tooltip: 'Reintentar',
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

void _scrollToFirstFormError(
  GlobalKey<FormState> formKey, {
  ScrollController? fallbackScrollController,
}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = _firstFormValidationError(formKey)?.context;
    if (target == null) {
      if (fallbackScrollController?.hasClients ?? false) {
        unawaited(
          fallbackScrollController!.animateTo(
            fallbackScrollController.position.minScrollExtent,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      return;
    }

    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: 0.12,
    );
  });
}

class _FormValidationError {
  final BuildContext context;
  final String message;

  const _FormValidationError({required this.context, required this.message});
}

_FormValidationError? _firstFormValidationError(GlobalKey<FormState> formKey) {
  final formContext = formKey.currentContext;
  if (formContext == null) return null;

  _FormValidationError? firstError;

  void visit(Element element) {
    if (firstError != null) return;
    if (element is StatefulElement &&
        element.state is FormFieldState<dynamic>) {
      final fieldState = element.state as FormFieldState<dynamic>;
      final errorText = fieldState.errorText?.trim() ?? '';
      if (fieldState.hasError && errorText.isNotEmpty) {
        firstError = _FormValidationError(context: element, message: errorText);
        return;
      }
    }
    element.visitChildren(visit);
  }

  final element = formContext;
  if (element is Element) visit(element);
  return firstError;
}

class _ModalHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const _ModalHeader({required this.title, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ),
        IconButton(
          tooltip: 'Cerrar',
          onPressed: onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }
}

String? _empty(String? value) {
  final text = (value ?? '').trim();
  return text.isEmpty ? null : text;
}

String _date(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
