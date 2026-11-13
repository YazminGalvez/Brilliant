import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/partida_compartida.dart';
import 'package:frontend/partidas.dart';
import 'package:frontend/reloj_turno.dart';

import '../helpers.dart';
import '../partidas_de_prueba.dart';

Map<String, Object?> jugadorConReloj(String nombre) => {
  'nombre': nombre,
  'listo': true,
  'tableroListo': true,
  'conectado': true,
  'concedio': false,
  'jugoRonda': false,
  'tiemposAgotados': 0,
};

class ServidorConReloj extends ServicioPartidas {
  ServidorConReloj({int segundosTurno = 60, int? segundosRestantes = 42})
    : datos = salaJson(
        comenzada: true,
        ronda: 1,
        cambios: {
          'dados': [1, 3],
          'miTablero': [1, 2, 3, 4, 5, 6],
          'jugadores': [jugadorConReloj('ana'), jugadorConReloj('luis')],
          'segundosTurno': segundosTurno,
          'segundosRestantes': segundosRestantes,
        },
      ),
      super(AutenticacionFalsa('ana'));

  Map<String, Object?> datos;
  var consultas = 0;

  SalaPartida get sala => SalaPartida.desdeJson(datos);

  void cambiar(Map<String, Object?> cambios) => datos = {...datos, ...cambios};

  void cambiarAna(Map<String, Object?> cambios) => cambiar({
    'jugadores': [
      for (final jugador
          in (datos['jugadores']! as List<Object?>)
              .cast<Map<String, Object?>>())
        jugador['nombre'] == 'ana' ? {...jugador, ...cambios} : jugador,
    ],
  });

  @override
  Future<SalaPartida> consultar(String codigo) async {
    consultas++;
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
    cambiarAna({'jugoRonda': true});
    return sala;
  }

  @override
  Future<SalaPartida> conceder(String codigo) async {
    cambiarAna({'concedio': true});
    return sala;
  }

  @override
  Future<void> salir(String codigo) async {}
}

class AvisoContado extends AvisoSonoro {
  var veces = 0;

  @override
  void tiempoPorAcabar() => veces++;
}

Future<PartidaCompartida> abrirConReloj(
  WidgetTester tester,
  ServidorConReloj servidor, {
  Duration intervalo = const Duration(minutes: 5),
  AvisoSonoro avisoSonoro = const AvisoSonoro(),
  Size tamano = const Size(1000, 2400),
  double escalaTexto = 1,
}) async {
  usarTamanoDePantalla(tester, tamano);
  final compartida = PartidaCompartida(
    partidas: servidor,
    salaInicial: servidor.sala,
    intervalo: intervalo,
    avisoSonoro: avisoSonoro,
  );
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(escalaTexto)),
        child: child!,
      ),
      home: TableroPage(compartida: compartida),
    ),
  );
  await tester.pump();
  return compartida;
}

String textoDelReloj(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('reloj-texto'))).data!;

Color? colorDelReloj(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('reloj-texto'))).style?.color;

