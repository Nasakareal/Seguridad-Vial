import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../models/actividad.dart';
import '../../models/actividad_categoria.dart';
import '../../models/actividad_subcategoria.dart';
import '../../services/actividad_share_service.dart';
import '../../services/actividades_service.dart';
import '../../services/app_version_service.dart';
import '../../services/auth_service.dart';
import '../../services/tracking_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/account_drawer.dart';
import '../../widgets/header_card.dart';
import '../../widgets/safe_network_image.dart';
import '../login_screen.dart';
import 'actividad_ui_labels.dart';

class ActividadesScreen extends StatefulWidget {
  const ActividadesScreen({super.key});

  @override
  State<ActividadesScreen> createState() => _ActividadesScreenState();
}

class _ActividadesScreenState extends State<ActividadesScreen>
    with WidgetsBindingObserver {
  static const int _pageSize = 10;

  bool _trackingOn = false;
  bool _bootstrapped = false;
  bool _busy = false;
  bool _sharingTotals = false;
  bool _isFomentoUser = false;
  bool _loadingPage = false;
  bool _showingAll = false;

  DateTime _selectedDate = DateTime.now();

  bool _loading = true;
  String? _error;
  List<Actividad> _items = [];
  int _currentPage = 1;
  int? _lastPage;
  int? _total;
  bool _hasMore = false;
  int? _currentUserId;

  List<ActividadCategoria> _categorias = [];
  List<ActividadSubcategoria> _subcategorias = [];
  List<ActividadRef> _unidades = [];
  List<ActividadRef> _delegaciones = [];

  int? _categoriaId;
  int? _subcategoriaId;
  int? _unidadId;
  int? _delegacionId;

  final TextEditingController _qCtrl = TextEditingController();
  final GlobalKey _listStartKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      try {
        await AppVersionService.enforceUpdateIfNeeded(context);
        if (!mounted) return;
      } catch (_) {}

      await _bootstrapTrackingStatusOnly();
      if (!mounted) return;

      await _loadCatalogos();
      if (!mounted) return;

      await _load();
    });
  }

  Future<void> _bootstrapTrackingStatusOnly() async {
    if (_bootstrapped) return;
    _bootstrapped = true;

    final running = await TrackingService.isRunning();
    if (!mounted) return;
    setState(() => _trackingOn = running);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      final running = await TrackingService.isRunning();
      await ActividadShareService.onAppResumed();
      if (!mounted) return;
      setState(() => _trackingOn = running);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _qCtrl.dispose();
    super.dispose();
  }

  Future<void> _logout(BuildContext context) async {
    if (_busy) return;
    _busy = true;

    try {
      await TrackingService.stop();
      await AuthService.logout();
    } finally {
      _busy = false;
    }

    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _go(BuildContext context, String route, {Object? args}) async {
    final result = await Navigator.pushNamed(context, route, arguments: args);
    if (!mounted) return;
    if (_routeChanged(result)) {
      final resultDate = _dateFromRouteResult(result);
      if (resultDate != null) {
        setState(() => _selectedDate = resultDate);
      }
      await _load();
    }
  }

  bool _routeChanged(Object? result) {
    if (result == true) return true;
    if (result is Map) return result['changed'] == true;
    return false;
  }

  DateTime? _dateFromRouteResult(Object? result) {
    if (result is! Map) return null;
    final raw = result['date'] ?? result['fecha'];
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  String _fmtYmd(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _fmtDmY(DateTime d) {
    String two(int x) => x.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
    );

    if (picked == null) return;

    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });

    await _load();
  }

  Future<void> _loadCatalogos() async {
    var isFomentoUser = false;
    try {
      isFomentoUser = await AuthService.isFomentoCulturaVialUser();
    } catch (_) {}
    final currentUserId = await AuthService.getUserId();
    if (mounted) {
      setState(() => _currentUserId = currentUserId);
    }

    try {
      final cats = await ActividadesService.fetchCategorias();
      if (!mounted) return;

      final defaultCategoriaId = isFomentoUser && _categoriaId == null
          ? ActividadUiLabels.defaultFomentoCategoriaId(cats)
          : null;

      setState(() {
        _isFomentoUser = isFomentoUser;
        _categorias = cats;
        if (defaultCategoriaId != null) {
          _categoriaId = defaultCategoriaId;
        }
      });

      if (defaultCategoriaId != null) {
        await _loadSubcategorias(defaultCategoriaId);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isFomentoUser = isFomentoUser;
        _categorias = const [];
      });
    }

    try {
      final unidades = await ActividadesService.fetchUnidadesFiltro();
      if (!mounted) return;
      setState(() => _unidades = unidades);
    } catch (_) {
      if (!mounted) return;
      setState(() => _unidades = const []);
    }

    try {
      final delegaciones = await ActividadesService.fetchDelegacionesFiltro();
      if (!mounted) return;
      setState(() => _delegaciones = delegaciones);
    } catch (_) {
      if (!mounted) return;
      setState(() => _delegaciones = const []);
    }
  }

  Future<void> _loadSubcategorias(int categoriaId) async {
    setState(() {
      _subcategorias = [];
      _subcategoriaId = null;
    });

    try {
      final subs = await ActividadesService.fetchSubcategorias(categoriaId);
      if (!mounted) return;
      setState(() => _subcategorias = subs);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subcategorias = const [];
        _subcategoriaId = null;
      });

      final message = ActividadesService.cleanExceptionMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudieron cargar subcategorías.\n$message'),
        ),
      );
    }
  }

  Future<void> _load({bool showAll = false}) async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      late final List<Actividad> items;
      var currentPage = 1;
      int? lastPage;
      int? total;
      var hasMore = false;

      if (showAll) {
        items = await ActividadesService.fetchIndex(
          date: _selectedDate,
          perPage: 20,
          actividadCategoriaId: _categoriaId,
          actividadSubcategoriaId: _subcategoriaId,
          unidadId: _unidadId,
          delegacionId: _delegacionId,
          q: _qCtrl.text,
          fetchAll: true,
        );
        total = items.length;
        lastPage = 1;
      } else {
        final page = await ActividadesService.fetchIndexPage(
          date: _selectedDate,
          page: 1,
          perPage: _pageSize,
          actividadCategoriaId: _categoriaId,
          actividadSubcategoriaId: _subcategoriaId,
          unidadId: _unidadId,
          delegacionId: _delegacionId,
          q: _qCtrl.text,
        );
        items = page.items;
        currentPage = page.currentPage;
        lastPage = page.lastPage;
        total = page.total;
        hasMore = page.hasMore;
      }

      if (!mounted) return;
      setState(() {
        _items = items;
        _currentPage = currentPage;
        _lastPage = lastPage;
        _total = total;
        _hasMore = hasMore;
        _showingAll = showAll;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        final message = ActividadesService.cleanExceptionMessage(e);
        _error = 'No se pudieron obtener las actividades.\n$message';
      });
    }
  }

  Future<void> _goToPage(int targetPage) async {
    if (_loading || _loadingPage || _showingAll || targetPage < 1) return;
    final lastPage = _lastPage;
    if (lastPage != null && targetPage > lastPage) return;

    setState(() => _loadingPage = true);
    try {
      final page = await ActividadesService.fetchIndexPage(
        date: _selectedDate,
        page: targetPage,
        perPage: _pageSize,
        actividadCategoriaId: _categoriaId,
        actividadSubcategoriaId: _subcategoriaId,
        unidadId: _unidadId,
        delegacionId: _delegacionId,
        q: _qCtrl.text,
      );

      if (!mounted) return;
      setState(() {
        _items = page.items;
        _currentPage = page.currentPage;
        _lastPage = page.lastPage ?? _lastPage;
        _total = page.total ?? _total;
        _hasMore = page.hasMore;
      });
      _scrollToListStart();
    } catch (e) {
      if (!mounted) return;
      final message = ActividadesService.cleanExceptionMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cargar la página.\n$message')),
      );
    } finally {
      if (mounted) setState(() => _loadingPage = false);
    }
  }

  void _scrollToListStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final listContext = _listStartKey.currentContext;
      if (!mounted || listContext == null) return;
      Scrollable.ensureVisible(
        listContext,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignment: .02,
      );
    });
  }

  String get _resultsLabel {
    if (_showingAll) return 'Mostrando todas: ${_items.length}';
    final total = _total;
    final lastPage =
        _lastPage ??
        (total == null ? null : ((total + _pageSize - 1) ~/ _pageSize));
    final pageLabel = lastPage == null
        ? 'Página $_currentPage'
        : 'Página $_currentPage de $lastPage';
    if (total != null) return '$pageLabel · ${_items.length} de $total';
    return '$pageLabel · ${_items.length} actividades';
  }

  Widget _paginationControls() {
    if (_items.isEmpty) return const SizedBox.shrink();
    final canGoPrevious = !_showingAll && _currentPage > 1;
    final canGoNext =
        !_showingAll &&
        (_hasMore ||
            (_lastPage != null && _currentPage < (_lastPage ?? _currentPage)));
    final hasMoreThanOnePage =
        !_showingAll &&
        (canGoPrevious ||
            canGoNext ||
            (_total != null && (_total ?? 0) > _items.length));

    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Column(
        children: [
          Text(
            _resultsLabel,
            style: TextStyle(
              color: _showingAll
                  ? Colors.green.shade800
                  : Colors.blueGrey.shade700,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (_showingAll) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _loadingPage ? null : _load,
              icon: const Icon(Icons.view_carousel_outlined),
              label: const Text('Volver a páginas'),
            ),
          ] else if (hasMoreThanOnePage) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: canGoPrevious && !_loadingPage
                        ? () => _goToPage(_currentPage - 1)
                        : null,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [Icon(Icons.chevron_left), Text('Anterior')],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: _loadingPage
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          '$_currentPage',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                ),
                Expanded(
                  child: OutlinedButton(
                    onPressed: canGoNext && !_loadingPage
                        ? () => _goToPage(_currentPage + 1)
                        : null,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [Text('Siguiente'), Icon(Icons.chevron_right)],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _loadingPage ? null : () => _load(showAll: true),
              icon: const Icon(Icons.view_list),
              label: const Text('Mostrar todo lo seleccionado'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLoadError() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: .28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.wifi_off, color: Colors.orange.shade800),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _error!,
              style: TextStyle(
                color: Colors.orange.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: _load, child: const Text('Reintentar')),
        ],
      ),
    );
  }

  Future<void> _shareTotals() async {
    if (_sharingTotals) return;

    setState(() => _sharingTotals = true);
    try {
      await ActividadShareService.compartirTotalesEnWhatsapp(
        fecha: _selectedDate,
      );
    } catch (e) {
      if (!mounted) return;
      final message = ActividadesService.cleanExceptionMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo compartir totales.\n$message')),
      );
    } finally {
      if (mounted) setState(() => _sharingTotals = false);
    }
  }

  Future<void> _confirmDelete(Actividad a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar'),
        content: Text('¿Eliminar la actividad #${a.id}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await ActividadesService.destroy(a.id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Actividad eliminada.')));
    } catch (e) {
      if (!mounted) return;
      final message = ActividadesService.cleanExceptionMessage(e);
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Error'),
          content: Text('No se pudo eliminar.\n\n$message'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    }
  }

  Widget _filtersBar() {
    final unidadIds = _unidades.map((item) => item.id).toSet();
    final safeUnidadId = unidadIds.contains(_unidadId) ? _unidadId : null;
    final delegacionIds = _delegaciones.map((item) => item.id).toSet();
    final safeDelegacionId = delegacionIds.contains(_delegacionId)
        ? _delegacionId
        : null;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Mostrando: ${_fmtYmd(_selectedDate)}',
                style: TextStyle(
                  color: Colors.blue.shade900,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_month, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      _fmtDmY(_selectedDate),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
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
              tooltip: 'Actualizar',
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _qCtrl,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _load(),
          decoration: InputDecoration(
            hintText: 'Buscar por nombre, lugar, municipio...',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_unidades.length > 1) ...[
          DropdownButtonFormField<int>(
            initialValue: safeUnidadId,
            isExpanded: true,
            items: [
              const DropdownMenuItem<int>(
                value: null,
                child: Text('Unidad (todas)'),
              ),
              ..._unidades.map(
                (u) => DropdownMenuItem<int>(
                  value: u.id,
                  child: Text(u.nombre, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (v) async {
              setState(() => _unidadId = v);
              await _load();
            },
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.apartment),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_delegaciones.length > 1) ...[
          DropdownButtonFormField<int>(
            initialValue: safeDelegacionId,
            isExpanded: true,
            items: [
              const DropdownMenuItem<int>(
                value: null,
                child: Text('Delegación (todas)'),
              ),
              ..._delegaciones.map(
                (delegacion) => DropdownMenuItem<int>(
                  value: delegacion.id,
                  child: Text(
                    delegacion.nombre,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (value) async {
              setState(() => _delegacionId = value);
              await _load();
            },
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.location_city),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _categoriaId,
                isExpanded: true,
                items: [
                  const DropdownMenuItem<int>(
                    value: null,
                    child: Text('Categoria (todas)'),
                  ),
                  ..._categorias.map(
                    (c) => DropdownMenuItem<int>(
                      value: c.id,
                      child: Text(c.nombre, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (v) async {
                  setState(() {
                    _categoriaId = v;
                    _subcategoriaId = null;
                    _subcategorias = [];
                  });

                  if (v != null) {
                    await _loadSubcategorias(v);
                  }

                  await _load();
                },
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _subcategoriaId,
                isExpanded: true,
                items: [
                  const DropdownMenuItem<int>(
                    value: null,
                    child: Text('Subcategoria (todas)'),
                  ),
                  ..._subcategorias.map(
                    (s) => DropdownMenuItem<int>(
                      value: s.id,
                      child: Text(
                        ActividadUiLabels.subcategoriaNombre(
                          s,
                          isFomentoUser: _isFomentoUser,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (v) async {
                  setState(() => _subcategoriaId = v);
                  await _load();
                },
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _thumb(Actividad a) {
    final photos = a.previewPhotoPaths;
    if (photos.isEmpty) {
      return Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Icon(Icons.image_not_supported, color: Colors.grey.shade500),
      );
    }

    final url = ActividadesService.toPublicUrl(photos.first);

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SafeNetworkImage(
        url,
        width: 58,
        height: 58,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: 58,
          height: 58,
          color: Colors.grey.shade200,
          child: const Icon(Icons.broken_image),
        ),
        loadingBuilder: (context, progress) {
          return Container(
            width: 58,
            height: 58,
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
    );
  }

  String _subtitle(Actividad a) {
    final parts = <String>[
      if ((a.subcategoria?.nombre ?? '').trim().isNotEmpty)
        ActividadUiLabels.subcategoriaNombre(
          a.subcategoria,
          isFomentoUser: _isFomentoUser,
        ),
      if ((a.municipio ?? '').trim().isNotEmpty) a.municipio!.trim(),
      if ((a.fecha ?? '').trim().isNotEmpty) a.fecha!.trim(),
      if ((a.hora ?? '').trim().isNotEmpty) a.hora!.trim(),
    ];

    if (parts.isNotEmpty) return parts.join(' • ');
    return a.nombre;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.blue,
        title: const Text('Actividades'),
        actions: [
          IconButton(
            tooltip: 'Buscar hechos',
            icon: const Icon(Icons.search),
            onPressed: () => _go(context, AppRoutes.hechosBuscar),
          ),
          const AccountMenuAction(),
        ],
      ),
      drawer: AppDrawer(trackingOn: _trackingOn),
      endDrawer: AppAccountDrawer(onLogout: () => _logout(context)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await _bootstrapTrackingStatusOnly();
            await _load();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (_trackingOn) HeaderCard(trackingOn: _trackingOn),
              if (_trackingOn) const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: Colors.blue.withValues(alpha: .06),
                  border: Border.all(color: Colors.blue.withValues(alpha: .18)),
                ),
                child: _filtersBar(),
              ),
              const SizedBox(height: 12),
              SizedBox(key: _listStartKey),
              if (!_loading && _error != null) ...[
                _buildLoadError(),
                const SizedBox(height: 12),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_items.isEmpty && _error == null)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(
                    child: Text('No hay actividades para este filtro.'),
                  ),
                )
              else
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _items.length,
                  itemBuilder: (context, i) {
                    final a = _items[i];
                    final cat = a.categoria?.nombre ?? '—';
                    final isOwn =
                        _currentUserId != null &&
                        a.createdBy != null &&
                        a.createdBy == _currentUserId;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      color: isOwn ? Colors.green.shade50 : null,
                      surfaceTintColor: isOwn ? Colors.green.shade50 : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: isOwn
                            ? BorderSide(
                                color: Colors.green.shade400,
                                width: 1.4,
                              )
                            : BorderSide.none,
                      ),
                      child: ListTile(
                        leading: _thumb(a),
                        title: Row(
                          children: [
                            Expanded(child: Text('#${a.id} • $cat')),
                            if (isOwn)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade700,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'Tu actividad',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(_subtitle(a)),
                        onTap: () => _go(
                          context,
                          AppRoutes.actividadesShow,
                          args: {'actividad_id': a.id},
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'show') {
                              await _go(
                                context,
                                AppRoutes.actividadesShow,
                                args: {'actividad_id': a.id},
                              );
                            } else if (v == 'edit') {
                              await _go(
                                context,
                                AppRoutes.actividadesEdit,
                                args: {'actividad_id': a.id},
                              );
                            } else if (v == 'share') {
                              try {
                                await ActividadShareService.compartirEnWhatsapp(
                                  actividadId: a.id,
                                  actividad: a,
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                final message =
                                    ActividadesService.cleanExceptionMessage(e);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'No se pudo compartir la actividad.\n$message',
                                    ),
                                  ),
                                );
                              }
                            } else if (v == 'delete') {
                              await _confirmDelete(a);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'show', child: Text('Ver')),
                            PopupMenuItem(value: 'edit', child: Text('Editar')),
                            PopupMenuItem(
                              value: 'share',
                              child: Text('Compartir WhatsApp'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Eliminar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              if (!_loading && _items.isNotEmpty) _paginationControls(),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _go(context, AppRoutes.actividadesCreate),
        tooltip: 'Crear actividad',
        child: const Icon(Icons.add),
      ),
    );
  }
}
