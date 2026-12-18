import 'package:material_ui/material_ui.dart';

import '../../../core/vehiculos/estados_republica.dart';
import '../../../core/vehiculos/marcas_vehiculo.dart';
import '../../../core/vehiculos/vehiculo_taxonomia.dart';
import '../../../models/actividad.dart';
import '../../../services/gruas_catalog_service.dart';
import '../../../services/vehiculo_form_service.dart';
import '../../../widgets/antecedente_highlight_tile.dart';
import '../../../widgets/marca_vehiculo_dropdown.dart';
import '../../../widgets/tarjeta_circulacion_scanner_screen.dart';

Future<ActividadVehiculo?> showActividadVehiculoModal(
  BuildContext context, {
  ActividadVehiculo? initialVehiculo,
}) {
  return showModalBottomSheet<ActividadVehiculo>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ActividadVehiculoModal(initialVehiculo: initialVehiculo),
  );
}

class _ActividadVehiculoModal extends StatefulWidget {
  final ActividadVehiculo? initialVehiculo;

  const _ActividadVehiculoModal({this.initialVehiculo});

  @override
  State<_ActividadVehiculoModal> createState() =>
      _ActividadVehiculoModalState();
}

class _ActividadVehiculoModalState extends State<_ActividadVehiculoModal> {
  final _formKey = GlobalKey<FormState>();

  final _marcaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _lineaCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _placasCtrl = TextEditingController();
  final _serieCtrl = TextEditingController();
  final _capacidadCtrl = TextEditingController(text: '0');
  final _tarjetaCtrl = TextEditingController();
  final _aseguradoraCtrl = TextEditingController();
  final _montoDanosCtrl = TextEditingController(text: '0');
  final _partesDanadasCtrl = TextEditingController();

  String? _tipoGeneral;
  String? _carroceria;
  String? _estadoPlacas;
  String? _tipoServicio = 'PARTICULAR';
  bool _antecedenteVehiculo = false;
  bool _cargandoGruas = true;
  String? _gruasError;
  List<Map<String, dynamic>> _gruas = const <Map<String, dynamic>>[];
  int? _gruaIdSeleccionada;
  int? _corralonGruaIdSeleccionada;
  bool _gruaSelectionChanged = false;
  bool _corralonSelectionChanged = false;

  @override
  void initState() {
    super.initState();
    _cargarVehiculoInicial();
    _cargarGruas();
  }

  void _cargarVehiculoInicial() {
    final vehiculo = widget.initialVehiculo;
    if (vehiculo == null) return;

    _tipoGeneral = _tipoGeneralInicial(vehiculo);
    _carroceria = _carroceriaInicial(_tipoGeneral, vehiculo.tipo);
    _marcaCtrl.text = vehiculo.marca;
    _modeloCtrl.text = vehiculo.modelo ?? '';
    _lineaCtrl.text = vehiculo.linea;
    _colorCtrl.text = vehiculo.color;
    _placasCtrl.text = vehiculo.placas ?? '';
    _serieCtrl.text = vehiculo.serie ?? '';
    _capacidadCtrl.text = vehiculo.capacidadPersonas.toString();
    _tarjetaCtrl.text = vehiculo.tarjetaCirculacionNombre ?? '';
    _aseguradoraCtrl.text = vehiculo.aseguradora ?? '';
    _montoDanosCtrl.text = (vehiculo.montoDanos ?? 0).toString();
    _partesDanadasCtrl.text = vehiculo.partesDanadas ?? '';
    _estadoPlacas = VehiculoFormService.normalizeEstadoPlacas(
      vehiculo.estadoPlacas,
    );
    _tipoServicio = VehiculoFormService.tipoServicioPlacaValue(
      vehiculo.tipoServicio,
    );
    _antecedenteVehiculo = vehiculo.antecedenteVehiculo;
    _gruaIdSeleccionada = vehiculo.gruaId;
    _corralonGruaIdSeleccionada = vehiculo.corralonId;
  }

