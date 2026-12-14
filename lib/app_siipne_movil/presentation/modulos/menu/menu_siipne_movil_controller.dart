part of '../controllers.dart';

class MenuSiipneMovilController extends GetxController {
  final LoginController loginController = Get.find<LoginController>();
  final SiipneMovilUseCase siipneMovilUseCase = Get.find();

  final RxList<DataModulo> listModulos = <DataModulo>[].obs;

  late UserEntities user;

  final RxBool peticionServerState = false.obs;

  /// Mientras sea false la Page NO debe mostrar el menú.
  final RxBool flujoInicialFinalizado = false.obs;

  /// Resultado de la comprobación.
  final Rxn<Pendiente> operativoPendiente = Rxn<Pendiente>();

  final ScrollController scrollController = ScrollController();
  final RxBool mostrarIndicador = false.obs;

  bool _inicializando = false;

  // ============================================================
  // HISTORIAL OPERATIVOS
  // ============================================================

  final RxList<DataOperativosUsuario> operativosUsuario =
      <DataOperativosUsuario>[].obs;

  final RxBool consultandoOperativos = false.obs;
  final RxBool descargandoPdf = false.obs;
  final RxBool compartiendoWhatsapp = false.obs;

  final RxnInt idOperativoDescargando = RxnInt();
  final RxnInt idOperativoCompartiendo = RxnInt();

  late final Rx<DateTime> fechaInicio;
  late final Rx<DateTime> fechaFin;

  static const int _diasRangoOperativos = 10;

  String mensajeErrorOperativos = '';
  String mensajeErrorPdf = '';

  // ============================================================
  // INIT
  // ============================================================

  @override
  void onInit() {
    super.onInit();

    user = loginController.user.value;

    final DateTime hoy = DateTime.now();

    fechaInicio = _fechaLimiteInicio(hoy).obs;

    fechaFin = DateTime(hoy.year, hoy.month, hoy.day).obs;

    scrollController.addListener(_onScroll);

    _inicializarPantalla();
  }

  Future<void> _inicializarPantalla() async {
    if (_inicializando) {
      return;
    }

    _inicializando = true;
    flujoInicialFinalizado.value = false;

    try {
      final Pendiente? pendiente = await verificarOperativoPendiente();

      if (pendiente != null && pendiente.idHdrEvento > 0) {
        operativoPendiente.value = pendiente;
        listModulos.clear();
        return;
      }

      operativoPendiente.value = null;

      await getModulosPermitidos();
    } catch (e, stackTrace) {
      debugPrint('ERROR INICIALIZANDO MENU SIIPNE: $e');
      debugPrint('$stackTrace');
    } finally {
      flujoInicialFinalizado.value = true;
      _inicializando = false;
    }
  }

  // ============================================================
  // OPERATIVO PENDIENTE
  // ============================================================

  Future<Pendiente?> verificarOperativoPendiente() async {
    try {
      peticionServerState.value = true;

      final Pendiente pendiente = await siipneMovilUseCase.consultaPendiente(
        request: GetOperativosPendientesRequest(
          idGenPersona: user.idGenPersona,
          idGenUsuario: user.idGenUsuario,
        ),
      );

      if (pendiente.idHdrEvento <= 0) {
        operativoPendiente.value = null;
        return null;
      }

      operativoPendiente.value = pendiente;

      return pendiente;
    } catch (e) {
      debugPrint(
        'NO EXISTE OPERATIVO PENDIENTE O NO FUE POSIBLE CONSULTARLO: $e',
      );

      operativoPendiente.value = null;

      return null;
    } finally {
      peticionServerState.value = false;
    }
  }


  static const int _idTipoOperativoMovilMigracion = 21288;

