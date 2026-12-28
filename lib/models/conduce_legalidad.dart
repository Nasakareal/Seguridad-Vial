abstract final class ConduceLegalidadCapturaLimits {
  static const int maxVehiculos = 1;

  static bool canAddVehiculo(int currentCount) {
    return currentCount < maxVehiculos;
  }
}

class ConduceLegalidadMeta {
  static const Set<String> fundamentosExcluidosOperativoCodigos = <String>{
    'ART420_FIII_I_MOTO_PASAJERO_MENOR',
    'ART421_FI_I_PARTICULAR_MENOR_SIN_PERMISO',
    'ART421_FI_IA_PARTICULAR_MENOR_SIN_PERMISO',
    'ART402_LICENCIA_FORANEA_REINCIDENCIA',
    'ART420_FIV_IA_B_TRANSPORTE_PUBLICO_ESCOLAR',
    'ART432_FVII_REBASAR_IZQUIERDA_SEPARACION',
    'ART432_FVIII_ALINEARSE_DERECHA',
    'ART432_FIX_DISTANCIA_RAZONABLE',
    'ART432_FX_DIRECCIONALES',
    'ART432_FXI_PERMITIR_INCORPORACION',
    'ART432_FXII_CEDER_SERVICIO_SOCIAL',
    'ART432_FXV_VIAS_FERREAS',
    'ART432_FXVI_ASCENSO_CARRIL_ACERA',
    'ART432_FXVII_PORTAR_REGLAMENTO',
    'ART432_FXIX_CARAVANA_ESPACIO',
    'ART437_SERVICIO_SOCIAL_USO_INDEBIDO_SENALES',
    'ART439_FII_MOTO_REBASE_IZQUIERDA',
    'ART440_FIV_MOTO_PUENTE_PEATONAL',
    'ART465_FXI_POLARIZADO_MAYOR_20',
    'ART459_FII_I_MOTORIZADO_CINTURONES_SEGURIDAD',
    'ART459_FII_I_MOTORIZADO_LIMPIAPARABRISAS',
    'ART459_FII_I_MOTORIZADO_HERRAMIENTA_LLANTAS',
    'ART519_FIV_IA_NO_MOVER_SINIESTRO_DANOS',
  };
  static const List<String> fundamentosExcluidosOperativoTexto = <String>[
    'POLARIZADO',
    'TRANSPORTE PUBLICO',
    'SERVICIO PUBLICO',
    'SINIESTRO',
    'COMPETENCIAS DE VELOCIDAD',
    'PLACAS DE DEMOSTRACION',
    'SIN REGISTRO PREVIO EN REV',
    'PLACAS FORANEAS SIN REGISTRO PREVIO',
    'REGISTRO DE VISITA VENCIDO',
    'ESTACIONAR',
    'CERRAR U OBSTRUIR CIRCULACION',
    'OBSTRUIR CIRCULACION',
    'REPARACIONES A VEHICULOS',
    'REPARAR VEHICULO',
    'RESERVAR ESTACIONAMIENTO',
    'REQUERIMIENTO DE RETIRO',
    'ESPACIOS ESPECIALES DE ASCENSO',
    'ASCENSO DESCENSO TIEMPO EXCEDIDO',
  ];

  final String operativoNombre;
  final ConduceLegalidadAbilities abilities;
  final List<ConduceLegalidadFundamento> fundamentosCorralon;
  final List<ConduceLegalidadFundamento> fundamentosActividadCorralon;
  final List<ConduceLegalidadFundamento> fundamentosPersona;
  final List<ConduceLegalidadAgente> agentes;
  final List<ConduceLegalidadRef> unidades;
  final List<ConduceLegalidadRef> delegaciones;
  final List<ConduceLegalidadRef> destacamentos;

  const ConduceLegalidadMeta({
    required this.operativoNombre,
    required this.abilities,
    required this.fundamentosCorralon,
    this.fundamentosActividadCorralon = const <ConduceLegalidadFundamento>[],
    required this.fundamentosPersona,
    this.agentes = const <ConduceLegalidadAgente>[],
    this.unidades = const <ConduceLegalidadRef>[],
    this.delegaciones = const <ConduceLegalidadRef>[],
    this.destacamentos = const <ConduceLegalidadRef>[],
  });

  factory ConduceLegalidadMeta.fromJson(
    Map<String, dynamic> json, {
    bool filterConduceLegalidadMotos = true,
  }) {
    final data = _map(json['data'] ?? json);
    final fundamentosConduceRaw = _list(data['fundamentos_conduce_legalidad']);
    final usaCatalogoEspecificoConduce =
        filterConduceLegalidadMotos && fundamentosConduceRaw.isNotEmpty;
    final fundamentosCorralonRaw = usaCatalogoEspecificoConduce
        ? fundamentosConduceRaw
        : data['fundamentos_corralon'];
    final fundamentosExpanded = _expandirFundamentosOperativos(
      _list(
        fundamentosCorralonRaw,
      ).map((item) => ConduceLegalidadFundamento.fromJson(_map(item))),
    );
    // El endpoint ya entrega un catálogo específico y validado para Conduce
    // con Legalidad. No se vuelve a reducir a puras retenciones porque también
    // contiene causas visibles, como menor conduciendo, que deben documentarse.
    final fundamentos =
        filterConduceLegalidadMotos && !usaCatalogoEspecificoConduce
        ? fundamentosExpanded
              .where((item) => item.aplicaConduceLegalidadMotos)
              .toList()
        : fundamentosExpanded.toList();
    final fundamentosPersonaPayload = _expandirFundamentosOperativos(
      _list(
        data['fundamentos_persona'],
      ).map((item) => ConduceLegalidadFundamento.fromJson(_map(item))),
    ).where((item) => item.aplicaSancionPersona).toList();
    final fundamentosActividadCorralon = _expandirFundamentosOperativos(
      _list(
        data['fundamentos_actividad_corralon'],
      ).map((item) => ConduceLegalidadFundamento.fromJson(_map(item))),
    ).toList();

    return ConduceLegalidadMeta(
      operativoNombre:
          _str(data['operativo_nombre']) ?? 'Operativo conduce con legalidad',
      abilities: ConduceLegalidadAbilities.fromJson(_map(data['abilities'])),
      fundamentosCorralon: fundamentos,
      fundamentosActividadCorralon: fundamentosActividadCorralon.isNotEmpty
          ? fundamentosActividadCorralon
          : fundamentosExpanded.toList(),
      fundamentosPersona: fundamentosPersonaPayload.isNotEmpty
          ? fundamentosPersonaPayload
          : fundamentos.where((item) => item.aplicaSancionPersona).toList(),
      agentes: _list(data['agentes'])
          .whereType<Map>()
          .map((item) => ConduceLegalidadAgente.fromJson(_map(item)))
          .toList(),
      unidades: _list(data['unidades'])
          .map(ConduceLegalidadRef.tryParse)
          .whereType<ConduceLegalidadRef>()
          .toList(),
      destacamentos: _list(data['destacamentos'])
          .map(ConduceLegalidadRef.tryParse)
          .whereType<ConduceLegalidadRef>()
          .toList(),
      delegaciones: _list(data['delegaciones'])
          .map(ConduceLegalidadRef.tryParse)
          .whereType<ConduceLegalidadRef>()
          .toList(),
    );
  }
}

class ConduceLegalidadAgente {
  final int id;
  final String nombres;
  final String apellidoPaterno;
  final String apellidoMaterno;
  final String numeroPlaca;
  final String nombreCompleto;

