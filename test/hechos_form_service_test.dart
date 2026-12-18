import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seguridad_vial_app/core/hechos/hechos_catalogos.dart';
import 'package:seguridad_vial_app/models/hecho_form_data.dart';
import 'package:seguridad_vial_app/services/auth_service.dart';
import 'package:seguridad_vial_app/services/hechos_form_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('parses the Siniestros patrol catalog without blank duplicates', () {
    final result = HechosFormService.parseSiniestrosPatrolNumbers('''
      {"data":[
        {"id":1,"numero_economico":"04-151"},
        {"id":2,"numero_economico":" 04-151 "},
        {"id":3,"numero_economico":"C-20"},
        {"id":4,"numero_economico":""}
      ]}
    ''');

    expect(result, <String>['04-151', 'C-20']);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  HechoFormData validDelegacionesData({String vehiculosEsperados = '1'}) {
    return HechoFormData()
      ..perito = 'Elemento de prueba'
      ..unidad = 'Unidad 01'
      ..hora = const TimeOfDay(hour: 9, minute: 30)
      ..fecha = DateTime(2026, 4, 25)
      ..calle = 'Lugar de prueba'
      ..colonia = 'Centro'
      ..municipio = 'Morelia'
      ..tipoHecho = HechosCatalogos.tiposHecho.first
      ..superficieVia = HechosCatalogos.superficiesViaUi.first
      ..tiempo = HechosCatalogos.tiemposUi.first
      ..clima = HechosCatalogos.climasUi.first
      ..condiciones = HechosCatalogos.condicionesUi.first
      ..controlTransito = HechosCatalogos.controlesTransitoUi.last
      ..causa = HechosCatalogos.causasUi.first
      ..responsable = HechosCatalogos.responsablesUi.first
      ..colisionCamino = HechosCatalogos.colisionCaminoUi.first
      ..situacion = 'TURNADO'
      ..vehiculosMp = '1'
      ..personasMp = '0'
      ..vehiculosEsperados = vehiculosEsperados
      ..conductoresEsperados = vehiculosEsperados == '0' ? '0' : '1'
      ..lesionadosEsperados = '0'
      ..lat = 19.7
      ..lng = -101.2;
  }

  test('delegaciones can turnado a hecho without dictamen', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final data = validDelegacionesData();

    final error = await HechosFormService.validateBeforeSubmit(
      data: data,
      dictamenSelected: null,
    );

    expect(error, isNull);
  });

  test(
    'delegaciones effective unit can turnado without foto situacion',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'auth_role': 'Policia',
        'auth_user_payload': jsonEncode(<String, Object>{
          'id': 52,
          'role': <String, Object>{'name': 'Policia'},
          'unidad_efectiva_id': AuthService.unidadDelegacionesId,
          'unidad_efectiva_nombre': 'Delegaciones',
        }),
      });

      final error = await HechosFormService.validateBeforeSubmit(
        data: validDelegacionesData(),
        dictamenSelected: null,
      );

      expect(error, isNull);
    },
  );

  test('delegaciones turnado payload no longer links existing puesta', () {
    final data = validDelegacionesData()..puestaDisposicionId = 42;

    final fields = HechosFormService.buildFieldsForTesting(
      data,
      null,
      usesRelaxedHechosRules: true,
      canUseDictamenes: false,
      canUsePuestasDisposicion: true,
      canCaptureMpTurnado: true,
    );

    expect(fields.containsKey('puesta_disposicion_id'), isFalse);
    expect(fields.containsKey('dictamen_id'), isFalse);
  });

  test('delegaciones payload sends unidad org when data does not have it', () {
    final data = validDelegacionesData()..unidadOrgId = '';

    final fields = HechosFormService.buildFieldsForTesting(
      data,
      null,
      usesRelaxedHechosRules: true,
      canUseDictamenes: false,
      canUsePuestasDisposicion: true,
      canCaptureMpTurnado: true,
    );

    expect(fields['unidad_org_id'], '${AuthService.unidadDelegacionesId}');
  });

  test('siniestros payload does not send puesta disposicion link', () {
    final data = validDelegacionesData()..puestaDisposicionId = 42;

    final fields = HechosFormService.buildFieldsForTesting(
      data,
      null,
      usesRelaxedHechosRules: true,
      canUseDictamenes: true,
      canUsePuestasDisposicion: false,
      canCaptureMpTurnado: true,
    );

    expect(fields.containsKey('puesta_disposicion_id'), isFalse);
  });

  test('delegaciones turnado uses MP vehicle count for minimum', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final error = await HechosFormService.validateBeforeSubmit(
      data: validDelegacionesData(vehiculosEsperados: '0'),
      dictamenSelected: null,
    );

    expect(error, isNull);
  });

  test('delegaciones turnado requires MP vehicle count', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final data = validDelegacionesData()..vehiculosMp = '0';

    final error = await HechosFormService.validateBeforeSubmit(
      data: data,
      dictamenSelected: null,
    );

    expect(
      error,
      'Cuando el hecho está TURNADO, Vehículos MP debe ser mayor que cero.',
    );
  });

  test('delegaciones pending does not require MP counts', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final data = validDelegacionesData(vehiculosEsperados: '0')
      ..situacion = 'PENDIENTE'
      ..vehiculosMp = ''
      ..personasMp = '';

    final error = await HechosFormService.validateBeforeSubmit(
      data: data,
      dictamenSelected: null,
    );

    expect(error, isNull);
  });

  test('delegaciones can save a hecho as abanderamiento', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final data = validDelegacionesData()
      ..situacion = HechosCatalogos.situacionAbanderamiento
      ..vehiculosMp = ''
      ..personasMp = '';

    final error = await HechosFormService.validateBeforeSubmit(
      data: data,
      dictamenSelected: null,
    );

    expect(error, isNull);
  });

  test('users outside delegaciones cannot send abanderamiento', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadSiniestrosId,
      'auth_role': 'Policia',
    });

    final data = validDelegacionesData()
      ..sector = HechosCatalogos.sectoresUi.first
      ..situacion = HechosCatalogos.situacionAbanderamiento
      ..vehiculosMp = ''
      ..personasMp = '';

    final error = await HechosFormService.validateBeforeSubmit(
      data: data,
      dictamenSelected: null,
    );

    expect(
      error,
      'La situación ABANDERAMIENTO solo está disponible para Delegaciones.',
    );
  });

  test(
    'delegaciones pending keeps expected totals validation separate',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'auth_unidad_id': AuthService.unidadDelegacionesId,
        'auth_role': 'Policia',
      });

      final data = validDelegacionesData()
        ..situacion = 'PENDIENTE'
        ..vehiculosMp = ''
        ..personasMp = ''
        ..vehiculosEsperados = ''
        ..conductoresEsperados = '0'
        ..lesionadosEsperados = '0';

      final error = await HechosFormService.validateBeforeSubmit(
        data: data,
        dictamenSelected: null,
      );

      expect(error, 'Indica cuántos vehículos participaron.');
    },
  );

  test(
    'delegaciones privileged users still do not need dictamen for turnado',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'auth_unidad_id': AuthService.unidadDelegacionesId,
        'auth_role': 'Superadmin',
      });

      final error = await HechosFormService.validateBeforeSubmit(
        data: validDelegacionesData(),
        dictamenSelected: null,
      );

      expect(error, isNull);
    },
  );

  test('hecho capture rejects unknown municipality text', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final data = validDelegacionesData()..municipio = 'mirilia';

    final error = await HechosFormService.validateBeforeSubmit(
      data: data,
      dictamenSelected: null,
    );

    expect(error, 'Selecciona un municipio de Michoacan.');
  });

  test('missing cached photo uses a human message', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'auth_unidad_id': AuthService.unidadDelegacionesId,
      'auth_role': 'Policia',
    });

    final error = await HechosFormService.validateBeforeSubmit(
      data: validDelegacionesData(),
      dictamenSelected: null,
      fotoLugar: File('test/fixtures/photo_that_no_longer_exists.jpg'),
    );

    expect(
      error,
      'La foto del lugar ya no está disponible en el dispositivo. '
      'Vuelve a tomarla o selecciónala nuevamente antes de guardar.',
    );
    expect(error, isNot(contains('PathNotFoundException')));
  });
}
