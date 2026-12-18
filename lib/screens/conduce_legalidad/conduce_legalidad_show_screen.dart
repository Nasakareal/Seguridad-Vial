import 'dart:async';
import 'dart:io';

import 'package:file_saver/file_saver.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/conduce_legalidad.dart';
import '../../services/auth_service.dart';
import '../../services/conduce_legalidad_service.dart';
import '../../services/conduce_legalidad_share_service.dart';
import '../../widgets/safe_network_image.dart';
import 'conduce_legalidad_captura_show_screen.dart';
import 'conduce_legalidad_module.dart';
import 'ayuda/conduce_legalidad_action_help_sheet.dart';
import 'ayuda/conduce_legalidad_alimentar_help_sheet.dart';
import 'ayuda/conduce_legalidad_share_alimentacion_help_sheet.dart';
import 'ayuda/conduce_legalidad_share_totals_help_sheet.dart';
import 'ayuda/conduce_legalidad_ticket_alimentacion_help_sheet.dart';
import 'ayuda/conduce_legalidad_iph_alimentacion_help_sheet.dart';
import '../../widgets/help_options_menu.dart';

class ConduceLegalidadShowScreen extends StatefulWidget {
  final int operativoId;
  final int? highlightedCapturaId;
  final ConduceLegalidadModule module;

  const ConduceLegalidadShowScreen({
    super.key,
    required this.operativoId,
    this.highlightedCapturaId,
    this.module = ConduceLegalidadModule.conduceLegalidad,
  });

  @override
  State<ConduceLegalidadShowScreen> createState() =>
      _ConduceLegalidadShowScreenState();
}