  const ConduceLegalidadAgente({
    required this.id,
    required this.nombres,
    required this.apellidoPaterno,
    required this.apellidoMaterno,
    required this.numeroPlaca,
    required this.nombreCompleto,
  });

  factory ConduceLegalidadAgente.fromJson(Map<String, dynamic> json) {
    final nombres = _str(json['nombres']) ?? '';
    final apellidoPaterno = _str(json['apellido_paterno']) ?? '';
    final apellidoMaterno = _str(json['apellido_materno']) ?? '';
    final nombreCompleto =
        _str(json['nombre_completo']) ??
        [
          nombres,
          apellidoPaterno,
          apellidoMaterno,
        ].where((value) => value.isNotEmpty).join(' ');

    return ConduceLegalidadAgente(
      id: _asInt(json['id']),
      nombres: nombres,
      apellidoPaterno: apellidoPaterno,
      apellidoMaterno: apellidoMaterno,
      numeroPlaca: _str(json['numero_placa']) ?? '',
      nombreCompleto: nombreCompleto,
    );
  }
}

class ConduceLegalidadAbilities {
  final bool canFeed;
  final bool canCreateOperativo;
  final bool canAssignScope;
  final bool canManageOperativos;
  final bool canViewAllCapturas;
  final String scope;

  const ConduceLegalidadAbilities({
    required this.canFeed,
    required this.canCreateOperativo,
    required this.canAssignScope,
    required this.canManageOperativos,
    required this.canViewAllCapturas,
    required this.scope,
  });

  const ConduceLegalidadAbilities.empty()
    : canFeed = false,
      canCreateOperativo = false,
      canAssignScope = false,
      canManageOperativos = false,
      canViewAllCapturas = false,
      scope = 'own';

  factory ConduceLegalidadAbilities.fromJson(Map<String, dynamic> json) {
    return ConduceLegalidadAbilities(
      canFeed: _bool(json['can_feed']),
      canCreateOperativo: _bool(json['can_create_operativo']),
      canAssignScope: _bool(json['can_assign_scope']),
      canManageOperativos: _bool(json['can_manage_operativos']),
      canViewAllCapturas: _bool(json['can_view_all_capturas']),
      scope: _str(json['scope']) ?? 'own',
    );
  }
}

class ConduceLegalidadFundamento {
  final int id;
  final String? codigo;
  final String nombre;
  final String? articulo;
  final String? fraccion;
  final String? inciso;
  final String? ambitoVehiculo;
  final String? ambitoVehiculoTexto;
  final String? referenciaLegalCorta;
  final int puntos;
  final int? multaUmaMin;
  final int? multaUmaMax;
  final String? multaUmaTexto;
  final bool amonestacion;
  final bool arrestoPersona;
  final bool suspensionLicencia;
  final bool cancelacionLicencia;
  final bool depositoSiSinPersonaHabilitada;
  final bool retencionVehiculo;
  final String? sancionPersonaTexto;
  final String? resumenSanciones;
  final String? etiquetaOperativa;
  final String? textoOperativo;
  final String? descripcion;
  final String? fundamentoLegal;
  final String? narrativaSugerida;

  const ConduceLegalidadFundamento({
    required this.id,
    this.codigo,
    required this.nombre,
    this.articulo,
    this.fraccion,
    this.inciso,
    this.ambitoVehiculo,
    this.ambitoVehiculoTexto,
    this.referenciaLegalCorta,
    required this.puntos,
    this.multaUmaMin,
    this.multaUmaMax,
    this.multaUmaTexto,
    this.amonestacion = false,
    this.arrestoPersona = false,
    this.suspensionLicencia = false,
    this.cancelacionLicencia = false,
    this.depositoSiSinPersonaHabilitada = false,
    required this.retencionVehiculo,
    this.sancionPersonaTexto,
    this.resumenSanciones,
    this.etiquetaOperativa,
    this.textoOperativo,
    this.descripcion,
    this.fundamentoLegal,
    this.narrativaSugerida,
  });

  ConduceLegalidadFundamento copyWith({
    int? id,
    String? codigo,
    String? nombre,
    String? articulo,
    String? fraccion,
    String? inciso,
    String? ambitoVehiculo,
    String? ambitoVehiculoTexto,
    String? referenciaLegalCorta,
    int? puntos,
    int? multaUmaMin,
    int? multaUmaMax,
    String? multaUmaTexto,
    bool? amonestacion,
    bool? arrestoPersona,
    bool? suspensionLicencia,
    bool? cancelacionLicencia,
    bool? depositoSiSinPersonaHabilitada,
    bool? retencionVehiculo,
    String? sancionPersonaTexto,
    String? resumenSanciones,
    String? etiquetaOperativa,
    String? textoOperativo,
    String? descripcion,
    String? fundamentoLegal,
    String? narrativaSugerida,
  }) {
    return ConduceLegalidadFundamento(
      id: id ?? this.id,
      codigo: codigo ?? this.codigo,
      nombre: nombre ?? this.nombre,
      articulo: articulo ?? this.articulo,
      fraccion: fraccion ?? this.fraccion,
      inciso: inciso ?? this.inciso,
      ambitoVehiculo: ambitoVehiculo ?? this.ambitoVehiculo,
      ambitoVehiculoTexto: ambitoVehiculoTexto ?? this.ambitoVehiculoTexto,
      referenciaLegalCorta: referenciaLegalCorta ?? this.referenciaLegalCorta,
      puntos: puntos ?? this.puntos,
      multaUmaMin: multaUmaMin ?? this.multaUmaMin,
      multaUmaMax: multaUmaMax ?? this.multaUmaMax,
      multaUmaTexto: multaUmaTexto ?? this.multaUmaTexto,
      amonestacion: amonestacion ?? this.amonestacion,
      arrestoPersona: arrestoPersona ?? this.arrestoPersona,
      suspensionLicencia: suspensionLicencia ?? this.suspensionLicencia,
      cancelacionLicencia: cancelacionLicencia ?? this.cancelacionLicencia,
      depositoSiSinPersonaHabilitada:
          depositoSiSinPersonaHabilitada ?? this.depositoSiSinPersonaHabilitada,
      retencionVehiculo: retencionVehiculo ?? this.retencionVehiculo,
      sancionPersonaTexto: sancionPersonaTexto ?? this.sancionPersonaTexto,
      resumenSanciones: resumenSanciones ?? this.resumenSanciones,
      etiquetaOperativa: etiquetaOperativa ?? this.etiquetaOperativa,
      textoOperativo: textoOperativo ?? this.textoOperativo,
      descripcion: descripcion ?? this.descripcion,
      fundamentoLegal: fundamentoLegal ?? this.fundamentoLegal,
      narrativaSugerida: narrativaSugerida ?? this.narrativaSugerida,
    );
  }

