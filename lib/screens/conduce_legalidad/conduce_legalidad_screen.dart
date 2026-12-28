import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../models/conduce_legalidad.dart';
import '../../services/auth_service.dart';
import '../../services/conduce_legalidad_service.dart';
import '../../services/conduce_legalidad_share_service.dart';
import '../../widgets/app_drawer.dart';
import 'conduce_legalidad_module.dart';
import 'conduce_legalidad_operativo_form_screen.dart';
import 'ayuda/conduce_legalidad_help_sheet.dart';
import 'ayuda/conduce_legalidad_share_totals_help_sheet.dart';
import 'ayuda/conduce_legalidad_edit_help_sheet.dart';
import 'ayuda/conduce_legalidad_alimentar_help_sheet.dart';
import 'ayuda/conduce_legalidad_action_help_sheet.dart';
import '../../widgets/help_options_menu.dart';

enum _OperativosListMode { dia, mes, activos, rango }

class ConduceLegalidadScreen extends StatefulWidget {
  final ConduceLegalidadModule module;

  const ConduceLegalidadScreen({
    super.key,
    this.module = ConduceLegalidadModule.conduceLegalidad,
  });

  @override
  State<ConduceLegalidadScreen> createState() => _ConduceLegalidadScreenState();
}

class _ConduceLegalidadScreenState extends State<ConduceLegalidadScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _canCreateLocal = false;
  bool _canRecoverDeleted = false;
  bool _isSuperadmin = false;
  int? _deletingOperativoId;
  int? _sharingOperativoId;
  String? _error;
  ConduceLegalidadMeta? _meta;
  List<ConduceLegalidadOperativo> _operativos = const [];
  int _totalOperativos = 0;
  int _totalRegistros = 0;
  _OperativosListMode _listMode = _OperativosListMode.dia;
  late DateTime _selectedDay;
  late DateTime _selectedMonth;
  late DateTime _rangeStart;
  late DateTime _rangeEnd;

  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(DateTime.now());
    _selectedDay = today;
    _selectedMonth = DateTime(today.year, today.month);
    _rangeStart = DateTime(today.year, today.month);
    _rangeEnd = today;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ConduceLegalidadShareService.onAppResumed();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final canCreateLocal = await AuthService.canCreateConduceLegalidad(
        isAlcoholimetria: widget.module.isAlcoholimetria,
      );
      final isSuperadmin = await AuthService.isSuperadmin();
      final canRecoverDeleted = await AuthService.getUserId() == 1;
      final rawMeta = await ConduceLegalidadService.fetchMeta(
        filterConduceLegalidadMotos: !widget.module.isAlcoholimetria,
      );
      final meta = widget.module.applyMeta(rawMeta);
      final effectiveMode = canCreateLocal
          ? _listMode
          : _OperativosListMode.activos;
      final result = await ConduceLegalidadService.fetchOperativos(
        incluirCerrados: effectiveMode != _OperativosListMode.activos,
        tipoOperativo: widget.module.id,
        estado: effectiveMode == _OperativosListMode.activos ? 'activo' : null,
        fecha: effectiveMode == _OperativosListMode.dia
            ? _apiDate(_selectedDay)
            : null,
        fechaDesde: effectiveMode == _OperativosListMode.rango
            ? _apiDate(_rangeStart)
            : null,
        fechaHasta: effectiveMode == _OperativosListMode.rango
            ? _apiDate(_rangeEnd)
            : null,
        mes: effectiveMode == _OperativosListMode.mes
            ? '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}'
            : null,
      );
      // Compatibilidad defensiva con servidores anteriores: un operativo dado
      // de baja nunca debe reaparecer ni entrar en los indicadores de la app.
      final hiddenOperativos = result.operativos.where(
        (operativo) => operativo.estado.toLowerCase() == 'standby',
      );
      final operativos = result.operativos.where(
        (operativo) =>
            operativo.estado.toLowerCase() != 'standby' &&
            widget.module.ownsOperativo(operativo),
      );
      final hiddenCount = hiddenOperativos.length;
      final hiddenCapturas = hiddenOperativos.fold<int>(
        0,
        (total, operativo) => total + operativo.totalCapturas,
      );
      if (!mounted) return;
      setState(() {
        _canCreateLocal = canCreateLocal;
        _isSuperadmin = isSuperadmin;
        _canRecoverDeleted = canRecoverDeleted;
        _meta = meta;
        _listMode = effectiveMode;
        _operativos = operativos.toList();
        _totalOperativos = (result.totalOperativos - hiddenCount).clamp(
          0,
          result.totalOperativos,
        );
        _totalRegistros = (result.totalRegistros - hiddenCapturas).clamp(
          0,
          result.totalRegistros,
        );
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

  Future<void> _changeListMode(_OperativosListMode mode) async {
    if (_loading || mode == _listMode) return;
    setState(() => _listMode = mode);
    await _load();
  }

  Future<void> _pickDay() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Selecciona el día del operativo',
    );
    if (selected == null || !mounted) return;
    setState(() => _selectedDay = DateUtils.dateOnly(selected));
    await _load();
  }

  Future<void> _pickMonth() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Selecciona cualquier día del mes',
    );
    if (selected == null || !mounted) return;
    setState(() => _selectedMonth = DateTime(selected.year, selected.month));
    await _load();
  }

  Future<void> _pickRangeStart() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _rangeStart,
      firstDate: DateTime(2020),
      lastDate: _rangeEnd,
      helpText: 'Fecha inicial',
    );
    if (selected == null || !mounted) return;
    setState(() => _rangeStart = DateUtils.dateOnly(selected));
    await _load();
  }

  Future<void> _pickRangeEnd() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _rangeEnd,
      firstDate: _rangeStart,
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Fecha final',
    );
    if (selected == null || !mounted) return;
    setState(() => _rangeEnd = DateUtils.dateOnly(selected));
    await _load();
  }

  Future<void> _openCreate() async {
    final canCreate = await AuthService.canCreateConduceLegalidad(
      isAlcoholimetria: widget.module.isAlcoholimetria,
    );
    if (!mounted) return;
    if (!canCreate) {
      setState(() => _canCreateLocal = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tu rol puede alimentar operativos existentes, pero no activarlos.',
          ),
        ),
      );
      return;
    }

    final changed = await Navigator.pushNamed(
      context,
      widget.module.createRoute,
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _shareTotals(ConduceLegalidadOperativo operativo) async {
    if (_sharingOperativoId != null) return;

    setState(() => _sharingOperativoId = operativo.id);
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
        setState(() => _sharingOperativoId = null);
      }
    }
  }

  Future<void> _shareUserTotals(ConduceLegalidadOperativo operativo) async {
    if (_sharingOperativoId != null) return;

    setState(() => _sharingOperativoId = operativo.id);
    try {
      await ConduceLegalidadShareService.compartirTotalesPorUsuario(
        operativoId: operativo.id,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo exportar por usuario: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _sharingOperativoId = null);
      }
    }
  }

  Future<void> _openEdit(ConduceLegalidadOperativo operativo) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ConduceLegalidadOperativoFormScreen(
          initialOperativo: operativo,
          module: widget.module,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _openShow(int id) async {
    final changed = await Navigator.pushNamed(
      context,
      widget.module.showRoute,
      arguments: id,
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _confirmDeleteOperativo(
    ConduceLegalidadOperativo operativo,
  ) async {
    if (_deletingOperativoId != null) return;

    final punto = operativo.lugarConNumero.trim().isNotEmpty
        ? operativo.lugarConNumero
        : operativo.nombre;

    final firstConfirmation = await _confirmDeleteStep(
      title: 'Confirmación 1 de 3',
      message: '¿Quieres eliminar el operativo de "$punto"?',
      actionLabel: 'Sí, continuar',
    );
    if (!firstConfirmation) return;

    final secondConfirmation = await _confirmDeleteStep(
      title: 'Confirmación 2 de 3',
      message:
          '¿Estás seguro? El operativo dejará de aparecer y ya no permitirá nuevas capturas.',
      actionLabel: 'Entiendo, continuar',
    );
    if (!secondConfirmation) return;

    final password = await _requestDeletePassword(punto);
    if (password == null || password.isEmpty) return;

    setState(() => _deletingOperativoId = operativo.id);

    try {
      await ConduceLegalidadService.deleteOperativo(
        id: operativo.id,
        password: password,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Operativo eliminado correctamente.')),
      );

      await _load();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo eliminar el operativo: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _deletingOperativoId = null);
      }
    }
  }

  Future<bool> _confirmDeleteStep({
    required String title,
    required String message,
    required String actionLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.delete_outline),
              label: Text(actionLabel),
            ),
          ],
        );
      },
    );

    return confirmed == true;
  }

  Future<String?> _requestDeletePassword(String punto) async {
    var obscurePassword = true;
    var passwordValue = '';

    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Confirmación 3 de 3'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '¿Estás completamente seguro? Escribe tu contraseña para eliminar el operativo de "$punto".',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    autofocus: true,
                    obscureText: obscurePassword,
                    textInputAction: TextInputAction.done,
                    onChanged: (value) => passwordValue = value,
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: obscurePassword
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: () => setDialogState(
                          () => obscurePassword = !obscurePassword,
                        ),
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    onSubmitted: (value) {
                      if (value.isNotEmpty) {
                        Navigator.pop(dialogContext, value);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    final value = passwordValue;
                    if (value.isNotEmpty) Navigator.pop(dialogContext, value);
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Eliminar operativo'),
                ),
              ],
            );
          },
        );
      },
    );

    return password;
  }

  Future<String?> _requestRecoveryPassword(String punto) async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Recuperar operativo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'El operativo de "$punto" volverá a estar disponible. Escribe tu contraseña para confirmar.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Contraseña',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) {
                    Navigator.pop(dialogContext, value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isNotEmpty) Navigator.pop(dialogContext, value);
              },
              icon: const Icon(Icons.restore),
              label: const Text('Recuperar'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _showDeletedOperativos() async {
    List<Map<String, dynamic>> deleted;
    try {
      deleted = await ConduceLegalidadService.fetchDeletedOperativos(
        tipoOperativo: widget.module.id,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron cargar los eliminados: $e')),
      );
      return;
    }
    if (!mounted) return;
    if (deleted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay operativos eliminados.')),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Operativos eliminados'),
          content: SizedBox(
            width: 520,
            child: deleted.isEmpty
                ? const Text('No hay operativos eliminados.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: deleted.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, index) {
                      final item = deleted[index];
                      final id = int.tryParse('${item['id']}') ?? 0;
                      final lugar = [item['lugar'], item['numero']]
                          .where(
                            (value) =>
                                value != null && '$value'.trim().isNotEmpty,
                          )
                          .join(' ');
                      final title = lugar.trim().isNotEmpty
                          ? lugar
                          : '${item['nombre'] ?? 'Operativo'}';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(title),
                        subtitle: Text(
                          [
                                item['fecha'],
                                item['municipio'],
                                '${item['total_capturas'] ?? 0} capturas',
                              ]
                              .where(
                                (value) =>
                                    value != null && '$value'.trim().isNotEmpty,
                              )
                              .join('  |  '),
                        ),
                        trailing: IconButton(
                          tooltip: 'Recuperar',
                          icon: const Icon(Icons.restore),
                          onPressed: id <= 0
                              ? null
                              : () async {
                                  final password =
                                      await _requestRecoveryPassword(title);
                                  if (password == null || password.isEmpty) {
                                    return;
                                  }
                                  try {
                                    await ConduceLegalidadService.restoreOperativo(
                                      id: id,
                                      password: password,
                                    );
                                    if (context.mounted) {
                                      setDialogState(
                                        () => deleted.removeAt(index),
                                      );
                                    }
                                    await _load();
                                  } catch (e) {
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'No se pudo recuperar el operativo: $e',
                                        ),
                                      ),
                                    );
                                  }
                                },
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarAyuda() {
    final canCreate = _canCreateLocal;
    final hasOperativos = _operativos.isNotEmpty;
    final canShareTotals =
        hasOperativos && (_meta?.abilities.canViewAllCapturas ?? false);
    final canEdit = _operativos.any((operativo) => operativo.canEdit);
    final canDelete = _operativos.any((operativo) => operativo.canDelete);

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

        if (canCreate) {
          addOption(
            _listHelpOption(
              sheetContext: sheetContext,
              icon: Icons.add_road_outlined,
              color: const Color(0xFF2563EB),
              title: 'Cómo activar un operativo',
              subtitle:
                  'Crear un nuevo operativo y registrar sus datos básicos.',
              child: const ConduceLegalidadHelpSheet(),
            ),
          );
        }

        if (hasOperativos) {
          addOption(
            _listHelpOption(
              sheetContext: sheetContext,
              icon: Icons.playlist_add_outlined,
              color: const Color(0xFF6D28D9),
              title: 'Cómo alimentar un operativo',
              subtitle:
                  'Entrar a un operativo activo y registrar otra alimentación.',
              child: const ConduceLegalidadAlimentarHelpSheet(),
            ),
          );
        }

        if (canShareTotals) {
          addOption(
            _listHelpOption(
              sheetContext: sheetContext,
              icon: Icons.share_outlined,
              color: const Color(0xFF15803D),
              title: 'Cómo compartir totales',
              subtitle:
                  'Enviar por WhatsApp los resultados acumulados del operativo.',
              child: const ConduceLegalidadShareTotalsHelpSheet(),
            ),
          );
        }

        if (canEdit) {
          addOption(
            _listHelpOption(
              sheetContext: sheetContext,
              icon: Icons.edit_outlined,
              color: const Color(0xFFEA580C),
              title: 'Cómo editar un operativo',
              subtitle: 'Modificar los datos del punto seleccionado.',
              child: const ConduceLegalidadEditHelpSheet(),
            ),
          );
        }

        if (canDelete) {
          addOption(
            _listHelpOption(
              sheetContext: sheetContext,
              icon: Icons.delete_outline,
              color: const Color(0xFFB91C1C),
              title: 'Cómo eliminar un operativo',
              subtitle: 'Quitar de la operación un registro creado por error.',
              child: const ConduceLegalidadActionHelpSheet(
                title: 'Eliminar un operativo',
                description:
                    'Esta opción protegida aparece únicamente para el usuario con ID 1.',
                icon: Icons.delete_outline,
                color: Color(0xFFB91C1C),
                steps: [
                  'Ubica el operativo correcto en el listado.',
                  'Pulsa los tres puntos y selecciona Eliminar operativo.',
                  'Acepta las dos primeras confirmaciones después de revisar el punto.',
                  'En la tercera confirmación escribe tu contraseña.',
                ],
                note:
                    'No se borra nada: el operativo y toda su información quedan conservados.',
              ),
            ),
          );
        }

        return HelpOptionsMenu(
          description:
              'Sólo se muestran acciones disponibles en los operativos visibles.',
          children: options.isEmpty
              ? const [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.visibility_outlined),
                    title: Text('Sin acciones disponibles'),
                    subtitle: Text(
                      'Cuando exista un operativo habilitado podrás consultar aquí cómo alimentarlo.',
                    ),
                  ),
                ]
              : options,
        );
      },
    );
  }

  Widget _listHelpOption({
    required BuildContext sheetContext,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required Widget child,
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
          builder: (_) => child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta;
    final canCreate = _canCreateLocal;

    return Scaffold(
      drawer: const AppDrawer(trackingOn: false),
      appBar: AppBar(
        title: Text(widget.module.title),
        actions: [
          if (_canRecoverDeleted)
            IconButton(
              tooltip: 'Recuperar eliminados',
              onPressed: _showDeletedOperativos,
              icon: const Icon(Icons.restore_from_trash_outlined),
            ),
          IconButton(
            tooltip: 'Buscar registros',
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.hechosBuscar),
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
              label: const Text('Activar operativo'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(meta, canCreate),
      ),
    );
  }

  Widget _buildBody(ConduceLegalidadMeta? meta, bool canCreate) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatusPanel(
            icon: Icons.error_outline,
            title: 'No se pudo cargar',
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
      children: [
        _Header(
          meta: meta,
          module: widget.module,
          canCreate: canCreate,
          totalOperativos: _totalOperativos,
          totalRegistros: _totalRegistros,
          periodDescription: _filterDescription(
            _listMode,
            _selectedDay,
            _selectedMonth,
            _rangeStart,
            _rangeEnd,
          ),
        ),
        const SizedBox(height: 10),

        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: _mostrarAyuda,
            icon: const Icon(Icons.help_outline, size: 17),
            label: const Text('Ayuda'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),

        const SizedBox(height: 10),

        _OperativosFilters(
          canViewHistory: canCreate,
          mode: _listMode,
          selectedDay: _selectedDay,
          selectedMonth: _selectedMonth,
          rangeStart: _rangeStart,
          rangeEnd: _rangeEnd,
          onModeChanged: _changeListMode,
          onPickDay: _pickDay,
          onPickMonth: _pickMonth,
          onPickRangeStart: _pickRangeStart,
          onPickRangeEnd: _pickRangeEnd,
        ),
        const SizedBox(height: 14),
        if (!widget.module.hasFundamentos(meta))
          _StatusPanel(
            icon: Icons.gavel_outlined,
            title: 'Catalogo legal sin registros',
            message:
                'No se recibieron fundamentos activos para ${widget.module.title}. Revisa el catalogo del sistema antes de operar.',
          ),
        if (!widget.module.hasFundamentos(meta)) const SizedBox(height: 14),
        if (_operativos.isEmpty)
          _StatusPanel(
            icon: Icons.fact_check_outlined,
            title: _listMode == _OperativosListMode.activos
                ? 'Sin operativos activos'
                : 'Sin operativos en este periodo',
            message: canCreate
                ? 'No hay operativos para ${_filterDescription(_listMode, _selectedDay, _selectedMonth, _rangeStart, _rangeEnd)}.'
                : 'Cuando un delegado o mando habilitado active un punto, aparecerá aquí para alimentar capturas.',
          )
        else
          ..._operativos.map(
            (operativo) => _OperativoCard(
              operativo: operativo,
              canViewAll:
                  operativo.canViewAllCapturas ||
                  (meta?.abilities.canViewAllCapturas ?? false),
              canShareTotals: meta?.abilities.canViewAllCapturas ?? false,
              canExportUserTotals:
                  _isSuperadmin && !widget.module.isAlcoholimetria,
              deleting: _deletingOperativoId == operativo.id,
              sharing: _sharingOperativoId == operativo.id,
              onTap: () => _openShow(operativo.id),
              onShareTotals: () => _shareTotals(operativo),
              onExportUserTotals: () => _shareUserTotals(operativo),
              onEdit: () => _openEdit(operativo),
              onDelete: () => _confirmDeleteOperativo(operativo),
            ),
          ),
      ],
    );
  }
}

class _OperativosFilters extends StatelessWidget {
  final bool canViewHistory;
  final _OperativosListMode mode;
  final DateTime selectedDay;
  final DateTime selectedMonth;
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final ValueChanged<_OperativosListMode> onModeChanged;
  final VoidCallback onPickDay;
  final VoidCallback onPickMonth;
  final VoidCallback onPickRangeStart;
  final VoidCallback onPickRangeEnd;

  const _OperativosFilters({
    required this.canViewHistory,
    required this.mode,
    required this.selectedDay,
    required this.selectedMonth,
    required this.rangeStart,
    required this.rangeEnd,
    required this.onModeChanged,
    required this.onPickDay,
    required this.onPickMonth,
    required this.onPickRangeStart,
    required this.onPickRangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.filter_alt_outlined, color: Color(0xFF2563EB)),
              SizedBox(width: 8),
              Text(
                'Mostrar operativos',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!canViewHistory)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.radio_button_checked,
                  size: 18,
                  color: Colors.green.shade700,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sólo operativos activos disponibles para alimentar.',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  selected: mode == _OperativosListMode.dia,
                  onSelected: (_) => onModeChanged(_OperativosListMode.dia),
                  avatar: const Icon(Icons.today_outlined, size: 18),
                  label: const Text('Por día'),
                ),
                ChoiceChip(
                  selected: mode == _OperativosListMode.mes,
                  onSelected: (_) => onModeChanged(_OperativosListMode.mes),
                  avatar: const Icon(
                    Icons.calendar_view_month_outlined,
                    size: 18,
                  ),
                  label: const Text('Por mes'),
                ),
                ChoiceChip(
                  selected: mode == _OperativosListMode.activos,
                  onSelected: (_) => onModeChanged(_OperativosListMode.activos),
                  avatar: const Icon(Icons.play_circle_outline, size: 18),
                  label: const Text('Activos'),
                ),
                ChoiceChip(
                  selected: mode == _OperativosListMode.rango,
                  onSelected: (_) => onModeChanged(_OperativosListMode.rango),
                  avatar: const Icon(Icons.date_range_outlined, size: 18),
                  label: const Text('Rango'),
                ),
              ],
            ),
            if (mode == _OperativosListMode.dia) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onPickDay,
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(_displayDate(selectedDay)),
              ),
            ],
            if (mode == _OperativosListMode.mes) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onPickMonth,
                icon: const Icon(Icons.calendar_view_month_outlined),
                label: Text(_displayMonth(selectedMonth)),
              ),
            ],
            if (mode == _OperativosListMode.rango) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: onPickRangeStart,
                    icon: const Icon(Icons.first_page),
                    label: Text('Desde ${_displayDate(rangeStart)}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onPickRangeEnd,
                    icon: const Icon(Icons.last_page),
                    label: Text('Hasta ${_displayDate(rangeEnd)}'),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final ConduceLegalidadMeta? meta;
  final ConduceLegalidadModule module;
  final bool canCreate;
  final int totalOperativos;
  final int totalRegistros;
  final String periodDescription;

  const _Header({
    required this.meta,
    required this.module,
    required this.canCreate,
    required this.totalOperativos,
    required this.totalRegistros,
    required this.periodDescription,
  });

  @override
  Widget build(BuildContext context) {
    final abilities =
        meta?.abilities ?? const ConduceLegalidadAbilities.empty();
    final fundamentos = module.fundamentosCount(meta);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            module.operativoNombre,
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            abilities.canViewAllCapturas
                ? 'Vista total de capturas del operativo.'
                : 'Puedes apoyar operativos activos de otras adscripciones; en los de tu delegación sede verás el total si eres el delegado responsable.',
            style: const TextStyle(color: Colors.white70, height: 1.35),
          ),
          const SizedBox(height: 12),
          Text(
            'Resumen de $periodDescription',
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _HeaderMetric(
                icon: Icons.fact_check_outlined,
                value: '$totalOperativos',
                label: totalOperativos == 1 ? 'operativo' : 'operativos',
              ),
              _HeaderMetric(
                icon: Icons.inventory_2_outlined,
                value: '$totalRegistros',
                label: totalRegistros == 1
                    ? 'registro / resguardo'
                    : 'registros / resguardos',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(text: canCreate ? 'Puede activar' : 'Solo alimenta'),
              _Chip(
                text: abilities.scope == 'all' ? 'Vista total' : 'Vista propia',
              ),
              _Chip(text: '$fundamentos fundamentos'),
            ],
          ),
        ],
      ),
    );
  }
}