class _ConduceLegalidadShowScreenState extends State<ConduceLegalidadShowScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _updatingEstado = false;
  bool _sharingTotals = false;
  int? _deletingCapturaId;
  int? _sharingCapturaId;
  int? _downloadingIphCapturaId;
  String? _error;
  ConduceLegalidadOperativo? _operativo;
  ConduceLegalidadMeta? _meta;
  bool _isSuperadmin = false;
  bool _canManageCapturas = false;
  int? _currentUserId;
  int? _creatorFilterId;
  String _captureQuery = '';
  Timer? _feedingClosureTimer;
  bool _openedHighlightedCapture = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _feedingClosureTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _selectCreatorFilter() async {
    final operativo = _operativo;
    if (operativo == null) return;
    final creators = <int, ConduceLegalidadUserRef>{};
    for (final captura in operativo.capturas) {
      final creador = captura.creador;
      if (creador != null) creators[creador.id] = creador;
    }
    final ordered = creators.values.toList()
      ..sort((a, b) => a.nombre.compareTo(b.nombre));
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Filtrar capturas por usuario',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('Todos los usuarios'),
              trailing: _creatorFilterId == null
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(sheetContext, -1),
            ),
            ...ordered.map(
              (creator) => ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(creator.nombre),
                subtitle: (creator.placa ?? '').trim().isEmpty
                    ? null
                    : Text('Placa ${creator.placa}'),
                trailing: _creatorFilterId == creator.id
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(sheetContext, creator.id),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() => _creatorFilterId = selected == -1 ? null : selected);
  }

  Future<void> _searchCaptures() async {
    var currentQuery = _captureQuery;
    final query = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Buscar en este operativo'),
        content: TextFormField(
          initialValue: currentQuery,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            labelText: 'Folio, placa, inventario, serie, nombre…',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
          onChanged: (value) => currentQuery = value,
          onFieldSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, ''),
            child: const Text('Limpiar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, currentQuery),
            icon: const Icon(Icons.search),
            label: const Text('Buscar'),
          ),
        ],
      ),
    );
    if (query == null || !mounted) return;
    setState(() => _captureQuery = query.trim());
  }

  String _creatorFilterLabel(List<ConduceLegalidadCaptura> capturas) {
    final id = _creatorFilterId;
    if (id == null) return 'Usuario';
    for (final captura in capturas) {
      if (captura.creador?.id == id) return captura.creador!.nombre;
    }
    return 'Usuario';
  }

  bool _matchesCaptureSearch(
    ConduceLegalidadCaptura captura,
    ConduceLegalidadOperativo operativo,
  ) {
    final query = _normalizeSearch(_captureQuery);
    if (query.isEmpty) return true;
    final values = <String?>[
      captura.folioPara(
        operativoId: operativo.id,
        prefijo: operativo.ticketFolioPrefix,
      ),
      captura.id.toString(),
      captura.creador?.nombre,
      captura.creador?.email,
      captura.creador?.placa,
      captura.agenteNombre,
      captura.agenteNombres,
      captura.agenteApellidoPaterno,
      captura.agenteApellidoMaterno,
      captura.agenteNumeroPlaca,
      captura.fecha,
      captura.hora,
      captura.municipio,
      captura.lugar,
      captura.narrativa,
      captura.observaciones,
      for (final vehiculo in captura.vehiculos) ...[
        vehiculo.marca,
        vehiculo.modelo,
        vehiculo.linea,
        vehiculo.color,
        vehiculo.placas,
        vehiculo.serie,
        vehiculo.numeroInventario,
        vehiculo.grua,
        vehiculo.corralon,
      ],
      for (final persona in captura.personas) ...[
        persona.nombreCompleto,
        persona.telefono,
        persona.numeroLicencia,
      ],
    ];
    return _normalizeSearch(
      values.whereType<String>().join(' '),
    ).contains(query);
  }

  String _normalizeSearch(String value) {
    var normalized = value.toLowerCase().trim();
    const accents = <String, String>{
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    accents.forEach((from, to) => normalized = normalized.replaceAll(from, to));
    return normalized.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ConduceLegalidadShareService.onAppResumed();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final isSuperadmin = await AuthService.isSuperadmin();
      final canManageCapturas = await AuthService.canManageConduceLegalidad();
      final currentUserId = await AuthService.getUserId();
      final meta = widget.module.applyMeta(
        await ConduceLegalidadService.fetchMeta(
          filterConduceLegalidadMotos: !widget.module.isAlcoholimetria,
        ),
      );
      final operativo = await ConduceLegalidadService.fetchOperativo(
        widget.operativoId,
      );
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _operativo = operativo;
        _isSuperadmin = isSuperadmin;
        _canManageCapturas = canManageCapturas;
        _currentUserId = currentUserId;
        _loading = false;
      });
      _scheduleFeedingClosure(operativo);
      _openHighlightedCapture(operativo);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _openHighlightedCapture(ConduceLegalidadOperativo operativo) {
    final capturaId = widget.highlightedCapturaId;
    if (_openedHighlightedCapture || capturaId == null) return;

    ConduceLegalidadCaptura? target;
    for (final captura in operativo.capturas) {
      if (captura.id == capturaId) {
        target = captura;
        break;
      }
    }
    if (target == null) return;

    _openedHighlightedCapture = true;
    final selected = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openCapturaDetail(selected));
    });
  }

  Future<void> _shareTotals() async {
    final operativo = _operativo;
    if (operativo == null || _sharingTotals) return;

    setState(() => _sharingTotals = true);
    try {
      await ConduceLegalidadShareService.compartirTotalesOperativo(
        operativoId: operativo.id,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
    } finally {
      if (mounted) {
        setState(() => _sharingTotals = false);
      }
    }
  }

  Future<void> _shareCaptura(ConduceLegalidadCaptura captura) async {
    if (_sharingCapturaId != null) return;

    setState(() => _sharingCapturaId = captura.id);
    try {
      await ConduceLegalidadShareService.compartirCaptura(
        operativoId: widget.operativoId,
        capturaId: captura.id,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
    } finally {
      if (mounted) {
        setState(() => _sharingCapturaId = null);
      }
    }
  }

  void _mostrarAyuda() {
    final operativo = _operativo;
    final capturas = operativo?.capturas ?? const <ConduceLegalidadCaptura>[];
    final canFeed = (_meta?.abilities.canFeed ?? false) && _canFeedNow;
    final canShareTotals =
        (_meta?.abilities.canViewAllCapturas ?? false) && operativo != null;
    final canClose =
        (_meta?.abilities.canManageOperativos ?? false) &&
        operativo?.estado == 'activo';
    final canEdit = canFeed && capturas.any((captura) => captura.canEdit);
    final canDelete = canFeed && capturas.any((captura) => captura.canDelete);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final options = <Widget>[];

        void addOption(Widget option) {
          if (options.isNotEmpty) options.add(const Divider());
          options.add(option);
        }

        if (canFeed) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.playlist_add_outlined,
              color: const Color(0xFF2563EB),
              title: 'Cómo agregar otra alimentación',
              subtitle: 'Abrir una captura nueva dentro de este operativo.',
              onOpen: () =>
                  _showHelpSheet(const ConduceLegalidadAlimentarHelpSheet()),
            ),
          );
        }

        if (canShareTotals) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.share,
              color: const Color(0xFF15803D),
              title: 'Cómo compartir los totales',
              subtitle:
                  'Enviar el resumen acumulado del operativo desde el botón superior.',
              onOpen: () =>
                  _showHelpSheet(const ConduceLegalidadShareTotalsHelpSheet()),
            ),
          );
        }

        if (!widget.module.isAlcoholimetria) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.mark_chat_read_outlined,
              color: const Color(0xFF16A34A),
              title: 'Envío automático de la boleta',
              subtitle:
                  'Avisar al ciudadano al guardar, usando su teléfono capturado.',
              onOpen: () => _showHelpSheet(
                const ConduceLegalidadShareAlimentacionHelpSheet(),
              ),
            ),
          );
        }

        if (capturas.isNotEmpty) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.receipt_long_outlined,
              color: const Color(0xFFEA580C),
              title: 'Cómo abrir e imprimir la boleta',
              subtitle:
                  'Usar el icono de boleta de una alimentación específica.',
              onOpen: () => _showHelpSheet(
                const ConduceLegalidadTicketAlimentacionHelpSheet(),
              ),
            ),
          );
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.description_outlined,
              color: const Color(0xFF7C3AED),
              title: 'Cómo descargar el IPH',
              subtitle:
                  'Generar el documento desde las opciones de una alimentación.',
              onOpen: () => _showHelpSheet(
                const ConduceLegalidadIphAlimentacionHelpSheet(),
              ),
            ),
          );
        }

        if (canEdit) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.edit_outlined,
              color: const Color(0xFF0369A1),
              title: 'Cómo editar una alimentación',
              subtitle: 'Corregir una captura desde el menú de tres puntos.',
              onOpen: () => _showActionHelp(
                title: 'Editar una alimentación',
                description:
                    'La opción Editar aparece sólo en las capturas que tienes permitido modificar.',
                icon: Icons.edit_outlined,
                color: const Color(0xFF0369A1),
                preview: const ConduceLegalidadCaptureCardPreview(
                  highlighted: ConduceLegalidadCardControl.menu,
                  selectedMenuItem: 'editar',
                ),
                steps: const [
                  'Ubica la alimentación que necesitas corregir.',
                  'Pulsa los tres puntos de su tarjeta y selecciona Editar.',
                  'Modifica únicamente los datos necesarios.',
                  'Pulsa Actualizar captura y espera la confirmación.',
                ],
              ),
            ),
          );
        }

        if (canDelete) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.delete_outline,
              color: const Color(0xFFB91C1C),
              title: 'Cómo eliminar una alimentación',
              subtitle: 'Borrar una captura y todos sus datos relacionados.',
              onOpen: () => _showActionHelp(
                title: 'Eliminar una alimentación',
                description:
                    'Eliminar borra la narrativa, vehículo, personas y fotografías de esa captura.',
                icon: Icons.delete_outline,
                color: const Color(0xFFB91C1C),
                preview: const ConduceLegalidadCaptureCardPreview(
                  highlighted: ConduceLegalidadCardControl.menu,
                  selectedMenuItem: 'eliminar',
                ),
                steps: const [
                  'Ubica la alimentación que deseas eliminar.',
                  'Pulsa los tres puntos y selecciona Eliminar.',
                  'Lee la advertencia y confirma sólo si elegiste la captura correcta.',
                  'Espera a que la tarjeta desaparezca del listado.',
                ],
                note: 'Esta acción no se puede deshacer.',
              ),
            ),
          );
        }

        if (canClose) {
          addOption(
            _helpOption(
              sheetContext: sheetContext,
              icon: Icons.lock_outline,
              color: const Color(0xFF92400E),
              title: 'Cómo inactivar el operativo',
              subtitle: 'Cerrar el punto para impedir nuevas alimentaciones.',
              onOpen: () => _showActionHelp(
                title: 'Inactivar el operativo',
                description:
                    'Usa esta opción cuando el trabajo en el punto haya terminado.',
                icon: Icons.lock_outline,
                color: const Color(0xFF92400E),
                steps: const [
                  'Pulsa los tres puntos de la barra superior.',
                  'Selecciona Inactivar operativo.',
                  'Confirma únicamente cuando ya no falten alimentaciones.',
                ],
                note:
                    'Después de cerrarlo ya no se podrán agregar ni modificar capturas desde este operativo.',
              ),
            ),
          );
        }

        return HelpOptionsMenu(
          description:
              'Sólo se muestran las acciones disponibles en este operativo.',
          children: options.isEmpty
              ? const [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.visibility_outlined),
                    title: Text('Operativo en modo consulta'),
                    subtitle: Text(
                      'En este momento no tienes acciones adicionales disponibles.',
                    ),
                  ),
                ]
              : options,
        );
      },
    );
  }

  Widget _helpOption({
    required BuildContext sheetContext,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onOpen,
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
        onOpen();
      },
    );
  }

  void _showHelpSheet(Widget child) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => child,
    );
  }

  void _showActionHelp({
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required List<String> steps,
    String? note,
    Widget? preview,
  }) {
    _showHelpSheet(
      ConduceLegalidadActionHelpSheet(
        title: title,
        description: description,
        icon: icon,
        color: color,
        steps: steps,
        note: note,
        preview: preview,
      ),
    );
  }

  Future<void> _addCaptura() async {
    if (!_ensureCanFeed()) return;
    final changed = await Navigator.pushNamed(
      context,
      widget.module.capturaRoute,
      arguments: widget.operativoId,
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _editCaptura(ConduceLegalidadCaptura captura) async {
    if (!_canMutateCaptura(captura)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sólo puedes editar tus propias alimentaciones.'),
        ),
      );
      return;
    }
    if (!_ensureCanFeed()) return;
    final changed = await Navigator.pushNamed(
      context,
      widget.module.capturaRoute,
      arguments: {'operativoId': widget.operativoId, 'captura': captura},
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _openCapturaDetail(ConduceLegalidadCaptura captura) async {
    final operativo = _operativo;
    if (operativo == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConduceLegalidadCapturaShowScreen(
          operativo: operativo,
          captura: captura,
          module: widget.module,
        ),
      ),
    );
  }

  bool _canMutateCaptura(ConduceLegalidadCaptura captura) {
    if (_canManageCapturas) return true;
    final currentUserId = _currentUserId;
    return currentUserId != null &&
        currentUserId > 0 &&
        captura.createdBy == currentUserId;
  }

  Future<void> _openBoleta(ConduceLegalidadCaptura captura) async {
    final operativo = _operativo;
    await Navigator.pushNamed(
      context,
      widget.module.boletaRoute,
      arguments: {
        'operativoId': widget.operativoId,
        'capturaId': captura.id,
        'operativo': ?operativo,
        'captura': captura,
      },
    );
  }

  Future<void> _downloadIph(ConduceLegalidadCaptura captura) async {
    if (_downloadingIphCapturaId != null) return;

    setState(() => _downloadingIphCapturaId = captura.id);
    try {
      final bytes = await ConduceLegalidadService.downloadIphPuestaDisposicion(
        operativoId: widget.operativoId,
        capturaId: captura.id,
      );

      final fileName = _safeDocxFileName(
        'iph_puesta_disposicion_${widget.module.id}_${widget.operativoId}_${captura.id}.docx',
      );
      final baseName = p.basenameWithoutExtension(fileName);
      String? savedPath;

      try {
        savedPath = await FileSaver.instance.saveFile(
          name: baseName,
          bytes: bytes,
          fileExtension: 'docx',
          mimeType: MimeType.microsoftWord,
        );
      } catch (_) {
        savedPath = null;
      }

      final file = await _writeTemporaryDocx(bytes: bytes, fileName: fileName);
      if (!mounted) return;

      final savedMessage = (savedPath ?? '').trim().isNotEmpty
          ? 'IPH guardado. Ruta: $savedPath'
          : 'IPH descargado.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(savedMessage)));

      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile(
                file.path,
                mimeType:
                    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
              ),
            ],
            text: 'Informe Policial Homologado $fileName',
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo descargar el IPH: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingIphCapturaId = null);
      }
    }
  }

  Future<File> _writeTemporaryDocx({
    required List<int> bytes,
    required String fileName,
  }) async {
    final dir = await getTemporaryDirectory();
    final uniqueName =
        '${DateTime.now().millisecondsSinceEpoch}_${p.basename(fileName)}';
    final file = File(p.join(dir.path, uniqueName));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  String _safeDocxFileName(String value) {
    var clean = value.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (clean.isEmpty) clean = 'iph_puesta_disposicion.docx';
    if (!clean.toLowerCase().endsWith('.docx')) clean = '$clean.docx';
    return clean;
  }

  Future<void> _confirmDeleteCaptura(ConduceLegalidadCaptura captura) async {
    if (_deletingCapturaId != null) return;
    if (!_ensureCanFeed()) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Eliminar captura'),
          content: const Text(
            'Se eliminara la narrativa, vehiculos, personas y fotos de esta captura.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;

    setState(() => _deletingCapturaId = captura.id);
    try {
      await ConduceLegalidadService.destroyCaptura(
        operativoId: widget.operativoId,
        capturaId: captura.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Captura eliminada correctamente.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $e')));
    } finally {
      if (mounted) {
        setState(() => _deletingCapturaId = null);
      }
    }
  }

  Future<void> _confirmCloseOperativo() async {
    final operativo = _operativo;
    if (operativo == null || operativo.estado != 'activo' || _updatingEstado) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Inactivar operativo'),
          content: const Text(
            'Al cerrarlo ya no se podran agregar capturas a este punto.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Inactivar'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await _closeOperativo();
    }
  }

  Future<void> _confirmReopenOperativo() async {
    final operativo = _operativo;
    if (!_isSuperadmin ||
        operativo == null ||
        operativo.estado == 'activo' ||
        _updatingEstado) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Activar operativo nuevamente'),
          content: const Text(
            'Al activarlo se podran agregar capturas nuevamente a este punto.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Activar'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await _reopenOperativo();
    }
  }

  Future<void> _closeOperativo() async {
    final operativo = _operativo;
    if (operativo == null) return;

    setState(() => _updatingEstado = true);
    try {
      await ConduceLegalidadService.updateOperativo(operativo.id, {
        'estado': 'cerrado',
        'hora_cierre': _timeNow(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Operativo inactivado correctamente.')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo cerrar: $e')));
    } finally {
      if (mounted) {
        setState(() => _updatingEstado = false);
      }
    }
  }

  Future<void> _reopenOperativo() async {
    final operativo = _operativo;
    if (!_isSuperadmin || operativo == null) return;

    setState(() => _updatingEstado = true);
    try {
      await ConduceLegalidadService.updateOperativo(operativo.id, {
        'estado': 'activo',
        'hora_cierre': null,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Operativo activado correctamente.')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo activar: $e')));
    } finally {
      if (mounted) {
        setState(() => _updatingEstado = false);
      }
    }
  }

  String _timeNow() {
    final now = TimeOfDay.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  bool get _canFeedNow {
    final operativo = _operativo;
    return operativo != null &&
        operativo.canFeedAt(DateTime.now(), isSuperadmin: _isSuperadmin);
  }

  bool _ensureCanFeed() {
    if (_canFeedNow) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Este operativo de alcoholimetria cumplio 8 horas y ya no admite cambios. Solo Superadmin puede continuar.',
        ),
      ),
    );
    return false;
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
    final operativo = _operativo;
    final canFeed = (_meta?.abilities.canFeed ?? false) && _canFeedNow;
    final canClose =
        (_meta?.abilities.canManageOperativos ?? false) &&
        operativo?.estado == 'activo';
    final canReopen =
        _isSuperadmin && operativo != null && operativo.estado != 'activo';
    final canShareTotals =
        (_meta?.abilities.canViewAllCapturas ?? false) && operativo != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.module.title),
        actions: [
          if (canShareTotals)
            IconButton(
              tooltip: 'Compartir totales',
              onPressed: _sharingTotals ? null : _shareTotals,
              icon: _sharingTotals
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.share),
            ),
          IconButton(
            tooltip: 'Ayuda',
            onPressed: _mostrarAyuda,
            icon: const Icon(Icons.help_outline),
          ),

          if (canClose || canReopen)
            PopupMenuButton<String>(
              enabled: !_loading && !_updatingEstado,
              onSelected: (value) {
                if (value == 'cerrar') {
                  _confirmCloseOperativo();
                } else if (value == 'activar') {
                  _confirmReopenOperativo();
                }
              },
              itemBuilder: (context) => [
                if (canClose)
                  const PopupMenuItem<String>(
                    value: 'cerrar',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.lock_outline),
                      title: Text('Inactivar operativo'),
                    ),
                  ),
                if (canReopen)
                  const PopupMenuItem<String>(
                    value: 'activar',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.lock_open_outlined),
                      title: Text('Activar operativo nuevamente'),
                    ),
                  ),
              ],
            ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: (_loading || _updatingEstado) ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: canFeed
          ? FloatingActionButton.extended(
              onPressed: _addCaptura,
              icon: const Icon(Icons.add),
              label: const Text('Agregar captura'),
            )
          : null,
      body: RefreshIndicator(onRefresh: _load, child: _buildBody(operativo)),
    );
  }

  Widget _buildBody(ConduceLegalidadOperativo? operativo) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Panel(
            icon: Icons.error_outline,
            title: 'No se pudo cargar',
            action: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
            child: Text(_error!),
          ),
        ],
      );
    }

    if (operativo == null) {
      return const Center(child: Text('Operativo no disponible.'));
    }

    final allCapturas = operativo.capturas.toList();
    final capturas = allCapturas
        .where(
          (captura) =>
              (_creatorFilterId == null ||
                  captura.createdBy == _creatorFilterId) &&
              _matchesCaptureSearch(captura, operativo),
        )
        .toList();
    capturas.sort((a, b) {
      final aMoment = a.captureMoment;
      final bMoment = b.captureMoment;
      if (aMoment != null && bMoment != null) {
        final byMoment = bMoment.compareTo(aMoment);
        if (byMoment != 0) return byMoment;
      } else if (aMoment != null) {
        return -1;
      } else if (bMoment != null) {
        return 1;
      }

      return b.id.compareTo(a.id);
    });
    final highlightedCapturaId = widget.highlightedCapturaId;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
      children: [
        _OperativoHeader(operativo: operativo, meta: _meta),
        const SizedBox(height: 14),
        if (operativo.isFeedingClosedAt(DateTime.now()) && !_isSuperadmin) ...[
          const _Panel(
            icon: Icons.lock_clock_outlined,
            title: 'Alimentacion cerrada',
            child: Text(
              'Se cumplieron las 8 horas desde la creacion. El contenido queda en consulta; solo Superadmin puede modificarlo.',
            ),
          ),
          const SizedBox(height: 14),
        ],
        if ((operativo.objetivo ?? '').trim().isNotEmpty)
          _Panel(
            icon: Icons.flag_outlined,
            title: 'Objetivo',
            child: Text(operativo.objetivo!),
          ),
        if ((operativo.objetivo ?? '').trim().isNotEmpty)
          const SizedBox(height: 14),
        _CaptureFilters(
          userLabel: _creatorFilterLabel(allCapturas),
          query: _captureQuery,
          shown: capturas.length,
          total: allCapturas.length,
          onUser: _selectCreatorFilter,
          onSearch: _searchCaptures,
          onClear: () => setState(() {
            _creatorFilterId = null;
            _captureQuery = '';
          }),
        ),
        const SizedBox(height: 14),
        if (capturas.isEmpty)
          _Panel(
            icon: Icons.inbox_outlined,
            title: allCapturas.isEmpty
                ? 'Sin capturas visibles'
                : 'Sin coincidencias',
            child: Text(
              allCapturas.isEmpty
                  ? 'Agrega una narrativa, vehiculos o personas para alimentar este punto.'
                  : 'Cambia el usuario o limpia la búsqueda para ver otras capturas.',
            ),
          )
        else
          ...capturas.map(
            (captura) => _CapturaCard(
              captura: captura,
              highlighted: captura.id == highlightedCapturaId,
              deleting: _deletingCapturaId == captura.id,
              sharing: _sharingCapturaId == captura.id,
              downloadingIph: _downloadingIphCapturaId == captura.id,
              allowMutation: _canFeedNow && _canMutateCaptura(captura),
              onTap: () => _openCapturaDetail(captura),
              onTicket: () => _openBoleta(captura),
              onShare: () => _shareCaptura(captura),
              onDownloadIph: () => _downloadIph(captura),
              onEdit: () => _editCaptura(captura),
              onDelete: () => _confirmDeleteCaptura(captura),
            ),
          ),
      ],
    );
  }
}