  factory ConduceLegalidadFundamento.fromJson(Map<String, dynamic> json) {
    return ConduceLegalidadFundamento(
      id: _asInt(json['id']),
      codigo: _str(json['codigo']),
      nombre: _str(json['nombre']) ?? '',
      articulo: _str(json['articulo']),
      fraccion: _str(json['fraccion']),
      inciso: _str(json['inciso']),
      ambitoVehiculo: _str(json['ambito_vehiculo']),
      ambitoVehiculoTexto: _str(json['ambito_vehiculo_texto']),
      referenciaLegalCorta: _str(json['referencia_legal_corta']),
      puntos: _asInt(json['puntos']),
      multaUmaMin: _nullableInt(json['multa_uma_min']),
      multaUmaMax: _nullableInt(json['multa_uma_max']),
      multaUmaTexto: _str(json['multa_uma_texto']),
      amonestacion: _bool(json['amonestacion']),
      arrestoPersona: _bool(json['arresto_persona']),
      suspensionLicencia: _bool(json['suspension_licencia']),
      cancelacionLicencia: _bool(json['cancelacion_licencia']),
      depositoSiSinPersonaHabilitada: _bool(
        json['deposito_si_sin_persona_habilitada'],
      ),
      retencionVehiculo: _bool(json['retencion_vehiculo']),
      sancionPersonaTexto: _str(json['sancion_persona_texto']),
      resumenSanciones: _str(json['resumen_sanciones']),
      etiquetaOperativa: _str(json['etiqueta_operativa']),
      textoOperativo: _str(json['texto_operativo']),
      descripcion: _str(json['descripcion']),
      fundamentoLegal: _str(json['fundamento_legal']),
      narrativaSugerida: _str(json['narrativa_sugerida']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'codigo': codigo,
    'nombre': nombre,
    'articulo': articulo,
    'fraccion': fraccion,
    'inciso': inciso,
    'ambito_vehiculo': ambitoVehiculo,
    'ambito_vehiculo_texto': ambitoVehiculoTexto,
    'referencia_legal_corta': referenciaLegalCorta,
    'puntos': puntos,
    'multa_uma_min': multaUmaMin,
    'multa_uma_max': multaUmaMax,
    'multa_uma_texto': multaUmaTexto,
    'amonestacion': amonestacion,
    'arresto_persona': arrestoPersona,
    'suspension_licencia': suspensionLicencia,
    'cancelacion_licencia': cancelacionLicencia,
    'deposito_si_sin_persona_habilitada': depositoSiSinPersonaHabilitada,
    'retencion_vehiculo': retencionVehiculo,
    'sancion_persona_texto': sancionPersonaTexto,
    'resumen_sanciones': resumenSanciones,
    'etiqueta_operativa': etiquetaOperativa,
    'texto_operativo': textoOperativo,
    'descripcion': descripcion,
    'fundamento_legal': fundamentoLegal,
    'narrativa_sugerida': narrativaSugerida,
  }..removeWhere((_, value) => value == null);

  String get display {
    if ((codigo ?? '').trim().toUpperCase() ==
        'ART440_FVI_MOTO_CARRILES_CENTRALES') {
      return 'Moto circula por carriles centrales o puentes';
    }

    final text = (textoOperativo ?? '').trim();
    if (text.isNotEmpty) return text;
    final nombreText = nombre.trim();
    if (nombreText.isNotEmpty) return nombreText;
    final descripcionText = (descripcion ?? '').trim();
    if (descripcionText.isNotEmpty) return descripcionText;
    final etiquetaText = (etiquetaOperativa ?? '').trim();
    if (etiquetaText.isNotEmpty) return etiquetaText;
    final codigoText = (codigo ?? '').trim();
    if (codigoText.isNotEmpty) return codigoText;
    return 'Fundamento #$id';
  }

  bool get aplicaConduceLegalidadMotos {
    if (!retencionVehiculo &&
        !depositoSiSinPersonaHabilitada &&
        !arrestoPersona) {
      return false;
    }

    final ambito = (ambitoVehiculo ?? '').trim().toLowerCase();
    if (ambito.isNotEmpty && ambito != 'general' && ambito != 'motocicleta') {
      return false;
    }

    final codigoText = (codigo ?? '').trim().toUpperCase();
    if (ConduceLegalidadMeta.fundamentosExcluidosOperativoCodigos.contains(
      codigoText,
    )) {
      return false;
    }

    final text = _normalizeFilterText(
      [
        codigo,
        nombre,
        etiquetaOperativa,
        textoOperativo,
        descripcion,
        fundamentoLegal,
      ].whereType<String>().join(' '),
    );

    for (final excluded
        in ConduceLegalidadMeta.fundamentosExcluidosOperativoTexto) {
      if (text.contains(excluded)) return false;
    }

    return true;
  }

  bool aplicaParaTipoGeneral(String? tipoGeneral) {
    final tipo = (tipoGeneral ?? '').trim();
    final ambito = (ambitoVehiculo ?? '').trim();
    if (tipo.isEmpty || ambito.isEmpty || ambito == 'general') return true;

    if (tipo == ambito) return true;

    if (tipo == 'motocicleta') return ambito == 'motocicleta';
    if (tipo == 'bicicleta' || tipo == 'no_motorizado') {
      return ambito == 'no_motorizado';
    }
    if (tipo == 'camion' || tipo == 'remolque' || tipo == 'maquinaria') {
      return ambito == 'carga' || ambito == 'sustancias_peligrosas';
    }

    if (tipo == 'automovil' || tipo == 'camioneta') {
      return ambito == 'automovil';
    }

    return false;
  }

  String get sancionResumen {
    final resumen = (resumenSanciones ?? '').trim();
    if (resumen.isNotEmpty) return resumen;

    final partes = <String>[
      if (amonestacion) 'amonestacion',
      if (arrestoPersona) 'arresto',
      if (suspensionLicencia) 'suspension',
      if (cancelacionLicencia) 'cancelacion',
      if (puntos > 0) '$puntos puntos',
      if (retencionVehiculo) 'deposito',
      if (!retencionVehiculo && depositoSiSinPersonaHabilitada)
        'deposito condicional',
    ];

    return partes.isEmpty ? 'sin sancion registrada' : partes.join(' + ');
  }

  bool get aplicaSancionPersona {
    return amonestacion ||
        arrestoPersona ||
        suspensionLicencia ||
        cancelacionLicencia ||
        puntos > 0;
  }

  static String _normalizeFilterText(String value) {
    var text = value.toUpperCase().trim();
    text = text
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('Ü', 'U')
        .replaceAll('Ñ', 'N');
    text = text.replaceAll(RegExp(r'[^A-Z0-9]+'), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }
}

class ConduceLegalidadOperativo {
  static const String ticketCoordinadorNombre =
      'Lic. Luis Roberto Rosiles Soberanis';
  static const String ticketCoordinadorCargo =
      'Coordinador del Agrupamiento de Seguridad Vial';

  static const Duration alcoholimetriaFeedingWindow = Duration(hours: 8);

  final int id;
  final String? clientUuid;
  final String nombre;
  final String? tipoOperativo;
  final int? unidadId;
  final int? delegacionId;
  final ConduceLegalidadRef? delegacion;
  final ConduceLegalidadRef? destacamento;
  final ConduceLegalidadSupervisor? supervisor;
  final String? fecha;
  final String? horaInicio;
  final String? horaCierre;
  final String? municipio;
  final String? lugar;
  final String? numero;
  final String? colonia;
  final String? codigoPostal;
  final double? lat;
  final double? lng;
  final String? coordenadasTexto;
  final String? objetivo;
  final String? narrativa;
  final String? observaciones;
  final String? firmanteIphNombres;
  final String? firmanteIphApellidoPaterno;
  final String? firmanteIphApellidoMaterno;
  final String estado;
  final DateTime? createdAt;
  final DateTime? feedingClosesAt;
  final bool feedingClosed;
  final bool canFeed;
  final bool canViewAllCapturas;
  final bool canEdit;
  final bool canDelete;
  final int totalCapturas;
  final int misCapturas;
  final ConduceLegalidadUserRef? creador;
  final List<ConduceLegalidadCaptura> capturas;

  const ConduceLegalidadOperativo({
    required this.id,
    this.clientUuid,
    required this.nombre,
    this.tipoOperativo,
    this.unidadId,
    this.delegacionId,
    this.delegacion,
    this.destacamento,
    this.supervisor,
    this.fecha,
    this.horaInicio,
    this.horaCierre,
    this.municipio,
    this.lugar,
    this.numero,
    this.colonia,
    this.codigoPostal,
    this.lat,
    this.lng,
    this.coordenadasTexto,
    this.objetivo,
    this.narrativa,
    this.observaciones,
    this.firmanteIphNombres,
    this.firmanteIphApellidoPaterno,
    this.firmanteIphApellidoMaterno,
    required this.estado,
    this.createdAt,
    this.feedingClosesAt,
    this.feedingClosed = false,
    this.canFeed = true,
    this.canViewAllCapturas = false,
    this.canEdit = false,
    this.canDelete = false,
    required this.totalCapturas,
    required this.misCapturas,
    this.creador,
    this.capturas = const <ConduceLegalidadCaptura>[],
  });

  String get lugarConNumero {
    final lugarText = lugar?.trim() ?? '';
    final numeroText = numero?.trim() ?? '';
    if (lugarText.isEmpty) return numeroText;
    if (numeroText.isEmpty) return lugarText;
    return '$lugarText $numeroText';
  }

  String get direccionCompleta {
    final parts = <String>[
      lugarConNumero,
      if ((colonia ?? '').trim().isNotEmpty) 'Col. ${colonia!.trim()}',
      if ((codigoPostal ?? '').trim().isNotEmpty) 'CP ${codigoPostal!.trim()}',
      municipio?.trim() ?? '',
    ];
    return parts.where((part) => part.trim().isNotEmpty).join(', ');
  }

  bool get isDelegaciones =>
      unidadId == 2 || delegacionId != null || delegacion != null;

  String get firmanteIphNombreCompleto =>
      <String?>[
            firmanteIphNombres,
            firmanteIphApellidoPaterno,
            firmanteIphApellidoMaterno,
          ]
          .whereType<String>()
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .join(' ');

  String get ticketSupervisorNombre {
    if (unidadId == 4) return 'Juan Carlos Ponce Hinojosa';
    final nombre = supervisor?.nombre.trim();
    if (nombre != null && nombre.isNotEmpty) return nombre;
    return isDelegaciones
        ? 'Delegado no asignado'
        : 'Luis Eduardo Lugo Ordorica';
  }

  String get ticketSupervisorCargo {
    if (unidadId == 4) {
      return 'Subdirector de la Unidad de Protección en Carreteras';
    }
    final cargo = supervisor?.cargo.trim();
    if (cargo != null && cargo.isNotEmpty) return cargo;
    if (isDelegaciones) {
      final nombreDelegacion = delegacion?.nombre.trim();
      return nombreDelegacion != null && nombreDelegacion.isNotEmpty
          ? 'Delegado de la Delegación de $nombreDelegacion'
          : 'Delegado';
    }
    return 'Subdirector de la Unidad de Protección en Vialidades Urbanas';
  }

  bool get isAlcoholimetria {
    final tipo = tipoOperativo?.trim().toLowerCase();
    if (tipo == 'alcoholimetria') return true;
    if (tipo == 'conduce_legalidad') return false;
    return '$nombre ${objetivo ?? ''}'.toLowerCase().contains('alcohol');
  }

  DateTime? get effectiveFeedingClosesAt {
    if (!isAlcoholimetria) return null;
    return feedingClosesAt ?? createdAt?.add(alcoholimetriaFeedingWindow);
  }

  bool isFeedingClosedAt(DateTime instant) {
    if (!isAlcoholimetria) return false;
    final closesAt = effectiveFeedingClosesAt;
    if (closesAt == null) return feedingClosed;
    return !instant.toUtc().isBefore(closesAt.toUtc());
  }

  bool canFeedAt(DateTime instant, {required bool isSuperadmin}) {
    if (estado != 'activo') return false;
    if (isSuperadmin) return true;
    return canFeed && !isFeedingClosedAt(instant);
  }

  factory ConduceLegalidadOperativo.fromJson(Map<String, dynamic> json) {
    return ConduceLegalidadOperativo(
      id: _asInt(json['id']),
      clientUuid: _str(json['client_uuid']),
      nombre: _str(json['nombre']) ?? 'Operativo conduce con legalidad',
      tipoOperativo: _str(json['tipo_operativo']),
      unidadId: _nullableInt(json['unidad_id']),
      delegacionId: _nullableInt(json['delegacion_id']),
      delegacion: ConduceLegalidadRef.tryParse(json['delegacion']),
      destacamento: ConduceLegalidadRef.tryParse(json['destacamento']),
      supervisor: ConduceLegalidadSupervisor.tryParse(json['supervisor']),
      fecha: _str(json['fecha']),
      horaInicio: _str(json['hora_inicio']),
      horaCierre: _str(json['hora_cierre']),
      municipio: _str(json['municipio']),
      lugar: _str(json['lugar']),
      numero: _str(json['numero'] ?? json['numero_exterior']),
      colonia: _str(json['colonia']),
      codigoPostal: _str(json['codigo_postal'] ?? json['codigoPostal']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      coordenadasTexto: _str(json['coordenadas_texto']),
      objetivo: _str(json['objetivo']),
      narrativa: _str(json['narrativa']),
      observaciones: _str(json['observaciones']),
      firmanteIphNombres: _str(json['firmante_iph_nombres']),
      firmanteIphApellidoPaterno: _str(json['firmante_iph_apellido_paterno']),
      firmanteIphApellidoMaterno: _str(json['firmante_iph_apellido_materno']),
      estado: _str(json['estado']) ?? 'activo',
      createdAt: _dateTime(json['created_at']),
      feedingClosesAt: _dateTime(json['alimentacion_cierra_en']),
      feedingClosed: _bool(json['alimentacion_cerrada']),
      canFeed: !json.containsKey('can_feed') || _bool(json['can_feed']),
      canViewAllCapturas: _bool(json['can_view_all_capturas']),
      canEdit: _bool(json['can_edit']),
      canDelete: _bool(json['can_delete']),
      totalCapturas: _asInt(json['total_capturas']),
      misCapturas: _asInt(json['mis_capturas']),
      creador: ConduceLegalidadUserRef.tryParse(json['creador']),
      capturas: _list(
        json['capturas'],
      ).map((item) => ConduceLegalidadCaptura.fromJson(_map(item))).toList(),
    );
  }
}

class ConduceLegalidadCaptura {
  final int id;
  final int? folioNumero;
  final String? folio;
  final String? clientUuid;
  final int operativoId;
  final int? licenciaPuntoInfraccionId;
  final String? infraccionCodigo;
  final String? fundamentoLegal;
  final ConduceLegalidadFundamento? infraccion;
  final List<ConduceLegalidadFundamento> fundamentos;
  final int? createdBy;
  final ConduceLegalidadUserRef? creador;
  final String? agenteNombre;
  final String? agenteNombres;
  final String? agenteApellidoPaterno;
  final String? agenteApellidoMaterno;
  final String? agenteNumeroPlaca;
  final String? agenteAdscripcion;
  final ConduceLegalidadRef? unidad;
  final ConduceLegalidadRef? delegacion;
  final String? fecha;
  final String? hora;
  final String? municipio;
  final String? lugar;
  final double? lat;
  final double? lng;
  final String? coordenadasTexto;
  final String? narrativa;
  final String? observaciones;
  final DateTime? createdAt;
  final bool canEdit;
  final bool canDelete;
  final List<ConduceLegalidadVehiculo> vehiculos;
  final List<ConduceLegalidadPersona> personas;
  final List<ConduceLegalidadFoto> fotos;

  const ConduceLegalidadCaptura({
    required this.id,
    this.folioNumero,
    this.folio,
    this.clientUuid,
    required this.operativoId,
    this.licenciaPuntoInfraccionId,
    this.infraccionCodigo,
    this.fundamentoLegal,
    this.infraccion,
    this.fundamentos = const <ConduceLegalidadFundamento>[],
    this.createdBy,
    this.creador,
    this.agenteNombre,
    this.agenteNombres,
    this.agenteApellidoPaterno,
    this.agenteApellidoMaterno,
    this.agenteNumeroPlaca,
    this.agenteAdscripcion,
    this.unidad,
    this.delegacion,
    this.fecha,
    this.hora,
    this.municipio,
    this.lugar,
    this.lat,
    this.lng,
    this.coordenadasTexto,
    this.narrativa,
    this.observaciones,
    this.createdAt,
    required this.canEdit,
    this.canDelete = false,
    required this.vehiculos,
    required this.personas,
    this.fotos = const <ConduceLegalidadFoto>[],
  });

  factory ConduceLegalidadCaptura.fromJson(Map<String, dynamic> json) {
    final infraccionCodigo = _str(json['infraccion_codigo']);
    final fundamentoLegal = _str(json['fundamento_legal']);
    final infraccionBase = json['infraccion'] is Map
        ? ConduceLegalidadFundamento.fromJson(_map(json['infraccion']))
        : null;
    final infraccion = _fundamentoCapturaGuardado(
      infraccionBase,
      infraccionCodigo,
      fundamentoLegal,
    );
    final fundamentos = _list(json['fundamentos']).whereType<Map>().map((item) {
      final payload = Map<String, dynamic>.from(item);
      final base = ConduceLegalidadFundamento.fromJson(payload);
      return _fundamentoCapturaGuardado(
            base,
            _str(payload['infraccion_codigo']) ?? base.codigo,
            _str(payload['fundamento_legal_guardado']) ?? base.fundamentoLegal,
          ) ??
          base;
    }).toList();
    if (fundamentos.isEmpty && infraccion != null) {
      fundamentos.add(infraccion);
    }

    return ConduceLegalidadCaptura(
      id: _asInt(json['id']),
      folioNumero: _nullableInt(json['folio_numero']),
      folio: _str(json['folio']),
      clientUuid: _str(json['client_uuid']),
      operativoId: _asInt(json['operativo_id']),
      licenciaPuntoInfraccionId: _nullableInt(
        json['licencia_punto_infraccion_id'],
      ),
      infraccionCodigo: infraccionCodigo,
      fundamentoLegal: fundamentoLegal,
      infraccion: infraccion,
      fundamentos: fundamentos,
      createdBy: _nullableInt(json['created_by']),
      creador: ConduceLegalidadUserRef.tryParse(json['creador']),
      agenteNombre: _str(json['agente_nombre']),
      agenteNombres: _str(json['agente_nombres']),
      agenteApellidoPaterno: _str(json['agente_apellido_paterno']),
      agenteApellidoMaterno: _str(json['agente_apellido_materno']),
      agenteNumeroPlaca: _str(json['agente_numero_placa']),
      agenteAdscripcion: _str(json['agente_adscripcion']),
      unidad: ConduceLegalidadRef.tryParse(json['unidad']),
      delegacion: ConduceLegalidadRef.tryParse(json['delegacion']),
      fecha: _str(json['fecha']),
      hora: _str(json['hora']),
      municipio: _str(json['municipio']),
      lugar: _str(json['lugar']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      coordenadasTexto: _str(json['coordenadas_texto']),
      narrativa: _str(json['narrativa']),
      observaciones: _str(json['observaciones']),
      createdAt: _dateTime(json['created_at']),
      canEdit: _bool(json['can_edit']),
      canDelete: _bool(json['can_delete']),
      vehiculos: _list(
        json['vehiculos'],
      ).map((item) => ConduceLegalidadVehiculo.fromJson(_map(item))).toList(),
      personas: _list(
        json['personas'],
      ).map((item) => ConduceLegalidadPersona.fromJson(_map(item))).toList(),
      fotos: _list(
        json['fotos'],
      ).map((item) => ConduceLegalidadFoto.fromJson(_map(item))).toList(),
    );
  }

  /// Facilita editar capturas antiguas que todavía guardaban el fundamento
  /// dentro del vehículo o de la persona.
  ConduceLegalidadFundamento? get fundamentoEfectivo =>
      (fundamentos.isNotEmpty ? fundamentos.first : null) ??
      infraccion ??
      _firstFundamento(vehiculos.map((item) => item.infraccion)) ??
      _firstFundamento(personas.map((item) => item.infraccion));

  String folioPara({required int operativoId, required String prefijo}) {
    final asignado = folio?.trim() ?? '';
    if (asignado.isNotEmpty) return asignado;
    return '$prefijo-$operativoId-${folioNumero ?? id}';
  }

  DateTime? get captureMoment {
    final date = (fecha ?? '').trim();
    final time = (hora ?? '').trim();
    if (date.isNotEmpty && time.isNotEmpty) {
      final parsed = DateTime.tryParse('${date}T$time');
      if (parsed != null) return parsed;
    }

    return createdAt;
  }
}

class ConduceLegalidadFoto {
  final int id;
  final String? fotoPath;
  final String? fotoThumbnailPath;
  final String? fotoUrl;
  final String? fotoThumbnailUrl;
  final String? fotoPreviewUrl;
  final int orden;

  const ConduceLegalidadFoto({
    required this.id,
    this.fotoPath,
    this.fotoThumbnailPath,
    this.fotoUrl,
    this.fotoThumbnailUrl,
    this.fotoPreviewUrl,
    this.orden = 0,
  });

  factory ConduceLegalidadFoto.fromJson(Map<String, dynamic> json) {
    return ConduceLegalidadFoto(
      id: _asInt(json['id']),
      fotoPath: _str(json['foto_path']),
      fotoThumbnailPath: _str(json['foto_thumbnail_path']),
      fotoUrl: _str(json['foto_url']),
      fotoThumbnailUrl: _str(json['foto_thumbnail_url']),
      fotoPreviewUrl: _str(json['foto_preview_url']),
      orden: _asInt(json['orden']),
    );
  }

  String? get previewUrl => fotoPreviewUrl ?? fotoThumbnailUrl ?? fotoUrl;
}

class ConduceLegalidadVehiculo {
  final int? id;
  final String? marca;
  final String? modelo;
  final String? tipoGeneral;
  final String? tipo;
  final String? linea;
  final String? color;
  final String? placas;
  final String? estadoPlacas;
  final String? serie;
  final String? numeroInventario;
  final int capacidadPersonas;
  final String? tipoServicio;
  final String? tarjetaCirculacionNombre;
  final int? gruaId;
  final int? corralonId;
  final String? grua;
  final String? corralon;
  final String? corralonDireccion;
  final String? corralonTelefono;
  final int? servicioUnidadId;
  final int? servicioDelegacionId;
  final int? servicioCreatedBy;
  final String? aseguradora;
  final double? montoDanos;
  final String? partesDanadas;
  final bool antecedenteVehiculo;
  final String? rawTarjetaQr;
  final int? licenciaPuntoInfraccionId;
  final String? infraccionCodigo;
  final String? fundamentoLegal;
  final bool retencionVehiculo;
  final String? motivoRetencion;
  final String? observaciones;
  final ConduceLegalidadFundamento? infraccion;

  const ConduceLegalidadVehiculo({
    this.id,
    this.marca,
    this.modelo,
    this.tipoGeneral,
    this.tipo,
    this.linea,
    this.color,
    this.placas,
    this.estadoPlacas,
    this.serie,
    this.numeroInventario,
    this.capacidadPersonas = 0,
    this.tipoServicio,
    this.tarjetaCirculacionNombre,
    this.gruaId,
    this.corralonId,
    this.grua,
    this.corralon,
    this.corralonDireccion,
    this.corralonTelefono,
    this.servicioUnidadId,
    this.servicioDelegacionId,
    this.servicioCreatedBy,
    this.aseguradora,
    this.montoDanos,
    this.partesDanadas,
    this.antecedenteVehiculo = false,
    this.rawTarjetaQr,
    this.licenciaPuntoInfraccionId,
    this.infraccionCodigo,
    this.fundamentoLegal,
    this.retencionVehiculo = false,
    this.motivoRetencion,
    this.observaciones,
    this.infraccion,
  });

  factory ConduceLegalidadVehiculo.fromJson(Map<String, dynamic> json) {
    final motivoRetencion = _str(json['motivo_retencion']);
    final infraccion = json['infraccion'] is Map
        ? ConduceLegalidadFundamento.fromJson(_map(json['infraccion']))
        : null;

    return ConduceLegalidadVehiculo(
      id: _nullableInt(json['id']),
      marca: _str(json['marca']),
      modelo: _str(json['modelo']),
      tipoGeneral: _str(json['tipo_general']),
      tipo: _str(json['tipo']),
      linea: _str(json['linea']),
      color: _str(json['color']),
      placas: _str(json['placas']),
      estadoPlacas: _str(json['estado_placas']),
      serie: _str(json['serie']),
      numeroInventario: _str(json['numero_inventario']),
      capacidadPersonas: _asInt(json['capacidad_personas']),
      tipoServicio: _str(json['tipo_servicio']),
      tarjetaCirculacionNombre: _str(json['tarjeta_circulacion_nombre']),
      gruaId: _nullableInt(json['grua_id']),
      corralonId: _nullableInt(json['corralon_id']),
      grua: _str(json['grua']),
      corralon: _str(json['corralon']),
      corralonDireccion: _str(
        json['corralon_direccion'] ??
            json['ubicacion_corralon'] ??
            json['grua_ubicacion_corralon'] ??
            json['grua_direccion'],
      ),
      corralonTelefono: _str(
        json['corralon_telefono'] ?? json['grua_telefono'],
      ),
      servicioUnidadId: _nullableInt(json['servicio_unidad_id']),
      servicioDelegacionId: _nullableInt(json['servicio_delegacion_id']),
      servicioCreatedBy: _nullableInt(json['servicio_created_by']),
      aseguradora: _str(json['aseguradora']),
      montoDanos: _double(json['monto_danos']),
      partesDanadas: _str(json['partes_danadas']),
      antecedenteVehiculo: _bool(json['antecedente_vehiculo']),
      rawTarjetaQr: _str(json['raw_tarjeta_qr']),
      licenciaPuntoInfraccionId: _nullableInt(
        json['licencia_punto_infraccion_id'],
      ),
      infraccionCodigo: _str(json['infraccion_codigo']),
      fundamentoLegal: _str(json['fundamento_legal']),
      retencionVehiculo: _bool(json['retencion_vehiculo']),
      motivoRetencion: motivoRetencion,
      observaciones: _str(json['observaciones']),
      infraccion: _fundamentoPorMotivoGuardado(infraccion, motivoRetencion),
    );
  }

  Map<String, dynamic> toJson() => {
    'marca': marca,
    'modelo': modelo,
    'tipo_general': tipoGeneral,
    'tipo': tipo,
    'linea': linea,
    'color': color,
    'placas': placas,
    'estado_placas': estadoPlacas,
    'serie': serie,
    'numero_inventario': numeroInventario,
    'capacidad_personas': capacidadPersonas,
    'tipo_servicio': tipoServicio,
    'tarjeta_circulacion_nombre': tarjetaCirculacionNombre,
    'grua_id': gruaId,
    'corralon_id': corralonId,
    'grua': grua,
    'corralon': corralon,
    'corralon_direccion': corralonDireccion,
    'corralon_telefono': corralonTelefono,
    'aseguradora': aseguradora,
    'monto_danos': montoDanos,
    'partes_danadas': partesDanadas,
    'antecedente_vehiculo': antecedenteVehiculo,
    'raw_tarjeta_qr': rawTarjetaQr,
    'licencia_punto_infraccion_id': licenciaPuntoInfraccionId,
    'motivo_retencion': motivoRetencion,
    'observaciones': observaciones,
  }..removeWhere((_, value) => value == null);
}

class ConduceLegalidadCapturaRequirements {
  const ConduceLegalidadCapturaRequirements._();

  static String? vehiculoError({
    required bool isAlcoholimetria,
    required List<ConduceLegalidadVehiculo> vehiculos,
  }) {
    if (isAlcoholimetria) return null;
    if (vehiculos.isEmpty) {
      return 'Agrega el vehículo antes de guardar la captura.';
    }

    final vehiculo = vehiculos.first;
    if ((vehiculo.numeroInventario ?? '').trim().isEmpty) {
      return 'Captura el número de inventario del vehículo.';
    }
    if (vehiculo.corralonId == null ||
        (vehiculo.corralon ?? '').trim().isEmpty) {
      return 'Selecciona el corralón al que se trasladará el vehículo.';
    }

    return null;
  }
}

class ConduceLegalidadPersona {
  final int? id;
  final String? nombre;
  final String? nombres;
  final String? apellidoPaterno;
  final String? apellidoMaterno;
  final String? telefono;
  final String? domicilio;
  final String? sexo;
  final String? nacionalidad;
  final String? ocupacion;
  final int? edad;
  final String? edadTexto;
  final String? estadoCivil;
  final String? tipoLicencia;
  final String? estadoLicencia;
  final String? numeroLicencia;
  final String? vigenciaLicencia;
  final bool permanente;
  final String? rawLicenciaQr;
  final int? licenciaPuntoInfraccionId;
  final String? infraccionCodigo;
  final String? fundamentoLegal;
  final ConduceLegalidadFundamento? infraccion;
  final String? edadAproximada;
  final String? complexion;
  final String? estatura;
  final String? tez;
  final String? cabello;
  final String? prendaSuperior;
  final String? colorSuperior;
  final String? prendaInferior;
  final String? colorInferior;
  final String? calzado;
  final String? colorCalzado;
  final List<String> rasgosVisibles;
  final String? observaciones;

  const ConduceLegalidadPersona({
    this.id,
    this.nombre,
    this.nombres,
    this.apellidoPaterno,
    this.apellidoMaterno,
    this.telefono,
    this.domicilio,
    this.sexo,
    this.nacionalidad,
    this.ocupacion,
    this.edad,
    this.edadTexto,
    this.estadoCivil,
    this.tipoLicencia,
    this.estadoLicencia,
    this.numeroLicencia,
    this.vigenciaLicencia,
    this.permanente = false,
    this.rawLicenciaQr,
    this.licenciaPuntoInfraccionId,
    this.infraccionCodigo,
    this.fundamentoLegal,
    this.infraccion,
    this.edadAproximada,
    this.complexion,
    this.estatura,
    this.tez,
    this.cabello,
    this.prendaSuperior,
    this.colorSuperior,
    this.prendaInferior,
    this.colorInferior,
    this.calzado,
    this.colorCalzado,
    this.rasgosVisibles = const <String>[],
    this.observaciones,
  });

  factory ConduceLegalidadPersona.fromJson(Map<String, dynamic> json) {
    return ConduceLegalidadPersona(
      id: _nullableInt(json['id']),
      nombre: _str(json['nombre']),
      nombres: _str(json['nombres']),
      apellidoPaterno: _str(json['apellido_paterno']),
      apellidoMaterno: _str(json['apellido_materno']),
      telefono: _str(json['telefono']),
      domicilio: _str(json['domicilio']),
      sexo: _str(json['sexo']),
      nacionalidad: _str(json['nacionalidad']),
      ocupacion: _str(json['ocupacion']),
      edad: _nullableInt(json['edad']),
      edadTexto: _str(json['edad_texto']),
      estadoCivil: _str(json['estado_civil']),
      tipoLicencia: _str(json['tipo_licencia']),
      estadoLicencia: _str(json['estado_licencia']),
      numeroLicencia: _str(json['numero_licencia']),
      vigenciaLicencia: _str(json['vigencia_licencia']),
      permanente: _bool(json['permanente']),
      rawLicenciaQr: _str(json['raw_licencia_qr']),
      licenciaPuntoInfraccionId: _nullableInt(
        json['licencia_punto_infraccion_id'],
      ),
      infraccionCodigo: _str(json['infraccion_codigo']),
      fundamentoLegal: _str(json['fundamento_legal']),
      infraccion: json['infraccion'] is Map
          ? ConduceLegalidadFundamento.fromJson(_map(json['infraccion']))
          : null,
      edadAproximada: _str(json['edad_aproximada']),
      complexion: _str(json['complexion']),
      estatura: _str(json['estatura']),
      tez: _str(json['tez']),
      cabello: _str(json['cabello']),
      prendaSuperior: _str(json['prenda_superior']),
      colorSuperior: _str(json['color_superior']),
      prendaInferior: _str(json['prenda_inferior']),
      colorInferior: _str(json['color_inferior']),
      calzado: _str(json['calzado']),
      colorCalzado: _str(json['color_calzado']),
      rasgosVisibles: _list(json['rasgos_visibles'])
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList(),
      observaciones: _str(json['observaciones']),
    );
  }

  bool get hasDescripcionFisica =>
      edadAproximada != null ||
      complexion != null ||
      estatura != null ||
      tez != null ||
      cabello != null ||
      prendaSuperior != null ||
      colorSuperior != null ||
      prendaInferior != null ||
      colorInferior != null ||
      calzado != null ||
      colorCalzado != null ||
      rasgosVisibles.isNotEmpty;

  String? get nombreCompleto {
    final separado = <String?>[nombres, apellidoPaterno, apellidoMaterno]
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .join(' ');
    if (separado.isNotEmpty) return separado;
    final anterior = nombre?.trim() ?? '';
    return anterior.isEmpty ? null : anterior;
  }

  Map<String, dynamic> toJson() => {
    'nombre': nombre,
    'nombres': nombres,
    'apellido_paterno': apellidoPaterno,
    'apellido_materno': apellidoMaterno,
    'telefono': telefono,
    'domicilio': domicilio,
    'sexo': sexo,
    'nacionalidad': nacionalidad,
    'ocupacion': ocupacion,
    'edad': edad,
    'edad_texto': edadTexto,
    'estado_civil': estadoCivil,
    'tipo_licencia': tipoLicencia,
    'estado_licencia': estadoLicencia,
    'numero_licencia': numeroLicencia,
    'vigencia_licencia': permanente ? null : vigenciaLicencia,
    'permanente': permanente,
    'raw_licencia_qr': rawLicenciaQr,
    'licencia_punto_infraccion_id': licenciaPuntoInfraccionId,
    'edad_aproximada': edadAproximada,
    'complexion': complexion,
    'estatura': estatura,
    'tez': tez,
    'cabello': cabello,
    'prenda_superior': prendaSuperior,
    'color_superior': colorSuperior,
    'prenda_inferior': prendaInferior,
    'color_inferior': colorInferior,
    'calzado': calzado,
    'color_calzado': colorCalzado,
    'rasgos_visibles': rasgosVisibles.isEmpty ? null : rasgosVisibles,
    'observaciones': observaciones,
  }..removeWhere((_, value) => value == null);
}

class ConduceLegalidadUserRef {
  final int id;
  final String nombre;
  final String? email;
  final String? placa;
  final String? adscripcion;
  final int? unidadId;
  final int? delegacionId;

  const ConduceLegalidadUserRef({
    required this.id,
    required this.nombre,
    this.email,
    this.placa,
    this.adscripcion,
    this.unidadId,
    this.delegacionId,
  });

  static ConduceLegalidadUserRef? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final json = _map(raw);
    final id = _asInt(json['id']);
    if (id <= 0) return null;
    return ConduceLegalidadUserRef(
      id: id,
      nombre: _str(json['name'] ?? json['nombre']) ?? 'Usuario #$id',
      email: _str(json['email']),
      placa: _str(
        json['placa'] ??
            json['numero_placa'] ??
            json['placa_agente'] ??
            json['numero_placa_agente'],
      ),
      adscripcion: _str(
        json['adscripcion'] ?? json['adscripción'] ?? json['unidad_nombre'],
      ),
      unidadId: _nullableInt(json['unidad_id']),
      delegacionId: _nullableInt(json['delegacion_id']),
    );
  }
}

class ConduceLegalidadRef {
  final int id;
  final String nombre;
  final String? direccionCompleta;

  const ConduceLegalidadRef({
    required this.id,
    required this.nombre,
    this.direccionCompleta,
  });

  static ConduceLegalidadRef? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final json = _map(raw);
    final id = _asInt(json['id']);
    if (id <= 0) return null;
    return ConduceLegalidadRef(
      id: id,
      nombre: _str(json['nombre'] ?? json['name']) ?? '#$id',
      direccionCompleta: _str(
        json['direccion_completa'] ?? json['direccionCompleta'],
      ),
    );
  }
}

class ConduceLegalidadSupervisor {
  final String nombre;
  final String cargo;

  const ConduceLegalidadSupervisor({required this.nombre, required this.cargo});

  static ConduceLegalidadSupervisor? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final json = _map(raw);
    final nombre = _str(json['nombre'] ?? json['name']);
    final cargo = _str(json['cargo']);
    if (nombre == null || cargo == null) return null;

    return ConduceLegalidadSupervisor(nombre: nombre, cargo: cargo);
  }
}

Map<String, dynamic> _map(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  return const <String, dynamic>{};
}

List<dynamic> _list(dynamic raw) {
  if (raw is List) return raw;
  return const <dynamic>[];
}

String? _str(dynamic value) {
  final text = (value ?? '').toString().trim();
  return text.isEmpty ? null : text;
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is double) return value.toInt();
  return int.tryParse((value ?? '').toString().trim()) ?? 0;
}

int? _nullableInt(dynamic value) {
  final parsed = _asInt(value);
  return parsed > 0 ? parsed : null;
}

double? _double(dynamic value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  return double.tryParse((value ?? '').toString().trim());
}

bool _bool(dynamic value) {
  if (value is bool) return value;
  final text = (value ?? '').toString().trim().toLowerCase();
  return text == '1' || text == 'true' || text == 'si';
}

DateTime? _dateTime(dynamic value) {
  final text = _str(value);
  return text == null ? null : DateTime.tryParse(text);
}

List<ConduceLegalidadFundamento> _expandirFundamentosOperativos(
  Iterable<ConduceLegalidadFundamento> fundamentos,
) {
  final result = <ConduceLegalidadFundamento>[];
  final seen = <String>{};

  for (final fundamento in fundamentos) {
    for (final item in _variantesFundamentoOperativo(fundamento)) {
      final key = ConduceLegalidadFundamento._normalizeFilterText(
        [
          item.id.toString(),
          item.codigo,
          item.display,
          item.referenciaLegalCorta,
        ].whereType<String>().join(' '),
      );
      if (seen.add(key)) {
        result.add(item);
      }
    }
  }

  return result;
}

ConduceLegalidadFundamento? _fundamentoPorMotivoGuardado(
  ConduceLegalidadFundamento? fundamento,
  String? motivoRetencion,
) {
  if (fundamento == null) return null;

  final variantes = _variantesFundamentoOperativo(fundamento);
  if (variantes.length <= 1) return fundamento;

  final motivo = ConduceLegalidadFundamento._normalizeFilterText(
    motivoRetencion ?? '',
  );
  if (motivo.isEmpty) return fundamento;

  for (final variante in variantes) {
    final display = ConduceLegalidadFundamento._normalizeFilterText(
      variante.display,
    );
    final etiqueta = ConduceLegalidadFundamento._normalizeFilterText(
      variante.etiquetaOperativa ?? '',
    );
    if ((display.isNotEmpty && motivo.contains(display)) ||
        (etiqueta.isNotEmpty && motivo.contains(etiqueta))) {
      return variante;
    }
  }

  return fundamento;
}

List<ConduceLegalidadFundamento> _variantesFundamentoOperativo(
  ConduceLegalidadFundamento fundamento,
) {
  final text = ConduceLegalidadFundamento._normalizeFilterText(
    [
      fundamento.codigo,
      fundamento.nombre,
      fundamento.etiquetaOperativa,
      fundamento.textoOperativo,
      fundamento.descripcion,
      fundamento.fundamentoLegal,
    ].whereType<String>().join(' '),
  );

  final esMotocicleta = text.contains('MOTO') || text.contains('MOTOCIC');
  final contieneCasco = text.contains('CASCO') || text.contains('PROTECTOR');
  final contieneMenor = text.contains('MENOR');
  final contieneExcesoPersonas =
      text.contains('EXCESO') &&
      (text.contains('PERSONA') || text.contains('PASAJER'));
  final contieneLuces = text.contains('LUCES') || text.contains('LUZ');

  if (esMotocicleta && contieneCasco && contieneMenor) {
    return <ConduceLegalidadFundamento>[
      _varianteFundamento(
        fundamento,
        codigoSuffix: 'CASCO',
        nombre: 'Motocicleta sin casco protector',
        etiqueta: 'Sin casco protector',
        descripcion: 'Conducir o viajar en motocicleta sin casco protector.',
        narrativa: 'Se detecta motocicleta circulando sin casco protector.',
      ),
      _varianteFundamento(
        fundamento,
        codigoSuffix: 'MENOR',
        nombre: 'Motocicleta con pasajero menor de edad',
        etiqueta: 'Pasajero menor de edad',
        descripcion: 'Transportar pasajero menor de edad en motocicleta.',
        narrativa:
            'Se detecta motocicleta circulando con pasajero menor de edad.',
      ),
    ];
  }

  if (esMotocicleta && contieneCasco && contieneExcesoPersonas) {
    return <ConduceLegalidadFundamento>[
      _varianteFundamento(
        fundamento,
        codigoSuffix: 'EXCESO_PERSONAS',
        nombre: 'Motocicleta con exceso de personas',
        etiqueta: 'Exceso de personas',
        descripcion:
            'Llevar a bordo mas personas que las senaladas en la tarjeta de circulacion.',
        narrativa:
            'Se detecta motocicleta circulando con exceso de personas conforme a la tarjeta de circulacion.',
      ),
      _varianteFundamento(
        fundamento,
        codigoSuffix: 'CASCO',
        nombre: 'Motocicleta sin casco protector',
        etiqueta: 'Sin casco protector',
        descripcion: 'Conducir o viajar en motocicleta sin casco protector.',
        narrativa: 'Se detecta motocicleta circulando sin casco protector.',
      ),
    ];
  }

  if (esMotocicleta && contieneCasco && contieneLuces) {
    return <ConduceLegalidadFundamento>[
      _varianteFundamento(
        fundamento,
        codigoSuffix: 'LUCES',
        nombre: 'Motocicleta sin luces encendidas',
        etiqueta: 'Sin luces encendidas',
        descripcion:
            'Circular en motocicleta sin luces delanteras y traseras encendidas.',
        narrativa:
            'Se detecta motocicleta circulando sin luces delanteras y traseras encendidas.',
      ),
      _varianteFundamento(
        fundamento,
        codigoSuffix: 'REFLEJANTES',
        nombre: 'Motocicleta sin aditamentos luminosos o bandas reflejantes',
        etiqueta: 'Sin reflejantes',
        descripcion:
            'Circular en motocicleta sin aditamentos luminosos o bandas reflejantes en horario nocturno.',
        narrativa:
            'Se detecta motocicleta circulando sin aditamentos luminosos o bandas reflejantes en horario nocturno.',
      ),
    ];
  }

  return <ConduceLegalidadFundamento>[fundamento];
}

ConduceLegalidadFundamento _varianteFundamento(
  ConduceLegalidadFundamento source, {
  required String codigoSuffix,
  required String nombre,
  required String etiqueta,
  required String descripcion,
  required String narrativa,
}) {
  final codigoBase = (source.codigo ?? 'FUND_${source.id}').trim();

  return source.copyWith(
    codigo: '${codigoBase}_$codigoSuffix',
    nombre: nombre,
    etiquetaOperativa: etiqueta,
    textoOperativo: nombre,
    descripcion: descripcion,
    fundamentoLegal: _fundamentoLegalVariante(source, nombre),
    narrativaSugerida: narrativa,
  );
}

String _fundamentoLegalVariante(
  ConduceLegalidadFundamento source,
  String nombre,
) {
  final referencia = (source.referenciaLegalCorta ?? '').trim();
  if (referencia.isNotEmpty) return '$referencia - $nombre';

  final articulo = (source.articulo ?? '').trim();
  if (articulo.isNotEmpty) {
    final partes = <String>['Art. $articulo'];
    final fraccion = (source.fraccion ?? '').trim();
    final inciso = (source.inciso ?? '').trim();
    if (fraccion.isNotEmpty) partes.add('fr. $fraccion');
    if (inciso.isNotEmpty) partes.add('inc. $inciso');
    return '${partes.join(', ')} - $nombre';
  }

  return nombre;
}

ConduceLegalidadFundamento? _firstFundamento(
  Iterable<ConduceLegalidadFundamento?> fundamentos,
) {
  for (final fundamento in fundamentos) {
    if (fundamento != null) return fundamento;
  }
  return null;
}

ConduceLegalidadFundamento? _fundamentoCapturaGuardado(
  ConduceLegalidadFundamento? base,
  String? codigoGuardado,
  String? fundamentoLegalGuardado,
) {
  if (base == null) return null;

  final codigo = (codigoGuardado ?? '').trim();
  final expandidos = _expandirFundamentosOperativos([base]);
  final seleccionado = expandidos.firstWhere(
    (item) => item.codigo == codigo,
    orElse: () => base,
  );

  return seleccionado.copyWith(
    codigo: codigo.isEmpty ? null : codigo,
    fundamentoLegal: fundamentoLegalGuardado,
  );
}
