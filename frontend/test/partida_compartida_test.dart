import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/autenticacion.dart';
import 'package:frontend/partida_compartida.dart';
import 'package:frontend/partidas.dart';
import 'package:juego_brilliant/mapa_dos.dart';
import 'package:juego_brilliant/mapa.dart';
import 'package:juego_brilliant/mapas.dart';

import 'partidas_de_prueba.dart';

class AutenticacionDeAna implements ServicioAutenticacion {
  @override
  SesionUsuario? get sesion =>
      const SesionUsuario(token: 't', idUsuario: '1', nombre: 'ana');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PartidasFalsas extends ServicioPartidas {
  PartidasFalsas() : super(AutenticacionDeAna());

  FutureOr<SalaPartida> Function(String codigo) alConsultar = (_) =>
      SalaPartida.desdeJson(salaJson(comenzada: true));
  FutureOr<SalaPartida> Function(List<int> numeros) alEnviarTablero = (_) =>
      SalaPartida.desdeJson(salaJson(comenzada: true));
  FutureOr<SalaPartida> Function(AvisoTurno aviso) alTerminarTurno = (aviso) =>
      salaConJugadores([
        jugador('ana', jugoRonda: true),
        jugador('luis'),
      ], ronda: aviso.ronda);
  FutureOr<SalaPartida> Function() alConceder = () => salaConJugadores([
    jugador('ana', tableroListo: true, concedio: true),
    jugador('luis', tableroListo: true),
    jugador('eva', tableroListo: true),
  ], ronda: 3);
  final tablerosEnviados = <List<int>>[];
  final turnosAvisados = <AvisoTurno>[];
  final casillasEnviadas = <List<int>?>[];
  var concesiones = 0;

  @override
  Future<SalaPartida> conceder(String codigo) async {
    concesiones++;
    return alConceder();
  }

  @override
  Future<SalaPartida> consultar(String codigo) async => alConsultar(codigo);

  @override
  Future<SalaPartida> enviarTablero(
    String codigo,
    List<int> numeros, {
    List<int>? casillas,
  }) async {
    tablerosEnviados.add(numeros);
    casillasEnviadas.add(casillas);
    return alEnviarTablero(numeros);
  }

  @override
  Future<SalaPartida> terminarTurno(
    String codigo,
    int ronda, {
    required bool tableroLleno,
    int? zona,
    List<int>? casillas,
  }) async {
    final aviso = AvisoTurno(
      ronda: ronda,
      tableroLleno: tableroLleno,
      zona: zona,
      casillas: casillas,
    );
    turnosAvisados.add(aviso);
    return alTerminarTurno(aviso);
  }
}

Map<String, Object?> jugador(
  String nombre, {
  bool tableroListo = false,
  bool concedio = false,
  bool jugoRonda = false,
}) => {
  'nombre': nombre,
  'listo': true,
  'tableroListo': tableroListo,
  'conectado': true,
  'concedio': concedio,
  'jugoRonda': jugoRonda,
};

SalaPartida salaConJugadores(
  List<Map<String, Object?>> jugadores, {
  List<int> miTablero = const [],
  int ronda = 0,
  bool terminada = false,
}) => SalaPartida.desdeJson(
  salaJson(
    comenzada: true,
    ronda: ronda,
    cambios: {
      'jugadores': jugadores,
      'miTablero': miTablero,
      'terminada': terminada,
    },
  ),
);

void comprobarCasillasIniciales(Mapa mapa) {
  final tablero = mapa.crearTablero()
    ..establecerValoresIniciales([1, 2, 3, 4, 5, 6]);
  final esperadas = List.filled(49, 0);
  for (final (indice, (fila, columna)) in mapa.celdasIniciales.indexed) {
    esperadas[(fila - 1) * 7 + columna - 1] = indice + 1;
  }

  expect(casillasDelTablero(tablero), esperadas);
}

final casillasDePrueba = List.generate(49, (indice) => indice % 7);

const rechazoDeDatos = ErrorAutenticacion(
  'Los datos de la partida no son válidos.',
  codigo: 400,
  codigoServidor: 'DATOS_INVALIDOS',
);

SalaPartida rondaDeAnaYLuis(int ronda, {bool anaJugo = false}) =>
    salaConJugadores([
      jugador('ana', tableroListo: true, jugoRonda: anaJugo),
      jugador('luis', tableroListo: true),
    ], ronda: ronda);

const errorDeConexion = ErrorAutenticacion(
  'No se pudo conectar con el servidor.',
);

void main() {
  late PartidasFalsas partidas;

  setUp(() => partidas = PartidasFalsas());

  PartidaCompartida compartidaCon(SalaPartida sala) {
    final compartida = PartidaCompartida(partidas: partidas, salaInicial: sala);
    addTearDown(compartida.dispose);
    return compartida;
  }

  group('Estado de la partida compartida', () {
    test('Empieza con la sala inicial y sin haber finalizado el tablero', () {
      final sala = salaConJugadores([jugador('ana'), jugador('luis')]);
      final compartida = compartidaCon(sala);

      expect(compartida.sala, sala);
      expect(compartida.miNombre, 'ana');
      expect(compartida.yaFinalice, isFalse);
      expect(compartida.todosTerminaron, isFalse);
      expect(compartida.cerrada, isFalse);
      expect(compartida.error, isNull);
    });

    test(
      'yaFinalice es verdadero cuando mi jugador tiene el tablero listo',
      () {
        final compartida = compartidaCon(
          salaConJugadores([
            jugador('ana', tableroListo: true),
            jugador('luis'),
          ]),
        );

        expect(compartida.yaFinalice, isTrue);
        expect(compartida.todosTerminaron, isFalse);
      },
    );

    test('yaFinalice es verdadero si la sala ya trae mi tablero', () {
      final compartida = compartidaCon(
        salaConJugadores(
          [jugador('ana'), jugador('luis')],
          miTablero: [1, 2, 3, 4, 5, 6],
        ),
      );

      expect(compartida.yaFinalice, isTrue);
    });

    test('todosTerminaron cuando todos tienen el tablero listo', () {
      final compartida = compartidaCon(
        salaConJugadores([
          jugador('ana', tableroListo: true),
          jugador('luis', tableroListo: true),
        ]),
      );

      expect(compartida.todosTerminaron, isTrue);
    });

    test('Quien concedió no cuenta para que todos terminen', () {
      final compartida = compartidaCon(
        salaConJugadores([
          jugador('ana', tableroListo: true),
          jugador('luis', concedio: true),
        ]),
      );

      expect(compartida.jugadoresEnJuego.map((j) => j.nombre), ['ana']);
      expect(compartida.todosTerminaron, isTrue);
    });
  });

  group('Enviar el tablero', () {
    test(
      'Envía los números y guarda la sala que responde el servidor',
      () async {
        final respuesta = salaConJugadores(
          [jugador('ana', tableroListo: true), jugador('luis')],
          miTablero: [6, 5, 4, 3, 2, 1],
        );
        partidas.alEnviarTablero = (_) => respuesta;
        final compartida = compartidaCon(
          salaConJugadores([jugador('ana'), jugador('luis')]),
        );
        var avisos = 0;
        compartida.addListener(() => avisos++);

        final enviado = await compartida.enviarTablero([6, 5, 4, 3, 2, 1]);

        expect(enviado, isTrue);
        expect(partidas.tablerosEnviados, [
          [6, 5, 4, 3, 2, 1],
        ]);
        expect(compartida.sala, respuesta);
        expect(compartida.yaFinalice, isTrue);
        expect(compartida.enviando, isFalse);
        expect(avisos, 2);
      },
    );

    test(
      'No envía el tablero dos veces mientras espera la respuesta',
      () async {
        final espera = Completer<SalaPartida>();
        partidas.alEnviarTablero = (_) => espera.future;
        final compartida = compartidaCon(
          salaConJugadores([jugador('ana'), jugador('luis')]),
        );

        final primero = compartida.enviarTablero([1, 2, 3, 4, 5, 6]);
        final segundo = await compartida.enviarTablero([1, 2, 3, 4, 5, 6]);

        expect(compartida.enviando, isTrue);
        expect(segundo, isFalse);
        espera.complete(salaConJugadores([jugador('ana', tableroListo: true)]));
        expect(await primero, isTrue);
        expect(partidas.tablerosEnviados, hasLength(1));
      },
    );

    test(
      'Un error del servidor se guarda y se puede volver a intentar',
      () async {
        partidas.alEnviarTablero = (_) => throw const ErrorAutenticacion(
          'Los datos de la partida no son válidos.',
          codigo: 400,
          codigoServidor: 'DATOS_INVALIDOS',
        );
        final compartida = compartidaCon(
          salaConJugadores([jugador('ana'), jugador('luis')]),
        );

        final enviado = await compartida.enviarTablero([1, 1, 1, 1, 1, 1]);

        expect(enviado, isFalse);
        expect(compartida.error?.codigoServidor, 'DATOS_INVALIDOS');
        expect(compartida.enviando, isFalse);
        expect(compartida.cerrada, isFalse);

        partidas.alEnviarTablero = (_) =>
            salaConJugadores([jugador('ana', tableroListo: true)]);
        expect(await compartida.enviarTablero([1, 2, 3, 4, 5, 6]), isTrue);
        expect(compartida.error, isNull);
      },
    );

    test('Si la partida ya no existe queda cerrada', () async {
      partidas.alEnviarTablero = (_) => throw const ErrorAutenticacion(
        'Esa partida ya no existe.',
        codigo: 404,
        codigoServidor: 'PARTIDA_NO_ENCONTRADA',
      );
      final compartida = compartidaCon(
        salaConJugadores([jugador('ana'), jugador('luis')]),
      );

      await compartida.enviarTablero([1, 2, 3, 4, 5, 6]);

      expect(compartida.cerrada, isTrue);
      expect(await compartida.enviarTablero([1, 2, 3, 4, 5, 6]), isFalse);
      expect(partidas.tablerosEnviados, hasLength(1));
    });
  });

  group('Vigilancia de la partida compartida', () {
    testWidgets('Avisa cuando llega una sala nueva y sabe quién finalizó', (
      tester,
    ) async {
      partidas.alConsultar = (_) => salaConJugadores([
        jugador('ana'),
        jugador('luis', tableroListo: true),
      ]);
      final compartida = PartidaCompartida(
        partidas: partidas,
        salaInicial: salaConJugadores([jugador('ana'), jugador('luis')]),
      );
      var avisos = 0;
      compartida
        ..addListener(() => avisos++)
        ..iniciar();

      await tester.pump(const Duration(seconds: 2));

      expect(avisos, 1);
      expect(compartida.sala.jugadores.last.tableroListo, isTrue);
      expect(compartida.yaFinalice, isFalse);
      compartida.dispose();
    });

    testWidgets('Un fallo de conexión no cambia la sala ni la cierra', (
      tester,
    ) async {
      partidas.alConsultar = (_) => throw const ErrorAutenticacion(
        'No se pudo conectar con el servidor.',
      );
      final sala = salaConJugadores([jugador('ana'), jugador('luis')]);
      final compartida = PartidaCompartida(
        partidas: partidas,
        salaInicial: sala,
      )..iniciar();

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));

      expect(compartida.sala, sala);
      expect(compartida.cerrada, isFalse);
      expect(compartida.activa, isTrue);
      compartida.dispose();
    });

    testWidgets('Si la sala desaparece queda cerrada y deja de consultar', (
      tester,
    ) async {
      partidas.alConsultar = (_) => throw const ErrorAutenticacion(
        'Esa partida ya no existe.',
        codigo: 404,
        codigoServidor: 'PARTIDA_NO_ENCONTRADA',
      );
      final compartida = PartidaCompartida(
        partidas: partidas,
        salaInicial: salaConJugadores([jugador('ana'), jugador('luis')]),
      )..iniciar();

      await tester.pump(const Duration(seconds: 2));

      expect(compartida.cerrada, isTrue);
      expect(compartida.activa, isFalse);
      compartida.dispose();
    });
  });

  group('Puedo jugar la ronda', () {
    test('No se juega antes de la primera ronda', () {
      final compartida = compartidaCon(rondaDeAnaYLuis(0));

      expect(compartida.resultado, isNull);
      expect(compartida.puedoJugarRonda, isFalse);
      expect(compartida.esperandoALosDemas, isFalse);
    });

    test('En una ronda con dados y sin haber jugado se puede jugar', () {
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      expect(compartida.resultado, [3, 5]);
      expect(compartida.puedoJugarRonda, isTrue);
      expect(compartida.esperandoALosDemas, isFalse);
    });

    test('Si el servidor dice que ya jugué la ronda no se puede jugar', () {
      final compartida = compartidaCon(rondaDeAnaYLuis(1, anaJugo: true));

      expect(compartida.puedoJugarRonda, isFalse);
      expect(compartida.esperandoALosDemas, isTrue);
    });

    test('Una partida terminada no se puede jugar', () {
      final compartida = compartidaCon(
        salaConJugadores([jugador('ana')], ronda: 5, terminada: true),
      );

      expect(compartida.puedoJugarRonda, isFalse);
    });

    test('Quien concedió no puede jugar la ronda', () {
      final compartida = compartidaCon(
        salaConJugadores([jugador('ana', concedio: true)], ronda: 2),
      );

      expect(compartida.puedoJugarRonda, isFalse);
    });
  });

  group('Aviso de turno', () {
    test('Avisa la ronda en curso con la zona y el tablero lleno', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(2));

      compartida.terminarTurno(tableroLleno: false, zona: 4);
      await pumpEventQueue();

      final aviso = partidas.turnosAvisados.single;
      expect(aviso.ronda, 2);
      expect(aviso.tableroLleno, isFalse);
      expect(aviso.zona, 4);
      expect(compartida.avisoPendiente, isNull);
      expect(compartida.puedoJugarRonda, isFalse);
    });

    test('Mientras se envía el aviso ya no se puede jugar la ronda', () async {
      final espera = Completer<SalaPartida>();
      partidas.alTerminarTurno = (_) => espera.future;
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      compartida.terminarTurno(tableroLleno: false);

      expect(compartida.avisoPendiente?.ronda, 1);
      expect(compartida.puedoJugarRonda, isFalse);
      expect(compartida.esperandoALosDemas, isTrue);
      espera.complete(rondaDeAnaYLuis(1, anaJugo: true));
      await pumpEventQueue();
      expect(compartida.avisoPendiente, isNull);
    });

    test('No avisa dos veces la misma ronda', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(3));

      compartida.terminarTurno(tableroLleno: false);
      compartida.terminarTurno(tableroLleno: false, zona: 2);
      await pumpEventQueue();
      compartida.terminarTurno(tableroLleno: true);
      await pumpEventQueue();

      expect(partidas.turnosAvisados, hasLength(1));
      expect(partidas.turnosAvisados.single.zona, isNull);
    });

    test(
      'Aunque la respuesta traiga la misma ronda sin marcar, no repite el aviso',
      () async {
        partidas.alTerminarTurno = (_) => rondaDeAnaYLuis(3);
        final compartida = compartidaCon(rondaDeAnaYLuis(3));

        compartida.terminarTurno(tableroLleno: false);
        await pumpEventQueue();
        compartida.terminarTurno(tableroLleno: false);
        await pumpEventQueue();

        expect(partidas.turnosAvisados, hasLength(1));
        expect(compartida.puedoJugarRonda, isFalse);
      },
    );

    test('En la ronda siguiente se puede volver a jugar y avisar', () async {
      partidas.alTerminarTurno = (aviso) => rondaDeAnaYLuis(aviso.ronda + 1);
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();

      expect(compartida.sala.ronda, 2);
      expect(compartida.puedoJugarRonda, isTrue);
      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();
      expect(partidas.turnosAvisados.map((aviso) => aviso.ronda), [1, 2]);
    });

    test('Con el tablero lleno ya no se juegan más rondas', () async {
      partidas.alTerminarTurno = (aviso) => rondaDeAnaYLuis(aviso.ronda + 1);
      final compartida = compartidaCon(rondaDeAnaYLuis(6));

      compartida.terminarTurno(tableroLleno: true, zona: 1);
      await pumpEventQueue();

      expect(compartida.sala.ronda, 7);
      expect(compartida.puedoJugarRonda, isFalse);
    });

    testWidgets('Si el aviso falla por la red lo reintenta hasta que llega', (
      tester,
    ) async {
      var fallos = 2;
      partidas.alTerminarTurno = (aviso) {
        if (fallos > 0) {
          fallos--;
          throw errorDeConexion;
        }
        return rondaDeAnaYLuis(aviso.ronda + 1);
      };
      final compartida = PartidaCompartida(
        partidas: partidas,
        salaInicial: rondaDeAnaYLuis(1),
      );

      compartida.terminarTurno(tableroLleno: false, zona: 3);
      await tester.pump();

      expect(partidas.turnosAvisados, hasLength(1));
      expect(compartida.avisoPendiente?.ronda, 1);
      expect(compartida.errorTurno, errorDeConexion);
      expect(compartida.puedoJugarRonda, isFalse);

      await tester.pump(const Duration(seconds: 2));
      expect(partidas.turnosAvisados, hasLength(2));
      expect(compartida.avisoPendiente, isNotNull);

      await tester.pump(const Duration(seconds: 2));
      expect(partidas.turnosAvisados, hasLength(3));
      expect(partidas.turnosAvisados.every((aviso) => aviso.zona == 3), isTrue);
      expect(compartida.avisoPendiente, isNull);
      expect(compartida.errorTurno, isNull);
      expect(compartida.sala.ronda, 2);

      await tester.pump(const Duration(seconds: 10));
      expect(partidas.turnosAvisados, hasLength(3));
      compartida.dispose();
    });

    testWidgets('Si la sala ya muestra que jugué, deja de reintentar', (
      tester,
    ) async {
      partidas.alTerminarTurno = (_) => throw errorDeConexion;
      partidas.alConsultar = (_) => rondaDeAnaYLuis(1, anaJugo: true);
      final compartida = PartidaCompartida(
        partidas: partidas,
        salaInicial: rondaDeAnaYLuis(1),
        intervalo: const Duration(seconds: 1),
        esperaReintento: const Duration(seconds: 5),
      )..iniciar();

      compartida.terminarTurno(tableroLleno: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(compartida.avisoPendiente, isNull);
      await tester.pump(const Duration(seconds: 10));
      expect(partidas.turnosAvisados, hasLength(1));
      expect(compartida.puedoJugarRonda, isFalse);
      compartida.dispose();
    });

    testWidgets(
      'Un rechazo del servidor no se da por enviado ni se repite solo',
      (tester) async {
        partidas.alTerminarTurno = (_) => throw const ErrorAutenticacion(
          'Los datos de la partida no son válidos.',
          codigo: 400,
          codigoServidor: 'DATOS_INVALIDOS',
        );
        final compartida = PartidaCompartida(
          partidas: partidas,
          salaInicial: rondaDeAnaYLuis(1),
        );

        compartida.terminarTurno(tableroLleno: false, zona: 99);
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));

        expect(partidas.turnosAvisados, hasLength(1));
        expect(compartida.avisoPendiente?.ronda, 1);
        expect(compartida.errorTurno?.codigoServidor, 'DATOS_INVALIDOS');
        compartida.dispose();
      },
    );

    test('Si la partida ya no existe al avisar queda cerrada', () async {
      partidas.alTerminarTurno = (_) => throw const ErrorAutenticacion(
        'Esa partida ya no existe.',
        codigo: 404,
        codigoServidor: 'PARTIDA_NO_ENCONTRADA',
      );
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();

      expect(compartida.cerrada, isTrue);
      expect(compartida.puedoJugarRonda, isFalse);
    });
  });

  group('Puntos de la partida compartida', () {
    SalaPartida salaConPuntos({
      int ronda = 2,
      Map<String, int> puntos = const {'ana': 0, 'luis': 0},
      Map<String, Object?> zonas = const {},
      bool terminada = false,
      List<String> ganadores = const [],
      String? motivoFin,
    }) => SalaPartida.desdeJson(
      salaJson(
        comenzada: true,
        ronda: ronda,
        cambios: {
          'jugadores': [
            jugador('ana', tableroListo: true),
            jugador('luis', tableroListo: true),
          ],
          'puntos': puntos,
          'zonas': zonas,
          'terminada': terminada,
          'ganadores': ganadores,
          'motivoFin': motivoFin,
        },
      ),
    );

    test('Los puntos vienen de la sala y quien no tiene puntos lleva 0', () {
      final compartida = compartidaCon(
        salaConPuntos(puntos: const {'luis': 7}),
      );

      expect(compartida.puntos, {'ana': 0, 'luis': 7});
    });

    test(
      'Mi zona completada suma puntos antes de que el servidor la registre',
      () async {
        final espera = Completer<SalaPartida>();
        partidas.alTerminarTurno = (_) => espera.future;
        final compartida = compartidaCon(salaConPuntos());

        compartida.terminarTurno(tableroLleno: false, zona: 1);

        expect(compartida.puntos['ana'], 6);
        expect(compartida.puntos['luis'], 0);
        espera.complete(salaConPuntos());
        await pumpEventQueue();
        expect(compartida.puntos['ana'], 6);
      },
    );

    test(
      'Si otro completó antes la misma zona, mis puntos son los del segundo lugar',
      () {
        final compartida = compartidaCon(
          salaConPuntos(
            puntos: const {'ana': 0, 'luis': 6},
            zonas: const {
              '1': {'luis': 1},
            },
          ),
        );
        partidas.alTerminarTurno = (_) => Completer<SalaPartida>().future;

        compartida.terminarTurno(tableroLleno: false, zona: 1);

        expect(compartida.puntos, {'ana': 4, 'luis': 6});
      },
    );

    test('Cuando el servidor registra mi zona se usan sus puntos', () async {
      partidas.alTerminarTurno = (_) => salaConPuntos(
        ronda: 3,
        puntos: const {'ana': 9, 'luis': 0},
        zonas: const {
          '1': {'ana': 2},
        },
      );
      final compartida = compartidaCon(salaConPuntos());

      compartida.terminarTurno(tableroLleno: false, zona: 1);
      await pumpEventQueue();

      expect(compartida.puntos['ana'], 9);
    });

    test('La clasificación ordena de más a menos puntos', () {
      final compartida = compartidaCon(
        salaConPuntos(puntos: const {'ana': 4, 'luis': 11}),
      );

      expect(compartida.clasificacion.map((entrada) => entrada.key), [
        'luis',
        'ana',
      ]);
    });
  });

  group('Fin de la partida compartida', () {
    SalaPartida salaTerminada(List<String> ganadores, String motivo) =>
        SalaPartida.desdeJson(
          salaJson(
            comenzada: true,
            ronda: 8,
            cambios: {
              'jugadores': [jugador('ana'), jugador('luis')],
              'terminada': true,
              'puntos': {'ana': 26, 'luis': 20},
              'ganadores': ganadores,
              'motivoFin': motivo,
            },
          ),
        );

    test('Antes de terminar no se gana', () {
      final compartida = compartidaCon(rondaDeAnaYLuis(3));

      expect(compartida.terminada, isFalse);
      expect(compartida.gane, isFalse);
    });

    test('Si estoy entre los ganadores, gané', () {
      final compartida = compartidaCon(salaTerminada(['ana'], 'meta'));

      expect(compartida.terminada, isTrue);
      expect(compartida.gane, isTrue);
      expect(compartida.puedoJugarRonda, isFalse);
      expect(compartida.esperandoALosDemas, isFalse);
    });

    test('En un empate todos los ganadores ganan', () {
      final compartida = compartidaCon(
        salaTerminada(['luis', 'ana'], 'sin_tableros'),
      );

      expect(compartida.gane, isTrue);
    });

    test('Si gana otro, no gané', () {
      final compartida = compartidaCon(salaTerminada(['luis'], 'meta'));

      expect(compartida.gane, isFalse);
    });

    testWidgets(
      'Al llegar la sala terminada deja de consultar y de reintentar',
      (tester) async {
        partidas.alTerminarTurno = (_) => throw errorDeConexion;
        partidas.alConsultar = (_) => salaTerminada(['ana'], 'meta');
        final compartida = PartidaCompartida(
          partidas: partidas,
          salaInicial: rondaDeAnaYLuis(4),
        )..iniciar();

        compartida.terminarTurno(tableroLleno: false);
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));

        expect(compartida.terminada, isTrue);
        expect(compartida.gane, isTrue);
        expect(compartida.activa, isFalse);
        expect(compartida.avisoPendiente, isNull);
        final avisos = partidas.turnosAvisados.length;
        await tester.pump(const Duration(seconds: 10));
        expect(partidas.turnosAvisados, hasLength(avisos));
        compartida.dispose();
      },
    );
  });

  group('Conceder la partida compartida', () {
    test('Antes de comenzar no se puede conceder', () async {
      final compartida = compartidaCon(
        SalaPartida.desdeJson(
          salaJson(
            cambios: {
              'jugadores': [jugador('ana')],
            },
          ),
        ),
      );

      expect(compartida.puedoConceder, isFalse);
      expect(await compartida.conceder(), isFalse);
      expect(partidas.concesiones, 0);
    });

    test('Al conceder deja de jugar y guarda la sala del servidor', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(3));
      expect(compartida.puedoConceder, isTrue);
      expect(compartida.puedoJugarRonda, isTrue);

      final concedido = await compartida.conceder();

      expect(concedido, isTrue);
      expect(partidas.concesiones, 1);
      expect(compartida.concedi, isTrue);
      expect(compartida.puedoJugarRonda, isFalse);
      expect(compartida.puedoConceder, isFalse);
      expect(compartida.esperandoALosDemas, isFalse);
      expect(compartida.activa, isFalse);
      expect(compartida.gane, isFalse);
      expect(compartida.sala.jugadores.first.concedio, isTrue);
    });

    test('Mientras se concede no se manda otra vez', () async {
      final espera = Completer<SalaPartida>();
      partidas.alConceder = () => espera.future;
      final compartida = compartidaCon(rondaDeAnaYLuis(3));

      final primera = compartida.conceder();
      final segunda = await compartida.conceder();

      expect(compartida.concediendo, isTrue);
      expect(segunda, isFalse);
      espera.complete(
        salaConJugadores([jugador('ana', concedio: true)], ronda: 3),
      );
      expect(await primera, isTrue);
      expect(partidas.concesiones, 1);
      expect(compartida.concediendo, isFalse);
    });

    test('Después de conceder no se avisan más turnos', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(3));

      await compartida.conceder();
      compartida.terminarTurno(tableroLleno: false, zona: 2);
      await pumpEventQueue();

      expect(partidas.turnosAvisados, isEmpty);
      expect(compartida.avisoPendiente, isNull);
    });

    testWidgets(
      'Conceder cancela el aviso de turno que se estaba reintentando',
      (tester) async {
        partidas.alTerminarTurno = (_) => throw errorDeConexion;
        final compartida = PartidaCompartida(
          partidas: partidas,
          salaInicial: rondaDeAnaYLuis(3),
        );

        compartida.terminarTurno(tableroLleno: false);
        await tester.pump();
        await compartida.conceder();
        await tester.pump(const Duration(seconds: 10));

        expect(partidas.turnosAvisados, hasLength(1));
        expect(compartida.avisoPendiente, isNull);
        compartida.dispose();
      },
    );

    test('Si falla al conceder sigue jugando y guarda el error', () async {
      partidas.alConceder = () => throw errorDeConexion;
      final compartida = compartidaCon(rondaDeAnaYLuis(3));

      final concedido = await compartida.conceder();

      expect(concedido, isFalse);
      expect(compartida.concedi, isFalse);
      expect(compartida.errorConceder, errorDeConexion);
      expect(compartida.puedoJugarRonda, isTrue);
      expect(compartida.puedoConceder, isTrue);
    });

    test('Si la partida ya no existe al conceder queda cerrada', () async {
      partidas.alConceder = () => throw const ErrorAutenticacion(
        'Esa partida ya no existe.',
        codigo: 404,
        codigoServidor: 'PARTIDA_NO_ENCONTRADA',
      );
      final compartida = compartidaCon(rondaDeAnaYLuis(3));

      await compartida.conceder();

      expect(compartida.cerrada, isTrue);
      expect(compartida.concedi, isFalse);
    });

    test('Si la sala dice que concedí, cuenta como concedido', () {
      final compartida = compartidaCon(
        salaConJugadores([
          jugador('ana', concedio: true),
          jugador('luis'),
        ], ronda: 4),
      );

      expect(compartida.concedi, isTrue);
      expect(compartida.puedoJugarRonda, isFalse);
    });

    test('Cuando los demás conceden y quedo solo, gano por abandono', () {
      final compartida = compartidaCon(
        SalaPartida.desdeJson(
          salaJson(
            comenzada: true,
            ronda: 5,
            cambios: {
              'jugadores': [jugador('ana'), jugador('luis', concedio: true)],
              'terminada': true,
              'ganadores': ['ana'],
              'motivoFin': 'abandono',
            },
          ),
        ),
      );

      expect(compartida.terminada, isTrue);
      expect(compartida.gane, isTrue);
      expect(compartida.concedi, isFalse);
      expect(compartida.sala.motivoFin, SalaPartida.motivoAbandono);
    });
  });

  group('Desconexiones de la partida compartida', () {
    PartidaCompartida vigilada(
      SalaPartida sala, {
      Duration esperaReintento = const Duration(seconds: 2),
    }) => PartidaCompartida(
      partidas: partidas,
      salaInicial: sala,
      esperaReintento: esperaReintento,
    )..iniciar();

    testWidgets(
      'Avisa que no hay conexión tras 2 fallos seguidos y deja de avisar al volver',
      (tester) async {
        var hayRed = false;
        partidas.alConsultar = (_) =>
            hayRed ? rondaDeAnaYLuis(1) : throw errorDeConexion;
        final compartida = vigilada(rondaDeAnaYLuis(1));
        var avisos = 0;
        compartida.addListener(() => avisos++);

        await tester.pump(const Duration(seconds: 2));
        expect(compartida.sinConexion, isFalse);

        await tester.pump(const Duration(seconds: 2));
        expect(compartida.sinConexion, isTrue);
        expect(avisos, 1);

        await tester.pump(const Duration(seconds: 2));
        expect(compartida.sinConexion, isTrue);
        expect(compartida.activa, isTrue);

        hayRed = true;
        await tester.pump(const Duration(seconds: 2));
        expect(compartida.sinConexion, isFalse);
        expect(avisos, 2);
        compartida.dispose();
      },
    );

    testWidgets('Un fallo suelto entre consultas buenas no avisa', (
      tester,
    ) async {
      var consultas = 0;
      partidas.alConsultar = (_) =>
          (++consultas).isOdd ? throw errorDeConexion : rondaDeAnaYLuis(1);
      final compartida = vigilada(rondaDeAnaYLuis(1));

      for (var vez = 0; vez < 4; vez++) {
        await tester.pump(const Duration(seconds: 2));
        expect(compartida.sinConexion, isFalse);
      }
      expect(consultas, 4);
      compartida.dispose();
    });

    testWidgets(
      'Al volver la conexión reenvía enseguida el aviso de turno pendiente',
      (tester) async {
        var hayRed = false;
        partidas.alConsultar = (_) =>
            hayRed ? rondaDeAnaYLuis(1) : throw errorDeConexion;
        partidas.alTerminarTurno = (aviso) =>
            hayRed ? rondaDeAnaYLuis(1, anaJugo: true) : throw errorDeConexion;
        final compartida = vigilada(
          rondaDeAnaYLuis(1),
          esperaReintento: const Duration(minutes: 1),
        );

        compartida.terminarTurno(tableroLleno: false, zona: 4);
        await tester.pump();
        await tester.pump(const Duration(seconds: 4));
        expect(compartida.sinConexion, isTrue);
        expect(compartida.avisoPendiente?.ronda, 1);
        expect(partidas.turnosAvisados, hasLength(1));

        hayRed = true;
        await tester.pump(const Duration(seconds: 2));

        expect(partidas.turnosAvisados, hasLength(2));
        expect(partidas.turnosAvisados.last.zona, 4);
        expect(compartida.avisoPendiente, isNull);
        expect(compartida.errorTurno, isNull);
        expect(compartida.sinConexion, isFalse);

        await tester.pump(const Duration(minutes: 2));
        expect(partidas.turnosAvisados, hasLength(2));
        compartida.dispose();
      },
    );

    testWidgets('Un aviso rechazado no se reenvía en cada consulta', (
      tester,
    ) async {
      partidas.alTerminarTurno = (_) => throw const ErrorAutenticacion(
        'Los datos de la partida no son válidos.',
        codigo: 400,
        codigoServidor: 'DATOS_INVALIDOS',
      );
      partidas.alConsultar = (_) => rondaDeAnaYLuis(1);
      final compartida = vigilada(rondaDeAnaYLuis(1));

      compartida.terminarTurno(tableroLleno: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));

      expect(partidas.turnosAvisados, hasLength(1));
      compartida.dispose();
    });

    testWidgets(
      'Si al volver la partida ya no existe queda cerrada y sin la franja',
      (tester) async {
        var existe = true;
        partidas.alConsultar = (_) => existe
            ? throw errorDeConexion
            : throw const ErrorAutenticacion(
                'Esa partida ya no existe.',
                codigo: 404,
                codigoServidor: 'PARTIDA_NO_ENCONTRADA',
              );
        final compartida = vigilada(rondaDeAnaYLuis(2));

        await tester.pump(const Duration(seconds: 4));
        expect(compartida.sinConexion, isTrue);

        existe = false;
        await tester.pump(const Duration(seconds: 2));

        expect(compartida.cerrada, isTrue);
        expect(compartida.sinConexion, isFalse);
        expect(compartida.activa, isFalse);
        expect(compartida.salioPorInactividad, isFalse);
        compartida.dispose();
      },
    );

    testWidgets(
      'Si el servidor me sacó por inactividad, sale con el resultado y sin jugar',
      (tester) async {
        partidas.alTerminarTurno = (_) => throw errorDeConexion;
        partidas.alConsultar = (_) => SalaPartida.desdeJson(
          salaJson(
            comenzada: true,
            ronda: 3,
            cambios: {
              'jugadores': [
                jugador('ana', tableroListo: true, concedio: true),
                jugador('luis', tableroListo: true),
                jugador('eva', tableroListo: true),
              ],
              'puntos': {'ana': 4, 'luis': 9, 'eva': 6},
            },
          ),
        );
        final compartida = vigilada(
          salaConJugadores([
            jugador('ana', tableroListo: true),
            jugador('luis', tableroListo: true),
            jugador('eva', tableroListo: true),
          ], ronda: 3),
          esperaReintento: const Duration(minutes: 1),
        );
        compartida.terminarTurno(tableroLleno: false);
        await tester.pump();

        await tester.pump(const Duration(seconds: 2));

        expect(compartida.salioPorInactividad, isTrue);
        expect(compartida.concedi, isTrue);
        expect(compartida.puedoJugarRonda, isFalse);
        expect(compartida.puedoConceder, isFalse);
        expect(compartida.avisoPendiente, isNull);
        expect(compartida.activa, isFalse);
        expect(compartida.cerrada, isFalse);
        expect(compartida.clasificacion.map((entrada) => entrada.key), [
          'luis',
          'eva',
          'ana',
        ]);
        expect(partidas.autenticacion.sesion?.nombre, 'ana');

        await tester.pump(const Duration(minutes: 2));
        expect(partidas.turnosAvisados, hasLength(1));
        compartida.dispose();
      },
    );

    test(
      'Conceder por mi cuenta no cuenta como salir por inactividad',
      () async {
        final compartida = compartidaCon(rondaDeAnaYLuis(3));

        await compartida.conceder();

        expect(compartida.concedi, isTrue);
        expect(compartida.salioPorInactividad, isFalse);
      },
    );

    test(
      'Una sala que ya llega con mi concesión no cuenta como inactividad',
      () {
        final compartida = compartidaCon(
          salaConJugadores([
            jugador('ana', concedio: true),
            jugador('luis'),
          ], ronda: 4),
        );

        expect(compartida.salioPorInactividad, isFalse);
      },
    );
  });

  test('El mapa de la sala es el mapa disponible con ese número', () {
    final sala = salaConJugadores([jugador('ana')]);

    expect(mapaDeLaSala(sala), same(mapaDos));
  });

  group('Casillas del tablero', () {
    test('Un tablero vacío da 49 ceros', () {
      expect(casillasDelTablero(mapaDos.crearTablero()), List.filled(49, 0));
    });

    test(
      'Un tablero parcial pone cada número en fila por siete más columna',
      () {
        final tablero = mapaDos.crearTablero()
          ..colocarDato(0, 0, 5)
          ..colocarDato(3, 4, 2)
          ..colocarDato(6, 6, 6);

        final casillas = casillasDelTablero(tablero);

        expect(casillas, hasLength(49));
        expect(casillas[0], 5);
        expect(casillas[3 * 7 + 4], 2);
        expect(casillas[48], 6);
        expect(casillas.where((casilla) => casilla != 0), hasLength(3));
      },
    );

    test('Un tablero lleno conserva todos sus números', () {
      final tablero = mapaDos.crearTablero();
      for (var fila = 0; fila < 7; fila++) {
        for (var columna = 0; columna < 7; columna++) {
          tablero.colocarDato(fila, columna, (fila + columna) % 6 + 1);
        }
      }

      expect(casillasDelTablero(tablero), [
        for (var fila = 0; fila < 7; fila++)
          for (var columna = 0; columna < 7; columna++)
            (fila + columna) % 6 + 1,
      ]);
    });

    test('En el mapa uno los números iniciales caen en sus celdas', () {
      comprobarCasillasIniciales(mapasDisponibles[0]);
    });

    test('En el mapa dos los números iniciales caen en sus celdas', () {
      comprobarCasillasIniciales(mapasDisponibles[1]);
    });

    test('En el mapa tres los números iniciales caen en sus celdas', () {
      comprobarCasillasIniciales(mapasDisponibles[2]);
    });

    test('En el mapa cuatro los números iniciales caen en sus celdas', () {
      comprobarCasillasIniciales(mapasDisponibles[3]);
    });
  });

  group('Casillas en los envíos', () {
    test('Enviar el tablero pasa las casillas al servidor', () async {
      final compartida = compartidaCon(
        salaConJugadores([jugador('ana'), jugador('luis')]),
      );

      await compartida.enviarTablero([
        1,
        2,
        3,
        4,
        5,
        6,
      ], casillas: casillasDePrueba);

      expect(partidas.casillasEnviadas.single, casillasDePrueba);
    });

    test('Terminar el turno pasa las casillas al servidor', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(2));

      compartida.terminarTurno(tableroLleno: false, casillas: casillasDePrueba);
      await pumpEventQueue();

      expect(partidas.turnosAvisados.single.casillas, casillasDePrueba);
    });

    testWidgets('El reintento del turno manda las mismas casillas', (
      tester,
    ) async {
      var fallos = 1;
      partidas.alTerminarTurno = (aviso) {
        if (fallos-- > 0) throw errorDeConexion;
        return rondaDeAnaYLuis(aviso.ronda + 1);
      };
      final compartida = PartidaCompartida(
        partidas: partidas,
        salaInicial: rondaDeAnaYLuis(1),
      );

      compartida.terminarTurno(tableroLleno: false, casillas: casillasDePrueba);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(partidas.turnosAvisados, hasLength(2));
      expect(partidas.turnosAvisados[0].casillas, casillasDePrueba);
      expect(partidas.turnosAvisados[1].casillas, casillasDePrueba);
      expect(compartida.avisoPendiente, isNull);
      compartida.dispose();
    });

    test(
      'Si el servidor rechaza las casillas del turno lo reenvía sin ellas',
      () async {
        partidas.alTerminarTurno = (aviso) {
          if (aviso.casillas != null) throw rechazoDeDatos;
          return rondaDeAnaYLuis(aviso.ronda + 1);
        };
        final compartida = compartidaCon(rondaDeAnaYLuis(1));

        compartida.terminarTurno(
          tableroLleno: false,
          zona: 3,
          casillas: casillasDePrueba,
        );
        await pumpEventQueue();

        expect(partidas.turnosAvisados, hasLength(2));
        expect(partidas.turnosAvisados[1].casillas, isNull);
        expect(partidas.turnosAvisados[1].zona, 3);
        expect(compartida.avisoCasillas, rechazoDeDatos);
        expect(compartida.errorTurno, isNull);
        expect(compartida.avisoPendiente, isNull);
        expect(compartida.sala.ronda, 2);
      },
    );

    test('Tras un rechazo de casillas ya no se vuelven a mandar', () async {
      partidas.alTerminarTurno = (aviso) {
        if (aviso.casillas != null) throw rechazoDeDatos;
        return rondaDeAnaYLuis(aviso.ronda + 1);
      };
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      compartida.terminarTurno(tableroLleno: false, casillas: casillasDePrueba);
      await pumpEventQueue();
      compartida.terminarTurno(tableroLleno: false, casillas: casillasDePrueba);
      await pumpEventQueue();

      expect(partidas.turnosAvisados, hasLength(3));
      expect(partidas.turnosAvisados[2].casillas, isNull);
    });

    test('Un turno rechazado sin casillas no se reenvía', () async {
      partidas.alTerminarTurno = (_) => throw rechazoDeDatos;
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      compartida.terminarTurno(tableroLleno: false, casillas: casillasDePrueba);
      await pumpEventQueue();

      expect(partidas.turnosAvisados, hasLength(2));
      expect(compartida.errorTurno, rechazoDeDatos);
      expect(compartida.avisoPendiente?.casillas, isNull);
    });

    test(
      'Si el servidor rechaza las casillas del tablero lo reenvía sin ellas',
      () async {
        var llamadas = 0;
        partidas.alEnviarTablero = (_) {
          if (llamadas++ == 0) throw rechazoDeDatos;
          return salaConJugadores([jugador('ana', tableroListo: true)]);
        };
        final compartida = compartidaCon(
          salaConJugadores([jugador('ana'), jugador('luis')]),
        );

        final enviado = await compartida.enviarTablero([
          1,
          2,
          3,
          4,
          5,
          6,
        ], casillas: casillasDePrueba);

        expect(enviado, isTrue);
        expect(partidas.casillasEnviadas, [casillasDePrueba, null]);
        expect(partidas.tablerosEnviados, hasLength(2));
        expect(compartida.avisoCasillas, rechazoDeDatos);
        expect(compartida.error, isNull);
      },
    );
  });

  group('Una jugada por ronda', () {
    test('Tomar los dados deja colocar una sola vez en la ronda', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(1));

      expect(compartida.tomarDados(), [3, 5]);
      expect(compartida.tomarDados(), isNull);
      expect(compartida.puedoColocar, isTrue);

      compartida.terminarTurno(tableroLleno: false);
      expect(compartida.puedoColocar, isFalse);
      expect(compartida.puedoTirarDados, isFalse);
      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();

      expect(partidas.turnosAvisados, hasLength(1));
      expect(compartida.puedoColocar, isFalse);
    });

    test('Una respuesta con la misma ronda no desbloquea', () async {
      partidas.alTerminarTurno = (_) => rondaDeAnaYLuis(1);
      final compartida = compartidaCon(rondaDeAnaYLuis(1));
      compartida.tomarDados();

      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();

      expect(compartida.puedoColocar, isFalse);
      expect(compartida.puedoTirarDados, isFalse);
      expect(compartida.jugueEstaRonda, isTrue);
    });

    test('Si el aviso falla sigue bloqueado', () async {
      partidas.alTerminarTurno = (_) => throw errorDeConexion;
      final compartida = compartidaCon(rondaDeAnaYLuis(1));
      compartida.tomarDados();

      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();

      expect(compartida.avisoPendiente?.ronda, 1);
      expect(compartida.puedoColocar, isFalse);
      expect(compartida.puedoTirarDados, isFalse);
    });

    testWidgets(
      'Si llega una sala vieja antes de colocar, el aviso va con la ronda de los dados',
      (tester) async {
        final compartida = PartidaCompartida(
          partidas: partidas,
          salaInicial: rondaDeAnaYLuis(2),
          intervalo: const Duration(seconds: 1),
        )..iniciar();
        compartida.tomarDados();
        partidas.alConsultar = (_) => rondaDeAnaYLuis(1);
        await tester.pump(const Duration(seconds: 1));
        expect(compartida.sala.ronda, 1);

        compartida.terminarTurno(tableroLleno: false);
        await tester.pump();

        expect(partidas.turnosAvisados.single.ronda, 2);
        expect(compartida.puedoColocar, isFalse);
        compartida.dispose();
      },
    );

    test('Al llegar una ronda mayor se puede volver a tirar', () async {
      final compartida = compartidaCon(rondaDeAnaYLuis(1));
      compartida.tomarDados();
      partidas.alTerminarTurno = (aviso) => rondaDeAnaYLuis(aviso.ronda + 1);

      compartida.terminarTurno(tableroLleno: false);
      await pumpEventQueue();

      expect(compartida.puedoTirarDados, isTrue);
      expect(compartida.puedoColocar, isFalse);
    });

    test('Faltan quienes no jugaron, sin los que concedieron ni salieron', () {
      final compartida = compartidaCon(
        salaConJugadores([
          jugador('ana', tableroListo: true),
          jugador('luis', tableroListo: true, jugoRonda: true),
          jugador('eva', tableroListo: true),
          {...jugador('pedro', tableroListo: true), 'conectado': false},
          jugador('sofia', tableroListo: true, concedio: true),
        ], ronda: 1),
      );

      expect(compartida.faltanPorJugar, ['eva']);
      expect(compartida.progresoDeRonda, (jugaron: 1, total: 3));

      compartida.tomarDados();
      compartida.terminarTurno(tableroLleno: false);
      expect(compartida.progresoDeRonda, (jugaron: 2, total: 3));
    });
  });
}