class _CaptureFilters extends StatelessWidget {
  final String userLabel;
  final String query;
  final int shown;
  final int total;
  final VoidCallback onUser;
  final VoidCallback onSearch;
  final VoidCallback onClear;

  const _CaptureFilters({
    required this.userLabel,
    required this.query,
    required this.shown,
    required this.total,
    required this.onUser,
    required this.onSearch,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final active = query.isNotEmpty || userLabel != 'Usuario';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onUser,
                  icon: const Icon(Icons.person_search_outlined),
                  label: Text(userLabel, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onSearch,
                  icon: const Icon(Icons.search),
                  label: Text(
                    query.isEmpty ? 'Buscar dato' : query,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$shown de $total capturas',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ),
              if (active)
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Limpiar'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OperativoHeader extends StatelessWidget {
  final ConduceLegalidadOperativo operativo;
  final ConduceLegalidadMeta? meta;

  const _OperativoHeader({required this.operativo, required this.meta});

  @override
  Widget build(BuildContext context) {
    final canViewAll =
        operativo.canViewAllCapturas ||
        (meta?.abilities.canViewAllCapturas ?? false);
    final count = canViewAll
        ? '${operativo.totalCapturas} capturas'
        : '${operativo.misCapturas} mias';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            operativo.lugarConNumero.trim().isNotEmpty
                ? operativo.lugarConNumero
                : operativo.nombre,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            [
              operativo.fecha,
              operativo.horaInicio,
              operativo.municipio,
              operativo.colonia,
              operativo.codigoPostal == null
                  ? null
                  : 'CP ${operativo.codigoPostal}',
            ].whereType<String>().where((v) => v.trim().isNotEmpty).join(' | '),
            style: const TextStyle(color: Colors.white70),
          ),
          if (!operativo.isAlcoholimetria &&
              operativo.firmanteIphNombreCompleto.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.draw_outlined,
                  size: 18,
                  color: Colors.white70,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Firma IPH: ${operativo.firmanteIphNombreCompleto}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeaderChip(text: operativo.estado.toUpperCase()),
              _HeaderChip(text: count),
              _HeaderChip(text: canViewAll ? 'Vista total' : 'Vista propia'),
            ],
          ),
        ],
      ),
    );
  }
}