  String _normalizarModuloPendiente(String value) {
    return value
        .trim()
        .toUpperCase()
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('Ü', 'U')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  bool _esPendienteMovilMigracion(Pendiente pendiente) {
    // El ID es la fuente principal. La respuesta real describe este operativo
    // como "EXTRANJEROS", por eso el texto no puede ser el único criterio.
    if (pendiente.idTipoOperativo == _idTipoOperativoMovilMigracion) {
      return true;
    }

    final String descripcion =
    _normalizarModuloPendiente(pendiente.descripcion);
    return descripcion.contains('MOVIL MIGRACION') ||
        descripcion.contains('OPERATIVO MIGRACION');
  }

  void continuarOperativoPendiente() {
    final Pendiente? pendiente = operativoPendiente.value;

    if (pendiente == null || pendiente.idHdrEvento <= 0) {
      DialogosAwesome.getError(
        title: 'OPERATIVO NO DISPONIBLE',
        descripcion:
        'No se recibió un identificador válido del operativo pendiente.',
      );
      return;
    }

    final bool esMigracion = _esPendienteMovilMigracion(pendiente);
    final String ruta = esMigracion
        ? SiipneMovilRoutes.OPERATIVOS_MIGRACION
        : SiipneMovilRoutes.OPERATIVOS_SERVICIO_URBANO;

    debugPrint('==========================================');
    debugPrint('ABRIENDO OPERATIVO PENDIENTE');
    debugPrint('ID HDR EVENTO: ${pendiente.idHdrEvento}');
    debugPrint('ID TIPO: ${pendiente.idTipoOperativo}');
    debugPrint('DESCRIPCIÓN: ${pendiente.descripcion}');
    debugPrint('ES MIGRACIÓN: $esMigracion');
    debugPrint('RUTA: $ruta');
    debugPrint('==========================================');

    Get.offAllNamed(
      ruta,
      arguments: <String, dynamic>{
        'tipoAcceso': 'PENDIENTE',
        'pendiente': pendiente,
        'idHdrEvento': pendiente.idHdrEvento,
        'idGenGeoSenplades': pendiente.idGenGeoSenplades,
        'idOperativo': pendiente.idTipoOperativo,
        'idTipoOperativo': pendiente.idTipoOperativo,
        'nombreModulo': esMigracion ? 'Móvil Migración' : 'Servicio Urbano',
        'nombreOperativo': pendiente.descripcion,
      },
    );
  }

  // ============================================================
  // MÓDULOS
  // ============================================================

  Future<void> getModulosPermitidos() async {
    try {
      peticionServerState.value = true;

      final List<DataModulo> data = await siipneMovilUseCase.getModulos(
        request: GetPermisosModulosRequest(
          idGenUsuario: user.idGenUsuario,
          idGenPersona: user.idGenPersona,
        ),
      );

      listModulos.assignAll(data);

      _actualizarIndicador();
    } catch (e, stackTrace) {
      listModulos.clear();

      debugPrint('ERROR CONSULTANDO MÓDULOS: $e');
      debugPrint('$stackTrace');
    } finally {
      peticionServerState.value = false;
    }
  }

  void goToNextPage(DataModulo modulo) {
    if (peticionServerState.value) {
      return;
    }

    Get.toNamed(
      SiipneMovilRoutes.TIPOS_OPERATIVOS,
      arguments: {"modulo": modulo},
    );
  }

  // ============================================================
  // FECHAS
  // ============================================================

  DateTime _fechaLimiteInicio(DateTime fecha) {
    final DateTime limite = fecha.subtract(
      const Duration(days: _diasRangoOperativos - 1),
    );

    return DateTime(limite.year, limite.month, limite.day);
  }

  DateTime get fechaLimiteInicio => _fechaLimiteInicio(DateTime.now());

  DateTime get fechaActual =>
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  void cambiarFechaInicio(DateTime fecha) {
    fechaInicio.value = DateTime(fecha.year, fecha.month, fecha.day);
  }

  void cambiarFechaFin(DateTime fecha) {
    fechaFin.value = DateTime(fecha.year, fecha.month, fecha.day);
  }

  String fechaFormato(DateTime fecha) {
    final String mes = fecha.month.toString().padLeft(2, '0');

    final String dia = fecha.day.toString().padLeft(2, '0');

    return '${fecha.year}-$mes-$dia';
  }

  String fechaVisual(DateTime fecha) {
    final String mes = fecha.month.toString().padLeft(2, '0');

    final String dia = fecha.day.toString().padLeft(2, '0');

    return '$dia/$mes/${fecha.year}';
  }

  bool validarFechas() {
    mensajeErrorOperativos = '';

    final DateTime limiteInicio = fechaLimiteInicio;
    final DateTime actual = fechaActual;

    if (fechaInicio.value.isBefore(limiteInicio) ||
        fechaFin.value.isAfter(actual)) {
      mensajeErrorOperativos =
          'Solo puede consultar los últimos $_diasRangoOperativos días hasta la fecha actual.';

      return false;
    }

    if (fechaInicio.value.isAfter(fechaFin.value)) {
      mensajeErrorOperativos =
          'La fecha inicial no puede ser mayor a la fecha final.';

      return false;
    }

    // VALIDACIÓN DE RANGO MÁXIMO DE 10 DÍAS
    final int diferenciaDias =
        fechaFin.value.difference(fechaInicio.value).inDays;

    if (diferenciaDias >= _diasRangoOperativos) {
      mensajeErrorOperativos =
          'El rango de búsqueda no puede superar los $_diasRangoOperativos días.';

      return false;
    }

    return true;
  }

  // ============================================================
  // CONSULTAR OPERATIVOS DEL USUARIO
  // ============================================================

  Future<bool> consultarOperativosUsuario() async {
    if (consultandoOperativos.value || descargandoPdf.value) {
      return false;
    }

    mensajeErrorOperativos = '';

    if (!validarFechas()) {
      return false;
    }

    consultandoOperativos.value = true;

    try {
      final GetDatosOperativoUsuarioRequest request =
          GetDatosOperativoUsuarioRequest(
            idGenPersona: user.idGenPersona,
            fechaInicio: fechaFormato(fechaInicio.value),
            fechaFin: fechaFormato(fechaFin.value),
          );

      debugPrint('==========================================');
      debugPrint('CONSULTA OPERATIVOS USUARIO');
      debugPrint('PERSONA: ${user.idGenPersona}');
      debugPrint('DESDE: ${request.fechaInicio}');
      debugPrint('HASTA: ${request.fechaFin}');
      debugPrint('==========================================');

      final List<DataOperativosUsuario> resultado = await siipneMovilUseCase
          .consultarOperativosUsuario(request: request);

      /*
       * Por seguridad volvemos a ordenar desde el móvil.
       * El más reciente queda primero.
       */
      resultado.sort((DataOperativosUsuario a, DataOperativosUsuario b) {
        final DateTime? fa = DateTime.tryParse(a.fechaEvento);

        final DateTime? fb = DateTime.tryParse(b.fechaEvento);

        if (fa == null || fb == null) {
          return b.idHdrEvento.compareTo(a.idHdrEvento);
        }

        return fb.compareTo(fa);
      });

      operativosUsuario.assignAll(resultado);

      return true;
    } catch (e, stackTrace) {
      operativosUsuario.clear();

      mensajeErrorOperativos =
          'No fue posible consultar los operativos del período seleccionado.';

      debugPrint('ERROR CONSULTANDO OPERATIVOS USUARIO: $e');
      debugPrint('$stackTrace');

      return false;
    } finally {
      consultandoOperativos.value = false;
    }
  }

  void limpiarConsultaOperativos() {
    operativosUsuario.clear();
    mensajeErrorOperativos = '';

    final DateTime hoy = DateTime.now();

    fechaInicio.value = _fechaLimiteInicio(hoy);

    fechaFin.value = DateTime(hoy.year, hoy.month, hoy.day);
  }

  // ============================================================
  // PDF
  // ============================================================
  Future<String?> descargarPdfOperativo(DataOperativosUsuario operativo) async {
    if (descargandoPdf.value || consultandoOperativos.value) {
      return null;
    }

    if (operativo.idHdrEvento <= 0) {
      mensajeErrorPdf = 'El número del operativo no es válido.';

      return null;
    }

    if (user.idGenUsuario <= 0) {
      mensajeErrorPdf = 'No se pudo identificar al usuario autenticado.';

      return null;
    }

    mensajeErrorPdf = '';

    descargandoPdf.value = true;

    idOperativoDescargando.value = operativo.idHdrEvento;

    try {
      debugPrint('==========================================');
      debugPrint('DESCARGANDO REPORTE OPERATIVO');
      debugPrint('ID USUARIO: ${user.idGenUsuario}');
      debugPrint('ID HDR EVENTO: ${operativo.idHdrEvento}');
      debugPrint('==========================================');

      final String filePath = await siipneMovilUseCase.downloadPdfOperativo(
        idGenUsuario: user.idGenUsuario,
        idHdrEvento: operativo.idHdrEvento,
      );

      if (filePath.trim().isEmpty) {
        mensajeErrorPdf = 'No fue posible obtener el archivo PDF.';

        return null;
      }

      return filePath;
    } catch (e, stackTrace) {
      mensajeErrorPdf = 'No fue posible descargar el reporte del operativo.';

      debugPrint('ERROR DESCARGANDO PDF: $e');
      debugPrint('$stackTrace');

      return null;
    } finally {
      descargandoPdf.value = false;
      idOperativoDescargando.value = null;
    }
  }

  // ============================================================
  // WHATSAPP
  // ============================================================

  Future<void> compartirOperativoWhatsapp(DataOperativosUsuario op) async {
    if (compartiendoWhatsapp.value || descargandoPdf.value) {
      return;
    }

    compartiendoWhatsapp.value = true;
    idOperativoCompartiendo.value = op.idHdrEvento;

    try {
      final ResultadosOperativo resultado = await siipneMovilUseCase
          .getDatosResultadosOperativo(
            request: ResultadosOperativoRequest(idHdrEvento: op.idHdrEvento),
          );

      if (resultado.idHdrEvento <= 0) {
        throw Exception('El servidor no devolvió resultados válidos.');
      }

      final DateTime now = DateTime.now();
      final String fecha = DateFormat('dd/MM/yyyy').format(now);
      final String hora = DateFormat('HH:mm').format(now);

      final int h = now.hour;
      String saludo = "buenos días";
      if (h >= 12 && h < 18) {
        saludo = "buenas tardes";
      } else if (h >= 18 || h < 6) {
        saludo = "buenas noches";
      }

      final String nombreOp = resultado.tipoOperativo.trim().isEmpty
          ? "OPERATIVO"
          : resultado.tipoOperativo.trim();

      final String idOp = resultado.codigoEvento.trim().isEmpty
          ? resultado.idHdrEvento.toString()
          : resultado.codigoEvento.trim();

      String buffer = "🚨🚔*POLICÍA NACIONAL DEL ECUADOR* 🚔🚨\n\n";
      buffer += "Zona: ${resultado.zona.trim()}\n";
      buffer += "Subzona: ${resultado.subzona.trim()}\n";
      buffer += "Distrito: ${resultado.distrito.trim()}\n";
      buffer += "Circuito: ${resultado.circuito.trim()}\n";
      buffer += "Subcircuito: ${resultado.subcircuito.trim()}\n";
      buffer += "FECHA: $fecha\n";
      buffer += "HORA: $hora\n\n";

      buffer += "📋 *DATOS DEL OPERATIVO*\n";
      buffer += "· Operativo Nro. $idOp\n";
      buffer += "· Tipo: $nombreOp\n\n";

      buffer += "📊 *ESTADÍSTICAS*\n";
      buffer += "· Consultas Realizadas: ${resultado.totalConsultas}\n";
      buffer += "· Personas: ${resultado.totalPersonas} (${resultado.totalAlertasPersona} Alertas)\n";
      buffer += "· Vehículos: ${resultado.totalVehiculos} (${resultado.totalAlertasVehiculo} Alertas)\n";
      buffer += "· Conductores: ${resultado.totalConductores}\n";
      buffer += "· Ocupantes: ${resultado.totalOcupantes}\n\n";

      final variables = resultado.variablesResultado
          .where((v) => v.cantidad > 0)
          .toList();

      if (variables.isNotEmpty) {
        buffer += "📋 *RESULTADOS PRELIMINARES*\n";
        for (final varRes in variables) {
          buffer += "· ${varRes.desHdrTipoResum.trim().toUpperCase()}: ${varRes.cantidad}\n";
        }
        buffer += "\n";
      }

      buffer += "Atte.\n";
      buffer += "${user.gradoSiglas.trim()} ${user.nombres.trim()}\n";
      buffer += "Técnico ${user.unidad.trim()}";

      await Share.share(buffer);
    } catch (e) {
      debugPrint('ERROR COMPARTIENDO WHATSAPP: $e');
      DialogosAwesome.getError(
        title: "REPORTE NO DISPONIBLE",
        descripcion: "No fue posible generar el reporte para compartir.",
      );
    } finally {
      compartiendoWhatsapp.value = false;
      idOperativoCompartiendo.value = null;
    }
  }

  // ============================================================
  // CERRAR SESIÓN
  // ============================================================

  Future<void> cerrarSesion() async {
    if (peticionServerState.value ||
        consultandoOperativos.value ||
        descargandoPdf.value) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();

    debugPrint('==========================================');
    debugPrint('CERRANDO SESIÓN SIIPNE MÓVIL');
    debugPrint('ID USUARIO: ${user.idGenUsuario}');
    debugPrint('==========================================');

    await OperativoPushService.instance.salirOperativo();
    await SystemNavigator.pop();
  }

  // ============================================================
  // SCROLL
  // ============================================================

  void _onScroll() {
    _actualizarIndicador();
  }

  void _actualizarIndicador() {
    if (!scrollController.hasClients) {
      mostrarIndicador.value = false;
      return;
    }

    mostrarIndicador.value =
        scrollController.position.maxScrollExtent > 0 &&
        scrollController.position.pixels <
            scrollController.position.maxScrollExtent - 15;
  }

  // ============================================================
  // CLOSE
  // ============================================================

  @override
  void onClose() {
    scrollController.removeListener(_onScroll);
    scrollController.dispose();

    super.onClose();
  }
}
