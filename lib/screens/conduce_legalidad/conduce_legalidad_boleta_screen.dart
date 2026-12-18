import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../constants/vehicle_release_notice.dart';

import '../../models/conduce_legalidad.dart';
import '../../services/browser_print_service.dart';
import '../../services/conduce_legalidad_service.dart';
import '../../services/thermal_printer_service.dart';
import 'ayuda/conduce_legalidad_workflow_help_sheet.dart';
import 'conduce_legalidad_module.dart';

const String _vialidadesUrbanasTicketAdscripcion =
    'UNIDAD DE PROTECCIÓN EN VIALIDADES URBANAS';
const String _delegacionesTicketAdscripcion = 'UNIDAD DE DELEGACIONES';

bool _esUnidadDelegaciones(
  ConduceLegalidadOperativo operativo,
  ConduceLegalidadCaptura captura,
) {
  return operativo.unidadId == 2 || captura.unidad?.id == 2;
}

bool _esOperativoDelegacionesMorelia(
  ConduceLegalidadOperativo operativo,
  ConduceLegalidadCaptura captura,
) {
  if (!_esUnidadDelegaciones(operativo, captura)) return false;
  final delegacion = operativo.delegacion ?? captura.delegacion;
  return delegacion?.id == 5 ||
      (delegacion?.nombre.trim().toUpperCase() ?? '') == 'MORELIA';
}

String _ticketAdscripcionAgente(
  ConduceLegalidadOperativo operativo,
  ConduceLegalidadCaptura captura,
) {
  if (_esUnidadDelegaciones(operativo, captura)) {
    return _delegacionesTicketAdscripcion;
  }

  final adscripcionGuardada = captura.agenteAdscripcion?.trim() ?? '';
  final esVialidadesUrbanas =
      operativo.unidadId == 5 ||
      captura.unidad?.id == 5 ||
      adscripcionGuardada.toUpperCase().contains('VIALIDADES URBANAS');
  if (esVialidadesUrbanas) return _vialidadesUrbanasTicketAdscripcion;

  return _value(
    captura.agenteAdscripcion ??
        captura.creador?.adscripcion ??
        captura.unidad?.nombre ??
        captura.delegacion?.nombre,
    fallback: 'Pendiente de unidad',
  );
}

enum _PrintableDocument { boleta, inventario }

enum _BoletaMenuAction { bluetoothTest, refresh }

class ConduceLegalidadBoletaScreen extends StatefulWidget {
  final ConduceLegalidadOperativo? initialOperativo;
  final ConduceLegalidadCaptura? initialCaptura;
  final int? operativoId;
  final int? capturaId;
  final bool preview;
  final ConduceLegalidadModule module;

  const ConduceLegalidadBoletaScreen({
    super.key,
    this.initialOperativo,
    this.initialCaptura,
    this.operativoId,
    this.capturaId,
    this.preview = false,
    this.module = ConduceLegalidadModule.conduceLegalidad,
  });

  @override
  State<ConduceLegalidadBoletaScreen> createState() =>
      _ConduceLegalidadBoletaScreenState();
}

