import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:juego_brilliant/mapa.dart';
import 'package:juego_brilliant/mapas.dart';
import 'package:juego_brilliant/puntos_multijugador.dart';
import 'package:juego_brilliant/tablero.dart';
import 'package:frontend/autenticacion.dart';
import 'package:frontend/partidas.dart';
import 'package:frontend/reloj_turno.dart';
import 'package:frontend/vigilante_sala.dart';

Mapa? mapaDeLaSala(SalaPartida sala) {
  for (final mapa in mapasDisponibles) {
    if (mapa.numero == sala.mapa) return mapa;
  }
  return null;
}

List<int> casillasDelTablero(Tablero tablero) => [
  for (var fila = 0; fila < 7; fila++)
    for (var columna = 0; columna < 7; columna++)
      tablero.obtenerCelda(fila, columna).valor ?? 0,
];

class AvisoTurno {
  const AvisoTurno({
    required this.ronda,
    required this.tableroLleno,
    required this.zona,
    this.casillas,
  });

  final int ronda;
  final bool tableroLleno;
  final int? zona;
  final List<int>? casillas;

  AvisoTurno sinCasillas() =>
      AvisoTurno(ronda: ronda, tableroLleno: tableroLleno, zona: zona);
}

class PartidaCompartida extends ChangeNotifier {
  PartidaCompartida({
    required this.partidas,
    required SalaPartida salaInicial,
    Duration intervalo = const Duration(seconds: 2),
    this.esperaReintento = const Duration(seconds: 2),
    this.avisoSonoro = const AvisoSonoro(),
  }) : _sala = salaInicial {
    _tiemposAgotadosVistos = yo?.tiemposAgotados ?? 0;
    _vigilante = VigilanteSala(
      partidas: partidas,
      codigo: salaInicial.codigo,
      salaInicial: salaInicial,
      intervalo: intervalo,
      alCambiar: _recibirSala,
      alResponder: _alResponder,
      alFallar: _alFallar,
      alCerrar: () {
        _cerrada = true;
        detener();
        notifyListeners();
      },
    );
  }

  static const errorGeneral =
      'No se pudo enviar el tablero. Inténtalo de nuevo.';
  static const errorAlConceder =
      'No se pudo conceder la partida. Inténtalo de nuevo.';
  static const fallosParaAvisar = 2;

  final ServicioPartidas partidas;
  final Duration esperaReintento;
  final AvisoSonoro avisoSonoro;
  late final VigilanteSala _vigilante;

  final reloj = ValueNotifier<int?>(null);
  Timer? _tic;
  int _rondaDelAvisoSonoro = 0;
  int _tiemposAgotadosVistos = 0;
  int _rondaDelSalto = 0;
  bool _saltoPorAvisar = false;

  bool get relojCorriendo => _tic != null;

  bool get seAcaboMiTiempo => reloj.value == 0 && !jugueEstaRonda;

  bool tomarAvisoDeSalto() {
    final hay = _saltoPorAvisar;
    _saltoPorAvisar = false;
    return hay;
  }

  SalaPartida _sala;
  bool _cerrada = false;
  bool _enviando = false;
  ErrorAutenticacion? _error;

  int _rondaAvisada = 0;
  int _rondaDeMisDados = 0;
  AvisoTurno? _avisoPendiente;
  bool _avisando = false;
  bool _miTableroLleno = false;
  final Map<int, int> _misZonas = {};
  Timer? _reintento;
  ErrorAutenticacion? _errorTurno;

  bool _concedi = false;
  bool _salioPorInactividad = false;
  int _fallosSeguidos = 0;
  bool _concediendo = false;
  ErrorAutenticacion? _errorConceder;
  ErrorAutenticacion? _avisoCasillas;

  ErrorAutenticacion? get avisoCasillas => _avisoCasillas;

  bool get concedi => _concedi || (yo?.concedio ?? false);
  bool get concediendo => _concediendo;
  bool get salioPorInactividad => _salioPorInactividad;
  bool get sinConexion => !_cerrada && _fallosSeguidos >= fallosParaAvisar;
  ErrorAutenticacion? get errorConceder => _errorConceder;

  bool get puedoConceder =>
      _sala.comenzada &&
      !_sala.terminada &&
      !_cerrada &&
      !concedi &&
      !_concediendo;

