import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:juego_brilliant/color_zona.dart';
import 'package:juego_brilliant/partida.dart';

import '../helpers.dart';

Set<(int, int)> casillasMarcadas(String prefijo) => {
  for (var fila = 1; fila <= 7; fila++)
    for (var columna = 1; columna <= 7; columna++)
      if (find.byKey(Key('$prefijo-$fila-$columna')).evaluate().isNotEmpty)
        (fila, columna),
};

Set<(int, int)> destinosDe(Partida partida, int ancla) {
  final opcion = partida.opcionesAncla.firstWhere(
    (opcion) => opcion.ancla == ancla,
  );
  return {
    for (final destino in partida.destinosValidos(opcion))
      (destino.fila + 1, destino.columna + 1),
  };
}

double contraste(Color uno, Color otro) {
  final claro = uno.computeLuminance();
  final oscuro = otro.computeLuminance();
  final (mayor, menor) = claro > oscuro ? (claro, oscuro) : (oscuro, claro);
  return (mayor + 0.05) / (menor + 0.05);
}

void main() {
  group('Widgets: destinos iluminados', () {
    testWidgets(
      'Con una sola opción se elige sola y se iluminan sus casillas',
      (tester) async {
        final partida = partidaEnJuego();
        await abrirPartida(tester, partida, random: DadosFijos([4, 4]));

        await lanzarDados(tester);

        final esperadas = destinosDe(partida, 4);
        expect(esperadas, isNotEmpty);
        expect(casillasMarcadas('valid-move-cell'), esperadas);
        expect(casillasMarcadas('other-move-cell'), isEmpty);
        expect(find.byKey(const Key('elige-numero')), findsNothing);
      },
    );

    testWidgets(
      'Con dos opciones se ilumina la elegida, la otra queda tenue y al cambiar se mueve',
      (tester) async {
        final partida = partidaEnJuego();
        await abrirPartida(tester, partida, random: DadosFijos([1, 2]));

        await lanzarDados(tester);

        final deLaUno = destinosDe(partida, 1);
        final deLaDos = destinosDe(partida, 2);
        expect(deLaDos.difference(deLaUno), isNotEmpty);
        expect(find.byKey(const Key('elige-numero')), findsOneWidget);
        expect(find.text('Elige qué número colocar'), findsOneWidget);
        expect(casillasMarcadas('valid-move-cell'), deLaUno);
        expect(
          casillasMarcadas('other-move-cell'),
          deLaDos.difference(deLaUno),
        );

        await elegirAncla(tester, 2);

        expect(casillasMarcadas('valid-move-cell'), deLaDos);
        expect(
          casillasMarcadas('other-move-cell'),
          deLaUno.difference(deLaDos),
        );
      },
    );

    testWidgets('Sin jugadas posibles avisa y resalta el botón de saltar', (
      tester,
    ) async {
      List<int>? sinJugadas;
      for (var primero = 1; primero <= 6 && sinJugadas == null; primero++) {
        for (var segundo = primero; segundo <= 6; segundo++) {
          final prueba = partidaCasiTerminada()
            ..registrarTirada([primero, segundo]);
          if (!prueba.hayMovimientosPosibles) {
            sinJugadas = [primero, segundo];
            break;
          }
        }
      }
      expect(sinJugadas, isNotNull);
      await abrirPartida(
        tester,
        partidaCasiTerminada(),
        random: DadosFijos(sinJugadas!),
      );

      await lanzarDados(tester);

      expect(find.text('No hay dónde colocar: salta el turno'), findsOneWidget);
      final saltar = find.byKey(const Key('skip-turn-button'));
      expect(
        find.descendant(of: saltar, matching: find.byIcon(Icons.skip_next)),
        findsOneWidget,
      );
      expect(tester.getSize(saltar).height, greaterThanOrEqualTo(48));
      expect(casillasMarcadas('valid-move-cell'), isEmpty);
    });

    testWidgets('Tocar una casilla iluminada coloca el número', (tester) async {
      final partida = partidaEnJuego();
      await abrirPartida(tester, partida, random: DadosFijos([1, 2]));
      await lanzarDados(tester);

      await tocarDestino(tester, 1, 2);

      expect(partida.tablero.obtenerCelda(0, 1).valor, 2);
      expect(casillasMarcadas('valid-move-cell'), isEmpty);
    });

    testWidgets('Una casilla no iluminada no responde al toque', (
      tester,
    ) async {
      final partida = partidaEnJuego();
      await abrirPartida(tester, partida, random: DadosFijos([1, 2]));
      await lanzarDados(tester);

      expect(casillasMarcadas('valid-move-cell').contains((7, 7)), isFalse);
      expect(
        tester.widget<InkWell>(find.byKey(const Key('cell-7-7'))).onTap,
        isNull,
      );
      await tocarDestino(tester, 7, 7);
      expect(partida.historialMovimientos.movimientos, isEmpty);
    });

    testWidgets('Antes de lanzar no se ilumina nada', (tester) async {
      await abrirPartida(tester, partidaEnJuego(), random: DadosFijos([1, 2]));

      expect(casillasMarcadas('valid-move-cell'), isEmpty);
      expect(casillasMarcadas('other-move-cell'), isEmpty);
    });

    testWidgets('Con el texto al 130% en 360x740 no se desborda', (
      tester,
    ) async {
      usarTamanoDePantalla(tester, const Size(360, 740));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: TableroPage(
            partida: partidaEnJuego(),
            random: DadosFijos([1, 2]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await lanzarDados(tester);
      await tester.ensureVisible(find.byKey(const Key('elige-numero')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(casillasMarcadas('valid-move-cell'), isNotEmpty);
    });

    test('El verde de los destinos contrasta al menos 3 a 1 con cada zona', () {
      for (final zona in ColorZona.values) {
        expect(
          contraste(colorDestino, colorDeZona(zona)),
          greaterThanOrEqualTo(3),
          reason: zona.name,
        );
      }
    });
  });
}