class _ConduceLegalidadBoletaScreenState
    extends State<ConduceLegalidadBoletaScreen> {
  bool _loading = true;
  String? _error;
  ConduceLegalidadOperativo? _operativo;
  ConduceLegalidadCaptura? _captura;
  bool _usingPreview = false;
  bool _printing = false;
  bool _downloadingPdf = false;
  _PrintableDocument _document = _PrintableDocument.boleta;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final initialOperativo = widget.initialOperativo;
    final initialCaptura = widget.initialCaptura;
    if (initialOperativo != null && initialCaptura != null) {
      setState(() {
        _operativo = initialOperativo;
        _captura = initialCaptura;
        _usingPreview = false;
        _loading = false;
      });
      return;
    }

    final operativoId = widget.operativoId;
    final capturaId = widget.capturaId;
    if (widget.preview || operativoId == null || capturaId == null) {
      final sample = _BoletaPreviewData.create(module: widget.module);
      setState(() {
        _operativo = sample.operativo;
        _captura = sample.captura;
        _usingPreview = true;
        _loading = false;
      });
      return;
    }

    try {
      final operativo = await ConduceLegalidadService.fetchOperativo(
        operativoId,
      );
      final captura = operativo.capturas
          .where((item) => item.id == capturaId)
          .cast<ConduceLegalidadCaptura?>()
          .firstWhere((item) => item != null, orElse: () => null);
      if (!mounted) return;
      if (captura == null) {
        setState(() {
          _error = 'No se encontro la captura #$capturaId en el operativo.';
          _loading = false;
        });
        return;
      }
      setState(() {
        _operativo = operativo;
        _captura = captura;
        _usingPreview = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _print() async {
    final operativo = _operativo;
    final captura = _captura;
    if (_printing || operativo == null || captura == null) return;

    final quantities = await _selectPrintQuantities(
      canPrintInventory: captura.vehiculos.any(
        (vehiculo) => (vehiculo.numeroInventario ?? '').trim().isNotEmpty,
      ),
    );
    if (!mounted || quantities == null) return;

    setState(() => _printing = true);
    try {
      if (ThermalPrinterService.supportsBluetoothPrinting) {
        const paperSize = _ThermalPaperSize.paper80mm;

        final printer = await _selectBondedPrinter();
        if (!mounted || printer == null) return;

        await ThermalPrinterService.printEscPos(
          address: printer.address,
          bytes: _buildEscPosBatch(operativo, captura, paperSize, quantities),
        );
        if (!mounted) return;

        _showSnackBar(
          '${quantities.summary} ${paperSize.label} enviados a ${printer.name}.',
        );
        return;
      }

      final ok = await printCurrentBrowserPage();
      if (!ok && mounted) {
        _showSnackBar(
          'La impresion termica Bluetooth esta disponible desde la app Android.',
        );
      }
    } on ThermalPrinterException catch (e) {
      if (mounted) _showSnackBar(e.message);
    } catch (e) {
      if (mounted) _showSnackBar('No se pudo imprimir la boleta: $e');
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _downloadPdf() async {
    final operativo = _operativo;
    final captura = _captura;
    if (_downloadingPdf || operativo == null || captura == null) return;

    setState(() => _downloadingPdf = true);
    try {
      final isInventory = _document == _PrintableDocument.inventario;
      final bytes = await buildConduceLegalidadTicketPdf(
        operativo: operativo,
        captura: captura,
        inventory: isInventory,
      );
      final folio = captura.folioPara(
        operativoId: operativo.id,
        prefijo: operativo.ticketFolioPrefix,
      );
      final safeFolio = folio.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
      final fileName = isInventory
          ? 'inventario_$safeFolio.pdf'
          : 'boleta_$safeFolio.pdf';
      if (!mounted) return;

      final shareBox = context.findRenderObject() as RenderBox?;
      final shareOrigin = shareBox != null && shareBox.hasSize
          ? shareBox.localToGlobal(Offset.zero) & shareBox.size
          : Rect.fromLTWH(
              MediaQuery.sizeOf(context).width / 2,
              MediaQuery.sizeOf(context).height / 2,
              1,
              1,
            );

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName),
          ],
          subject: isInventory
              ? 'Inventario $folio'
              : 'Boleta de notificación $folio',
          text: isInventory
              ? 'Inventario de vehículo remitido $folio'
              : 'Boleta de notificación $folio',
          sharePositionOrigin: shareOrigin,
        ),
      );
    } catch (e) {
      if (mounted) _showSnackBar('No se pudo compartir el PDF: $e');
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  Future<_PrintQuantities?> _selectPrintQuantities({
    required bool canPrintInventory,
  }) {
    var notifications = _document == _PrintableDocument.boleta ? 1 : 0;
    var inventories = canPrintInventory ? 1 : 0;

    return showDialog<_PrintQuantities>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          void changeNotifications(int delta) {
            setDialogState(() {
              notifications = (notifications + delta).clamp(0, 20).toInt();
            });
          }

          void changeInventories(int delta) {
            setDialogState(() {
              inventories = (inventories + delta).clamp(0, 20).toInt();
            });
          }

          return AlertDialog(
            title: const Text('¿Cuántos documentos quieres imprimir?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PrintQuantityRow(
                  label: 'Notificaciones (boletas)',
                  value: notifications,
                  onDecrease: notifications > 0
                      ? () => changeNotifications(-1)
                      : null,
                  onIncrease: notifications < 20
                      ? () => changeNotifications(1)
                      : null,
                ),
                const SizedBox(height: 12),
                _PrintQuantityRow(
                  label: 'Inventarios',
                  value: inventories,
                  enabled: canPrintInventory,
                  unavailableMessage: canPrintInventory
                      ? null
                      : 'Esta captura no tiene inventario disponible.',
                  onDecrease: canPrintInventory && inventories > 0
                      ? () => changeInventories(-1)
                      : null,
                  onIncrease: canPrintInventory && inventories < 20
                      ? () => changeInventories(1)
                      : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Los documentos se enviarán juntos y saldrán automáticamente uno después de otro.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                onPressed: notifications + inventories == 0
                    ? null
                    : () => Navigator.of(dialogContext).pop(
                        _PrintQuantities(
                          notifications: notifications,
                          inventories: inventories,
                        ),
                      ),
                icon: const Icon(Icons.print_outlined),
                label: const Text('Continuar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _printTest() async {
    if (_printing) return;

    setState(() => _printing = true);
    try {
      if (!ThermalPrinterService.supportsBluetoothPrinting) {
        _showSnackBar(
          'La impresion termica Bluetooth esta disponible desde la app Android.',
        );
        return;
      }

      const paperSize = _ThermalPaperSize.paper80mm;

      final printer = await _selectBondedPrinter();
      if (!mounted || printer == null) return;

      await ThermalPrinterService.printEscPos(
        address: printer.address,
        bytes: _buildEscPosTestTicket(paperSize),
      );
      if (!mounted) return;

      _showSnackBar('Prueba ${paperSize.label} enviada a ${printer.name}.');
    } on ThermalPrinterException catch (e) {
      if (mounted) _showSnackBar(e.message);
    } catch (e) {
      if (mounted) _showSnackBar('No se pudo imprimir la prueba: $e');
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<ThermalPrinterDevice?> _selectBondedPrinter() async {
    final devices = await ThermalPrinterService.getBondedPrinters();
    if (!mounted) return null;

    if (devices.isEmpty) {
      _showSnackBar(
        'No encontre impresoras Bluetooth emparejadas. Empareja la impresora desde Android e intenta de nuevo.',
      );
      return null;
    }

    return _selectPrinter(devices);
  }

  Future<ThermalPrinterDevice?> _selectPrinter(
    List<ThermalPrinterDevice> devices,
  ) async {
    if (devices.length == 1) return devices.first;

    return showModalBottomSheet<ThermalPrinterDevice>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text(
                  'Selecciona impresora Bluetooth',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                subtitle: Text('Usa una impresora termica ya emparejada.'),
              ),
              for (final device in devices)
                ListTile(
                  leading: const Icon(Icons.print_outlined),
                  title: Text(device.name),
                  subtitle: Text(device.address),
                  onTap: () => Navigator.of(context).pop(device),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showPrintHelp() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ConduceLegalidadWorkflowHelpSheet(
        mode: ConduceLegalidadHelpMode.impresion,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        title: Text(
          _document == _PrintableDocument.inventario
              ? 'Inventario del vehículo'
              : 'Boleta de infracción',
        ),
        actions: [
          IconButton(
            tooltip: 'Ayuda para imprimir',
            onPressed: _showPrintHelp,
            icon: const Icon(Icons.help_outline),
          ),
          IconButton(
            tooltip: _document == _PrintableDocument.inventario
                ? 'Imprimir inventario'
                : 'Imprimir boleta',
            onPressed: _loading || _printing ? null : _print,
            icon: _printing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print_outlined),
          ),
          IconButton(
            tooltip: _document == _PrintableDocument.inventario
                ? 'Compartir inventario en PDF'
                : 'Compartir boleta en PDF',
            onPressed: _loading || _downloadingPdf ? null : _downloadPdf,
            icon: _downloadingPdf
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
          ),
          PopupMenuButton<_BoletaMenuAction>(
            tooltip: 'Más opciones',
            enabled: !_printing,
            onSelected: (action) {
              switch (action) {
                case _BoletaMenuAction.bluetoothTest:
                  _printTest();
                case _BoletaMenuAction.refresh:
                  _load();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _BoletaMenuAction.bluetoothTest,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.receipt_long_outlined),
                  title: Text('Prueba Bluetooth'),
                ),
              ),
              PopupMenuItem(
                value: _BoletaMenuAction.refresh,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.refresh),
                  title: Text('Actualizar'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _BoletaStatusPanel(
            icon: Icons.error_outline,
            title: 'No se pudo cargar la boleta',
            message: _error!,
            action: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ),
        ],
      );
    }

    final operativo = _operativo;
    final captura = _captura;
    if (operativo == null || captura == null) {
      return const Center(child: Text('Boleta no disponible.'));
    }

    final vehiculos = captura.vehiculos.isEmpty
        ? <ConduceLegalidadVehiculo?>[null]
        : captura.vehiculos.cast<ConduceLegalidadVehiculo?>().toList();
    final canShowInventory = captura.vehiculos.any(
      (vehiculo) => (vehiculo.numeroInventario ?? '').trim().isNotEmpty,
    );

    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (_usingPreview) ...[
            const _BoletaStatusPanel(
              icon: Icons.visibility_outlined,
              title: 'Previsualizacion local',
              message:
                  'Esta boleta usa datos de ejemplo. Desde una captura real se llenara con la informacion registrada.',
            ),
            const SizedBox(height: 14),
          ],
          Center(
            child: SegmentedButton<_PrintableDocument>(
              segments: const [
                ButtonSegment<_PrintableDocument>(
                  value: _PrintableDocument.boleta,
                  icon: Icon(Icons.receipt_long_outlined),
                  label: Text('Boleta'),
                ),
                ButtonSegment<_PrintableDocument>(
                  value: _PrintableDocument.inventario,
                  icon: Icon(Icons.inventory_2_outlined),
                  label: Text('Inventario'),
                ),
              ],
              selected: {_document},
              onSelectionChanged: (selection) {
                final selected = selection.first;
                if (selected == _PrintableDocument.inventario &&
                    !canShowInventory) {
                  _showSnackBar(
                    captura.vehiculos.isEmpty
                        ? 'La captura no tiene un vehículo para generar inventario.'
                        : 'Este registro es anterior al inicio de la serie digital y se conserva sin inventario.',
                  );
                  return;
                }
                setState(() => _document = selected);
              },
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Column(
              children: [
                for (var i = 0; i < vehiculos.length; i++) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: _document == _PrintableDocument.inventario
                        ? _InventarioPaper(
                            operativo: operativo,
                            captura: captura,
                            vehiculo: vehiculos[i],
                            persona: _personaFor(captura, i),
                            index: i,
                            total: vehiculos.length,
                            preview: _usingPreview,
                          )
                        : _BoletaPaper(
                            operativo: operativo,
                            captura: captura,
                            vehiculo: vehiculos[i],
                            persona: _personaFor(captura, i),
                            index: i,
                            total: vehiculos.length,
                            preview: _usingPreview,
                          ),
                  ),
                  if (i < vehiculos.length - 1) const SizedBox(height: 18),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  ConduceLegalidadPersona? _personaFor(
    ConduceLegalidadCaptura captura,
    int index,
  ) {
    if (captura.personas.isEmpty) return null;
    if (captura.personas.length > index) return captura.personas[index];
    return captura.personas.first;
  }
}

class _PrintQuantities {
  final int notifications;
  final int inventories;

  const _PrintQuantities({
    required this.notifications,
    required this.inventories,
  });

  String get summary {
    final parts = <String>[];
    if (notifications > 0) {
      parts.add(
        '$notifications ${notifications == 1 ? 'notificación' : 'notificaciones'}',
      );
    }
    if (inventories > 0) {
      parts.add(
        '$inventories ${inventories == 1 ? 'inventario' : 'inventarios'}',
      );
    }
    return parts.join(' y ');
  }
}

class _PrintQuantityRow extends StatelessWidget {
  final String label;
  final int value;
  final bool enabled;
  final String? unavailableMessage;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  const _PrintQuantityRow({
    required this.label,
    required this.value,
    this.enabled = true,
    this.unavailableMessage,
    required this.onDecrease,
    required this.onIncrease,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: enabled ? null : Theme.of(context).disabledColor,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Quitar una de $label',
              onPressed: onDecrease,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            SizedBox(
              width: 54,
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Agregar una de $label',
              onPressed: onIncrease,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        if (unavailableMessage != null)
          Text(
            unavailableMessage!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
      ],
    );
  }
}

class _BoletaPaper extends StatelessWidget {
  final ConduceLegalidadOperativo operativo;
  final ConduceLegalidadCaptura captura;
  final ConduceLegalidadVehiculo? vehiculo;
  final ConduceLegalidadPersona? persona;
  final int index;
  final int total;
  final bool preview;

  const _BoletaPaper({
    required this.operativo,
    required this.captura,
    required this.vehiculo,
    required this.persona,
    required this.index,
    required this.total,
    required this.preview,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = const TextStyle(
      color: Colors.black,
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.28,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: baseStyle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TicketCenter(
              children: [
                const Text(
                  'SECRETARÍA DE SEGURIDAD PÚBLICA',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                ),
                const SizedBox(height: 1),
                const Text(
                  'COORDINACIÓN DEL AGRUPAMIENTO DE SEGURIDAD VIAL',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                ),
                const SizedBox(height: 5),
                const Text(
                  'BOLETA DE NOTIFICACIÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                const SizedBox(height: 1),
                Text(
                  operativo.ticketOperativoTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const _TicketDivider(),
            _TicketPairRow(
              leftLabel: 'Folio',
              leftValue: _folio,
              rightLabel: 'Municipio',
              rightValue: _value(captura.municipio),
            ),
            _TicketPairRow(
              leftLabel: 'Fecha',
              leftValue: _value(captura.fecha),
              rightLabel: 'Hora',
              rightValue: _value(captura.hora),
            ),
            _TicketBlock(label: 'Lugar', value: _lugar),
            const _TicketDivider(),
            const _TicketSection('I. FUNDAMENTO JURÍDICO'),
            _TicketBlock(
              label: 'a) Artículo(s) infringido(s)',
              value: _fundamentoInfraccion,
            ),
            _TicketBlock(
              label: 'b) Los cuales ameritan',
              value: _fundamentoSancion,
            ),
            const _TicketDivider(),
            const _TicketSection('II. MOTIVACIÓN'),
            _TicketPairRow(
              leftLabel: 'Día',
              leftValue: _value(captura.fecha),
              rightLabel: 'Hora',
              rightValue: _value(captura.hora),
            ),
            _TicketBlock(label: 'Lugar', value: _lugar),
            _TicketBlock(
              label: 'Descripción breve de la conducta',
              value: _conducta,
            ),
            const _TicketDivider(),
            const _TicketSection('PERSONA INFRACTORA'),
            _TicketPair(
              label: 'Nombre',
              value: _value(
                persona?.nombreCompleto,
                fallback: 'No presente o no proporcionado',
              ),
            ),
            _TicketBlock(
              label: 'Domicilio',
              value: _value(
                persona?.domicilio,
                fallback: 'No presente o no proporcionado',
              ),
            ),
            const _TicketDivider(),
            const _TicketSection('VEHÍCULO'),
            _TicketPairRow(
              leftLabel: 'Placas/permiso',
              leftValue: _value(vehiculo?.placas, fallback: 'No capturado'),
              rightLabel: 'Estado placas',
              rightValue: _value(
                vehiculo?.estadoPlacas,
                fallback: 'No capturado',
              ),
            ),
            _TicketBlock(
              label: 'NÚMERO DE INVENTARIO',
              value: _value(
                vehiculo?.numeroInventario,
                fallback: 'No capturado',
              ),
            ),
            _TicketBlock(
              label: 'CORRALÓN DE DESTINO',
              value: _value(vehiculo?.corralon, fallback: 'No capturado'),
            ),
            _TicketBlock(label: 'Descripción', value: _vehiculoDescripcion),
            if (_mostrarInformacionLiberacion) ...[
              const _TicketDivider(),
              const _TicketSection('LIBERACIÓN DEL VEHÍCULO'),
              _TicketBlock(
                label: 'Trámite',
                value: _informacionLiberacionVehiculo,
              ),
              const _LiberacionRequirementsTable(),
            ],
            const _TicketDivider(),
            const _TicketSection('LICENCIA O PERMISO'),
            _TicketPairRow(
              leftLabel: 'Tipo',
              leftValue: _value(
                persona?.tipoLicencia,
                fallback: 'No capturado',
              ),
              rightLabel: 'Número',
              rightValue: _value(
                persona?.numeroLicencia,
                fallback: 'No capturado',
              ),
            ),
            _TicketPairRow(
              leftLabel: 'Estado',
              leftValue: _value(
                persona?.estadoLicencia,
                fallback: 'No capturado',
              ),
              rightLabel: 'Vigencia',
              rightValue: _vigenciaLicencia,
            ),
            const _TicketDivider(),
            const _TicketSection('FIRMA Y MANIFESTACIÓN'),
            const Text('Firma de la persona infractora:'),
            const SizedBox(height: 24),
            const _SignatureLine(),
            const SizedBox(height: 6),
            const Text('Manifestación de inconformidad (opcional):'),
            const SizedBox(height: 4),
            const _HandwrittenLines(lines: 3),
            const _TicketDivider(),
            const _TicketSection('RESPONSABLES DEL OPERATIVO'),
            _TicketBlock(label: _coordinadorCargo, value: _coordinadorNombre),
            _TicketBlock(
              label: 'Supervisión operativa',
              value: '$_supervisorNombre\n$_supervisorCargo',
            ),
            const _TicketDivider(),
            const _TicketSection('AGENTE'),
            _TicketPair(
              label: 'Nombre',
              value: _value(
                captura.agenteNombre ?? captura.creador?.nombre,
                fallback: 'No capturado',
              ),
            ),
            _TicketPair(label: 'No. placa', value: _placaAgente),
            _TicketBlock(label: 'Adscripcion', value: _adscripcionAgente),
            const SizedBox(height: 12),
            const Text('Firma autógrafa/electrónica:'),
            const SizedBox(height: 24),
            const _SignatureLine(),
            const SizedBox(height: 5),
            Text(
              preview
                  ? 'PREVISUALIZACION LOCAL'
                  : 'Captura #${captura.id} / Operativo #${operativo.id}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }

  String get _folio {
    final suffix = total > 1 ? '-${index + 1}' : '';
    return '${captura.folioPara(operativoId: operativo.id, prefijo: operativo.ticketFolioPrefix)}$suffix';
  }

  String get _supervisorNombre => operativo.ticketSupervisorNombre;

  String get _supervisorCargo => operativo.ticketSupervisorCargo;

  String get _coordinadorNombre =>
      ConduceLegalidadOperativo.ticketCoordinadorNombre;

  String get _coordinadorCargo =>
      ConduceLegalidadOperativo.ticketCoordinadorCargo;

  String get _lugar {
    final operativoDireccion = operativo.direccionCompleta;
    final parts = <String>[
      if ((captura.lugar ?? '').trim().isNotEmpty) captura.lugar!.trim(),
      if (operativoDireccion.trim().isNotEmpty &&
          operativo.lugarConNumero.trim() != captura.lugar?.trim())
        operativoDireccion.trim(),
    ];
    if (parts.isEmpty) return 'No capturado';
    return parts.join(' / ');
  }

  String get _fundamentoInfraccion {
    return ConduceLegalidadBoletaLegalText.fundamentoInfraccion(
      captura,
      vehiculo,
      persona,
    );
  }

  String get _fundamentoSancion {
    return ConduceLegalidadBoletaLegalText.fundamentoSancion(
      captura,
      vehiculo,
      persona,
    );
  }

  String get _conducta {
    return ConduceLegalidadBoletaLegalText.conducta(captura, vehiculo, persona);
  }

  String get _vehiculoDescripcion {
    final title = _joinUnique(
      [
        vehiculo?.marca,
        vehiculo?.linea,
        vehiculo?.modelo,
        vehiculo?.tipoGeneral,
        vehiculo?.tipo,
        vehiculo?.color,
      ],
      separator: ' ',
      fallback: '',
    );
    final serie = _value(vehiculo?.serie, fallback: '');
    final servicio = _value(vehiculo?.tipoServicio, fallback: '');
    return _joinUnique([
      title.isNotEmpty ? title : null,
      serie.isNotEmpty ? 'Serie: $serie' : null,
      servicio.isNotEmpty ? 'Servicio: $servicio' : null,
    ], fallback: 'No capturado');
  }

  String get _vigenciaLicencia {
    if (persona?.permanente == true) return 'Permanente';
    return _value(persona?.vigenciaLicencia, fallback: 'No capturado');
  }

  String get _placaAgente {
    return _value(
      captura.agenteNumeroPlaca ?? captura.creador?.placa,
      fallback: 'Pendiente de captura en Personal',
    );
  }

  String get _adscripcionAgente {
    return _ticketAdscripcionAgente(operativo, captura);
  }

  bool get _mostrarInformacionLiberacion {
    return ConduceLegalidadBoletaLegalText.requiereInformacionLiberacion(
      vehiculo,
    );
  }

  String get _informacionLiberacionVehiculo {
    return ConduceLegalidadBoletaLegalText.informacionLiberacion(
      vehiculo,
      esDelegaciones:
          _esUnidadDelegaciones(operativo, captura) &&
          !_esOperativoDelegacionesMorelia(operativo, captura),
      delegacion: operativo.delegacion ?? captura.delegacion,
    );
  }
}

class ConduceLegalidadInventarioLegalText {
  const ConduceLegalidadInventarioLegalText._();

  static const String article352Notice =
      'Inventario elaborado antes de iniciar el arrastre y sellado del vehículo, conforme al artículo 352 de la Ley de Movilidad y Seguridad Vial del Estado de Michoacán de Ocampo. Las condiciones, daños y objetos asentados se reciben para su guarda y custodia.';
}

class _InventarioPaper extends StatelessWidget {
  final ConduceLegalidadOperativo operativo;
  final ConduceLegalidadCaptura captura;
  final ConduceLegalidadVehiculo? vehiculo;
  final ConduceLegalidadPersona? persona;
  final int index;
  final int total;
  final bool preview;

  const _InventarioPaper({
    required this.operativo,
    required this.captura,
    required this.vehiculo,
    required this.persona,
    required this.index,
    required this.total,
    required this.preview,
  });

  @override
  Widget build(BuildContext context) {
    final data = _BoletaTicketData(
      operativo: operativo,
      captura: captura,
      vehiculo: vehiculo,
      persona: persona,
      index: index,
      total: total,
    );
    const style = TextStyle(
      color: Colors.black,
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.25,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: style,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'SECRETARÍA DE SEGURIDAD PÚBLICA',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
            ),
            const Text(
              'INVENTARIO DE VEHÍCULO REMITIDO',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
            ),
            const Text(
              'PREVIO AL ARRASTRE · ARTÍCULO 352',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
            ),
            const _TicketDivider(),
            _TicketPair(label: 'Folio', value: data.folio),
            _TicketBlock(
              label: 'NÚMERO DE INVENTARIO',
              value: _value(
                vehiculo?.numeroInventario,
                fallback: 'No capturado',
              ),
            ),
            _TicketPairRow(
              leftLabel: 'Fecha',
              leftValue: _value(captura.fecha),
              rightLabel: 'Hora',
              rightValue: _value(captura.hora),
            ),
            _TicketBlock(label: 'Lugar', value: data.lugar),
            const _TicketDivider(),
            const _TicketSection('DATOS DEL VEHÍCULO'),
            _TicketPairRow(
              leftLabel: 'Placas/permiso',
              leftValue: _value(vehiculo?.placas, fallback: 'No capturado'),
              rightLabel: 'Estado',
              rightValue: _value(
                vehiculo?.estadoPlacas,
                fallback: 'No capturado',
              ),
            ),
            _TicketBlock(label: 'Descripción', value: data.vehiculoDescripcion),
            _TicketBlock(
              label: 'Serie/NIV',
              value: _value(vehiculo?.serie, fallback: 'No capturado'),
            ),
            const _TicketDivider(),
            const _TicketSection('TRASLADO Y CUSTODIA'),
            _TicketBlock(
              label: 'Grúa',
              value: _value(vehiculo?.grua, fallback: 'No capturada'),
            ),
            _TicketBlock(
              label: 'Corralón',
              value: _value(vehiculo?.corralon, fallback: 'No capturado'),
            ),
            if ((vehiculo?.corralonDireccion ?? '').trim().isNotEmpty)
              _TicketBlock(
                label: 'Domicilio del corralón',
                value: vehiculo!.corralonDireccion!.trim(),
              ),
            if ((vehiculo?.corralonTelefono ?? '').trim().isNotEmpty)
              _TicketBlock(
                label: 'Teléfono del corralón',
                value: vehiculo!.corralonTelefono!.trim(),
              ),
            const Text('Número de sello:'),
            const SizedBox(height: 18),
            const _SignatureLine(),
            const SizedBox(height: 6),
            const _TicketSection('CONDICIONES Y CONTENIDO'),
            _TicketBlock(
              label: 'Daños o partes afectadas',
              value: _value(
                vehiculo?.partesDanadas,
                fallback: 'Sin daños capturados',
              ),
            ),
            _TicketBlock(
              label: 'Observaciones registradas',
              value: _value(
                vehiculo?.observaciones,
                fallback: 'Sin observaciones capturadas',
              ),
            ),
            const Text('Objetos y accesorios inventariados:'),
            const SizedBox(height: 4),
            const _HandwrittenLines(lines: 3),
            const SizedBox(height: 6),
            const Text(
              ConduceLegalidadInventarioLegalText.article352Notice,
              textAlign: TextAlign.justify,
              style: TextStyle(fontSize: 10.5),
            ),
            const _TicketDivider(),
            const _TicketSection('NOMBRES Y FIRMAS DE ENTREGA'),
            _InventorySignature(
              title: 'PROPIETARIO / CONDUCTOR',
              name: _value(
                persona?.nombreCompleto,
                fallback: 'Nombre: ______________________________',
              ),
            ),
            _InventorySignature(
              title: 'AGENTE QUE ELABORA',
              name:
                  '${_value(captura.agenteNombre ?? captura.creador?.nombre, fallback: 'Nombre no capturado')} · Placa ${data.placaAgente}',
            ),
            _InventorySignature(
              title: 'OPERADOR DE GRÚA',
              name:
                  '${_value(vehiculo?.grua, fallback: 'Grúa no capturada')}\nNombre del operador: ____________________',
            ),
            Text(
              preview
                  ? 'PREVISUALIZACIÓN LOCAL'
                  : 'Captura #${captura.id} / Operativo #${operativo.id}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _InventorySignature extends StatelessWidget {
  final String title;
  final String name;

  const _InventorySignature({required this.title, required this.name});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
          Text(name),
          const SizedBox(height: 24),
          const _SignatureLine(),
          const Text('Nombre y firma', textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

Uint8List _buildEscPosTicket(
  ConduceLegalidadOperativo operativo,
  ConduceLegalidadCaptura captura,
  _ThermalPaperSize paperSize,
) {
  final text = buildConduceLegalidadTicketText(
    operativo: operativo,
    captura: captura,
    width: paperSize.columns,
  );
  final textBytes = _thermalEncode(text.replaceAll('\n', '\r\n'));
  return Uint8List.fromList(<int>[
    0x1B, 0x40, // Inicializa impresora.
    ...ThermalPrinterService.escPos80mmPrintArea,
    0x1B, 0x21, 0x00, // Fuente A normal y legible.
    0x1B, 0x4D, 0x00, // Selecciona fuente A explícitamente.
    0x1D, 0x21, 0x00, // Tamaño normal.
    0x1B, 0x45, 0x00, // Negritas apagadas.
    0x1B, 0x61, 0x00, // Alineación izquierda; el centrado va en texto.
    ...textBytes,
    ..._thermalTicketBottomFeed,
  ]);
}

String buildConduceLegalidadTicketText({
  required ConduceLegalidadOperativo operativo,
  required ConduceLegalidadCaptura captura,
  int width = 48,
}) {
  final vehiculos = captura.vehiculos.isEmpty
      ? <ConduceLegalidadVehiculo?>[null]
      : captura.vehiculos.cast<ConduceLegalidadVehiculo?>().toList();
  final writer = ThermalTicketRowFormatter(width: width);

  for (var i = 0; i < vehiculos.length; i++) {
    final data = _BoletaTicketData(
      operativo: operativo,
      captura: captura,
      vehiculo: vehiculos[i],
      persona: _personaForTicket(captura, i),
      index: i,
      total: vehiculos.length,
    );
    _writeThermalTicket(writer, data);
    if (i < vehiculos.length - 1) {
      writer.blank();
      writer.blank();
      writer.rule();
      writer.blank();
      writer.blank();
    }
  }

  return writer.toString();
}

String buildConduceLegalidadInventoryTicketText({
  required ConduceLegalidadOperativo operativo,
  required ConduceLegalidadCaptura captura,
  int width = 48,
}) {
  final vehiculos = captura.vehiculos.isEmpty
      ? <ConduceLegalidadVehiculo?>[null]
      : captura.vehiculos.cast<ConduceLegalidadVehiculo?>().toList();
  final writer = ThermalTicketRowFormatter(width: width);

  for (var i = 0; i < vehiculos.length; i++) {
    _writeThermalInventory(
      writer,
      _BoletaTicketData(
        operativo: operativo,
        captura: captura,
        vehiculo: vehiculos[i],
        persona: _personaForTicket(captura, i),
        index: i,
        total: vehiculos.length,
      ),
    );
    if (i < vehiculos.length - 1) {
      writer.blank();
      writer.rule();
      writer.blank();
    }
  }

  return writer.toString();
}

Future<Uint8List> buildConduceLegalidadTicketPdf({
  required ConduceLegalidadOperativo operativo,
  required ConduceLegalidadCaptura captura,
  bool inventory = false,
}) async {
  final text = inventory
      ? buildConduceLegalidadInventoryTicketText(
          operativo: operativo,
          captura: captura,
          width: 72,
        )
      : buildConduceLegalidadTicketText(
          operativo: operativo,
          captura: captura,
          width: 72,
        );
  final document = pw.Document(
    title: inventory ? 'Inventario del vehículo' : 'Boleta de infracción',
    author: 'Secretaría de Seguridad Pública de Michoacán',
    subject: captura.folioPara(
      operativoId: operativo.id,
      prefijo: operativo.ticketFolioPrefix,
    ),
  );

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 30),
      build: (_) => text.split('\n').map((line) {
        return pw.Text(
          line.isEmpty ? ' ' : line,
          style: pw.TextStyle(
            font: pw.Font.courier(),
            fontSize: 7.6,
            lineSpacing: 1.5,
          ),
        );
      }).toList(),
    ),
  );

  return document.save();
}

Uint8List _buildEscPosInventory(
  ConduceLegalidadOperativo operativo,
  ConduceLegalidadCaptura captura,
  _ThermalPaperSize paperSize,
) {
  final text = buildConduceLegalidadInventoryTicketText(
    operativo: operativo,
    captura: captura,
    width: paperSize.columns,
  );
  final textBytes = _thermalEncode(text.replaceAll('\n', '\r\n'));
  return Uint8List.fromList(<int>[
    0x1B,
    0x40,
    ...ThermalPrinterService.escPos80mmPrintArea,
    0x1B,
    0x21,
    0x00,
    0x1B,
    0x4D,
    0x00,
    0x1D,
    0x21,
    0x00,
    0x1B,
    0x45,
    0x00,
    0x1B,
    0x61,
    0x00,
    ...textBytes,
    ..._thermalTicketBottomFeed,
  ]);
}

Uint8List _buildEscPosBatch(
  ConduceLegalidadOperativo operativo,
  ConduceLegalidadCaptura captura,
  _ThermalPaperSize paperSize,
  _PrintQuantities quantities,
) {
  final bytes = BytesBuilder(copy: false);
  for (var i = 0; i < quantities.notifications; i++) {
    bytes.add(_buildEscPosTicket(operativo, captura, paperSize));
  }
  for (var i = 0; i < quantities.inventories; i++) {
    bytes.add(_buildEscPosInventory(operativo, captura, paperSize));
  }
  return bytes.takeBytes();
}

Uint8List _buildEscPosTestTicket(_ThermalPaperSize paperSize) {
  final timestamp = DateTime.now().toString().split('.').first;
  final textBytes = _thermalEncode(
    'SEGURIDAD VIAL\r\n'
    'PRUEBA DE IMPRESIÓN\r\n'
    'Ticket ${paperSize.label}\r\n'
    '$timestamp\r\n'
    'Descripción, prevén, infracción\r\n'
    'Si puedes leer esto, la impresora\r\n'
    'recibió texto ESC/POS desde la app.\r\n',
  );
  return Uint8List.fromList(<int>[
    0x1B,
    0x40,
    ...ThermalPrinterService.escPos80mmPrintArea,
    0x1B,
    0x21,
    0x00,
    0x1B,
    0x4D,
    0x00,
    0x1D,
    0x21,
    0x00,
    0x1B,
    0x45,
    0x00,
    0x1B,
    0x61,
    0x01,
    ...textBytes,
    0x1B,
    0x61,
    0x00,
    ..._thermalTicketBottomFeed,
  ]);
}

const List<int> _thermalTicketBottomFeed = <int>[
  0x0A,
  0x0A,
  0x0A,
  0x0A,
  0x0A,
  0x0A,
  0x0A,
];

void _writeThermalTicket(
  ThermalTicketRowFormatter ticket,
  _BoletaTicketData data,
) {
  ticket.center('SECRETARÍA DE SEGURIDAD PÚBLICA');
  ticket.center('COORDINACIÓN DEL AGRUPAMIENTO DE SEGURIDAD VIAL');
  ticket.blank();
  ticket.center('BOLETA DE NOTIFICACIÓN');
  ticket.center(data.operativo.ticketOperativoTitle);
  ticket.rule();
  ticket.pairRow(
    'Folio',
    data.folio,
    'Municipio',
    _value(data.captura.municipio),
  );
  ticket.pairRow(
    'Fecha',
    _value(data.captura.fecha),
    'Hora',
    _value(data.captura.hora),
  );
  ticket.block('Lugar', data.lugar);
  ticket.rule();
  ticket.section('I. FUNDAMENTO JURÍDICO');
  ticket.block('a) Artículo(s) infringido(s)', data.fundamentoInfraccion);
  ticket.block('b) Los cuales ameritan', data.fundamentoSancion);
  ticket.rule();
  ticket.section('II. MOTIVACIÓN');
  ticket.pairRow(
    'Día',
    _value(data.captura.fecha),
    'Hora',
    _value(data.captura.hora),
  );
  ticket.block('Lugar', data.lugar);
  ticket.block('Descripción breve de la conducta', data.conducta);
  ticket.rule();
  ticket.section('PERSONA INFRACTORA');
  ticket.pair(
    'Nombre',
    _value(
      data.persona?.nombreCompleto,
      fallback: 'No presente o no proporcionado',
    ),
  );
  ticket.block(
    'Domicilio',
    _value(data.persona?.domicilio, fallback: 'No presente o no proporcionado'),
  );
  ticket.rule();
  ticket.section('VEHÍCULO');
  ticket.pairRow(
    'Placas/permiso',
    _value(data.vehiculo?.placas, fallback: 'No capturado'),
    'Estado placas',
    _value(data.vehiculo?.estadoPlacas, fallback: 'No capturado'),
  );
  ticket.block(
    'NÚMERO DE INVENTARIO',
    _value(data.vehiculo?.numeroInventario, fallback: 'No capturado'),
  );
  ticket.block(
    'CORRALÓN DE DESTINO',
    _value(data.vehiculo?.corralon, fallback: 'No capturado'),
  );
  ticket.block('Descripción', data.vehiculoDescripcion);
  if (data.mostrarInformacionLiberacion) {
    ticket.rule();
    ticket.section('LIBERACIÓN DEL VEHÍCULO');
    ticket.block('Trámite', data.informacionLiberacionVehiculo);
    ticket.compactColumns('REQUISITO', 'FUNDAMENTO');
    for (final requisito
        in ConduceLegalidadBoletaLegalText.requisitosLiberacion) {
      ticket.compactColumns(requisito.requisito, requisito.fundamentoCompacto);
    }
  }
  ticket.rule();
  ticket.section('LICENCIA O PERMISO');
  ticket.pairRow(
    'Tipo',
    _value(data.persona?.tipoLicencia, fallback: 'No capturado'),
    'Número',
    _value(data.persona?.numeroLicencia, fallback: 'No capturado'),
  );
  ticket.pairRow(
    'Estado',
    _value(data.persona?.estadoLicencia, fallback: 'No capturado'),
    'Vigencia',
    data.vigenciaLicencia,
  );
  ticket.rule();
  ticket.section('FIRMA Y MANIFESTACIÓN');
  ticket.line('Firma de la persona infractora:');
  ticket.blank();
  ticket.blank();
  ticket.line(ThermalTicketRowFormatter.repeat('_', ticket.width));
  ticket.blank();
  ticket.line('Manifestación de inconformidad');
  ticket.line('(opcional):');
  ticket.blank();
  ticket.line(ThermalTicketRowFormatter.repeat('_', ticket.width));
  ticket.blank();
  ticket.line(ThermalTicketRowFormatter.repeat('_', ticket.width));
  ticket.blank();
  ticket.line(ThermalTicketRowFormatter.repeat('_', ticket.width));
  ticket.rule();
  ticket.section('RESPONSABLES DEL OPERATIVO');
  ticket.block(data.coordinadorCargo, data.coordinadorNombre);
  ticket.block(
    'Supervisión operativa',
    '${data.supervisorNombre}\n${data.supervisorCargo}',
  );
  ticket.rule();
  ticket.section('AGENTE');
  ticket.pair(
    'Nombre',
    _value(
      data.captura.agenteNombre ?? data.captura.creador?.nombre,
      fallback: 'No capturado',
    ),
  );
  ticket.pair('No. placa', data.placaAgente);
  ticket.block('Adscripcion', data.adscripcionAgente);
  ticket.blank();
  ticket.line('Firma autógrafa/electrónica:');
  ticket.blank();
  ticket.blank();
  ticket.line(ThermalTicketRowFormatter.repeat('_', ticket.width));
  ticket.blank();
  ticket.center(
    'Captura #${data.captura.id} / Operativo #${data.operativo.id}',
  );
}

void _writeThermalInventory(
  ThermalTicketRowFormatter ticket,
  _BoletaTicketData data,
) {
  final line = ThermalTicketRowFormatter.repeat('_', ticket.width);
  ticket.center('SECRETARÍA DE SEGURIDAD PÚBLICA');
  ticket.center('INVENTARIO DE VEHÍCULO REMITIDO');
  ticket.center('PREVIO AL ARRASTRE - ARTÍCULO 352');
  ticket.rule();
  ticket.pairRow(
    'Folio',
    data.folio,
    'Inventario',
    _value(data.vehiculo?.numeroInventario, fallback: 'No capturado'),
  );
  ticket.pairRow(
    'Fecha',
    _value(data.captura.fecha),
    'Hora',
    _value(data.captura.hora),
  );
  ticket.block('Lugar', data.lugar);
  ticket.rule();
  ticket.section('DATOS DEL VEHÍCULO');
  ticket.pairRow(
    'Placas/permiso',
    _value(data.vehiculo?.placas, fallback: 'No capturado'),
    'Estado',
    _value(data.vehiculo?.estadoPlacas, fallback: 'No capturado'),
  );
  ticket.block('Descripción', data.vehiculoDescripcion);
  ticket.block(
    'Serie/NIV',
    _value(data.vehiculo?.serie, fallback: 'No capturado'),
  );
  ticket.rule();
  ticket.section('TRASLADO Y CUSTODIA');
  ticket.block('Grúa', _value(data.vehiculo?.grua, fallback: 'No capturada'));
  ticket.block(
    'Corralón',
    _value(data.vehiculo?.corralon, fallback: 'No capturado'),
  );
  if ((data.vehiculo?.corralonDireccion ?? '').trim().isNotEmpty) {
    ticket.block(
      'Domicilio del corralón',
      data.vehiculo!.corralonDireccion!.trim(),
    );
  }
  if ((data.vehiculo?.corralonTelefono ?? '').trim().isNotEmpty) {
    ticket.block(
      'Teléfono del corralón',
      data.vehiculo!.corralonTelefono!.trim(),
    );
  }
  ticket.line('Número de sello:');
  ticket.blank();
  ticket.line(line);
  ticket.rule();
  ticket.section('CONDICIONES Y CONTENIDO');
  ticket.block(
    'Daños o partes afectadas',
    _value(data.vehiculo?.partesDanadas, fallback: 'Sin daños capturados'),
  );
  ticket.block(
    'Observaciones registradas',
    _value(
      data.vehiculo?.observaciones,
      fallback: 'Sin observaciones capturadas',
    ),
  );
  ticket.line('Objetos y accesorios inventariados:');
  ticket.blank();
  ticket.line(line);
  ticket.blank();
  ticket.line(line);
  ticket.blank();
  ticket.line(line);
  ticket.blank();
  ticket.block(
    'Constancia',
    ConduceLegalidadInventarioLegalText.article352Notice,
  );
  ticket.rule();
  ticket.section('NOMBRES Y FIRMAS DE ENTREGA');
  _writeThermalInventorySignature(
    ticket,
    'PROPIETARIO / CONDUCTOR',
    _value(
      data.persona?.nombreCompleto,
      fallback: 'Nombre: __________________________',
    ),
  );
  _writeThermalInventorySignature(
    ticket,
    'AGENTE QUE ELABORA',
    '${_value(data.captura.agenteNombre ?? data.captura.creador?.nombre, fallback: 'Nombre no capturado')} / Placa ${data.placaAgente}',
  );
  _writeThermalInventorySignature(
    ticket,
    'OPERADOR DE GRÚA',
    '${_value(data.vehiculo?.grua, fallback: 'Grúa no capturada')}\nNombre del operador: ____________________',
  );
  ticket.center(
    'Captura #${data.captura.id} / Operativo #${data.operativo.id}',
  );
}

void _writeThermalInventorySignature(
  ThermalTicketRowFormatter ticket,
  String title,
  String name,
) {
  ticket.line(title);
  ticket.block('Nombre', name);
  ticket.blank();
  ticket.blank();
  ticket.line(ThermalTicketRowFormatter.repeat('_', ticket.width));
  ticket.center('Nombre y firma');
  ticket.blank();
}

class _BoletaTicketData {
  final ConduceLegalidadOperativo operativo;
  final ConduceLegalidadCaptura captura;
  final ConduceLegalidadVehiculo? vehiculo;
  final ConduceLegalidadPersona? persona;
  final int index;
  final int total;

  const _BoletaTicketData({
    required this.operativo,
    required this.captura,
    required this.vehiculo,
    required this.persona,
    required this.index,
    required this.total,
  });

  String get folio {
    final suffix = total > 1 ? '-${index + 1}' : '';
    return '${captura.folioPara(operativoId: operativo.id, prefijo: operativo.ticketFolioPrefix)}$suffix';
  }

  String get supervisorNombre => operativo.ticketSupervisorNombre;

  String get supervisorCargo => operativo.ticketSupervisorCargo;

  String get coordinadorNombre =>
      ConduceLegalidadOperativo.ticketCoordinadorNombre;

  String get coordinadorCargo =>
      ConduceLegalidadOperativo.ticketCoordinadorCargo;

  String get lugar {
    final operativoDireccion = operativo.direccionCompleta;
    final parts = <String>[
      if ((captura.lugar ?? '').trim().isNotEmpty) captura.lugar!.trim(),
      if (operativoDireccion.trim().isNotEmpty &&
          operativo.lugarConNumero.trim() != captura.lugar?.trim())
        operativoDireccion.trim(),
    ];
    if (parts.isEmpty) return 'No capturado';
    return parts.join(' / ');
  }

  String get fundamentoInfraccion {
    return ConduceLegalidadBoletaLegalText.fundamentoInfraccion(
      captura,
      vehiculo,
      persona,
    );
  }

  String get fundamentoSancion {
    return ConduceLegalidadBoletaLegalText.fundamentoSancion(
      captura,
      vehiculo,
      persona,
    );
  }

  String get conducta {
    return ConduceLegalidadBoletaLegalText.conducta(captura, vehiculo, persona);
  }

  String get vehiculoDescripcion {
    final title = _joinUnique(
      [
        vehiculo?.marca,
        vehiculo?.linea,
        vehiculo?.modelo,
        vehiculo?.tipoGeneral,
        vehiculo?.tipo,
        vehiculo?.color,
      ],
      separator: ' ',
      fallback: '',
    );
    final serie = _value(vehiculo?.serie, fallback: '');
    final servicio = _value(vehiculo?.tipoServicio, fallback: '');
    return _joinUnique([
      title.isNotEmpty ? title : null,
      serie.isNotEmpty ? 'Serie: $serie' : null,
      servicio.isNotEmpty ? 'Servicio: $servicio' : null,
    ], fallback: 'No capturado');
  }

  String get vigenciaLicencia {
    if (persona?.permanente == true) return 'Permanente';
    return _value(persona?.vigenciaLicencia, fallback: 'No capturado');
  }

  String get placaAgente {
    return _value(
      captura.agenteNumeroPlaca ?? captura.creador?.placa,
      fallback: 'Pendiente de captura en Personal',
    );
  }

  String get adscripcionAgente {
    return _ticketAdscripcionAgente(operativo, captura);
  }

  bool get mostrarInformacionLiberacion {
    return ConduceLegalidadBoletaLegalText.requiereInformacionLiberacion(
      vehiculo,
    );
  }

  String get informacionLiberacionVehiculo {
    final delegacion = operativo.delegacion ?? captura.delegacion;
    return ConduceLegalidadBoletaLegalText.informacionLiberacion(
      vehiculo,
      esDelegaciones:
          _esUnidadDelegaciones(operativo, captura) &&
          !_esOperativoDelegacionesMorelia(operativo, captura),
      delegacion: delegacion,
    );
  }
}

class ThermalTicketRowFormatter {
  final int width;

  final StringBuffer _buffer = StringBuffer();

  ThermalTicketRowFormatter({required this.width});

  void center(String text) {
    for (final line in _wrapText(text, width)) {
      final padding = ((width - line.length) / 2)
          .floor()
          .clamp(0, width)
          .toInt();
      _buffer.writeln('${repeat(' ', padding)}$line');
    }
  }

  void section(String text) {
    center(text);
  }

  void pair(String label, String value) {
    final cleanLabel = _thermalClean(label);
    final cleanValue = _thermalClean(value);
    final prefix = '$cleanLabel: ';
    final singleLine =
        !cleanValue.contains('\n') &&
        prefix.length + cleanValue.length <= width;
    if (singleLine) {
      line('$prefix$cleanValue');
      return;
    }

    line('$cleanLabel:');
    _writeWrappedParagraphs(cleanValue, indent: 2);
  }

  void pairRow(
    String leftLabel,
    String leftValue,
    String rightLabel,
    String rightValue,
  ) {
    final left = '${_thermalClean(leftLabel)}: ${_thermalClean(leftValue)}';
    final right = '${_thermalClean(rightLabel)}: ${_thermalClean(rightValue)}';
    final spaces = width - left.length - right.length;
    if (!left.contains('\n') && !right.contains('\n') && spaces >= 2) {
      line('$left${repeat(' ', spaces)}$right');
      return;
    }

    pair(leftLabel, leftValue);
    pair(rightLabel, rightValue);
  }

  void block(String label, String value) {
    line('${_thermalClean(label)}:');
    _writeWrappedParagraphs(value, indent: 2);
  }

  void compactColumns(String left, String right) {
    final rightWidth = width >= 48 ? 15 : 12;
    const gap = 1;
    final leftWidth = width - rightWidth - gap;
    final leftLines = _wrapText(left, leftWidth);
    final rightLines = _wrapText(right, rightWidth);
    final rows = leftLines.length > rightLines.length
        ? leftLines.length
        : rightLines.length;

    for (var index = 0; index < rows; index += 1) {
      final leftLine = index < leftLines.length ? leftLines[index] : '';
      final rightIndex = index - (rows - rightLines.length);
      final rightLine = rightIndex >= 0 && rightIndex < rightLines.length
          ? rightLines[rightIndex]
          : '';
      final padding = leftWidth - leftLine.length;
      line('$leftLine${repeat(' ', padding + gap)}$rightLine');
    }
  }

  void rule() {
    line(repeat('-', width));
  }

  void blank() {
    _buffer.writeln();
  }

  void line(String text) {
    _buffer.writeln(_thermalClean(text));
  }

  void _writeWrappedParagraphs(String text, {required int indent}) {
    final paragraphs = _thermalClean(text).split(RegExp(r'\r?\n'));
    for (final paragraph in paragraphs) {
      final lines = _wrapText(paragraph, width - indent);
      for (final line in lines) {
        _buffer.writeln('${repeat(' ', indent)}$line');
      }
    }
  }

  @override
  String toString() => _buffer.toString();

  static String repeat(String value, int count) {
    if (count <= 0) return '';
    return List<String>.filled(count, value).join();
  }
}

enum _ThermalPaperSize {
  paper80mm('80 mm', 48);

  final String label;
  final int columns;

  const _ThermalPaperSize(this.label, this.columns);
}

ConduceLegalidadPersona? _personaForTicket(
  ConduceLegalidadCaptura captura,
  int index,
) {
  if (captura.personas.isEmpty) return null;
  if (captura.personas.length > index) return captura.personas[index];
  return captura.personas.first;
}

class _BoletaInfractionEntry {
  final String label;
  final ConduceLegalidadFundamento? infraccion;
  final String? fallbackLegal;
  final ConduceLegalidadVehiculo? vehiculo;

  const _BoletaInfractionEntry({
    required this.label,
    required this.infraccion,
    required this.fallbackLegal,
    this.vehiculo,
  });
}

class LiberacionRequisito {
  final String requisito;
  final String fundamento;
  final String fundamentoCompacto;

  const LiberacionRequisito(
    this.requisito,
    this.fundamento,
    this.fundamentoCompacto,
  );
}

class ConduceLegalidadBoletaLegalText {
  static const String _reglamento =
      'del Reglamento de la Ley de Movilidad y Seguridad Vial del Estado de Michoacán';
  static const String _ley =
      'de la Ley de Movilidad y Seguridad Vial del Estado de Michoacán de Ocampo';
  static const Set<String> _articulosLey = {'328', '333', '352'};

  static const List<LiberacionRequisito>
  requisitosLiberacion = <LiberacionRequisito>[
    LiberacionRequisito(
      'Solicitud de liberación',
      'Art. 672, fracc. I, inciso a)',
      'Art. 672-I-a)',
    ),
    LiberacionRequisito(
      'Identificación oficial vigente',
      'Art. 672, fracc. I, inciso b)',
      'Art. 672-I-b)',
    ),
    LiberacionRequisito(
      'Factura, carta factura vigente o acreditación de posesión legítima mediante tarjeta de circulación',
      'Art. 672, fracc. I, inciso c)',
      'Art. 672-I-c)',
    ),
    LiberacionRequisito(
      'Tarjeta de circulación y placa o permiso provisional vigentes, según corresponda',
      'Art. 672, fracc. I, inciso d)',
      'Art. 672-I-d)',
    ),
    LiberacionRequisito(
      'Licencia de conducir correspondiente',
      'Art. 510',
      'Art. 510',
    ),
    LiberacionRequisito(
      'Estar al corriente en pagos de placas y/o refrendos',
      'Art. 510',
      'Art. 510',
    ),
    LiberacionRequisito(
      'Oficio de liberación para retirar el vehículo del depósito',
      'Art. 673, fracc. I',
      'Art. 673-I',
    ),
    LiberacionRequisito(
      'Pago de arrastre, salvamento y depósito, cuando procedan',
      'Art. 673, fracc. III',
      'Art. 673-III',
    ),
  ];

  static String get requisitosLiberacionTexto => requisitosLiberacion
      .asMap()
      .entries
      .map(
        (entry) =>
            '${entry.key + 1}. ${entry.value.requisito} — ${entry.value.fundamento}',
      )
      .join('\n');

  static String fundamentoInfraccion(
    ConduceLegalidadCaptura captura,
    ConduceLegalidadVehiculo? vehiculo,
    ConduceLegalidadPersona? persona,
  ) {
    final blocks = <String>[];
    for (final entry in _entries(captura, vehiculo, persona)) {
      final referencias = _referenciasLegales(entry.infraccion);
      final fallback = referencias.isEmpty
          ? _sanitizedFallback(entry.fallbackLegal)
          : null;
      final lines = <String>[...referencias, ?fallback];
      if (lines.isNotEmpty) {
        blocks.add(_entryBlock(entry.label, lines));
      }
    }

    return blocks.isEmpty ? 'Pendiente de catálogo legal' : blocks.join('\n');
  }

  static String fundamentoSancion(
    ConduceLegalidadCaptura captura,
    ConduceLegalidadVehiculo? vehiculo,
    ConduceLegalidadPersona? persona,
  ) {
    final consecuencias = <MapEntry<String, String>>[];
    for (final entry in _entries(captura, vehiculo, persona)) {
      final sancion = _sancionAplicable(
        entry.infraccion,
        entry.vehiculo,
        incluirRetencion: entry.vehiculo != null,
      );
      if (sancion != null) {
        consecuencias.add(MapEntry(entry.label, _compactSancion(sancion)));
      }
    }

    if (consecuencias.isEmpty && requiereInformacionLiberacion(vehiculo)) {
      return 'remisión o retiro del vehículo al depósito.';
    }

    if (consecuencias.length == 1) return consecuencias.first.value;
    if (consecuencias.isEmpty) return 'consecuencia pendiente de catálogo.';

    return consecuencias
        .map((entry) => '${entry.key}: ${entry.value}')
        .join('\n');
  }

  static String _compactSancion(String value) {
    final text = value
        .replaceFirst(RegExp(r'^Sanción aplicable:\s*'), '')
        .trim();
    return _lowerFirst(text);
  }

  static String conducta(
    ConduceLegalidadCaptura captura,
    ConduceLegalidadVehiculo? vehiculo,
    ConduceLegalidadPersona? persona,
  ) {
    final infraccionesCaptura = captura.fundamentos.isNotEmpty
        ? captura.fundamentos
        : [if (captura.infraccion != null) captura.infraccion!];
    final infraccionVehiculo = vehiculo?.infraccion;
    final infraccionPersona = persona?.infraccion;
    return _joinUnique([
      captura.narrativa,
      ...infraccionesCaptura.map((item) => item.narrativaSugerida),
      infraccionPersona?.narrativaSugerida,
      infraccionVehiculo?.narrativaSugerida,
      ...infraccionesCaptura.map(_conductaCatalogo),
      _conductaCatalogo(infraccionPersona),
      _conductaCatalogo(infraccionVehiculo),
      vehiculo?.observaciones,
      persona?.observaciones,
    ], fallback: 'No capturada');
  }

  static bool requiereInformacionLiberacion(
    ConduceLegalidadVehiculo? vehiculo,
  ) {
    final infraccion = vehiculo?.infraccion;
    return (vehiculo?.retencionVehiculo ?? false) ||
        (infraccion?.retencionVehiculo ?? false) ||
        (infraccion?.depositoSiSinPersonaHabilitada ?? false);
  }

  static String informacionLiberacion(
    ConduceLegalidadVehiculo? vehiculo, {
    bool esDelegaciones = false,
    ConduceLegalidadRef? delegacion,
  }) {
    final deposito = _cleanValue(vehiculo?.corralon);
    final retiro = deposito == null
        ? 'La entrega física se realizará conforme al depósito vehicular autorizado que corresponda.'
        : 'La entrega física se realizará en $deposito, previa autorización.';

    if (esDelegaciones) {
      final nombre = _cleanValue(delegacion?.nombre);
      final direccion = _cleanValue(delegacion?.direccionCompleta);
      final oficina = nombre == null
          ? 'la delegación correspondiente'
          : 'la Delegación de $nombre';
      final ubicacion = direccion == null ? '' : ', ubicada en $direccion';

      return 'Para iniciar el trámite de liberación del vehículo, la persona interesada deberá acudir a $oficina$ubicacion, en un horario de 9:00 a. m. a 3:00 p. m., con identificación oficial y documentación que acredite propiedad o legítima posesión. $retiro';
    }

    return '$justiciaCivicaVehicleReleaseNotice $retiro';
  }

  static List<_BoletaInfractionEntry> _entries(
    ConduceLegalidadCaptura captura,
    ConduceLegalidadVehiculo? vehiculo,
    ConduceLegalidadPersona? persona,
  ) {
    if (captura.fundamentos.isNotEmpty) {
      final multiples = captura.fundamentos.length > 1;
      return captura.fundamentos
          .asMap()
          .entries
          .map((entry) {
            final fundamento = entry.value;
            return _BoletaInfractionEntry(
              label: multiples ? 'Fundamento ${entry.key + 1}' : 'Intervención',
              infraccion: fundamento,
              fallbackLegal: fundamento.fundamentoLegal,
              vehiculo: vehiculo,
            );
          })
          .toList(growable: false);
    }

    if (captura.infraccion != null ||
        _cleanValue(captura.fundamentoLegal) != null) {
      return <_BoletaInfractionEntry>[
        _BoletaInfractionEntry(
          label: 'Intervención',
          infraccion: captura.infraccion,
          fallbackLegal: captura.fundamentoLegal,
          vehiculo: vehiculo,
        ),
      ];
    }

    return <_BoletaInfractionEntry>[
      if (persona?.infraccion != null ||
          _cleanValue(persona?.fundamentoLegal) != null)
        _BoletaInfractionEntry(
          label: 'Persona infractora',
          infraccion: persona?.infraccion,
          fallbackLegal: persona?.fundamentoLegal,
        ),
      if (vehiculo?.infraccion != null ||
          _cleanValue(vehiculo?.fundamentoLegal) != null ||
          (vehiculo?.retencionVehiculo ?? false))
        _BoletaInfractionEntry(
          label: 'Vehículo',
          infraccion: vehiculo?.infraccion,
          fallbackLegal: vehiculo?.fundamentoLegal,
          vehiculo: vehiculo,
        ),
    ];
  }

  static String _entryBlock(String label, List<String> lines) {
    return '$label:\n${lines.map((line) => '- $line').join('\n')}';
  }

  static List<String> _referenciasLegales(
    ConduceLegalidadFundamento? infraccion,
  ) {
    if (infraccion == null) return const <String>[];

    final articulos = _numbers(infraccion.articulo);
    if (articulos.isNotEmpty) {
      final fraccion = _fracciones(infraccion.fraccion);
      final inciso = _incisos(infraccion.inciso);
      return articulos
          .map((articulo) {
            final partes = <String>['Artículo $articulo'];
            if (fraccion != null) partes.add(fraccion);
            if (inciso != null) partes.add(inciso);
            return '${partes.join(', ')} ${_normativaPara(infraccion, articulo)}.';
          })
          .toList(growable: false);
    }

    final corta = _cleanValue(infraccion.referenciaLegalCorta);
    if (corta == null || _looksLikeInternalCode(corta)) return const <String>[];

    final normalizada = corta
        .replaceAll(RegExp(r'\bArt\.\s*'), 'Artículo ')
        .replaceAll(RegExp(r'\bArticulos\b'), 'Artículos')
        .replaceAll(RegExp(r'\bArticulo\b'), 'Artículo')
        .replaceAll(RegExp(r'\bfracc\.\s*'), 'fracción ')
        .replaceAll(RegExp(r'\bfraccion\b'), 'fracción');
    return <String>[_sentence('$normalizada ${_normativaPara(infraccion)}')];
  }

  static String _normativaPara(
    ConduceLegalidadFundamento infraccion, [
    String? articulo,
  ]) {
    final fundamento = _cleanValue(infraccion.fundamentoLegal)?.toLowerCase();
    if (fundamento != null) {
      if (fundamento.contains('reglamento de la ley')) return _reglamento;
      if (fundamento.contains('ley de movilidad y seguridad vial')) return _ley;
    }

    final numeros = articulo == null
        ? _numbers(infraccion.articulo)
        : <String>[articulo];
    return numeros.any(_articulosLey.contains) ? _ley : _reglamento;
  }

  static String? _sancionAplicable(
    ConduceLegalidadFundamento? infraccion,
    ConduceLegalidadVehiculo? vehiculo, {
    bool incluirRetencion = true,
  }) {
    if (infraccion == null) {
      return requiereInformacionLiberacion(vehiculo)
          ? 'Sanción aplicable: remisión o retiro del vehículo al depósito.'
          : null;
    }

    final partes = <String>[
      if (infraccion.amonestacion) 'amonestación a la persona infractora',
      if (infraccion.arrestoPersona) 'arresto de la persona hasta por 36 horas',
      if (infraccion.suspensionLicencia)
        'suspensión de la licencia o permiso para conducir',
      if (infraccion.cancelacionLicencia)
        'cancelación de la licencia o permiso para conducir',
      if (infraccion.puntos > 0)
        'penalización de ${infraccion.puntos} ${infraccion.puntos == 1 ? 'punto' : 'puntos'} en la licencia para conducir',
      if (incluirRetencion &&
          ((vehiculo?.retencionVehiculo ?? false) ||
              infraccion.retencionVehiculo))
        'remisión o retiro del vehículo al depósito',
      if (incluirRetencion &&
          !(vehiculo?.retencionVehiculo ?? false) &&
          !infraccion.retencionVehiculo &&
          infraccion.depositoSiSinPersonaHabilitada)
        'depósito del vehículo cuando no exista persona legalmente habilitada para hacerse cargo inmediato',
    ];

    if (partes.isEmpty) {
      final resumen = _cleanValue(infraccion.resumenSanciones);
      if (resumen == null || resumen == 'sin sanción registrada') return null;
      partes.add(resumen.replaceAll(' + ', '; '));
    }

    return 'Sanción aplicable: ${_humanJoin(partes)}.';
  }

  static String? _conductaCatalogo(ConduceLegalidadFundamento? infraccion) {
    final texto =
        _cleanValue(infraccion?.descripcion) ??
        _cleanValue(infraccion?.nombre) ??
        _cleanValue(infraccion?.textoOperativo);
    if (texto == null || _looksLikeInternalCode(texto)) return null;
    return 'La conducta asentada consiste en: ${_lowerFirst(texto)}.';
  }

  static String? _fracciones(String? raw) {
    final text = _cleanValue(raw);
    if (text == null) return null;
    final plural =
        text.contains(',') || text.contains('-') || text.contains(' y ');
    return '${plural ? 'fracciones' : 'fracción'} $text';
  }

  static String? _incisos(String? raw) {
    final text = _cleanValue(raw);
    if (text == null) return null;
    final values = text
        .split(RegExp(r'\s*(?:,|;|\sy\s)\s*'))
        .map(_cleanValue)
        .whereType<String>()
        .map((value) => value.endsWith(')') ? value : '$value)')
        .toList();
    if (values.isEmpty) return null;
    return values.length == 1
        ? 'inciso ${values.first}'
        : 'incisos ${_humanJoin(values)}';
  }

  static List<String> _numbers(String? raw) {
    final text = _cleanValue(raw);
    if (text == null) return const <String>[];
    return RegExp(r'\d+')
        .allMatches(text)
        .map((match) => match.group(0))
        .whereType<String>()
        .toSet()
        .toList();
  }

  static String? _sanitizedFallback(String? raw) {
    final text = _cleanValue(raw);
    if (text == null) return null;

    final lines = text
        .split(RegExp(r'\r?\n'))
        .map(_cleanValue)
        .whereType<String>()
        .where((line) => !_looksLikeInternalCode(line))
        .map(
          (line) => line
              .replaceAll(RegExp(r'\b(?:ART|OP_CL)[A-Z0-9_]{4,}\b'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim(),
        )
        .where((line) => line.isNotEmpty)
        .toList();

    if (lines.isEmpty) return null;
    return lines.join('\n');
  }

  static String? _cleanValue(String? value) {
    final text = value?.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text == null || text.isEmpty) return null;
    return text;
  }

  static String _humanJoin(List<String> values) {
    if (values.length <= 1) return values.join();
    if (values.length == 2) return '${values[0]} y ${values[1]}';
    return '${values.take(values.length - 1).join(', ')} y ${values.last}';
  }

  static String _sentence(String value) {
    final text = value.trim();
    return text.endsWith('.') ? text : '$text.';
  }

  static String _lowerFirst(String value) {
    final text = value.trim();
    if (text.isEmpty) return text;
    return text[0].toLowerCase() + text.substring(1);
  }

  static bool _looksLikeInternalCode(String value) {
    return RegExp(r'^(?:ART\d+|OP_CL)[A-Z0-9_]*$').hasMatch(value.trim());
  }
}

List<String> _wrapText(String text, int width) {
  final maxWidth = width <= 0 ? 1 : width;
  final normalized = _thermalClean(
    text,
  ).replaceAll(RegExp(r'[ \t]+'), ' ').trim();
  if (normalized.isEmpty) return const <String>[''];

  final lines = <String>[];
  var current = '';
  for (final rawWord in normalized.split(' ')) {
    var word = rawWord;
    while (word.length > maxWidth) {
      if (current.isNotEmpty) {
        lines.add(current);
        current = '';
      }
      lines.add(word.substring(0, maxWidth));
      word = word.substring(maxWidth);
    }
    if (word.isEmpty) continue;

    if (current.isEmpty) {
      current = word;
    } else if (current.length + 1 + word.length <= maxWidth) {
      current = '$current $word';
    } else {
      lines.add(current);
      current = word;
    }
  }

  if (current.isNotEmpty) lines.add(current);
  return lines.isEmpty ? const <String>[''] : lines;
}

String _thermalClean(String value) {
  final replacements = <String, String>{
    'À': 'A',
    'Á': 'A',
    'Â': 'A',
    'Ã': 'A',
    'Ä': 'A',
    'Å': 'A',
    'Æ': 'AE',
    'Ç': 'C',
    'È': 'E',
    'É': 'E',
    'Ê': 'E',
    'Ë': 'E',
    'Ì': 'I',
    'Í': 'I',
    'Î': 'I',
    'Ï': 'I',
    'Ñ': 'N',
    'Ò': 'O',
    'Ó': 'O',
    'Ô': 'O',
    'Õ': 'O',
    'Ö': 'O',
    'Œ': 'OE',
    'Ù': 'U',
    'Ú': 'U',
    'Û': 'U',
    'Ü': 'U',
    'Ý': 'Y',
    'Ÿ': 'Y',
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'æ': 'ae',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'œ': 'oe',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'ß': 'ss',
    '¿': '?',
    '¡': '!',
    '°': ' grados',
    'º': 'o',
    'ª': 'a',
    '“': '"',
    '”': '"',
    '‘': "'",
    '’': "'",
    '–': '-',
    '—': '-',
    '…': '...',
    ' ': ' ',
  };

  var text = value;
  for (final entry in replacements.entries) {
    text = text.replaceAll(entry.key, entry.value);
  }
  return text.replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E]'), '');
}

List<int> _thermalEncode(String value) => _thermalClean(value).codeUnits;

class _TicketCenter extends StatelessWidget {
  final List<Widget> children;

  const _TicketCenter({required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _TicketDivider extends StatelessWidget {
  const _TicketDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Colors.black, width: 1)),
        ),
        child: SizedBox(height: 0),
      ),
    );
  }
}

class _TicketSection extends StatelessWidget {
  final String text;

  const _TicketSection(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
    );
  }
}

class _TicketPair extends StatelessWidget {
  final String label;
  final String value;

  const _TicketPair({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 102,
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

class _TicketPairRow extends StatelessWidget {
  final String leftLabel;
  final String leftValue;
  final String rightLabel;
  final String rightValue;

  const _TicketPairRow({
    required this.leftLabel,
    required this.leftValue,
    required this.rightLabel,
    required this.rightValue,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _TicketInlinePair(leftLabel, leftValue)),
          const SizedBox(width: 8),
          Expanded(child: _TicketInlinePair(rightLabel, rightValue)),
        ],
      ),
    );
  }
}

class _TicketInlinePair extends StatelessWidget {
  final String label;
  final String value;

  const _TicketInlinePair(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          TextSpan(text: value),
        ],
      ),
    );
  }
}

class _TicketBlock extends StatelessWidget {
  final String label;
  final String value;

  const _TicketBlock({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label:', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 1),
          Text(value),
        ],
      ),
    );
  }
}

class _LiberacionRequirementsTable extends StatelessWidget {
  const _LiberacionRequirementsTable();

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(fontWeight: FontWeight.w900, fontSize: 9);
    const cellStyle = TextStyle(fontSize: 9, height: 1.12);
    const border = BorderSide(color: Colors.black, width: 0.45);

    Widget row(String requisito, String fundamento, {bool header = false}) {
      final style = header ? headerStyle : cellStyle;
      return DecoratedBox(
        decoration: const BoxDecoration(border: Border(bottom: border)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: Text(requisito, style: style)),
              const SizedBox(width: 5),
              Expanded(flex: 3, child: Text(fundamento, style: style)),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'REQUISITOS PARA LA LIBERACIÓN',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 10),
          ),
          row('REQUISITO', 'FUNDAMENTO', header: true),
          for (final item
              in ConduceLegalidadBoletaLegalText.requisitosLiberacion)
            row(item.requisito, item.fundamento),
        ],
      ),
    );
  }
}

class _SignatureLine extends StatelessWidget {
  const _SignatureLine();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.black, width: 1)),
      ),
      child: SizedBox(height: 1),
    );
  }
}

class _HandwrittenLines extends StatelessWidget {
  final int lines;

  const _HandwrittenLines({required this.lines});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < lines; i++) ...[
          const SizedBox(height: 14),
          const _SignatureLine(),
        ],
      ],
    );
  }
}