  SalaPartida get sala => _sala;
  bool get cerrada => _cerrada;
  bool get enviando => _enviando;
  ErrorAutenticacion? get error => _error;
  bool get activa => _vigilante.activo;
  AvisoTurno? get avisoPendiente => _avisoPendiente;
  ErrorAutenticacion? get errorTurno => _errorTurno;

  String? get miNombre => partidas.autenticacion.sesion?.nombre;

  JugadorSala? get yo {
    for (final jugador in _sala.jugadores) {
      if (jugador.nombre == miNombre) return jugador;
    }
    return null;
  }

  bool get yaFinalice =>
      (yo?.tableroListo ?? false) || _sala.miTablero.isNotEmpty;

  List<JugadorSala> get jugadoresEnJuego => [
    for (final jugador in _sala.jugadores)
      if (!jugador.concedio) jugador,
  ];

  bool get todosTerminaron {
    final enJuego = jugadoresEnJuego;
    return enJuego.isNotEmpty &&
        enJuego.every((jugador) => jugador.tableroListo);
  }

  bool get terminada => _sala.terminada;

  bool get gane => terminada && _sala.ganadores.contains(miNombre);

  Map<String, int> get puntos {
    final puntos = {
      for (final jugador in _sala.jugadores) jugador.nombre: 0,
      ..._sala.puntos,
    };
    final nombre = miNombre;
    final mapa = mapaDeLaSala(_sala);
    if (nombre == null || mapa == null || terminada) return puntos;

    final pendientes = {
      for (final MapEntry(key: zona, value: ronda) in _misZonas.entries)
        if (!(_sala.zonas[zona]?.containsKey(nombre) ?? false)) zona: ronda,
    };
    if (pendientes.isEmpty) return puntos;

    final zonas = {
      for (final MapEntry(:key, :value) in _sala.zonas.entries) key: {...value},
    };
    pendientes.forEach((zona, ronda) {
      (zonas[zona] ??= {})[nombre] = ronda;
    });
    try {
      puntos[nombre] =
          PuntosMultijugador.puntosTotales(mapa, zonas)[nombre] ?? 0;
    } on ArgumentError {
      return puntos;
    }
    return puntos;
  }

  List<MapEntry<String, int>> get clasificacion {
    final puntos = this.puntos;
    final orden = [
      for (final jugador in _sala.jugadores)
        MapEntry(jugador.nombre, puntos[jugador.nombre] ?? 0),
    ];
    for (final MapEntry(:key, :value) in puntos.entries) {
      if (!orden.any((entrada) => entrada.key == key)) {
        orden.add(MapEntry(key, value));
      }
    }
    return orden..sort((a, b) => b.value.compareTo(a.value));
  }

  List<int>? get resultado =>
      _sala.ronda > 0 && _sala.dados.length == 2 ? _sala.dados : null;

  bool _rondaLibre(int ronda) {
    final jugador = yo;
    return !_cerrada &&
        _sala.comenzada &&
        !_sala.terminada &&
        jugador != null &&
        !jugador.concedio &&
        !_concedi &&
        !_miTableroLleno &&
        reloj.value != 0 &&
        _rondaAvisada < ronda &&
        _avisoPendiente == null;
  }

  bool get puedoJugarRonda =>
      resultado != null && _rondaLibre(_sala.ronda) && !(yo?.jugoRonda ?? true);

  bool get puedoTirarDados => puedoJugarRonda && _sala.ronda > _rondaDeMisDados;

  List<int>? tomarDados() {
    final dados = resultado;
    if (!puedoTirarDados || dados == null) return null;
    _rondaDeMisDados = _sala.ronda;
    return dados;
  }

  bool get puedoColocar =>
      _rondaDeMisDados >= _sala.ronda &&
      _rondaLibre(_rondaDeMisDados) &&
      !(_sala.ronda == _rondaDeMisDados && (yo?.jugoRonda ?? false));

  bool get jugueEstaRonda =>
      _sala.ronda > 0 &&
      (_avisoPendiente != null ||
          _rondaAvisada >= _sala.ronda ||
          (yo?.jugoRonda ?? false));

  List<String> get faltanPorJugar => [
    for (final jugador in _jugadoresActivos)
      if (jugador.nombre != miNombre && !jugador.jugoRonda) jugador.nombre,
  ];

