import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/autenticacion.dart';
import 'package:frontend/main.dart';
import 'package:frontend/partida_compartida.dart';
import 'package:frontend/partidas.dart';
import 'package:frontend/tablero_miniatura.dart';
import 'package:juego_brilliant/mapa_cuatro.dart';
import 'package:juego_brilliant/mapa_dos.dart';
import 'package:juego_brilliant/mapa_uno.dart';
import 'package:juego_brilliant/partida.dart';

import '../helpers.dart';
import '../partidas_de_prueba.dart';

typedef TurnoAvisado = ({int ronda, bool tableroLleno, int? zona});

Map<String, Object?> jugadorEnPartida(
  String nombre, {
  bool tableroListo = true,
  bool jugoRonda = false,
  bool concedio = false,
}) => {
  'nombre': nombre,
  'listo': true,
  'tableroListo': tableroListo,
  'conectado': true,
  'concedio': concedio,
  'jugoRonda': jugoRonda,
};

class ServicioPartidasFalso extends ServicioPartidas {
  ServicioPartidasFalso({
    int mapa = 2,
    int ronda = 0,
    List<int> dados = const [],
    List<Map<String, Object?>>? jugadores,
    List<int> miTablero = const [],
    Map<String, int> puntos = const {},
  }) : datos = salaJson(
         comenzada: true,
         ronda: ronda,
         cambios: {
           'mapa': mapa,
           'dados': dados,
           'jugadores':
               jugadores ??
               [
                 jugadorEnPartida('ana', tableroListo: ronda > 0),
                 jugadorEnPartida('luis', tableroListo: ronda > 0),
               ],
           'miTablero': miTablero,
           'puntos': puntos,
         },
       ),
       super(AutenticacionFalsa('ana'));

  Map<String, Object?> datos;

  final tablerosEnviados = <List<int>>[];
  final turnosAvisados = <TurnoAvisado>[];
  final casillasEnviadas = <List<int>?>[];
  var servidorRecuerdaMiTurno = true;
  ErrorAutenticacion? errorAlAvisar;

  SalaPartida get sala => SalaPartida.desdeJson(datos);

  List<Map<String, Object?>> get listaDeJugadores =>
      (datos['jugadores']! as List<Object?>).cast<Map<String, Object?>>();

  void cambiarJugador(String nombre, Map<String, Object?> cambios) {
    datos = {
      ...datos,
      'jugadores': [
        for (final jugador in listaDeJugadores)
          jugador['nombre'] == nombre ? {...jugador, ...cambios} : jugador,
      ],
    };
  }

  void nuevaRonda(int ronda, List<int> dados) {
    datos = {...datos, 'ronda': ronda, 'dados': dados};
    for (final jugador in listaDeJugadores) {
      cambiarJugador(jugador['nombre']! as String, {'jugoRonda': false});
    }
  }

  void cambiarSala(Map<String, Object?> cambios) {
    datos = {...datos, ...cambios};
  }

  @override
  Future<SalaPartida> consultar(String codigo) async => sala;

  @override
  Future<SalaPartida> enviarTablero(
    String codigo,
    List<int> numeros, {
    List<int>? casillas,
  }) async {
    tablerosEnviados.add(numeros);
    casillasEnviadas.add(casillas);
    cambiarJugador('ana', {'tableroListo': true});
    cambiarSala({'miTablero': numeros});
    return sala;
  }

  @override
  Future<SalaPartida> terminarTurno(
    String codigo,
    int ronda, {
    required bool tableroLleno,
    int? zona,
    List<int>? casillas,
  }) async {
    turnosAvisados.add((ronda: ronda, tableroLleno: tableroLleno, zona: zona));
    casillasEnviadas.add(casillas);
    final error = errorAlAvisar;
    if (error != null) throw error;
    if (!servidorRecuerdaMiTurno) return sala;
    cambiarJugador('ana', {'jugoRonda': true});
    return sala;
  }

  @override
  Future<void> salir(String codigo) async {}
}

