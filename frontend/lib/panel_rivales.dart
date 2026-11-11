import 'package:flutter/material.dart';
import 'package:frontend/partida_compartida.dart';
import 'package:frontend/partidas.dart';
import 'package:frontend/tablero_miniatura.dart';

class PanelRivales extends StatefulWidget {
  const PanelRivales({required this.compartida, super.key});

  static const anchoParaMostrarDentro = 600.0;

  final PartidaCompartida compartida;

  @override
  State<PanelRivales> createState() => _PanelRivalesState();
}

class _PanelRivalesState extends State<PanelRivales> {
  final _tableros = <String, List<int>>{};
  final _cambiadas = <String, Set<(int, int)>>{};
  final _cambios = ValueNotifier(0);
  SalaPartida? _salaVista;
  String? _elegido;

  @override
  void initState() {
    super.initState();
    _leerSala();
    widget.compartida.addListener(_alCambiarSala);
  }

  @override
  void dispose() {
    widget.compartida.removeListener(_alCambiarSala);
    _cambios.dispose();
    super.dispose();
  }

  void _alCambiarSala() {
    if (identical(widget.compartida.sala, _salaVista)) return;
    setState(_leerSala);
    _cambios.value++;
  }

  void _leerSala() {
    final sala = _salaVista = widget.compartida.sala;
    for (final nombre in _rivales) {
      final nuevo = sala.tableros[nombre];
      final anterior = _tableros[nombre];
      if (nuevo == null || (anterior != null && _estadoDe(nombre) != null)) {
        continue;
      }
      if (anterior != null) {
        final distintas = {
          for (var indice = 0; indice < 49; indice++)
            if (anterior[indice] != nuevo[indice]) (indice ~/ 7, indice % 7),
        };
        if (distintas.isNotEmpty) _cambiadas[nombre] = distintas;
      }
      _tableros[nombre] = nuevo;
    }
  }

  List<JugadorSala> get _jugadores => widget.compartida.sala.jugadores;

  /// Quien salió ya no viene en `jugadores`, pero su último tablero sí se conserva.
  List<String> get _rivales => [
    for (final jugador in _jugadores)
      if (jugador.nombre != widget.compartida.miNombre) jugador.nombre,
    for (final nombre in _tableros.keys)
      if (!_jugadores.any((jugador) => jugador.nombre == nombre)) nombre,
  ];

  String? _estadoDe(String nombre) {
    final jugador = _jugadores
        .where((jugador) => jugador.nombre == nombre)
        .firstOrNull;
    if (jugador == null) return 'Salió';
    return jugador.concedio ? 'Concedió' : null;
  }

  Widget _tableroDe(String nombre) {
    final mapa = mapaDeLaSala(widget.compartida.sala);
    final casillas = _tableros[nombre];
    if (mapa == null || casillas == null) {
      return const Text('Todavía no hay tablero.');
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: TableroMiniatura(
        key: Key('rival-tablero-$nombre'),
        mapa: mapa,
        casillas: casillas,
        resaltadas: _cambiadas[nombre] ?? const {},
      ),
    );
  }

  void _abrirHoja(String nombre) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (contexto) => ValueListenableBuilder(
        valueListenable: _cambios,
        builder: (contexto, _, _) => SingleChildScrollView(
          key: const Key('rival-hoja'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            children: [
              Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(contexto).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Center(child: _tableroDe(nombre)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rivales = _rivales;
    if (_tableros.isEmpty || rivales.isEmpty) return const SizedBox.shrink();
    final puntos = widget.compartida.puntos;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const Key('multi-rivales'),
          title: const Text('Rivales'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, restricciones) {
                final dentro =
                    restricciones.maxWidth >=
                    PanelRivales.anchoParaMostrarDentro;
                final elegido = dentro ? _elegido : null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final nombre in rivales)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: restricciones.maxWidth,
                            ),
                            child: ChoiceChip(
                              key: Key('rival-$nombre'),
                              selected: elegido == nombre,
                              onSelected: (_) => dentro
                                  ? setState(() => _elegido = nombre)
                                  : _abrirHoja(nombre),
                              label: Text(
                                '$nombre · '
                                '${_estadoDe(nombre) ?? '${puntos[nombre] ?? 0} pts'}',
                                key: Key('rival-texto-$nombre'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (elegido != null) ...[
                      const SizedBox(height: 12),
                      _tableroDe(elegido),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