  String? _tipoGeneralInicial(ActividadVehiculo vehiculo) {
    final tipoGuardado = vehiculo.tipoGeneral?.trim().toLowerCase();
    if (VehiculoTaxonomia.esTipoGeneral(tipoGuardado)) return tipoGuardado;

    final carroceria = vehiculo.tipo.trim();
    for (final entry in VehiculoTaxonomia.carrocerias.entries) {
      if (entry.value.any(
        (item) => item.toLowerCase() == carroceria.toLowerCase(),
      )) {
        return entry.key;
      }
    }
    return null;
  }

  String? _carroceriaInicial(String? tipoGeneral, String value) {
    final actual = value.trim();
    for (final item in VehiculoTaxonomia.carroceriasDeTipoGeneral(
      tipoGeneral,
    )) {
      if (item.toLowerCase() == actual.toLowerCase()) return item;
    }
    return null;
  }

  @override
  void dispose() {
    _marcaCtrl.dispose();
    _modeloCtrl.dispose();
    _lineaCtrl.dispose();
    _colorCtrl.dispose();
    _placasCtrl.dispose();
    _serieCtrl.dispose();
    _capacidadCtrl.dispose();
    _tarjetaCtrl.dispose();
    _aseguradoraCtrl.dispose();
    _montoDanosCtrl.dispose();
    _partesDanadasCtrl.dispose();
    super.dispose();
  }

  String _t(TextEditingController c) => c.text.trim();

  String? _nullIfEmpty(String value) {
    final clean = value.trim();
    return clean.isEmpty ? null : clean;
  }

  String _marcaParaGuardar() {
    return MarcasVehiculo.valueFromAny(
          _t(_marcaCtrl),
          tipoGeneral: _tipoGeneral,
          carroceria: _carroceria,
        ) ??
        _t(_marcaCtrl);
  }

  void _syncMarcaConTipoYCarroceria() {
    final value = MarcasVehiculo.valueFromAny(
      _marcaCtrl.text,
      tipoGeneral: _tipoGeneral,
      carroceria: _carroceria,
    );
    _marcaCtrl.text = value ?? '';
  }