Future<void> abrirPartidaCompartida(
  WidgetTester tester,
  ServicioPartidasFalso partidas, {
  Partida? partida,
  Size tamano = const Size(1000, 2400),
}) async {
  usarTamanoDePantalla(tester, tamano);
  await tester.pumpWidget(
    MaterialApp(
      home: TableroPage(
        partida: partida,
        compartida: PartidaCompartida(
          partidas: partidas,
          salaInicial: partidas.sala,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> esperarConsulta(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

Future<void> mover(
  WidgetTester tester,
  int ancla,
  int fila,
  int columna,
) async {
  await elegirAncla(tester, ancla);
  await tocarDestino(tester, fila, columna);
}

Future<void> tirarDados(WidgetTester tester) async {
  await tocar(tester, find.byKey(const Key('multi-tirar-dados')));
  await tester.pumpAndSettle();
}

String textoDe(WidgetTester tester, String clave) =>
    tester.widget<Text>(find.byKey(Key(clave))).data!;

Partida tableroDelMapaUnoConUnaCeldaLibre() {
  final partida = Partida(mapa: mapaUno, permitirRelanzar: false);
  final celdas = mapaUno.celdasIniciales;
  for (var indice = 0; indice < celdas.length; indice++) {
    final (fila, columna) = celdas[indice];
    partida.colocarValorInicial(fila - 1, columna - 1, indice + 1);
  }
  partida.iniciar();
  for (final celda in partida.tablero.celdas) {
    if (celda.valor == null && !(celda.fila == 0 && celda.columna == 0)) {
      celda.valor = 1;
    }
  }
  return partida;
}

void main() {
  group('Widgets: partida multijugador', () {
    final botonFinalizar = find.byKey(const Key('multi-finalizar'));
    final botonLanzar = find.byKey(const Key('roll-dice-button'));
    final botonSaltar = find.byKey(const Key('skip-turn-button'));
    final miTurno = find.byKey(const Key('multi-tu-turno'));
    final esperandoRonda = find.byKey(const Key('multi-esperando-ronda'));
    final primerDestinoValido = find
        .byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'valid-move-cell-',
              ),
        )
        .first;

    testWidgets(
      'Finalizar tablero envía los números en el orden del mapa y espera a los demás',
      (tester) async {
        final partidas = ServicioPartidasFalso();
        await abrirPartidaCompartida(tester, partidas);
        final celdas = mapaDos.celdasIniciales;

        for (var indice = celdas.length - 1; indice > 0; indice--) {
          await ingresarNumeroInicial(tester, celdas[indice], indice + 1);
        }
        expect(tester.widget<FilledButton>(botonFinalizar).onPressed, isNull);
        await ingresarNumeroInicial(tester, celdas.first, 1);

        await tocar(tester, botonFinalizar);

        expect(partidas.tablerosEnviados, [
          [1, 2, 3, 4, 5, 6],
        ]);
        final casillas = partidas.casillasEnviadas.single!;
        expect(casillas, hasLength(49));
        for (final (indice, (fila, columna)) in celdas.indexed) {
          expect(casillas[(fila - 1) * 7 + columna - 1], indice + 1);
        }
        expect(casillas.where((casilla) => casilla != 0), hasLength(6));
        expect(botonFinalizar, findsNothing);
        expect(find.byKey(const Key('multi-esperando')), findsOneWidget);
        expect(find.text('Esperando a los demás jugadores...'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('multi-jugador-luis')),
            matching: find.text('Colocando números'),
          ),
          findsOneWidget,
        );

        partidas.cambiarJugador('luis', {'tableroListo': true});
        await esperarConsulta(tester);

        expect(find.byKey(const Key('multi-todos-listos')), findsOneWidget);
      },
    );

    testWidgets(
      'Los dados llegan del servidor y mover avisa la zona completada',
      (tester) async {
        final partidas = ServicioPartidasFalso(
          ronda: 1,
          dados: [1, 3],
          miTablero: [1, 2, 3, 4, 5, 6],
        );
        await abrirPartidaCompartida(tester, partidas);

        await tirarDados(tester);
        expect(textoDe(tester, 'multi-ronda'), 'Ronda 1');
        expect(find.text('Dado 1: 1'), findsOneWidget);
        expect(find.text('Dado 2: 3'), findsOneWidget);
        expect(botonLanzar, findsNothing);
        expect(miTurno, findsOneWidget);

        await mover(tester, 1, 1, 4);

        expect(partidas.turnosAvisados, [
          (ronda: 1, tableroLleno: false, zona: null),
        ]);
        final casillas = partidas.casillasEnviadas.single!;
        expect(casillas, hasLength(49));
        expect(casillas[3], isNonZero);
        expect(casillas.where((casilla) => casilla != 0), hasLength(7));
        expect(esperandoRonda, findsOneWidget);
        expect(find.text('Esperando a los demás...'), findsOneWidget);

        partidas.nuevaRonda(2, [3, 6]);
        await esperarConsulta(tester);

        await tirarDados(tester);
        expect(textoDe(tester, 'multi-ronda'), 'Ronda 2');
        expect(find.text('Dado 1: 3'), findsOneWidget);
        expect(find.text('Dado 2: 6'), findsOneWidget);
        expect(miTurno, findsOneWidget);

        await mover(tester, 6, 7, 4);

        expect(partidas.turnosAvisados.last, (
          ronda: 2,
          tableroLleno: false,
          zona: 2,
        ));
        expect(esperandoRonda, findsOneWidget);
      },
    );

    testWidgets(
      'Sin movimientos se salta el turno y la última celda avisa el tablero lleno',
      (tester) async {
        final partidas = ServicioPartidasFalso(
          mapa: 1,
          ronda: 1,
          dados: [2, 3],
        );
        final partida = tableroDelMapaUnoConUnaCeldaLibre();
        await abrirPartidaCompartida(tester, partidas, partida: partida);

        await tirarDados(tester);
        expect(botonLanzar, findsNothing);
        expect(
          find.text('No hay dónde colocar: salta el turno'),
          findsOneWidget,
        );

        final casillasAlSaltar = casillasDelTablero(partida.tablero);
        await tocar(tester, botonSaltar);

        expect(partidas.turnosAvisados, [
          (ronda: 1, tableroLleno: false, zona: null),
        ]);
        expect(partidas.casillasEnviadas.single, casillasAlSaltar);
        expect(casillasAlSaltar, hasLength(49));
        expect(casillasAlSaltar.first, 0);
        expect(casillasAlSaltar.skip(1), everyElement(inInclusiveRange(1, 6)));
        expect(esperandoRonda, findsOneWidget);
        expect(botonSaltar, findsNothing);

        partidas.nuevaRonda(2, [1, 4]);
        await esperarConsulta(tester);
        expect(miTurno, findsOneWidget);

        await tirarDados(tester);
        await mover(tester, 1, 1, 1);

        expect(partidas.turnosAvisados.last, (
          ronda: 2,
          tableroLleno: true,
          zona: 1,
        ));
        expect(find.text('Llenaste tu tablero.'), findsOneWidget);
        expect(esperandoRonda, findsOneWidget);
      },
    );

    testWidgets(
      'El panel muestra estado y puntos de cada jugador, resalta los propios y la meta',
      (tester) async {
        final partidas = ServicioPartidasFalso(
          mapa: 4,
          ronda: 3,
          dados: [2, 5],
          miTablero: numerosInicialesMapaCuatro,
          jugadores: [
            jugadorEnPartida('ana'),
            jugadorEnPartida('luis', jugoRonda: true),
            jugadorEnPartida('eva', concedio: true),
          ],
          puntos: {'ana': 12, 'luis': 18, 'eva': 3},
        );
        await abrirPartidaCompartida(tester, partidas);

        expect(textoDe(tester, 'multi-encabezado'), 'Partida K7M2QX · Mapa 4');
        expect(textoDe(tester, 'multi-meta'), 'Meta: 26 puntos');
        expect(textoDe(tester, 'multi-estado-ana'), 'Pensando');
        expect(textoDe(tester, 'multi-estado-luis'), 'Jugó');
        expect(textoDe(tester, 'multi-estado-eva'), 'Concedió');
        expect(textoDe(tester, 'multi-puntos-luis'), '18 pts');
        expect(textoDe(tester, 'multi-puntos-ana'), '12 pts');
        expect(textoDe(tester, 'multi-puntos-eva'), '3 pts');
        expect(find.text('ana (tú)'), findsOneWidget);

        final colores = Theme.of(tester.element(miTurno)).colorScheme;
        Color? fondoDe(String nombre) =>
            (tester
                        .widget<Container>(
                          find.byKey(Key('multi-jugador-$nombre')),
                        )
                        .decoration!
                    as BoxDecoration)
                .color;
        expect(fondoDe('ana'), colores.primaryContainer);
        expect(fondoDe('luis'), isNull);
        expect(fondoDe('eva'), isNull);

        await tirarDados(tester);
        await elegirAncla(tester, 2);
        await tocar(tester, primerDestinoValido);
        expect(partidas.turnosAvisados, hasLength(1));
        partidas.cambiarJugador('luis', {'jugoRonda': false});
        await esperarConsulta(tester);
        expect(textoDe(tester, 'multi-estado-ana'), 'Jugó');
        expect(textoDe(tester, 'multi-estado-luis'), 'Pensando');
      },
    );

    testWidgets(
      'Al terminar muestra la clasificación, quién ganó y el motivo',
      (tester) async {
        final partidas = ServicioPartidasFalso(
          ronda: 6,
          dados: [1, 3],
          miTablero: [1, 2, 3, 4, 5, 6],
          jugadores: [
            jugadorEnPartida('ana'),
            jugadorEnPartida('luis'),
            jugadorEnPartida('eva'),
          ],
          puntos: {'ana': 14, 'luis': 27, 'eva': 9},
        );
        await abrirPartidaCompartida(tester, partidas);
        expect(find.byKey(const Key('multi-fin')), findsNothing);

        partidas.cambiarSala({
          'terminada': true,
          'ganadores': ['luis'],
          'motivoFin': 'meta',
        });
        await esperarConsulta(tester);

        expect(find.byKey(const Key('multi-fin')), findsOneWidget);
        expect(textoDe(tester, 'multi-resultado'), 'Partida terminada');
        expect(textoDe(tester, 'multi-motivo'), 'Alguien llegó a la meta.');
        expect(textoDe(tester, 'multi-ganadores'), 'Ganó luis');
        final filas = [
          for (final nombre in ['luis', 'ana', 'eva'])
            tester.getTopLeft(find.byKey(Key('multi-jugador-$nombre'))).dy,
        ];
        expect(filas[0], lessThan(filas[1]));
        expect(filas[1], lessThan(filas[2]));
        expect(
          find.descendant(
            of: find.byKey(const Key('multi-jugador-luis')),
            matching: find.text('1.'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('multi-volver-menu')), findsOneWidget);
      },
    );

    testWidgets('Un empate muestra a todos los ganadores y el motivo', (
      tester,
    ) async {
      final partidas = ServicioPartidasFalso(
        ronda: 9,
        dados: [2, 2],
        miTablero: [1, 2, 3, 4, 5, 6],
        jugadores: [
          jugadorEnPartida('ana'),
          jugadorEnPartida('luis'),
          jugadorEnPartida('eva'),
        ],
        puntos: {'ana': 20, 'luis': 20, 'eva': 11},
      );
      partidas.cambiarSala({
        'terminada': true,
        'ganadores': ['ana', 'luis'],
        'motivoFin': 'sin_tableros',
      });
      await abrirPartidaCompartida(tester, partidas);

      expect(textoDe(tester, 'multi-resultado'), '¡Ganaste!');
      expect(textoDe(tester, 'multi-ganadores'), 'Empate: ana, luis');
      expect(textoDe(tester, 'multi-motivo'), 'Nadie puede seguir jugando.');
      expect(textoDe(tester, 'multi-puntos-ana'), '20 pts');
      expect(textoDe(tester, 'multi-puntos-luis'), '20 pts');
      expect(textoDe(tester, 'multi-puntos-eva'), '11 pts');
      expect(miTurno, findsNothing);
      expect(esperandoRonda, findsNothing);
    });

    testWidgets('Cada mapa del menú arma su propio tablero compartido', (
      tester,
    ) async {
      for (final (mapa, numeros) in [
        (mapaUno, [1, 2, 3, 4, 5, 6]),
        (mapaCuatro, numerosInicialesMapaCuatro),
      ]) {
        final partidas = ServicioPartidasFalso(
          mapa: mapa.numero,
          ronda: 1,
          dados: [3, 4],
          miTablero: numeros,
        );
        await tester.pumpWidget(const SizedBox());
        await abrirPartidaCompartida(tester, partidas);

        expect(
          textoDe(tester, 'multi-encabezado'),
          'Partida K7M2QX · Mapa ${mapa.numero}',
        );
        expect(miTurno, findsOneWidget);
        for (var indice = 0; indice < mapa.celdasIniciales.length; indice++) {
          final (fila, columna) = mapa.celdasIniciales[indice];
          expect(
            find.descendant(
              of: find.byKey(Key('cell-$fila-$columna')),
              matching: find.text('${numeros[indice]}'),
            ),
            findsOneWidget,
          );
        }
      }
    });
  });

  group('Widgets: tableros al terminar', () {
    final seccion = find.byKey(const Key('multi-tableros'));

    ServicioPartidasFalso partidaTerminada(
      Map<String, int> puntos, {
      Map<String, Object?>? tableros,
    }) =>
        ServicioPartidasFalso(
          ronda: 8,
          dados: [1, 3],
          miTablero: [1, 2, 3, 4, 5, 6],
          jugadores: [
            for (final nombre in puntos.keys) jugadorEnPartida(nombre),
          ],
          puntos: puntos,
        )..cambiarSala({
          'terminada': true,
          'ganadores': [puntos.keys.first],
          'motivoFin': 'meta',
          'tableros': ?tableros,
        });

    testWidgets(
      'Muestra el tablero de cada jugador en el orden de la clasificación',
      (tester) async {
        final partidas = partidaTerminada(
          {'ana': 14, 'luis': 27, 'eva': 9},
          tableros: {
            'ana': List.filled(49, 1),
            'luis': List.filled(49, 2),
            'eva': List.filled(49, 0),
          },
        );
        await abrirPartidaCompartida(tester, partidas);

        expect(seccion, findsOneWidget);
        expect(find.text('Tableros'), findsOneWidget);
        bool vaAntes(String primero, String segundo) {
          final a = tester.getTopLeft(find.byKey(Key('tablero-de-$primero')));
          final b = tester.getTopLeft(find.byKey(Key('tablero-de-$segundo')));
          return a.dy < b.dy || (a.dy == b.dy && a.dx < b.dx);
        }

        expect(vaAntes('luis', 'ana'), isTrue);
        expect(vaAntes('ana', 'eva'), isTrue);
        expect(textoDe(tester, 'tablero-puntos-luis'), '27 pts');
        expect(textoDe(tester, 'tablero-puntos-ana'), '14 pts');
        expect(textoDe(tester, 'tablero-puntos-eva'), '9 pts');
        expect(
          find.descendant(
            of: find.byKey(const Key('tablero-de-ana')),
            matching: find.text('ana (tú)'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('tablero-de-luis')),
            matching: find.text('2'),
          ),
          findsNWidgets(49),
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('tablero-de-eva')),
            matching: find.byType(Text),
          ),
          findsNWidgets(2),
        );
      },
    );

    testWidgets('Tocar un tablero abre el detalle con sus zonas', (
      tester,
    ) async {
      final partidas = partidaTerminada(
        {'ana': 14, 'luis': 27},
        tableros: {'ana': List.filled(49, 1), 'luis': List.filled(49, 2)},
      );
      partidas.cambiarSala({
        'zonas': {
          '3': {'luis': 2, 'ana': 4},
          '5': {'luis': 6},
        },
      });
      await abrirPartidaCompartida(tester, partidas);
      final regiones = {
        for (final zona in mapaDos.crearTablero().regiones)
          zona.id + 1: zona.tipo.nombre,
      };

      await tocar(tester, find.byKey(const Key('tablero-de-luis')));
      await tester.pumpAndSettle();

      final detalle = find.byKey(const Key('tablero-detalle'));
      expect(detalle, findsOneWidget);
      expect(
        find.descendant(of: detalle, matching: find.text('27 pts')),
        findsOneWidget,
      );
      expect(
        textoDe(tester, 'tablero-zona-3'),
        'Zona ${regiones[3]} 3 · ronda 2',
      );
      expect(
        textoDe(tester, 'tablero-zona-5'),
        'Zona ${regiones[5]} 5 · ronda 6',
      );
      expect(find.byKey(const Key('tablero-sin-zonas')), findsNothing);

      await tocar(tester, find.byKey(const Key('tablero-cerrar')));
      await tester.pumpAndSettle();
      expect(detalle, findsNothing);
    });

    testWidgets('Sin tableros del servidor no hay sección de tableros', (
      tester,
    ) async {
      final partidas = partidaTerminada({'ana': 14, 'luis': 27});
      await abrirPartidaCompartida(tester, partidas);

      expect(find.byKey(const Key('multi-fin')), findsOneWidget);
      expect(seccion, findsNothing);
      expect(find.text('Tableros'), findsNothing);
    });

    testWidgets('En 360x740 caben los tableros de 6 jugadores sin desbordar', (
      tester,
    ) async {
      const puntos = {
        'ana': 30,
        'luis': 25,
        'eva': 20,
        'mariana_de_la_cruz': 15,
        'pedro': 10,
        'sofia': 5,
      };
      final partidas = partidaTerminada(
        puntos,
        tableros: {
          for (final nombre in puntos.keys)
            nombre: List.generate(49, (indice) => indice % 7),
        },
      );
      await abrirPartidaCompartida(
        tester,
        partidas,
        tamano: const Size(360, 740),
      );

      expect(tester.takeException(), isNull);
      expect(seccion, findsOneWidget);
      final ultimo = find.byKey(const Key('tablero-de-sofia'));
      await tester.ensureVisible(ultimo);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final nombre in puntos.keys) {
        final tarjeta = tester.getRect(find.byKey(Key('tablero-de-$nombre')));
        expect(tarjeta.left, greaterThanOrEqualTo(0));
        expect(tarjeta.right, lessThanOrEqualTo(360));
      }

      await tocar(tester, ultimo);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tablero-detalle')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  pruebasDeTirarDados();
  pruebasDeUnaJugadaPorRonda();

  group('Widgets: tableros de los rivales', () {
    final panel = find.byKey(const Key('multi-rivales'));
    final hoja = find.byKey(const Key('rival-hoja'));

    List<int> tableroCon(Map<int, int> numeros) => [
      for (var indice = 0; indice < 49; indice++) numeros[indice] ?? 0,
    ];

    ServicioPartidasFalso partidaConRivales(
      Map<String, int> puntos, {
      bool conTableros = true,
    }) =>
        ServicioPartidasFalso(
          ronda: 2,
          dados: [1, 3],
          miTablero: [1, 2, 3, 4, 5, 6],
          jugadores: [
            for (final nombre in puntos.keys) jugadorEnPartida(nombre),
          ],
          puntos: puntos,
        )..cambiarSala({
          if (conTableros)
            'tableros': {
              for (final nombre in puntos.keys) nombre: tableroCon({0: 5}),
            },
        });

    Future<void> abrirRivales(WidgetTester tester) async {
      await tocar(tester, find.text('Rivales'));
      await tester.pumpAndSettle();
    }

    TableroMiniatura miniaturaDe(WidgetTester tester, String nombre) => tester
        .widget<TableroMiniatura>(find.byKey(Key('rival-tablero-$nombre')));

    testWidgets('Hay un chip con nombre y puntos por cada rival', (
      tester,
    ) async {
      final partidas = partidaConRivales({'ana': 12, 'luis': 18, 'eva': 3});
      await abrirPartidaCompartida(tester, partidas);

      expect(panel, findsOneWidget);
      expect(find.byKey(const Key('rival-luis')), findsNothing);
      await abrirRivales(tester);

      expect(textoDe(tester, 'rival-texto-luis'), 'luis · 18 pts');
      expect(textoDe(tester, 'rival-texto-eva'), 'eva · 3 pts');
      expect(find.byKey(const Key('rival-ana')), findsNothing);
      expect(find.byKey(const Key('rival-tablero-luis')), findsNothing);
    });

    testWidgets(
      'El tablero del rival cambia con la sala nueva y marca la casilla cambiada',
      (tester) async {
        final partidas = partidaConRivales({'ana': 0, 'luis': 0});
        await abrirPartidaCompartida(tester, partidas);
        await abrirRivales(tester);
        await tocar(tester, find.byKey(const Key('rival-luis')));
        await tester.pumpAndSettle();

        expect(miniaturaDe(tester, 'luis').casillas, tableroCon({0: 5}));
        expect(miniaturaDe(tester, 'luis').resaltadas, isEmpty);

        partidas.cambiarSala({
          'tableros': {
            'ana': tableroCon({0: 5}),
            'luis': tableroCon({0: 5, 10: 4}),
          },
        });
        await esperarConsulta(tester);

        expect(miniaturaDe(tester, 'luis').casillas, tableroCon({0: 5, 10: 4}));
        expect(miniaturaDe(tester, 'luis').resaltadas, {(1, 3)});
        expect(
          find.descendant(
            of: find.byKey(const Key('rival-tablero-luis')),
            matching: find.text('4'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('valid-move-marker-1-1')), findsNothing);
        expect(miTurnoSigue(tester), isTrue);
      },
    );

    testWidgets('Quien concedió o salió lo dice y su tablero se queda igual', (
      tester,
    ) async {
      final partidas = partidaConRivales({
        'ana': 0,
        'luis': 7,
        'eva': 4,
        'pedro': 2,
      });
      await abrirPartidaCompartida(tester, partidas);
      await abrirRivales(tester);
      await tocar(tester, find.byKey(const Key('rival-eva')));
      await tester.pumpAndSettle();

      partidas
        ..cambiarJugador('eva', {'concedio': true})
        ..cambiarJugador('pedro', {'conectado': false})
        ..cambiarSala({
          'jugadores': [
            for (final jugador in partidas.listaDeJugadores)
              if (jugador['nombre'] != 'luis') jugador,
          ],
          'tableros': {
            'ana': tableroCon({0: 5}),
            'luis': tableroCon({1: 2}),
            'eva': tableroCon({1: 2}),
            'pedro': tableroCon({0: 5, 1: 2}),
          },
        });
      await esperarConsulta(tester);

      expect(textoDe(tester, 'rival-texto-eva'), 'eva · Concedió');
      expect(textoDe(tester, 'rival-texto-luis'), 'luis · Salió');
      expect(textoDe(tester, 'rival-texto-pedro'), 'pedro · 2 pts');
      expect(miniaturaDe(tester, 'eva').casillas, tableroCon({0: 5}));
      expect(miniaturaDe(tester, 'eva').resaltadas, isEmpty);

      await tocar(tester, find.byKey(const Key('rival-luis')));
      await tester.pumpAndSettle();
      expect(miniaturaDe(tester, 'luis').casillas, tableroCon({0: 5}));

      await tocar(tester, find.byKey(const Key('rival-pedro')));
      await tester.pumpAndSettle();
      expect(miniaturaDe(tester, 'pedro').casillas, tableroCon({0: 5, 1: 2}));
    });

    testWidgets('Sin tableros del servidor no aparece el panel de rivales', (
      tester,
    ) async {
      final partidas = partidaConRivales({
        'ana': 0,
        'luis': 0,
      }, conTableros: false);
      await abrirPartidaCompartida(tester, partidas);

      expect(miTurnoSigue(tester), isTrue);
      expect(panel, findsNothing);
      expect(find.text('Rivales'), findsNothing);
    });

    testWidgets('En la sala de espera no aparece el panel de rivales', (
      tester,
    ) async {
      final partidas = partidaConRivales({'ana': 0, 'luis': 0})
        ..cambiarSala({'comenzada': false, 'ronda': 0, 'dados': <int>[]});
      await abrirPartidaCompartida(tester, partidas);

      expect(panel, findsNothing);
    });

    testWidgets(
      'En celular el tablero se abre en una hoja que se cierra al deslizar',
      (tester) async {
        final partidas = partidaConRivales({'ana': 0, 'luis': 9});
        await abrirPartidaCompartida(
          tester,
          partidas,
          tamano: const Size(360, 740),
        );
        await abrirRivales(tester);

        await tocar(tester, find.byKey(const Key('rival-luis')));
        await tester.pumpAndSettle();
        expect(hoja, findsOneWidget);
        expect(miniaturaDe(tester, 'luis').casillas, tableroCon({0: 5}));

        partidas.cambiarSala({
          'tableros': {
            'ana': tableroCon({0: 5}),
            'luis': tableroCon({0: 5, 48: 6}),
          },
        });
        await esperarConsulta(tester);
        expect(miniaturaDe(tester, 'luis').resaltadas, {(6, 6)});

        await tester.drag(hoja, const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(hoja, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('En 360x740 caben los chips de 6 jugadores sin desbordar', (
      tester,
    ) async {
      final partidas = partidaConRivales({
        'ana': 30,
        'luis': 25,
        'eva': 20,
        'mariana_de_la_cruz_gonzalez': 15,
        'pedro': 10,
        'sofia': 5,
      });
      await abrirPartidaCompartida(
        tester,
        partidas,
        tamano: const Size(360, 740),
      );
      await abrirRivales(tester);

      expect(tester.takeException(), isNull);
      final chip = find.byKey(const Key('rival-mariana_de_la_cruz_gonzalez'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      expect(tester.getRect(chip).right, lessThanOrEqualTo(360));
      expect(find.byKey(const Key('rival-sofia')), findsOneWidget);

      await tocar(tester, chip);
      await tester.pumpAndSettle();
      expect(hoja, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

bool miTurnoSigue(WidgetTester tester) =>
    find.byKey(const Key('multi-tu-turno')).evaluate().isNotEmpty;

void pruebasDeTirarDados() {
  group('Widgets: tirar los dados en multijugador', () {
    final tirar = find.byKey(const Key('multi-tirar-dados'));
    final estado = find.byKey(const Key('dados-estado'));

    ServicioPartidasFalso rondaUno({bool yaJugo = false}) =>
        ServicioPartidasFalso(
          ronda: 1,
          dados: [1, 3],
          miTablero: [1, 2, 3, 4, 5, 6],
          jugadores: [
            jugadorEnPartida('ana', jugoRonda: yaJugo),
            jugadorEnPartida('luis'),
          ],
        );

    void comprobarVisibleSinScroll(WidgetTester tester, Size pantalla) {
      expect(tirar, findsOneWidget);
      final rect = tester.getRect(tirar);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(pantalla.height));
      expect(rect.height, greaterThanOrEqualTo(48));
    }

    testWidgets('A 360x740 el botón de tirar se ve sin hacer scroll', (
      tester,
    ) async {
      await abrirPartidaCompartida(
        tester,
        rondaUno(),
        tamano: const Size(360, 740),
      );

      expect(
        tester.getRect(find.textContaining('Dado 2:')).bottom,
        lessThanOrEqualTo(740),
      );
      comprobarVisibleSinScroll(tester, const Size(360, 740));
      expect(textoDe(tester, 'dados-estado'), 'Tu turno: tira los dados');
      expect(tester.takeException(), isNull);
    });

    testWidgets('A 1200x1000 el botón de tirar se ve sin hacer scroll', (
      tester,
    ) async {
      await abrirPartidaCompartida(
        tester,
        rondaUno(),
        tamano: const Size(1200, 1000),
      );

      comprobarVisibleSinScroll(tester, const Size(1200, 1000));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Antes de tirar los dados del servidor están ocultos', (
      tester,
    ) async {
      await abrirPartidaCompartida(tester, rondaUno());

      expect(find.text('Dado 1: ?'), findsOneWidget);
      expect(find.text('Dado 2: ?'), findsOneWidget);
      expect(find.byKey(const Key('die-face-1')), findsNothing);
      expect(find.byKey(const Key('die-face-3')), findsNothing);
      expect(find.byKey(const Key('anchor-option-1')), findsNothing);
      expect(find.byKey(const Key('valid-move-marker-1-4')), findsNothing);
    });

    testWidgets(
      'Al tirar se ven los dados del servidor y se habilitan las opciones',
      (tester) async {
        final partidas = rondaUno();
        await abrirPartidaCompartida(tester, partidas);

        await tester.tap(tirar);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          tester.widget<FilledButton>(tirar).onPressed,
          isNull,
          reason: 'mientras anima no se puede volver a tirar',
        );
        expect(find.byKey(const Key('anchor-option-1')), findsNothing);
        await tester.pumpAndSettle();

        expect(tirar, findsNothing);
        expect(find.text('Dado 1: 1'), findsOneWidget);
        expect(find.text('Dado 2: 3'), findsOneWidget);
        expect(textoDe(tester, 'dados-estado'), 'Elige un número');
        expect(
          tester
              .widget<OutlinedButton>(find.byKey(const Key('anchor-option-1')))
              .onPressed,
          isNotNull,
        );

        await mover(tester, 1, 1, 4);
        expect(partidas.turnosAvisados, hasLength(1));
        expect(
          textoDe(tester, 'dados-estado'),
          'Ya jugaste. Esperando a: luis',
        );
        expect(tirar, findsNothing);

        partidas.nuevaRonda(2, [3, 6]);
        await esperarConsulta(tester);
        expect(tirar, findsOneWidget);
        expect(find.text('Dado 1: ?'), findsOneWidget);
      },
    );

    testWidgets('Si ya jugó la ronda no aparece el botón de tirar', (
      tester,
    ) async {
      await abrirPartidaCompartida(tester, rondaUno(yaJugo: true));

      expect(tirar, findsNothing);
      expect(find.text('Dado 1: 1'), findsOneWidget);
      expect(textoDe(tester, 'dados-estado'), 'Ya jugaste. Esperando a: luis');
    });

    testWidgets('Al terminar la partida no aparece el botón de tirar', (
      tester,
    ) async {
      final partidas = rondaUno()
        ..cambiarSala({
          'terminada': true,
          'ganadores': ['luis'],
          'motivoFin': 'meta',
        });
      await abrirPartidaCompartida(tester, partidas);

      expect(tirar, findsNothing);
      expect(estado, findsNothing);
    });

    testWidgets('Si concedió no aparece el botón de tirar', (tester) async {
      final partidas = rondaUno()..cambiarJugador('ana', {'concedio': true});
      await abrirPartidaCompartida(tester, partidas);

      expect(tirar, findsNothing);
    });

    testWidgets('El juego individual sigue lanzando los dados él mismo', (
      tester,
    ) async {
      usarTamanoDePantalla(tester, const Size(360, 740));
      await tester.pumpWidget(
        MaterialApp(home: TableroPage(partida: partidaEnJuegoMapaCuatro())),
      );
      await tester.pumpAndSettle();

      expect(tirar, findsNothing);
      expect(estado, findsNothing);
      await tocar(tester, find.byKey(const Key('roll-dice-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('anchor-options-panel')), findsOneWidget);
    });
  });
}

void pruebasDeUnaJugadaPorRonda() {
  group('Widgets: una sola jugada por ronda', () {
    final tirar = find.byKey(const Key('multi-tirar-dados'));
    final destinosIluminados = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          ((widget.key! as ValueKey<String>).value.startsWith('valid-move-') ||
              (widget.key! as ValueKey<String>).value.startsWith(
                'other-move-',
              )),
    );

    testWidgets('Al tirar se iluminan los destinos sin elegir antes', (
      tester,
    ) async {
      final partidas = ServicioPartidasFalso(
        ronda: 1,
        dados: [1, 3],
        miTablero: [1, 2, 3, 4, 5, 6],
      );
      await abrirPartidaCompartida(tester, partidas);
      expect(destinosIluminados, findsNothing);

      await tirarDados(tester);

      expect(find.byKey(const Key('valid-move-cell-1-4')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('cell-1-4')));
      expect(partidas.turnosAvisados, hasLength(1));
      expect(destinosIluminados, findsNothing);
    });

    ServicioPartidasFalso rondaUno({List<Map<String, Object?>>? jugadores}) =>
        ServicioPartidasFalso(
          ronda: 1,
          dados: [1, 3],
          miTablero: [1, 2, 3, 4, 5, 6],
          jugadores: jugadores,
        );

    void comprobarBloqueado(WidgetTester tester) {
      for (final celda
          in find
              .byWidgetPredicate(
                (widget) =>
                    widget is InkWell &&
                    widget.key is ValueKey<String> &&
                    (widget.key! as ValueKey<String>).value.startsWith('cell-'),
              )
              .evaluate()) {
        expect(
          (celda.widget as InkWell).onTap,
          isNull,
          reason: '${celda.widget.key} no debe responder',
        );
      }
      expect(destinosIluminados, findsNothing);
      expect(find.byKey(const Key('skip-turn-button')), findsNothing);
      expect(tirar, findsNothing);
    }

    testWidgets('Después de colocar, tocar otra celda no hace nada', (
      tester,
    ) async {
      final partidas = rondaUno();
      await abrirPartidaCompartida(tester, partidas);
      await tirarDados(tester);

      await mover(tester, 1, 1, 4);
      comprobarBloqueado(tester);
      final numeros = find.byType(TextoCelda).evaluate().length;

      for (final celda in ['cell-1-5', 'cell-2-4', 'cell-7-7']) {
        await tester.tap(find.byKey(Key(celda)), warnIfMissed: false);
      }
      await tester.pumpAndSettle();
      expect(find.byType(TextoCelda), findsNWidgets(numeros));
      expect(partidas.turnosAvisados, hasLength(1));
    });

    testWidgets('Saltar turno bloquea el tablero igual que colocar', (
      tester,
    ) async {
      final partidas = ServicioPartidasFalso(mapa: 1, ronda: 1, dados: [2, 3]);
      await abrirPartidaCompartida(
        tester,
        partidas,
        partida: tableroDelMapaUnoConUnaCeldaLibre(),
      );
      await tirarDados(tester);

      await tocar(tester, find.byKey(const Key('skip-turn-button')));

      comprobarBloqueado(tester);
      expect(partidas.turnosAvisados, hasLength(1));
    });

    testWidgets(
      'Con una respuesta vieja del servidor en la misma ronda sigue bloqueado',
      (tester) async {
        final partidas = rondaUno()..servidorRecuerdaMiTurno = false;
        await abrirPartidaCompartida(tester, partidas);
        await tirarDados(tester);

        await mover(tester, 1, 1, 4);
        await esperarConsulta(tester);
        await esperarConsulta(tester);

        comprobarBloqueado(tester);
        expect(partidas.turnosAvisados, hasLength(1));
      },
    );

    testWidgets('Si el aviso falla sigue bloqueado y se reintenta', (
      tester,
    ) async {
      final partidas = rondaUno()
        ..errorAlAvisar = const ErrorAutenticacion(
          'No se pudo conectar con el servidor.',
        );
      await abrirPartidaCompartida(tester, partidas);
      await tirarDados(tester);

      await mover(tester, 1, 1, 4);
      comprobarBloqueado(tester);
      await esperarConsulta(tester);
      await esperarConsulta(tester);

      expect(partidas.turnosAvisados.length, greaterThan(1));
      comprobarBloqueado(tester);

      partidas.errorAlAvisar = null;
      await esperarConsulta(tester);
      await esperarConsulta(tester);
      comprobarBloqueado(tester);
    });

    testWidgets('Una sala vieja de la ronda anterior no desbloquea', (
      tester,
    ) async {
      final partidas = rondaUno();
      await abrirPartidaCompartida(tester, partidas);
      await tirarDados(tester);
      await mover(tester, 1, 1, 4);
      partidas.nuevaRonda(2, [3, 6]);
      await esperarConsulta(tester);
      await tirarDados(tester);
      await mover(tester, 6, 7, 4);

      partidas.nuevaRonda(1, [1, 3]);
      await esperarConsulta(tester);

      comprobarBloqueado(tester);
      expect(partidas.turnosAvisados, hasLength(2));
    });

    testWidgets(
      'Al avanzar la ronda se desbloquea y vuelve el botón de tirar',
      (tester) async {
        final partidas = rondaUno();
        await abrirPartidaCompartida(tester, partidas);
        await tirarDados(tester);
        await mover(tester, 1, 1, 4);
        comprobarBloqueado(tester);

        partidas.nuevaRonda(2, [3, 6]);
        await esperarConsulta(tester);

        expect(tirar, findsOneWidget);
        await tirarDados(tester);
        expect(
          tester
              .widget<OutlinedButton>(find.byKey(const Key('anchor-option-3')))
              .onPressed,
          isNotNull,
        );
        await elegirAncla(tester, 3);
        expect(destinosIluminados, findsWidgets);
      },
    );

    testWidgets('El aviso dice a quién se espera y cuántos han jugado', (
      tester,
    ) async {
      final partidas = rondaUno(
        jugadores: [
          jugadorEnPartida('ana'),
          jugadorEnPartida('luis', jugoRonda: true),
          jugadorEnPartida('eva'),
          jugadorEnPartida('mario'),
          {...jugadorEnPartida('pedro'), 'conectado': false},
          jugadorEnPartida('sofia', concedio: true),
        ],
      );
      await abrirPartidaCompartida(tester, partidas);
      await tirarDados(tester);

      await mover(tester, 1, 1, 4);

      expect(
        textoDe(tester, 'dados-estado'),
        'Ya jugaste. Esperando a: eva, mario',
      );
      expect(textoDe(tester, 'dados-ayuda'), '2 de 4 han jugado');

      partidas.cambiarJugador('eva', {'jugoRonda': true});
      await esperarConsulta(tester);
      expect(textoDe(tester, 'dados-estado'), 'Ya jugaste. Esperando a: mario');
      expect(textoDe(tester, 'dados-ayuda'), '3 de 4 han jugado');
    });

    testWidgets('En 360x740 el aviso de espera cabe sin desbordar', (
      tester,
    ) async {
      final partidas = rondaUno(
        jugadores: [
          jugadorEnPartida('ana'),
          jugadorEnPartida('luis'),
          jugadorEnPartida('eva'),
          jugadorEnPartida('mariana_de_la_cruz_gonzalez'),
          jugadorEnPartida('pedro'),
          jugadorEnPartida('sofia'),
        ],
      );
      await abrirPartidaCompartida(
        tester,
        partidas,
        tamano: const Size(360, 740),
      );
      await tirarDados(tester);
      await elegirAncla(tester, 1);
      await tocarDestino(tester, 1, 4);

      expect(tester.takeException(), isNull);
      final estado = find.byKey(const Key('dados-estado'));
      await tester.ensureVisible(estado);
      await tester.pumpAndSettle();
      expect(tester.getRect(estado).right, lessThanOrEqualTo(360));
      expect(textoDe(tester, 'dados-ayuda'), '1 de 6 han jugado');
      expect(tester.takeException(), isNull);
    });
  });
}