class _CapturaCard extends StatelessWidget {
  final ConduceLegalidadCaptura captura;
  final bool highlighted;
  final bool deleting;
  final bool sharing;
  final bool downloadingIph;
  final bool allowMutation;
  final VoidCallback onTap;
  final VoidCallback onTicket;
  final VoidCallback onShare;
  final VoidCallback onDownloadIph;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CapturaCard({
    required this.captura,
    this.highlighted = false,
    required this.deleting,
    required this.sharing,
    required this.downloadingIph,
    required this.allowMutation,
    required this.onTap,
    required this.onTicket,
    required this.onShare,
    required this.onDownloadIph,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final creator = captura.creador?.nombre ?? 'Usuario';
    final folio = captura.folio?.trim() ?? '';
    final vehicleCount = captura.vehiculos.length;
    final peopleCount = captura.personas.length;
    final photoCount = captura.fotos.length;
    final timestamp = [
      captura.fecha,
      captura.hora,
    ].whereType<String>().where((v) => v.trim().isNotEmpty).join(' ');
    final busy = deleting || sharing || downloadingIph;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: highlighted ? const Color(0xFFEFF6FF) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: highlighted ? Colors.blue : Colors.grey.shade200,
              width: highlighted ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (highlighted) ...[
                const Row(
                  children: [
                    Icon(Icons.search, size: 18, color: Colors.blue),
                    SizedBox(width: 6),
                    Text(
                      'Resultado encontrado',
                      style: TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  const Icon(Icons.person_outline, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      creator,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else ...[
                    IconButton(
                      tooltip: 'Boleta',
                      onPressed: onTicket,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.receipt_long_outlined),
                    ),
                    IconButton(
                      tooltip: 'Compartir WhatsApp',
                      onPressed: onShare,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.share_outlined),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Opciones',
                      itemBuilder: (context) => [
                        const PopupMenuItem<String>(
                          value: 'iph',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.description_outlined),
                            title: Text('Descargar IPH'),
                          ),
                        ),
                        if (captura.canEdit && allowMutation)
                          const PopupMenuItem<String>(
                            value: 'editar',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.edit_outlined),
                              title: Text('Editar'),
                            ),
                          ),
                        if (captura.canDelete && allowMutation)
                          const PopupMenuItem<String>(
                            value: 'eliminar',
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              title: Text('Eliminar'),
                            ),
                          ),
                      ],
                      onSelected: (value) {
                        if (value == 'iph') {
                          onDownloadIph();
                        } else if (value == 'editar') {
                          onEdit();
                        } else if (value == 'eliminar') {
                          onDelete();
                        }
                      },
                    ),
                  ],
                ],
              ),
              if (folio.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Folio $folio',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
              if (timestamp.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  timestamp,
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                ),
              ],
              if ((captura.lugar ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  captura.lugar!,
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
              if ((captura.narrativa ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  captura.narrativa!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _SmallPill(
                    icon: Icons.directions_car,
                    text: '$vehicleCount vehiculos',
                  ),
                  _SmallPill(
                    icon: Icons.groups_outlined,
                    text: '$peopleCount personas',
                  ),
                  _SmallPill(
                    icon: Icons.photo_library,
                    text: '$photoCount fotos',
                  ),
                ],
              ),
              if (captura.fotos.isNotEmpty) ...[
                const SizedBox(height: 12),
                _FotosGrid(fotos: captura.fotos),
              ],
              if (captura.vehiculos.isNotEmpty) ...[
                const Divider(height: 22),
                ...captura.vehiculos.map(_VehicleLine.new),
              ],
              if (captura.personas.isNotEmpty) ...[
                const Divider(height: 22),
                ...captura.personas.map(_PersonLine.new),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.visibility_outlined,
                    size: 17,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Toca para ver todos los datos y fotografías',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FotosGrid extends StatelessWidget {
  final List<ConduceLegalidadFoto> fotos;

  const _FotosGrid({required this.fotos});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: fotos.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.25,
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

class _VehicleLine extends StatelessWidget {
  final ConduceLegalidadVehiculo vehiculo;

  const _VehicleLine(this.vehiculo);

  @override
  Widget build(BuildContext context) {
    final title = [
      vehiculo.marca,
      vehiculo.linea,
      vehiculo.modelo,
    ].whereType<String>().where((v) => v.trim().isNotEmpty).join(' ');
    final placas = vehiculo.placas?.trim().isNotEmpty == true
        ? vehiculo.placas!
        : 'Sin placas';
    final fundamento =
        vehiculo.fundamentoLegal ??
        vehiculo.infraccion?.fundamentoLegal ??
        vehiculo.infraccion?.display ??
        '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.directions_car, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.trim().isEmpty ? 'Vehiculo' : title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(placas, style: TextStyle(color: Colors.grey.shade700)),
                if ((vehiculo.numeroInventario ?? '').trim().isNotEmpty)
                  Text(
                    'Inventario: ${vehiculo.numeroInventario}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                if (fundamento.trim().isNotEmpty)
                  Text(
                    fundamento,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF92400E)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonLine extends StatelessWidget {
  final ConduceLegalidadPersona persona;

  const _PersonLine(this.persona);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.badge_outlined, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  persona.nombreCompleto ?? 'Persona',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if ((persona.edadTexto ?? '').trim().isNotEmpty ||
                    (persona.estadoCivil ?? '').trim().isNotEmpty)
                  Text(
                    <String>[
                      if ((persona.edadTexto ?? '').trim().isNotEmpty)
                        'Edad: ${persona.edadTexto}',
                      if ((persona.estadoCivil ?? '').trim().isNotEmpty)
                        'Estado civil: ${persona.estadoCivil}',
                    ].join(' · '),
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                if ((persona.numeroLicencia ?? '').trim().isNotEmpty)
                  Text(
                    'Licencia ${persona.numeroLicencia}',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                if (persona.infraccion != null)
                  Text(
                    '${persona.infraccion!.display} (${persona.infraccion!.sancionResumen})',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF92400E)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  final String text;

  const _HeaderChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SmallPill extends StatelessWidget {
  final IconData icon;
  final String text;

  const _SmallPill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? action;

  const _Panel({
    required this.icon,
    required this.title,
    required this.child,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF2563EB)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
          if (action != null) ...[const SizedBox(height: 10), action!],
        ],
      ),
    );
  }
}