  InputDecoration _dec(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      border: const OutlineInputBorder(),
    );
  }

  String? _requiredSelect(String? value) {
    return (value ?? '').trim().isEmpty ? 'Requerido' : null;
  }

  String? _optionalLongText(String? value, String label) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    if (text.length > 10000) return '$label: máximo 10000 caracteres';
    return null;
  }

  Future<void> _cargarGruas() async {
    setState(() {
      _cargandoGruas = true;
      _gruasError = null;
    });

    try {
      final gruas = await GruasCatalogService.fetchVisibleGruas();
      if (!mounted) return;
      setState(() {
        _gruas = gruas;
        _gruaIdSeleccionada ??= _buscarGruaPorNombre(
          widget.initialVehiculo?.grua,
        );
        _corralonGruaIdSeleccionada ??= _buscarGruaPorNombre(
          widget.initialVehiculo?.corralon,
        );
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
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _gruasError = e.toString();
        _cargandoGruas = false;
      });
    }
  }

  int? _buscarGruaPorNombre(String? nombre) {
    final buscado = (nombre ?? '').trim().toLowerCase();
    if (buscado.isEmpty) return null;
    for (final grua in _gruas) {
      if (GruasCatalogService.displayName(grua).trim().toLowerCase() ==
          buscado) {
        return GruasCatalogService.idOf(grua);
      }
    }
    return null;
  }

  Future<void> _scanTarjetaCirculacion() async {
    final raw = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const TarjetaCirculacionScannerScreen(),
      ),
    );
    final text = raw?.trim() ?? '';
    if (text.isEmpty || !mounted) return;

    final parsed = VehiculoFormService.parseTarjetaCirculacionQr(text);
    final applied = _applyTarjetaCirculacionData(parsed);

    if (!mounted) return;
    if (applied > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Se llenaron $applied campos desde el QR.')),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('QR leído'),
        content: const Text(
          'No pude identificar campos del vehículo en este QR. Puedes capturar manualmente o compartirnos un ejemplo del texto crudo para ajustar el lector.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  int _applyTarjetaCirculacionData(VehiculoQrData parsed) {
    var applied = 0;

    bool setText(TextEditingController controller, String? value) {
      final cleaned = (value ?? '').trim();
      if (cleaned.isEmpty || controller.text.trim() == cleaned) return false;
      controller.text = cleaned;
      return true;
    }

    setState(() {
      if (setText(_lineaCtrl, parsed.linea)) applied += 1;
      if (setText(_modeloCtrl, parsed.modelo)) applied += 1;
      if (setText(_colorCtrl, parsed.color)) applied += 1;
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
      if (setText(_tarjetaCtrl, parsed.tarjetaCirculacionNombre)) {
        applied += 1;
      }

      final tipoServicio = VehiculoFormService.normalizeTipoServicioPlaca(
        parsed.tipoServicio,
      );
      if ((tipoServicio ?? '').trim().isNotEmpty &&
          _tipoServicio != tipoServicio) {
        _tipoServicio = tipoServicio;
        applied += 1;
      }

      final estado = parsed.estadoPlacas;
      if ((estado ?? '').trim().isNotEmpty && _estadoPlacas != estado) {
        _estadoPlacas = estado;
        applied += 1;
      }

      final tipoGeneral = parsed.tipoGeneral;
      if (_isTipoGeneralDisponible(tipoGeneral) &&
          _tipoGeneral != tipoGeneral) {
        _tipoGeneral = tipoGeneral;
        _carroceria = null;
        applied += 1;
      }

      final carroceria = parsed.tipoCarroceria;
      if (_isCarroceriaDisponible(_tipoGeneral, carroceria) &&
          _carroceria != carroceria) {
        _carroceria = carroceria;
        applied += 1;
      }

      final hasShape =
          (_tipoGeneral ?? '').trim().isNotEmpty &&
          (_carroceria ?? '').trim().isNotEmpty;
      final marca = hasShape
          ? MarcasVehiculo.valueFromAny(
              parsed.marca,
              tipoGeneral: _tipoGeneral,
              carroceria: _carroceria,
            )
          : MarcasVehiculo.normalize(parsed.marca);
      if (setText(_marcaCtrl, marca)) applied += 1;
    });

    return applied;
  }

  bool _isTipoGeneralDisponible(String? value) {
    final current = (value ?? '').trim();
    if (current.isEmpty) return false;
    return VehiculoTaxonomia.tiposGenerales.any(
      (item) => item['value'] == current,
    );
  }

  bool _isCarroceriaDisponible(String? tipoGeneral, String? carroceria) {
    final current = (carroceria ?? '').trim();
    if (current.isEmpty) return false;
    return VehiculoTaxonomia.carroceriasDeTipoGeneral(
      tipoGeneral,
    ).contains(current);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final placasClean = VehiculoFormService.normalizePlacas(_t(_placasCtrl));
    final estadoClean = VehiculoFormService.normalizeEstadoPlacas(
      _estadoPlacas,
    );
    final serieClean = VehiculoFormService.normalizeSerie(_t(_serieCtrl));
    final capacidad = int.tryParse(_t(_capacidadCtrl)) ?? 0;
    final marca = _marcaParaGuardar();
    final montoDanos = double.tryParse(_t(_montoDanosCtrl));
    final gruaNombre = GruasCatalogService.findNameById(
      _gruas,
      _gruaIdSeleccionada,
    );
    final corralonNombre = GruasCatalogService.findNameById(
      _gruas,
      _corralonGruaIdSeleccionada,
    );
    final gruaParaGuardar = _gruaIdSeleccionada != null
        ? gruaNombre
        : _gruaSelectionChanged
        ? null
        : widget.initialVehiculo?.grua;
    final corralonParaGuardar = _corralonGruaIdSeleccionada != null
        ? corralonNombre
        : _corralonSelectionChanged
        ? null
        : widget.initialVehiculo?.corralon;

    Navigator.pop(
      context,
      ActividadVehiculo(
        id: widget.initialVehiculo?.id,
        clientUuid: widget.initialVehiculo?.clientUuid,
        marca: marca,
        modelo: _nullIfEmpty(_t(_modeloCtrl)),
        tipoGeneral: _tipoGeneral,
        tipo: _carroceria ?? '',
        linea: _t(_lineaCtrl),
        color: _t(_colorCtrl),
        placas: placasClean.isEmpty ? null : placasClean,
        estadoPlacas: placasClean.isEmpty ? null : estadoClean,
        serie: serieClean,
        capacidadPersonas: capacidad,
        tipoServicio: VehiculoFormService.tipoServicioPlacaValue(_tipoServicio),
        tarjetaCirculacionNombre: _nullIfEmpty(_t(_tarjetaCtrl)),
        gruaId: _gruaIdSeleccionada,
        grua: _nullIfEmpty(gruaParaGuardar ?? ''),
        corralonId: _corralonGruaIdSeleccionada,
        corralon: _nullIfEmpty(corralonParaGuardar ?? ''),
        aseguradora: _nullIfEmpty(_t(_aseguradoraCtrl)),
        antecedenteVehiculo: _antecedenteVehiculo,
        montoDanos: montoDanos ?? 0,
        partesDanadas: _nullIfEmpty(_t(_partesDanadasCtrl)),
      ),
    );
  }

  Widget _gruasSelector({
    required String label,
    required String emptyLabel,
    required IconData icon,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    if (_cargandoGruas) {
      return const ListTile(
        contentPadding: EdgeInsets.zero,
        leading: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Cargando grúas...'),
      );
    }

    if (_gruasError != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: .06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.withValues(alpha: .18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'No se pudieron cargar grúas.',
              style: TextStyle(
                color: Colors.red.shade700,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _cargarGruas,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    return DropdownButtonFormField<int?>(
      initialValue: value,
      isExpanded: true,
      decoration: _dec(label, icon: icon),
      items: [
        DropdownMenuItem<int?>(value: null, child: Text(emptyLabel)),
        ..._gruas.map((grua) {
          final id = GruasCatalogService.idOf(grua);
          return DropdownMenuItem<int?>(
            value: id,
            child: Text(
              GruasCatalogService.displayName(grua),
              overflow: TextOverflow.ellipsis,
            ),
          );
        }),
      ],
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final carrocerias = VehiculoTaxonomia.carroceriasDeTipoGeneral(
      _tipoGeneral,
    );
    final tienePlacas = _t(_placasCtrl).isNotEmpty;

    if (!tienePlacas && _estadoPlacas != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _estadoPlacas = null);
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
          child: ListView(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.initialVehiculo == null
                              ? 'Agregar vehículo'
                              : 'Editar vehículo',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text('Solo datos del vehículo.'),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _scanTarjetaCirculacion,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Escanear tarjeta de circulación'),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _tipoGeneral,
                decoration: _dec(
                  'Tipo de vehículo *',
                  icon: Icons.directions_car,
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Text('-- Seleccione --'),
                  ),
                  ...VehiculoTaxonomia.tiposGenerales.map((item) {
                    return DropdownMenuItem<String>(
                      value: item['value'],
                      child: Text(item['label'] ?? ''),
                    );
                  }),
                ],
                onChanged: (value) {
                  setState(() {
                    _tipoGeneral = value;
                    _carroceria = null;
                    _syncMarcaConTipoYCarroceria();
                  });
                },
                validator: _requiredSelect,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _carroceria,
                decoration: _dec('Carrocería *', icon: Icons.merge_type),
                items: carrocerias.isEmpty
                    ? const [
                        DropdownMenuItem<String>(
                          value: null,
                          child: Text('-- Seleccione un tipo primero --'),
                        ),
                      ]
                    : [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('-- Seleccione --'),
                        ),
                        ...carrocerias.map(
                          (item) => DropdownMenuItem<String>(
                            value: item,
                            child: Text(item),
                          ),
                        ),
                      ],
                onChanged: carrocerias.isEmpty
                    ? null
                    : (value) => setState(() {
                        _carroceria = value;
                        _syncMarcaConTipoYCarroceria();
                      }),
                validator: (value) {
                  if ((_tipoGeneral ?? '').trim().isEmpty) return null;
                  return _requiredSelect(value);
                },
              ),
              const SizedBox(height: 10),
              MarcaVehiculoDropdown(
                controller: _marcaCtrl,
                tipoGeneral: _tipoGeneral,
                carroceria: _carroceria,
                decoration: _dec('Marca *', icon: Icons.local_offer),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _lineaCtrl,
                decoration: _dec('Línea *', icon: Icons.text_fields),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => VehiculoFormService.validateRequiredText(
                  v,
                  max: 50,
                  label: 'Línea',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _modeloCtrl,
                decoration: _dec('Modelo', icon: Icons.calendar_month),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => VehiculoFormService.validateOptionalText(
                  v,
                  max: 10,
                  label: 'Modelo',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _colorCtrl,
                decoration: _dec('Color *', icon: Icons.color_lens),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => VehiculoFormService.validateRequiredText(
                  v,
                  max: 30,
                  label: 'Color',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _placasCtrl,
                decoration: _dec('Placas', icon: Icons.credit_card),
                textCapitalization: TextCapitalization.characters,
                validator: VehiculoFormService.validatePlacas,
                onChanged: (_) => setState(() {}),
              ),
              if (tienePlacas) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _estadoPlacas,
                  decoration: _dec('Estado de placas *', icon: Icons.map),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('-- Seleccione --'),
                    ),
                    ...EstadosRepublica.estados.map((item) {
                      return DropdownMenuItem<String>(
                        value: item['value'],
                        child: Text(item['label'] ?? ''),
                      );
                    }),
                  ],
                  onChanged: (value) => setState(() => _estadoPlacas = value),
                  validator: (value) {
                    if (!tienePlacas) return null;
                    return _requiredSelect(value);
                  },
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _serieCtrl,
                decoration: _dec('Serie', icon: Icons.confirmation_number),
                textCapitalization: TextCapitalization.characters,
                validator: VehiculoFormService.validateSerie,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _capacidadCtrl,
                keyboardType: TextInputType.number,
                decoration: _dec('Capacidad de personas *', icon: Icons.people),
                validator: VehiculoFormService.validateCapacidad,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: VehiculoFormService.tipoServicioPlacaValue(
                  _tipoServicio,
                ),
                decoration: _dec(
                  'Tipo de servicio de placa *',
                  icon: Icons.miscellaneous_services,
                ),
                items: VehiculoFormService.tiposServicioPlaca
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _tipoServicio = value),
                validator: VehiculoFormService.validateTipoServicioPlaca,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _tarjetaCtrl,
                decoration: _dec('Tarjeta de circulación', icon: Icons.badge),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => VehiculoFormService.validateOptionalText(
                  v,
                  max: 60,
                  label: 'Tarjeta de circulación',
                ),
              ),
              const SizedBox(height: 10),
              _gruasSelector(
                label: 'Grúa (empresa)',
                emptyLabel: 'SIN GRÚA / N/A',
                icon: Icons.local_shipping,
                value:
                    GruasCatalogService.containsId(_gruas, _gruaIdSeleccionada)
                    ? _gruaIdSeleccionada
                    : null,
                onChanged: (value) => setState(() {
                  _gruaIdSeleccionada = value;
                  _gruaSelectionChanged = true;
                }),
              ),
              const SizedBox(height: 10),
              _gruasSelector(
                label: 'Corralón (empresa)',
                emptyLabel: 'SIN CORRALÓN / N/A',
                icon: Icons.warehouse,
                value:
                    GruasCatalogService.containsId(
                      _gruas,
                      _corralonGruaIdSeleccionada,
                    )
                    ? _corralonGruaIdSeleccionada
                    : null,
                onChanged: (value) => setState(() {
                  _corralonGruaIdSeleccionada = value;
                  _corralonSelectionChanged = true;
                }),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _aseguradoraCtrl,
                decoration: _dec('Aseguradora', icon: Icons.security),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => VehiculoFormService.validateOptionalText(
                  v,
                  max: 100,
                  label: 'Aseguradora',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _montoDanosCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _dec('Monto de daños', icon: Icons.attach_money),
                validator: (v) =>
                    VehiculoFormService.validateMonto(v, required: false),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _partesDanadasCtrl,
                maxLines: 3,
                decoration: _dec('Partes dañadas', icon: Icons.car_crash),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => _optionalLongText(v, 'Partes dañadas'),
              ),
              const SizedBox(height: 6),
              AntecedenteHighlightTile(
                title: 'Antecedente del vehículo',
                value: _antecedenteVehiculo,
                onChanged: (value) =>
                    setState(() => _antecedenteVehiculo = value),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _submit,
                icon: Icon(
                  widget.initialVehiculo == null ? Icons.add : Icons.save,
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
      ),
    );
  }
}

class ActividadVehiculoCard extends StatelessWidget {
  final ActividadVehiculo vehiculo;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  const ActividadVehiculoCard({
    super.key,
    required this.vehiculo,
    this.onEdit,
    this.onRemove,
  });

  String _text(String? value, [String fallback = '—']) {
    final clean = (value ?? '').trim();
    return clean.isEmpty ? fallback : clean;
  }

  @override
  Widget build(BuildContext context) {
    final title = [
      vehiculo.marca,
      vehiculo.linea,
    ].where((item) => item.trim().isNotEmpty).join(' ');
    final placas = _text(vehiculo.placas, 'SIN PLACAS');
    final monto = vehiculo.montoDanos == null
        ? '—'
        : '\$${vehiculo.montoDanos!.toStringAsFixed(2)}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.trim().isEmpty ? 'Vehículo' : title,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vehiculo.modelo == null
                          ? 'Modelo no especificado'
                          : 'Modelo ${vehiculo.modelo}',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ],
                ),
              ),
              if (onEdit != null || onRemove != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onEdit != null)
                      IconButton(
                        tooltip: 'Editar vehículo',
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    if (onRemove != null)
                      IconButton(
                        tooltip: 'Quitar',
                        onPressed: onRemove,
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(Icons.credit_card, placas),
              _chip(Icons.directions_car, _text(vehiculo.tipo, 'Tipo N/D')),
              _chip(Icons.color_lens, _text(vehiculo.color, 'Color N/D')),
              _chip(Icons.people, vehiculo.capacidadPersonas.toString()),
              _chip(Icons.miscellaneous_services, _text(vehiculo.tipoServicio)),
            ],
          ),
          const SizedBox(height: 10),
          _mini('Serie', _text(vehiculo.serie)),
          _mini('Grúa', _text(vehiculo.grua)),
          _mini('Corralón', _text(vehiculo.corralon)),
          _mini('Aseguradora', _text(vehiculo.aseguradora)),
          _mini('Daños', monto),
          if ((vehiculo.partesDanadas ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Partes dañadas',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(vehiculo.partesDanadas!.trim()),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Chip(
              label: Text(
                vehiculo.antecedenteVehiculo
                    ? 'Antecedente: SÍ'
                    : 'Antecedente: NO',
              ),
              backgroundColor: vehiculo.antecedenteVehiculo
                  ? Colors.red.withValues(alpha: .12)
                  : Colors.green.withValues(alpha: .12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label) {
    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _mini(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
