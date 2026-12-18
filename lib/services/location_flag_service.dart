import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

class LocationFlagService {
  static const String apiBase = 'https://seguridadvial-mich.com/api';
  static const Duration fallbackRefreshInterval = Duration(minutes: 15);
  static const String _commandUserIdKey =
      'location_tracking_command_user_id_v1';
  static const String _commandEnabledKey =
      'location_tracking_command_enabled_v1';
  static const String _commandIssuedAtKey =
      'location_tracking_command_issued_at_v1';
  static int? _routeOwner;
  static bool _routeAllowed = false;
  static DateTime? _routeCheckedAt;
  static Future<bool>? _activeCheck;
  static int _appliedCommandIssuedAt = 0;

  static Future<bool> isEnabledForRoute() async {
    return isEnabledForMe();
  }

  static Future<bool> isEnabledForMe({bool forceRefresh = false}) async {
    final owner = await AuthService.getUserId();
    if (owner != _routeOwner) {
      _routeOwner = owner;
      _routeAllowed = false;
      _routeCheckedAt = null;
      _activeCheck = null;
      _appliedCommandIssuedAt = 0;
    }

    await _applyStoredCommand(owner);

    if (!forceRefresh &&
        _routeCheckedAt != null &&
        DateTime.now().difference(_routeCheckedAt!) < fallbackRefreshInterval) {
      return _routeAllowed;
    }

    final active = _activeCheck;
    if (active != null) return active;

    _routeCheckedAt = DateTime.now();
    final check = _fetchEnabledForMe();
    _activeCheck = check;

    try {
      _routeAllowed = await check;
    } catch (_) {
      // Keep the last explicit authorization while offline; the server also
      // verifies the shift at each sample's capture time before accepting it.
    } finally {
      if (identical(_activeCheck, check)) {
        _activeCheck = null;
      }
    }

    return _routeAllowed;
  }

  static Future<bool> applyPushData(Map<String, dynamic> data) async {
    final type = (data['type'] ?? '').toString().trim().toUpperCase();
    if (type != 'LOCATION_TRACKING_CONTROL') return false;

    final currentUserId = await AuthService.getUserId();
    final directUserId = int.tryParse((data['user_id'] ?? '').toString());
    final targets = _targetUserIds(data['user_ids']);
    final appliesToCurrentUser =
        currentUserId != null &&
        (directUserId == currentUserId || targets.contains(currentUserId));
    if (!appliesToCurrentUser) {
      return true;
    }

    final enabled = _toBool(data['enabled']);
    final issuedAt =
        int.tryParse((data['issued_at'] ?? '').toString()) ??
        DateTime.now().millisecondsSinceEpoch;
    final accepted = await _storeCommand(
      userId: currentUserId,
      enabled: enabled,
      issuedAtMillis: issuedAt,
    );
    if (!accepted) return true;

    _routeOwner = currentUserId;
    _routeAllowed = enabled;
    _routeCheckedAt = DateTime.now();
    _appliedCommandIssuedAt = issuedAt;
    return true;
  }

  static Set<int> _targetUserIds(dynamic raw) {
    dynamic decoded = raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {}
    }
    if (decoded is! List) return const <int>{};
    return decoded
        .map((item) => int.tryParse(item.toString()))
        .whereType<int>()
        .toSet();
  }

  static Future<void> _applyStoredCommand(int? owner) async {
    if (owner == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (prefs.getInt(_commandUserIdKey) != owner) return;

    final issuedAtMillis = prefs.getInt(_commandIssuedAtKey);
    if (issuedAtMillis == null || issuedAtMillis == _appliedCommandIssuedAt) {
      return;
    }

    _routeAllowed = prefs.getBool(_commandEnabledKey) ?? false;
    _routeCheckedAt = DateTime.now();
    _appliedCommandIssuedAt = issuedAtMillis;
  }

  static Future<bool> _storeCommand({
    required int userId,
    required bool enabled,
    required int issuedAtMillis,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final storedIssuedAt = prefs.getInt(_commandIssuedAtKey) ?? 0;
    if (storedIssuedAt > issuedAtMillis) return false;

    await prefs.setInt(_commandUserIdKey, userId);
    await prefs.setBool(_commandEnabledKey, enabled);
    await prefs.setInt(_commandIssuedAtKey, issuedAtMillis);
    return true;
  }

  static bool _toBool(dynamic v) {
    return v == true ||
        (v is num && v == 1) ||
        ('$v'.trim() == '1') ||
        ('$v'.trim().toLowerCase() == 'true');
  }

  static bool? _readBool(dynamic value) {
    if (value == null) return null;
    return _toBool(value);
  }

  static bool? _readTrackingAllowed(Map<dynamic, dynamic> source) {
    final direct = _readBool(source['location_tracking_allowed']);
    if (direct != null) return direct;

    final tracking = source['location_tracking'];
    if (tracking is Map) {
      final nested = _readBool(tracking['allowed']);
      if (nested != null) return nested;
    }

    for (final key in const <String>['user', 'user_meta', 'data']) {
      final nested = source[key];
      if (nested is Map) {
        final value = _readTrackingAllowed(nested);
        if (value != null) return value;
      }
    }

    return null;
  }

  static dynamic _readCompartirUbicacion(Map<dynamic, dynamic> source) {
    if (source['compartir_ubicacion'] != null) {
      return source['compartir_ubicacion'];
    }

    for (final key in const <String>['user', 'user_meta', 'data']) {
      final nested = source[key];
      if (nested is Map) {
        final value = _readCompartirUbicacion(nested);
        if (value != null) return value;
      }
    }

    return null;
  }

  static Future<bool> _fetchEnabledForMe() async {
    final token = await AuthService.getToken();
    if (token == null || token.isEmpty) return false;

    final res = await http
        .get(
          Uri.parse('$apiBase/me'),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 5));

    if (res.statusCode == 401 || res.statusCode == 403) return false;
    if (res.statusCode != 200) {
      throw http.ClientException(
        'No se pudo verificar temporalmente el permiso de ubicación '
        '(HTTP ${res.statusCode}).',
        res.request?.url,
      );
    }

    final j = jsonDecode(res.body);

    if (j is Map) {
      final trackingAllowed = _readTrackingAllowed(j);
      if (trackingAllowed == false) return false;

      final compartir = _readCompartirUbicacion(j);
      if (compartir != null) {
        return _toBool(compartir) && (trackingAllowed ?? true);
      }
    }

    return false;
  }
}