  ({int jugaron, int total}) get progresoDeRonda {
    final total = _jugadoresActivos.length;
    final faltan = faltanPorJugar.length + (jugueEstaRonda ? 0 : 1);
    return (jugaron: total - faltan, total: total);
  }

  List<JugadorSala> get _jugadoresActivos => [
    for (final jugador in _sala.jugadores)
      if (!jugador.concedio &&
          (jugador.conectado || jugador.nombre == miNombre))
        jugador,
  ];

  bool get esperandoALosDemas =>
      !_cerrada &&
      !concedi &&
      _sala.comenzada &&
      !_sala.terminada &&
      _sala.ronda > 0 &&
      !puedoJugarRonda;

  void iniciar() {
    if (_cerrada) return;
    _vigilante.iniciar();
    _ajustarReloj(_sala.segundosRestantes);
  }

  void detener() {
    _vigilante.detener();
    _reintento?.cancel();
    _reintento = null;
    _ajustarReloj(null);
  }

  bool get _relojAplica =>
      activa &&
      !_cerrada &&
      !concedi &&
      _sala.segundosTurno > 0 &&
      _sala.comenzada &&
      !_sala.terminada &&
      _sala.ronda > 0;

  void _ajustarReloj(int? segundos) {
    _tic?.cancel();
    _tic = null;
    if (segundos == null || !_relojAplica) {
      reloj.value = null;
      return;
    }
    _ponerReloj(segundos);
    if (segundos > 0) {
      _tic = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _ponerReloj((reloj.value ?? 0) - 1),
      );
    }
  }

  void _ponerReloj(int segundos) {
    final antes = reloj.value;
    final valor = segundos < 0 ? 0 : segundos;
    reloj.value = valor;
    if (valor == 0) {
      _tic?.cancel();
      _tic = null;
    }
    if (valor > 0 &&
        valor <= segundosDeAviso &&
        !jugueEstaRonda &&
        _rondaDelAvisoSonoro < _sala.ronda) {
      _rondaDelAvisoSonoro = _sala.ronda;
      avisoSonoro.tiempoPorAcabar();
    }
    if ((antes == 0) != (valor == 0)) notifyListeners();
  }

  Future<bool> enviarTablero(List<int> numeros, {List<int>? casillas}) async {
    if (_enviando || _cerrada) return false;

    _enviando = true;
    _error = null;
    notifyListeners();

    final enviadas = _casillasPermitidas(casillas);
    try {
      final sala = await partidas.enviarTablero(
        _sala.codigo,
        numeros,
        casillas: enviadas,
      );
      _enviando = false;
      _recibirSala(sala);
      return true;
    } on ErrorAutenticacion catch (error) {
      _enviando = false;
      if (_rechazoCasillas(error, enviadas)) return enviarTablero(numeros);
      _error = error;
      if (error.codigoServidor == 'PARTIDA_NO_ENCONTRADA') {
        _cerrada = true;
        detener();
      }
      notifyListeners();
      return false;
    } catch (_) {
      _enviando = false;
      _error = const ErrorAutenticacion(errorGeneral);
      notifyListeners();
      return false;
    }
  }

  Future<bool> conceder() async {
    if (!puedoConceder) return false;

    _concediendo = true;
    _errorConceder = null;
    notifyListeners();

    try {
      final sala = await partidas.conceder(_sala.codigo);
      _concediendo = false;
      _concedi = true;
      _avisoPendiente = null;
      detener();
      _sala = sala;
      notifyListeners();
      return true;
    } on ErrorAutenticacion catch (error) {
      _concediendo = false;
      _errorConceder = error;
      if (error.codigoServidor == 'PARTIDA_NO_ENCONTRADA') {
        _cerrada = true;
        detener();
      }
      notifyListeners();
      return false;
    } catch (_) {
      _concediendo = false;
      _errorConceder = const ErrorAutenticacion(errorAlConceder);
      notifyListeners();
      return false;
    }
  }

  Future<void> salir() async {
    detener();
    if (_cerrada) return;
    try {
      await partidas.salir(_sala.codigo);
    } on Object {
      return;
    }
  }

  void terminarTurno({
    required bool tableroLleno,
    int? zona,
    List<int>? casillas,
  }) {
    final ronda = puedoColocar
        ? _rondaDeMisDados
        : puedoJugarRonda
        ? _sala.ronda
        : null;
    if (ronda == null) return;

    _avisoPendiente = AvisoTurno(
      ronda: ronda,
      tableroLleno: tableroLleno,
      zona: zona,
      casillas: _casillasPermitidas(casillas),
    );
    _miTableroLleno = _miTableroLleno || tableroLleno;
    if (zona != null) _misZonas.putIfAbsent(zona, () => ronda);
    notifyListeners();
    _enviarAviso();
  }

  Future<void> _enviarAviso() async {
    final aviso = _avisoPendiente;
    if (aviso == null || _avisando || _cerrada) return;

    _avisando = true;
    _reintento?.cancel();
    _reintento = null;
    try {
      final sala = await partidas.terminarTurno(
        _sala.codigo,
        aviso.ronda,
        tableroLleno: aviso.tableroLleno,
        zona: aviso.zona,
        casillas: aviso.casillas,
      );
      _avisando = false;
      if (identical(_avisoPendiente, aviso)) _confirmarAviso();
      _recibirSala(sala);
    } on ErrorAutenticacion catch (error) {
      _avisando = false;
      if (_rechazoCasillas(error, aviso.casillas) &&
          identical(_avisoPendiente, aviso)) {
        _avisoPendiente = aviso.sinCasillas();
        _enviarAviso();
        return;
      }
      _errorTurno = error;
      if (error.codigoServidor == 'PARTIDA_NO_ENCONTRADA') {
        _cerrada = true;
        detener();
      } else if (_convieneReintentar(error)) {
        _programarReintento();
      }
      notifyListeners();
    } catch (_) {
      _avisando = false;
      _programarReintento();
    }
  }

  List<int>? _casillasPermitidas(List<int>? casillas) =>
      _avisoCasillas == null ? casillas : null;

  bool _rechazoCasillas(ErrorAutenticacion error, List<int>? enviadas) {
    if (enviadas == null || error.codigoServidor != 'DATOS_INVALIDOS') {
      return false;
    }
    _avisoCasillas = error;
    debugPrint('El servidor rechazó las casillas: ${error.mensaje}');
    return true;
  }

  static bool _convieneReintentar(ErrorAutenticacion error) {
    final estado = error.codigo;
    return estado == null || estado == 429 || estado >= 500;
  }

  void _programarReintento() {
    if (_cerrada || _avisoPendiente == null) return;
    _reintento?.cancel();
    _reintento = Timer(esperaReintento, _enviarAviso);
  }

  void _confirmarAviso() {
    final aviso = _avisoPendiente;
    if (aviso == null) return;
    if (aviso.ronda > _rondaAvisada) _rondaAvisada = aviso.ronda;
    _avisoPendiente = null;
    _errorTurno = null;
    _reintento?.cancel();
    _reintento = null;
  }

  void _alResponder(SalaPartida sala) {
    if (sala.ronda == _sala.ronda) _ajustarReloj(sala.segundosRestantes);
    final avisaba = sinConexion;
    _fallosSeguidos = 0;
    if (_avisoPendiente != null && _reintento != null) _enviarAviso();
    if (avisaba) notifyListeners();
  }

  void _alFallar(Object error) {
    _fallosSeguidos++;
    if (_fallosSeguidos == fallosParaAvisar) notifyListeners();
  }

  void _recibirSala(SalaPartida sala) {
    _sala = sala;
    _fallosSeguidos = 0;
    if (!_concedi &&
        !_concediendo &&
        sala.comenzada &&
        (yo?.concedio ?? false)) {
      _salioPorInactividad = true;
      _avisoPendiente = null;
      detener();
    }
    final aviso = _avisoPendiente;
    if (aviso != null &&
        (sala.terminada ||
            sala.ronda > aviso.ronda ||
            (sala.ronda == aviso.ronda && (yo?.jugoRonda ?? false)))) {
      _confirmarAviso();
    }
    if (sala.terminada) detener();
    final agotados = yo?.tiemposAgotados ?? 0;
    if (agotados > _tiemposAgotadosVistos) {
      _tiemposAgotadosVistos = agotados;
      if (_rondaDelSalto < sala.ronda) {
        _rondaDelSalto = sala.ronda;
        _saltoPorAvisar = true;
      }
    }
    _ajustarReloj(sala.segundosRestantes);
    notifyListeners();
  }

  @override
  void dispose() {
    detener();
    reloj.dispose();
    super.dispose();
  }
}
