import 'package:flutter/material.dart';
import 'package:frontend/partida_compartida.dart';

class AvisoSonoro {
  const AvisoSonoro();

  void tiempoPorAcabar() {}
}

const segundosDeAviso = 10;
const mensajeTiempoAgotado = 'Se acabó el tiempo. Se saltó tu turno';

String formatoReloj(int segundos) =>
    '${segundos ~/ 60}:${(segundos % 60).toString().padLeft(2, '0')}';

class RelojDelTurno extends StatelessWidget {
  const RelojDelTurno({required this.compartida, super.key});

  final PartidaCompartida compartida;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: compartida.reloj,
      builder: (context, restantes, _) {
        if (restantes == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _contenido(context, restantes),
        );
      },
    );
  }

  Widget _contenido(BuildContext context, int restantes) {
    final tema = Theme.of(context);

    if (compartida.seAcaboMiTiempo) {
      return Container(
        key: const Key('reloj-agotado'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFB91C1C)),
        ),
        child: Row(
          children: [
            const Icon(Icons.timer_off_outlined, color: Color(0xFFB91C1C)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mensajeTiempoAgotado,
                style: tema.textTheme.titleSmall?.copyWith(
                  color: const Color(0xFF7F1D1D),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (compartida.jugueEstaRonda) {
      return Row(
        key: const Key('reloj-esperando'),
        children: [
          const Icon(Icons.hourglass_empty, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Esperando a los demás · quedan ${formatoReloj(restantes)}',
              key: const Key('reloj-ronda'),
              style: tema.textTheme.bodySmall,
            ),
          ),
        ],
      );
    }

    final urgente = restantes <= segundosDeAviso;
    final color = urgente ? const Color(0xFFB91C1C) : tema.colorScheme.primary;
    final total = compartida.sala.segundosTurno;
    return Column(
      key: const Key('reloj-turno'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.timer_outlined, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Tiempo: ${formatoReloj(restantes)}',
                key: const Key('reloj-texto'),
                style: tema.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          key: const Key('reloj-barra'),
          value: total > 0 ? (restantes / total).clamp(0.0, 1.0) : 0,
          minHeight: 8,
          color: color,
          backgroundColor: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }
}