class _OperativoCard extends StatelessWidget {
  final ConduceLegalidadOperativo operativo;
  final bool canViewAll;
  final bool canShareTotals;
  final bool canExportUserTotals;
  final bool deleting;
  final bool sharing;
  final VoidCallback onTap;
  final VoidCallback onShareTotals;
  final VoidCallback onExportUserTotals;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _OperativoCard({
    required this.operativo,
    required this.canViewAll,
    required this.canShareTotals,
    required this.canExportUserTotals,
    required this.deleting,
    required this.sharing,
    required this.onTap,
    required this.onShareTotals,
    required this.onExportUserTotals,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final counts = canViewAll
        ? '${operativo.totalCapturas} capturas'
        : '${operativo.misCapturas} mías';
    final hasAdminActions = operativo.canEdit || operativo.canDelete;
    final displayState = operativo.isFeedingClosedAt(DateTime.now())
        ? 'CERRADO 8H'
        : operativo.estado.toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: ListTile(
          onTap: onTap,
          contentPadding: const EdgeInsets.all(14),
          leading: CircleAvatar(
            backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.12),
            foregroundColor: const Color(0xFF2563EB),
            child: const Icon(Icons.fact_check_outlined),
          ),
          title: Text(
            operativo.lugarConNumero.trim().isNotEmpty
                ? operativo.lugarConNumero
                : operativo.nombre,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              [
                    operativo.fecha,
                    operativo.municipio,
                    operativo.colonia,
                    operativo.codigoPostal == null
                        ? null
                        : 'CP ${operativo.codigoPostal}',
                    counts,
                    displayState,
                  ]
                  .whereType<String>()
                  .where((value) => value.trim().isNotEmpty)
                  .join('  |  '),
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (deleting || sharing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...[
                if (canShareTotals)
                  IconButton(
                    tooltip: 'Compartir totales',
                    onPressed: onShareTotals,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.share_outlined),
                  ),
                if (canExportUserTotals)
                  IconButton(
                    tooltip: 'Exportar boletas por usuario',
                    onPressed: onExportUserTotals,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.summarize_outlined),
                  ),
                if (hasAdminActions)
                  PopupMenuButton<String>(
                    tooltip: 'Opciones',
                    onSelected: (value) {
                      if (value == 'editar') {
                        onEdit();
                      } else if (value == 'eliminar') {
                        onDelete();
                      }
                    },
                    itemBuilder: (context) => [
                      if (operativo.canEdit)
                        const PopupMenuItem<String>(
                          value: 'editar',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.edit_outlined),
                            title: Text('Editar'),
                          ),
                        ),
                      if (operativo.canDelete)
                        const PopupMenuItem<String>(
                          value: 'eliminar',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.delete_outline,
                              color: Color(0xFFB91C1C),
                            ),
                            title: Text('Eliminar operativo'),
                          ),
                        ),
                    ],
                  ),
              ],
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _HeaderMetric({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 145),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: Colors.white),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;

  const _Chip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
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

class _StatusPanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const _StatusPanel({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF2563EB), size: 30),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(message, style: TextStyle(color: Colors.grey.shade700)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

String _apiDate(DateTime value) {
  return '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

String _displayDate(DateTime value) {
  return '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/'
      '${value.year.toString().padLeft(4, '0')}';
}

String _displayMonth(DateTime value) {
  const months = <String>[
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];
  return '${months[value.month - 1]} ${value.year}';
}

String _filterDescription(
  _OperativosListMode mode,
  DateTime selectedDay,
  DateTime selectedMonth,
  DateTime rangeStart,
  DateTime rangeEnd,
) {
  return switch (mode) {
    _OperativosListMode.dia => 'el día ${_displayDate(selectedDay)}',
    _OperativosListMode.mes => 'el mes de ${_displayMonth(selectedMonth)}',
    _OperativosListMode.activos => 'los operativos activos',
    _OperativosListMode.rango =>
      'el rango ${_displayDate(rangeStart)} a ${_displayDate(rangeEnd)}',
  };
}
