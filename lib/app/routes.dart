class AppRoutes {
  static const String login = '/login';
  static const String registroCiudadano = '/registro-ciudadano';
  static const String michoacanAlVolante = '/michoacan-al-volante';
  static const String academiaVial = '/michoacan-al-volante/academia';
  static const String misionesViales = '/michoacan-al-volante/misiones';
  static const String home = '/home';
  static const String gruaCorralon = '/grua/corralon';
  static const String homePerito = '/home-perito';
  static const String homeAgenteUpec = '/home-agente-upec';
  static const String homeAgenteVial = '/home-agente-vial';
  static const String homeMotociclista = '/home-motociclista';
  static const String homeFenix = '/home-fenix';
  static const String motociclistaReporte = '/motociclista/reporte';
  static const String motociclistaReportes = '/motociclista/reportes';
  static const String homeDelegaciones = '/home-delegaciones';
  static const String profile = '/profile';
  static const String accountSettings = '/account/settings';
  static const String changePassword = '/profile/change-password';
  static const String misCapturas = '/mis-capturas';
  static const String patrullaServicio = '/patrullas/servicio';
  static const String patrullaBitacoraDiaria = '/patrullas/bitacora-diaria';
  static const String notes = '/notes';
  static const String settings = '/settings';
  static const String users = '/settings/users';
  static const String usersCreate = '/settings/users/create';
  static const String usersShow = '/settings/users/show';
  static const String usersEdit = '/settings/users/edit';
  static const String settingsPersonal = '/settings/personal';
  static const String settingsPersonalShow = '/settings/personal/show';
  static const String settingsPersonalIncidenciaCreate =
      '/settings/personal/incidencias/create';
  static const String settingsStatisticsFiles = '/settings/statistics-files';
  static const String archivoSiniestros = '/settings/archivo-siniestros';
  static const String tutoriales = '/tutoriales';
  static const String directorioRedApoyo = '/directorio-red-apoyo';
  static const String directorioRedApoyoShow = '/directorio-red-apoyo/show';
  static const String calea = '/calea';
  static const String caleaDetalle = '/calea/detalle';
  static const String caleaEncuestas = '/calea/encuestas';
  static const String caleaEncuestaCrear = '/calea/encuestas/crear';
  static const String caleaEncuestaPublica = '/calea/encuestas/publica';

  static const String accidentes = '/accidentes';
  static const String accidentesCreate = '/accidentes/create';
  static const String accidentesShow = '/accidentes/show';
  static const String accidentesEdit = '/accidentes/edit';
  static const String accidentesCroquis = '/accidentes/croquis';
  static const String hechosSeguimiento = '/hechos/seguimiento';
  static const String pendingHechoCapture = '/accidentes/pending-capture';

  static const String vehiculos = '/accidentes/vehiculos';
  static const String vehiculosCreate = '/accidentes/vehiculos/create';
  static const String vehiculosEdit = '/accidentes/vehiculos/edit';
  static const String vehiculosShow = '/accidentes/vehiculos/show';
  static const String vehiculoConductorCreate =
      '/accidentes/vehiculos/conductor/create';

  static const String mapa = '/mapa';
  static const String mapaIncidencias = '/mapa-incidencias';

  static const String sustentoLegal = '/sustento-legal';
  static const String sustentoLegalCategoria = '/sustento-legal/categoria';
  static const String sustentoLegalDetalle = '/sustento-legal/detalle';
  static const String sustentoLegalBuscar = '/sustento-legal/buscar';

  static const String herramientasVelocidadFrenado =
      '/herramientas/velocidad-huella-frenado';
  static const String herramientasVelocidadDeformacion =
      '/herramientas/velocidad-deformacion-laminas';
  static const String herramientasRndFaltas =
      '/herramientas/solicitar-rnd-faltas';
  static const String herramientasReconstructorTransito2d =
      '/herramientas/reconstructor-transito-2d';
  static const String herramientasLicenciasEmision =
      '/herramientas/emision-licencias';
  static const String herramientasImpresorasBluetooth =
      '/herramientas/impresoras-bluetooth';

  static const String controlUbicacion = '/control-ubicacion';
  static const String controlSemaforico = '/control-semaforico';
  static const String semaforosTalleres = '/semaforos-talleres';
  static const String gruas = '/gruas';

  static const String lesionados = '/lesionados';
  static const String lesionadoCreate = '/lesionados/create';
  static const String lesionadoEdit = '/lesionados/edit';
  static const String lesionadoShow = '/lesionados/show';

  static const String hechosBuscar = '/hechos/buscar';

  static const String depositosVehiculares = '/estadisticas/depositos-vehiculares';
  static const String estadisticasGlobales = '/estadisticas-globales';
  static const String estadisticasGlobalesHechos =
      '/estadisticas-globales/hechos';
  static const String estadisticasActividades = '/estadisticas-actividades';
  static const String estadisticasAseguramientos =
      '/estadisticas-aseguramientos';
  static const String estadisticasReporte = '/estadisticas/reporte';

  static const String dictamenes = '/dictamenes';
  static const String dictamenesCreate = '/dictamenes/create';
  static const String dictamenesShow = '/dictamenes/show';
  static const String dictamenesBuscar = '/dictamenes/buscar';

  static const String puestasDisposicion = '/puestas-disposicion';
  static const String puestasDisposicionCreate = '/puestas-disposicion/create';
  static const String puestasDisposicionShow = '/puestas-disposicion/show';

  static const String actividades = '/actividades';
  static const String actividadesCreate = '/actividades/create';
  static const String actividadesShow = '/actividades/show';
  static const String actividadesEdit = '/actividades/edit';

  static const String operativos = '/operativos';
  static const String culturaVial = '/cultura-vial';
  static const String culturaVialSala = '/cultura-vial/sala';
  static const String culturaVialJoin = '/cultura-vial/join';

  static const String constanciasManejo = '/constancias-manejo';
  static const String constanciasManejoScanner = '/constancias-manejo/scanner';
  static const String constanciasManejoDetalle = '/constancias-manejo/detalle';
  static const String moduloExamenesDiarios = '/modulo-examenes-diarios';
  static const String licenciasPuntos = '/licencias-puntos';
  static const String licenciasPuntosPublica = '/consulta-puntos-licencia';

  static const String conduceLegalidad = '/conduce-legalidad';
  static const String conduceLegalidadCreate = '/conduce-legalidad/create';
  static const String conduceLegalidadShow = '/conduce-legalidad/show';
  static const String conduceLegalidadCaptura = '/conduce-legalidad/captura';
  static const String conduceLegalidadBoleta = '/conduce-legalidad/boleta';

  static const String alcoholimetria = '/alcoholimetria';
  static const String alcoholimetriaCreate = '/alcoholimetria/create';
  static const String alcoholimetriaShow = '/alcoholimetria/show';
  static const String alcoholimetriaCaptura = '/alcoholimetria/captura';
  static const String alcoholimetriaBoleta = '/alcoholimetria/boleta';

  static const String dispositivos = '/dispositivos';
  static const String dispositivosCreate = '/dispositivos/create';
  static const String dispositivosShow = '/dispositivos/show';
  static const String dispositivosRevision = '/dispositivos/revision';
  static const String vialidadesUrbanas = '/vialidades-urbanas';
  static const String vialidadesUrbanasCreate = '/vialidades-urbanas/create';
  static const String vialidadesUrbanasDispositivoShow =
      '/vialidades-urbanas/dispositivo/show';
  static const String vialidadesUrbanasDispositivoCreate =
      '/vialidades-urbanas/dispositivo/create';
  static const String vialidadesUrbanasDispositivoEdit =
      '/vialidades-urbanas/dispositivo/edit';

  static const String feed = '/feed';
  static const String offlineSyncErrors = '/offline-sync/errors';

  static const String pendientesCortes = '/pendientes/cortes';
  static const String pendientesCorteShow = '/pendientes/cortes/show';

  static const String delegacionesExcelRevision =
      '/delegaciones/excel-revision';
  static const String delegacionesActividadesFisicas =
      '/delegaciones/actividades-fisicas';

  static const String comunicaciones = '/comunicaciones';

  static const String comunicacionesCreate = '/comunicaciones/create';

  static const String comunicacionesConversacion =
      '/comunicaciones/conversacion';

  static const String comunicacionesDetalle = '/comunicaciones/detalle';
}