Future<void> pasar(WidgetTester tester, int segundos) async {
  for (var vuelta = 0; vuelta < segundos; vuelta++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

Future<void> tirarLosDados(WidgetTester tester) async {
  await tocar(tester, find.byKey(const Key('multi-tirar-dados')));
}

bool celdaResponde(WidgetTester tester, String clave) =>
    tester.widget<InkWell>(find.byKey(Key(clave))).onTap != null;

void main() {
  const rojo = Color(0xFFB91C1C);
  final reloj = find.byKey(const Key('reloj-turno'));
  final relojAgotado = find.byKey(const Key('reloj-agotado'));
  final avisoDeSalto = find.byKey(const Key('aviso-salto-por-tiempo'));

  group('Widgets: reloj del turno', () {
    testWidgets('Sin tiempo por turno no aparece el reloj', (tester) async {
      final compartida = await abrirConReloj(
        tester,
        ServidorConReloj(segundosTurno: 0, segundosRestantes: null),
      );

      expect(reloj, findsNothing);
      expect(find.byKey(const Key('reloj-ronda')), findsNothing);
      expect(compartida.relojCorriendo, isFalse);
      expect(compartida.reloj.value, isNull);
    });

    testWidgets('El reloj baja un segundo cada segundo', (tester) async {
      await abrirConReloj(tester, ServidorConReloj());

      expect(reloj, findsOneWidget);
      expect(textoDelReloj(tester), 'Tiempo: 0:42');

      await pasar(tester, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:41');

      await pasar(tester, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:40');
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const Key('reloj-barra')),
            )
            .value,
        closeTo(40 / 60, 0.001),
      );
    });

    testWidgets('Una respuesta nueva del servidor recalibra el reloj', (
      tester,
    ) async {
      final servidor = ServidorConReloj();
      await abrirConReloj(
        tester,
        servidor,
        intervalo: const Duration(seconds: 2),
      );

      await pasar(tester, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:41');

      servidor.cambiar({'segundosRestantes': 30});
      await pasar(tester, 1);

      expect(servidor.consultas, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:30');

      await pasar(tester, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:29');
      expect(servidor.consultas, 1);
    });

    testWidgets('A los 10 s el reloj se pone rojo y avisa una sola vez', (
      tester,
    ) async {
      final aviso = AvisoContado();
      await abrirConReloj(
        tester,
        ServidorConReloj(segundosRestantes: 12),
        avisoSonoro: aviso,
      );

      await pasar(tester, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:11');
      expect(colorDelReloj(tester), isNot(rojo));
      expect(aviso.veces, 0);

      await pasar(tester, 1);
      expect(textoDelReloj(tester), 'Tiempo: 0:10');
      expect(colorDelReloj(tester), rojo);
      expect(aviso.veces, 1);

      await pasar(tester, 3);
      expect(textoDelReloj(tester), 'Tiempo: 0:07');
      expect(aviso.veces, 1);
    });

    testWidgets('En 0 se bloquea el tablero y se dice que se saltó el turno', (
      tester,
    ) async {
      final compartida = await abrirConReloj(
        tester,
        ServidorConReloj(segundosRestantes: 5),
      );
      await tirarLosDados(tester);
      expect(celdaResponde(tester, 'cell-1-4'), isTrue);

      await pasar(tester, 5);

      expect(relojAgotado, findsOneWidget);
      expect(
        find.descendant(
          of: relojAgotado,
          matching: find.text('Se acabó el tiempo. Se saltó tu turno'),
        ),
        findsOneWidget,
      );
      expect(reloj, findsNothing);
      expect(compartida.seAcaboMiTiempo, isTrue);
      expect(compartida.puedoColocar, isFalse);
      expect(compartida.relojCorriendo, isFalse);
      expect(celdaResponde(tester, 'cell-1-4'), isFalse);
      expect(find.byKey(const Key('valid-move-cell-1-4')), findsNothing);

      await pasar(tester, 3);
      expect(relojAgotado, findsOneWidget);
    });

    testWidgets('La ronda nueva quita el bloqueo y deja tirar otra vez', (
      tester,
    ) async {
      final servidor = ServidorConReloj(segundosRestantes: 1);
      await abrirConReloj(
        tester,
        servidor,
        intervalo: const Duration(seconds: 2),
      );
      await tirarLosDados(tester);
      servidor.cambiar({'segundosRestantes': 0});
      await pasar(tester, 2);
      expect(relojAgotado, findsOneWidget);

      servidor
        ..cambiar({
          'ronda': 2,
          'dados': [4, 4],
          'segundosRestantes': 60,
        })
        ..cambiarAna({'tiemposAgotados': 1});
      await pasar(tester, 2);
      await tester.pumpAndSettle();

      expect(relojAgotado, findsNothing);
      expect(textoDelReloj(tester), startsWith('Tiempo: 0:'));
      expect(find.byKey(const Key('multi-tirar-dados')), findsOneWidget);
      await tirarLosDados(tester);
      expect(find.text('Dado 1: 4'), findsOneWidget);
    });

    testWidgets('El salto por tiempo agotado se avisa una sola vez', (
      tester,
    ) async {
      final servidor = ServidorConReloj();
      await abrirConReloj(
        tester,
        servidor,
        intervalo: const Duration(seconds: 2),
      );

      servidor
        ..cambiar({'ronda': 2, 'segundosRestantes': 60})
        ..cambiarAna({'tiemposAgotados': 1});
      await pasar(tester, 2);
      await tester.pump(const Duration(milliseconds: 500));

      expect(avisoDeSalto, findsOneWidget);
      expect(
        find.descendant(
          of: avisoDeSalto,
          matching: find.text('Se acabó el tiempo. Se saltó tu turno'),
        ),
        findsOneWidget,
      );

      await pasar(tester, 8);
      await tester.pumpAndSettle();
      expect(avisoDeSalto, findsNothing);
      expect(servidor.consultas, greaterThan(2));
    });

    testWidgets('Al abrir no se avisa un salto de una ronda anterior', (
      tester,
    ) async {
      final servidor = ServidorConReloj()..cambiarAna({'tiemposAgotados': 2});
      await abrirConReloj(
        tester,
        servidor,
        intervalo: const Duration(seconds: 2),
      );

      await pasar(tester, 4);
      await tester.pump(const Duration(milliseconds: 500));

      expect(avisoDeSalto, findsNothing);
    });

    testWidgets('Si ya jugué se muestra Esperando a los demás con el tiempo', (
      tester,
    ) async {
      await abrirConReloj(tester, ServidorConReloj());
      await tirarLosDados(tester);

      await tocar(tester, find.byKey(const Key('cell-1-4')));

      expect(reloj, findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('reloj-ronda'))).data,
        matches(RegExp(r'^Esperando a los demás · quedan 0:\d\d$')),
      );
    });

    testWidgets('Al terminar la partida el reloj se detiene y desaparece', (
      tester,
    ) async {
      final servidor = ServidorConReloj();
      final compartida = await abrirConReloj(
        tester,
        servidor,
        intervalo: const Duration(seconds: 2),
      );

      servidor.cambiar({'terminada': true, 'motivoFin': 'meta'});
      await pasar(tester, 2);

      expect(reloj, findsNothing);
      expect(compartida.relojCorriendo, isFalse);
      expect(compartida.reloj.value, isNull);
    });

    testWidgets('Al conceder el reloj se detiene y desaparece', (tester) async {
      final compartida = await abrirConReloj(tester, ServidorConReloj());

      await compartida.conceder();
      await tester.pump();

      expect(reloj, findsNothing);
      expect(compartida.relojCorriendo, isFalse);
    });

    testWidgets('Al cerrar el tablero se cancela el temporizador', (
      tester,
    ) async {
      final compartida = await abrirConReloj(tester, ServidorConReloj());
      expect(compartida.relojCorriendo, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(compartida.relojCorriendo, isFalse);
      expect(compartida.activa, isFalse);
    });

    testWidgets('En 360x740 con texto al 130% el reloj no se desborda', (
      tester,
    ) async {
      await abrirConReloj(
        tester,
        ServidorConReloj(segundosRestantes: 3),
        tamano: const Size(360, 740),
        escalaTexto: 1.3,
      );
      expect(reloj, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tirarLosDados(tester);
      await pasar(tester, 3);

      expect(relojAgotado, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
