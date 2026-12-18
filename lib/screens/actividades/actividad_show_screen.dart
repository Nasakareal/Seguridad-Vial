import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../models/actividad.dart';
import '../../services/actividad_share_service.dart';
import '../../services/actividades_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/photo_viewer.dart';
import '../../widgets/safe_network_image.dart';
import 'actividad_ui_labels.dart';
import 'actividad_corralon_ticket_screen.dart';
import 'widgets/actividad_vehiculo_modal.dart';

class ActividadShowScreen extends StatefulWidget {
  const ActividadShowScreen({super.key});

  @override
  State<ActividadShowScreen> createState() => _ActividadShowScreenState();
}

class _ActividadShowScreenState extends State<ActividadShowScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _sharing = false;
  String? _error;
  Actividad? _actividad;
  bool _bootstrapped = false;
  bool _isFomentoUser = false;
  bool _canCreatePuesta = false;

  int? _idFromArgs() {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final v = args['actividad_id'] ?? args['id'];
      if (v is int) return v;
      return int.tryParse(v?.toString() ?? '');
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootstrapped) return;
    _bootstrapped = true;
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      await ActividadShareService.onAppResumed();
    }
  }

  Future<void> _load() async {
    final id = _idFromArgs();
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'Falta actividad_id';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      var isFomentoUser = false;
      var canCreatePuesta = false;
      try {
        isFomentoUser = await AuthService.isFomentoCulturaVialUser();
      } catch (_) {}
      try {
        canCreatePuesta = await AuthService.can('crear puestas a disposicion');
      } catch (_) {}
      final a = await ActividadesService.fetchShow(id);
      if (!mounted) return;
      setState(() {
        _actividad = a;
        _isFomentoUser = isFomentoUser;
        _canCreatePuesta = canCreatePuesta;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final message = ActividadesService.cleanExceptionMessage(e);
      setState(() {
        _error = 'No se pudo cargar.\n$message';
        _loading = false;
      });
    }
  }

  Future<void> _shareWhatsapp() async {
    final a = _actividad;
    if (a == null || _sharing) return;

    setState(() => _sharing = true);
    try {
      await ActividadShareService.compartirEnWhatsapp(
        actividadId: a.id,
        actividad: a,
      );
    } catch (e) {
      if (!mounted) return;
      final message = ActividadesService.cleanExceptionMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo compartir.\n$message')),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _edit() async {
    final a = _actividad;
    if (a == null) return;

    final changed = await Navigator.pushNamed(
      context,
      AppRoutes.actividadesEdit,
      arguments: {'actividad_id': a.id},
    );

    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _openConduceLegalidadTicket() async {
    final a = _actividad;
    final operativoId = a?.conduceLegalidadOperativoId;
    final capturaId = a?.conduceLegalidadCapturaId;
    if (operativoId == null || capturaId == null) return;

    await Navigator.pushNamed(
      context,
      AppRoutes.conduceLegalidadBoleta,
      arguments: {'operativoId': operativoId, 'capturaId': capturaId},
    );
  }

  Future<void> _openCorralonTicket() async {
    final actividad = _actividad;
    if (actividad == null) return;
    if (actividad.infraccionesActividad.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Esta actividad todavía no tiene una infracción guardada. Edítala para capturar el fundamento antes de imprimir.',
          ),
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActividadCorralonTicketScreen(actividad: actividad),
      ),
    );
  }

  Future<void> _openPuestaDisposicion() async {
    final a = _actividad;
    if (a == null) return;

    final puestaId = a.puestaDisposicionId ?? 0;
    if (puestaId > 0) {
      await Navigator.pushNamed(
        context,
        AppRoutes.puestasDisposicionShow,
        arguments: {'puesta_disposicion_id': puestaId},
      );
      return;
    }

    final created = await Navigator.pushNamed(
      context,
      AppRoutes.puestasDisposicionCreate,
      arguments: {
        'actividad_id': a.id,
        'vehiculos_actividad': a.vehiculos
            .map((vehiculo) => vehiculo.toJson())
            .toList(),
        'vehiculos_mp': a.vehiculos.length,
        'prefill': {
          'motivo': _motivoPuesta(a),
          'lugar': [
            a.lugar?.trim() ?? '',
            a.municipio?.trim() ?? '',
          ].where((part) => part.isNotEmpty).join(', '),
          'policia': a.nombre,
          'fecha': a.fecha ?? '',
          'hora': a.hora ?? '',
        },
      },
    );

    if (created == true && mounted) {
      await _load();
    }
  }

  String _motivoPuesta(Actividad actividad) {
    if (actividad.vehiculos.any((vehiculo) => vehiculo.antecedenteVehiculo)) {
      return 'VEHICULO CON REPORTE DE ROBO';
    }

    final motivo = (actividad.motivo ?? '').trim();
    if (motivo.isNotEmpty) return motivo;
    return actividad.subcategoria?.nombre.trim() ?? '';
  }

  String _displayDate(String? value) =>
      (value ?? '').trim().isEmpty ? '—' : value!.trim();

  String _displayText(String? value) {
    final text = (value ?? '').trim();
    return text.isEmpty ? '—' : text;
  }

  String _displayKm(double? value) {
    if (value == null) return '—';
    if (!value.isFinite) return '—';
    return '${value.toStringAsFixed(2)} km';
  }

  String _normalizeForMatch(String? value) {
    return (value ?? '')
        .toUpperCase()
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('Ñ', 'N')
        .trim();
  }

  bool _isDelegacionesActivity(Actividad a) {
    final unidad = _normalizeForMatch(a.unidad?.nombre);
    if (unidad.contains('DELEGACIONES')) {
      return true;
    }

    final delegacion = a.delegacion;
    final delegacionName = _normalizeForMatch(delegacion?.nombre);
    return delegacion != null &&
        (delegacion.id > 0 || delegacionName.isNotEmpty);
  }

  bool _isAlCorralon(Actividad a) {
    return ActividadesService.isAlCorralonActivity(
      categoria: a.categoria?.nombre,
      subcategoria: a.subcategoria?.nombre,
    );
  }

  Widget _photoCarousel(Actividad a) {
    final photos = a.allPhotoPaths;
    if (photos.isEmpty) {
      return const Text('Sin foto.');
    }

    return SizedBox(
      height: 220,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final url = ActividadesService.toPublicUrl(photos[index]);
          return ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: InkWell(
                onTap: () => showPhotoViewer(
                  context: context,
                  title: 'Foto de actividad ${index + 1}',
                  photoUrl: url,
                ),
                child: SafeNetworkImage(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 260,
                    color: Colors.grey.shade200,
                    child: const Center(
                      child: Text('No se pudo cargar la imagen.'),
                    ),
                  ),
                  loadingBuilder: (context, progress) {
                    return Container(
                      width: 260,
                      color: Colors.grey.shade200,
                      alignment: Alignment.center,
                      child: const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sectionText(String title, String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: Colors.blue.shade900,
            ),
          ),
          const SizedBox(height: 6),
          Text(text),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _actividad;
    final isDelegaciones = a != null && _isDelegacionesActivity(a);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.blue,
        title: const Text('Detalle de actividad'),
        actions: [
          if (a?.conduceLegalidadCapturaId != null &&
              a?.conduceLegalidadOperativoId != null)
            IconButton(
              tooltip: 'Imprimir ticket de Conduce con Legalidad',
              onPressed: _openConduceLegalidadTicket,
              icon: const Icon(Icons.print_outlined),
            ),
          if (a != null && _isAlCorralon(a))
            IconButton(
              tooltip: 'Imprimir notificación de infracción',
              onPressed: _openCorralonTicket,
              icon: const Icon(Icons.receipt_long_outlined),
            ),
          if (a != null &&
              (_canCreatePuesta || (a.puestaDisposicionId ?? 0) > 0))
            IconButton(
              tooltip: (a.puestaDisposicionId ?? 0) > 0
                  ? 'Ver puesta a disposición'
                  : 'Crear puesta a disposición',
              onPressed: _openPuestaDisposicion,
              icon: Icon(
                (a.puestaDisposicionId ?? 0) > 0
                    ? Icons.assignment_turned_in_outlined
                    : Icons.assignment_add,
              ),
            ),
          IconButton(
            tooltip: 'Editar',
            onPressed: a == null ? null : _edit,
            icon: const Icon(Icons.edit),
          ),
          IconButton(
            tooltip: 'Compartir por WhatsApp',
            onPressed: _sharing ? null : _shareWhatsapp,
            icon: _sharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.share),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 30),
                  child: Center(child: Text(_error!)),
                )
              else if (a == null)
                const Padding(
                  padding: EdgeInsets.only(top: 30),
                  child: Center(child: Text('Sin datos.')),
                )
              else ...[
                _card(
                  title: 'Resumen',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _kv('ID', '#${a.id}'),
                      _kv('Categoria', a.categoria?.nombre ?? '—'),
                      _kv(
                        'Subcategoria',
                        ActividadUiLabels.subcategoriaNombre(
                          a.subcategoria,
                          isFomentoUser: _isFomentoUser,
                        ),
                      ),
                      _kv('Capturo', a.nombre),
                      _kv('Fecha', _displayDate(a.fecha)),
                      _kv('Hora', _displayText(a.hora)),
                      _kv('Unidad', a.unidad?.nombre ?? '—'),
                      _kv('Delegacion', a.delegacion?.nombre ?? '—'),
                      if (!isDelegaciones)
                        _kv('Destacamento', a.destacamento?.nombre ?? '—'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (a.conduceLegalidadFundamentos.isNotEmpty) ...[
                  _card(
                    title: 'Fundamentos legales',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: a.conduceLegalidadFundamentos
                          .map(
                            (fundamento) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                '• ${fundamento.display}\n'
                                '${fundamento.fundamentoLegal ?? ''}',
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _card(
                  title: 'Ubicacion',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _kv('Lugar', _displayText(a.lugar)),
                      _kv('Municipio', _displayText(a.municipio)),
                      if (!isDelegaciones) ...[
                        _kv('Carretera', _displayText(a.carretera)),
                        _kv('Tramo', _displayText(a.tramo)),
                        _kv('Kilometro', _displayText(a.kilometro)),
                      ],
                      _kv('Latitud', a.lat?.toString() ?? '—'),
                      _kv('Longitud', a.lng?.toString() ?? '—'),
                      _kv('Coordenadas', _displayText(a.coordenadasTexto)),
                      _kv('Fuente ubicacion', _displayText(a.fuenteUbicacion)),
                      _kv('Nota geo', _displayText(a.notaGeo)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_isAlCorralon(a)) ...[
                  _card(
                    title: 'Infracciones de la remisión',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (a.infraccionesActividad.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text(
                              'Sin fundamento guardado. Edita esta actividad y selecciona la infracción correspondiente.',
                            ),
                          )
                        else
                          for (final item in a.infraccionesActividad)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                '${item.display}\n${item.fundamentoLegal ?? item.referenciaLegalCorta ?? ''}\nSanción: ${item.sancionResumen}',
                              ),
                            ),
                        FilledButton.icon(
                          onPressed: a.infraccionesActividad.isEmpty
                              ? _edit
                              : _openCorralonTicket,
                          icon: Icon(
                            a.infraccionesActividad.isEmpty
                                ? Icons.edit_outlined
                                : Icons.print_outlined,
                          ),
                          label: Text(
                            a.infraccionesActividad.isEmpty
                                ? 'Capturar infracción'
                                : 'Imprimir notificación',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _card(
                  title: 'Contenido',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionText('Asunto', a.motivo),
                      _sectionText('Narrativa', a.narrativa),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  title: 'Totales',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _kv(
                        'Personas alcanzadas',
                        a.personasAlcanzadas.toString(),
                      ),
                      _kv(
                        'Personas participantes',
                        a.personasParticipantes.toString(),
                      ),
                      _kv('Personas detenidas', a.personasDetenidas.toString()),
                      _kv('Km recorridos', _displayKm(a.kmRecorridos)),
                      _sectionText(
                        'Elementos participantes',
                        a.elementosParticipantesTexto,
                      ),
                      _sectionText(
                        'Patrullas participantes',
                        a.patrullasParticipantesTexto,
                      ),
                    ],
                  ),
                ),
                if (a.fomentoCulturaVialDetalle != null) ...[
                  const SizedBox(height: 12),
                  _card(
                    title: 'Fomento a la Cultura Vial',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _kv(
                          'Programa',
                          _displayText(
                            a.fomentoCulturaVialDetalle!.programaNombre,
                          ),
                        ),
                        _kv(
                          'Escuela / institucion',
                          _displayText(a.fomentoCulturaVialDetalle!.escuela),
                        ),
                        _kv(
                          'Domicilio',
                          _displayText(a.fomentoCulturaVialDetalle!.domicilio),
                        ),
                        _kv(
                          'Nivel educativo',
                          _displayText(
                            a.fomentoCulturaVialDetalle!.nivelEducativo,
                          ),
                        ),
                        _kv(
                          'Sector',
                          _displayText(a.fomentoCulturaVialDetalle!.sector),
                        ),
                        _kv(
                          'Total poblacion atendida',
                          a.fomentoCulturaVialDetalle!.computedTotal.toString(),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _card(
                  title: 'Vehiculos relacionados',
                  child: a.vehiculos.isEmpty
                      ? const Text('No hay vehiculos vinculados.')
                      : Column(
                          children: a.vehiculos
                              .map(
                                (vehiculo) =>
                                    ActividadVehiculoCard(vehiculo: vehiculo),
                              )
                              .toList(),
                        ),
                ),
                const SizedBox(height: 12),
                _card(title: 'Fotos', child: _photoCarousel(a)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            blurRadius: 14,
            offset: const Offset(0, 8),
            color: Colors.black.withValues(alpha: .06),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              '$k:',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(child: Text(v)),
        ],
      ),
    );
  }
}