class _BoletaStatusPanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const _BoletaStatusPanel({
    required this.icon,
    required this.title,
    required this.message,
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
          const SizedBox(height: 8),
          Text(message, style: TextStyle(color: Colors.grey.shade700)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

class _BoletaPreviewData {
  final ConduceLegalidadOperativo operativo;
  final ConduceLegalidadCaptura captura;

  const _BoletaPreviewData({required this.operativo, required this.captura});

  static _BoletaPreviewData create({
    ConduceLegalidadModule module = ConduceLegalidadModule.conduceLegalidad,
  }) {
    final today = _date(DateTime.now());
    final now = TimeOfDay.now();
    final hour =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    const infraccion = ConduceLegalidadFundamento(
      id: 10,
      codigo: 'OP_CL_SIN_LICENCIA_SIN_HABILITADO',
      nombre: 'Persona sin licencia y sin persona habilitada inmediata',
      articulo: '402; 700; 702',
      referenciaLegalCorta: 'Artículos 402, 700 y 702',
      puntos: 0,
      retencionVehiculo: true,
      resumenSanciones: 'remisión o retiro del vehículo al depósito',
      fundamentoLegal:
          'Fundamento operativo compuesto relativo a licencia vigente y retiro del vehículo cuando no existe persona legalmente habilitada para hacerse cargo inmediato.',
      narrativaSugerida:
          'Conduce motocicleta sin licencia o permiso vigente, sin persona habilitada que pueda hacerse cargo inmediato del vehículo.',
    );

    return _BoletaPreviewData(
      operativo: ConduceLegalidadOperativo(
        id: 1,
        nombre: module.operativoNombre,
        tipoOperativo: module.id,
        fecha: today,
        horaInicio: hour,
        municipio: 'Morelia',
        lugar: 'Av. Camelinas y Ventura Puente',
        colonia: 'Félix Ireta',
        estado: 'activo',
        totalCapturas: 1,
        misCapturas: 1,
      ),
      captura: ConduceLegalidadCaptura(
        id: 125,
        operativoId: 1,
        creador: const ConduceLegalidadUserRef(
          id: 7,
          nombre: 'Agente de Seguridad Vial',
        ),
        unidad: const ConduceLegalidadRef(
          id: 1,
          nombre: 'Unidad de Atencion a Siniestros',
        ),
        delegacion: const ConduceLegalidadRef(id: 1, nombre: 'Morelia'),
        fecha: today,
        hora: hour,
        municipio: 'Morelia',
        lugar: 'Av. Camelinas y Ventura Puente',
        narrativa:
            'Se detecta motocicleta circulando durante operativo Conduce con Legalidad; la persona conductora no exhibe licencia vigente ni presenta persona habilitada inmediata.',
        canEdit: false,
        vehiculos: const [
          ConduceLegalidadVehiculo(
            marca: 'Italika',
            modelo: '2024',
            tipoGeneral: 'Motocicleta',
            linea: 'FT150',
            color: 'Negro',
            placas: 'ABC1D',
            estadoPlacas: 'Michoacán',
            serie: '3SCPFTDEMO0000001',
            numeroInventario: '00001',
            tipoServicio: 'Particular',
            retencionVehiculo: true,
            motivoRetencion: 'Retencion por falta de licencia vigente.',
            infraccion: infraccion,
          ),
        ],
        personas: const [
          ConduceLegalidadPersona(
            nombre: 'Juan Perez Lopez',
            domicilio: 'Calle Ejemplo 123, Morelia, Michoacán',
            tipoLicencia: 'Motociclista',
            estadoLicencia: 'No exhibe',
            numeroLicencia: 'No proporcionado',
          ),
        ],
      ),
    );
  }

  static String _date(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

String _value(String? value, {String fallback = 'No proporcionado'}) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return fallback;
  return text;
}

String _joinUnique(
  Iterable<String?> values, {
  String separator = '\n',
  required String fallback,
}) {
  final seen = <String>{};
  final parts = <String>[];
  for (final value in values) {
    final text = value?.trim();
    if (text == null || text.isEmpty) continue;
    final key = text.toLowerCase();
    if (!seen.add(key)) continue;
    parts.add(text);
  }
  if (parts.isEmpty) return fallback;
  return parts.join(separator);
}
