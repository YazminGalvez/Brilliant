import 'dart:math';

import 'package:flutter/material.dart';
import 'package:juego_brilliant/mapa.dart';
import 'package:juego_brilliant/zona.dart';
import 'package:frontend/main.dart';
import 'package:frontend/partida_compartida.dart';

class CuadriculaTablero extends StatelessWidget {
  const CuadriculaTablero({required this.celda, super.key});

  final Widget Function(int fila, int columna) celda;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: 49,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
        ),
        itemBuilder: (context, indice) => celda(indice ~/ 7, indice % 7),
      ),
    );
  }
}

class CeldaTablero extends StatelessWidget {
  const CeldaTablero({
    required this.fondo,
    this.borde = bordeNormal,
    this.grosorBorde = grosorNormal,
    this.margen = 2,
    this.claveToque,
    this.claveCaja,
    this.alTocar,
    this.child,
    super.key,
  });

  static const bordeNormal = Color(0x663D5147);
  static const grosorNormal = 0.7;

  final Color fondo;
  final Color borde;
  final double grosorBorde;
  final double margen;
  final Key? claveToque;
  final Key? claveCaja;
  final VoidCallback? alTocar;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(margen),
      child: Material(
        color: fondo,
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: claveToque,
          onTap: alTocar,
          child: AnimatedContainer(
            key: claveCaja,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              border: Border.all(color: borde, width: grosorBorde),
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

class TextoCelda extends StatelessWidget {
  const TextoCelda({required this.valor, this.ajustar = false, super.key});

  final int valor;
  final bool ajustar;

  @override
  Widget build(BuildContext context) {
    final texto = Text(
      '$valor',
      style: const TextStyle(
        color: Color(0xFF26332D),
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    );
    return ajustar ? FittedBox(child: texto) : texto;
  }
}

class TableroMiniatura extends StatelessWidget {
  const TableroMiniatura({
    required this.mapa,
    required this.casillas,
    this.resaltadas = const {},
    super.key,
  });

  final Mapa mapa;
  final List<int> casillas;
  final Set<(int, int)> resaltadas;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CuadriculaTablero(
        celda: (fila, columna) {
          final valor = casillas[fila * 7 + columna];
          final resaltada = resaltadas.contains((fila, columna));
          return CeldaTablero(
            fondo: colorDeZona(mapa.colorEn(fila, columna)),
            borde: resaltada
                ? const Color(0xFF16A34A)
                : CeldaTablero.bordeNormal,
            grosorBorde: resaltada ? 2 : CeldaTablero.grosorNormal,
            margen: 1,
            child: valor == 0
                ? null
                : Padding(
                    padding: const EdgeInsets.all(2),
                    child: TextoCelda(valor: valor, ajustar: true),
                  ),
          );
        },
      ),
    );
  }
}

class SeccionTableros extends StatelessWidget {
  const SeccionTableros({required this.compartida, super.key});

  final PartidaCompartida compartida;

  @override
  Widget build(BuildContext context) {
    final sala = compartida.sala;
    final mapa = mapaDeLaSala(sala);
    final jugadores = [
      for (final entrada in compartida.clasificacion)
        if (sala.tableros.containsKey(entrada.key)) entrada,
    ];
    if (mapa == null || jugadores.isEmpty) return const SizedBox.shrink();

    return Column(
      key: const Key('multi-tableros'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text('Tableros', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, restricciones) {
            const separacion = 12.0;
            final columnas = max(2, restricciones.maxWidth ~/ 170);
            final ancho =
                (restricciones.maxWidth - separacion * (columnas - 1)) /
                columnas;
            return Wrap(
              spacing: separacion,
              runSpacing: separacion,
              children: [
                for (final MapEntry(key: nombre, value: puntos) in jugadores)
                  SizedBox(
                    width: ancho,
                    child: _TarjetaTablero(
                      mapa: mapa,
                      nombre: nombre,
                      puntos: puntos,
                      esYo: nombre == compartida.miNombre,
                      casillas: sala.tableros[nombre]!,
                      zonas: {
                        for (final MapEntry(key: zona, value: rondas)
                            in sala.zonas.entries)
                          if (rondas[nombre] case final ronda?) zona: ronda,
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _TarjetaTablero extends StatelessWidget {
  const _TarjetaTablero({
    required this.mapa,
    required this.nombre,
    required this.puntos,
    required this.esYo,
    required this.casillas,
    required this.zonas,
  });

  final Mapa mapa;
  final String nombre;
  final int puntos;
  final bool esYo;
  final List<int> casillas;
  final Map<int, int> zonas;

  String get _titulo => esYo ? '$nombre (tú)' : nombre;

  void _mostrarDetalle(BuildContext context) {
    final regiones = {
      for (final zona in mapa.crearTablero().regiones) zona.id + 1: zona,
    };
    final completadas = [
      for (final MapEntry(key: numero, value: ronda) in zonas.entries)
        if (regiones[numero] case final zona?) (numero, zona, ronda),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final resaltadas = {
      for (final (_, Zona zona, _) in completadas)
        for (final coordenada in zona.coordenadas)
          (coordenada.fila, coordenada.columna),
    };

    showDialog<void>(
      context: context,
      builder: (contexto) => AlertDialog(
        key: const Key('tablero-detalle'),
        title: Text(_titulo, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TableroMiniatura(
                  mapa: mapa,
                  casillas: casillas,
                  resaltadas: resaltadas,
                ),
                const SizedBox(height: 12),
                Text(
                  '$puntos pts',
                  style: Theme.of(contexto).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Zonas completadas',
                  style: Theme.of(contexto).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                if (completadas.isEmpty)
                  const Text(
                    'Ninguna zona completada.',
                    key: Key('tablero-sin-zonas'),
                  ),
                for (final (numero, zona, ronda) in completadas)
                  Text(
                    'Zona ${zona.tipo.nombre} $numero · ronda $ronda',
                    key: Key('tablero-zona-$numero'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('tablero-cerrar'),
            onPressed: () => Navigator.of(contexto).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('tablero-de-$nombre'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => _mostrarDetalle(context),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TableroMiniatura(mapa: mapa, casillas: casillas),
            const SizedBox(height: 4),
            Text(
              _titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: esYo ? FontWeight.w700 : null),
            ),
            Text(
              '$puntos pts',
              key: Key('tablero-puntos-$nombre'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
