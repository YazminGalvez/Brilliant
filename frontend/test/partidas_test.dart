import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/autenticacion.dart';
import 'package:frontend/cliente_autenticacion.dart';
import 'package:frontend/partidas.dart';
import 'package:http/http.dart' as http;

import 'partidas_de_prueba.dart';

Matcher errorDePartida(String mensaje, {String? codigoServidor}) =>
    isA<ErrorAutenticacion>()
        .having((error) => error.mensaje, 'mensaje', mensaje)
        .having(
          (error) => error.codigoServidor,
          'codigoServidor',
          codigoServidor,
        );

void main() {
  Future<ServicioPartidas> partidasQueResponden(
    http.Response Function(http.Request peticion) responder, {
    List<http.Request>? peticiones,
  }) async {
    final servidor = ServidorDePartidasFalso((peticion) {
      peticiones?.add(peticion);
      return responder(peticion);
    });
    return ServicioPartidas(await servidor.clienteConSesion());
  }

  group('Servicio de partidas', () {
    test(
      'Crear una partida manda el mapa y los jugadores con el token',
      () async {
        final peticiones = <http.Request>[];
        final partidas = await partidasQueResponden(
          (_) => respuestaJson(salaJson(), 201),
          peticiones: peticiones,
        );

        final sala = await partidas.crear(mapa: 2, jugadores: 4);

        final peticion = peticiones.single;
        expect(peticion.method, 'POST');
        expect(peticion.url.toString(), '$servidorDePrueba/api/v1/partidas');
        expect(peticion.headers['Authorization'], 'Bearer token-de-prueba');
        expect(cuerpoDe(peticion), {'mapa': 2, 'jugadores': 4});
        expect(sala.codigo, 'K7M2QX');
      },
    );

    Future<Object?> cuerpoAlCrearCon(int segundosTurno) async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(), 201),
        peticiones: peticiones,
      );
      await partidas.crear(mapa: 1, jugadores: 2, segundosTurno: segundosTurno);
      return cuerpoDe(peticiones.single);
    }

    test('Crear sin tiempo no manda segundosTurno', () async {
      expect(await cuerpoAlCrearCon(0), {'mapa': 1, 'jugadores': 2});
    });

    test('Crear con 30 s manda segundosTurno 30', () async {
      expect(await cuerpoAlCrearCon(30), {
        'mapa': 1,
        'jugadores': 2,
        'segundosTurno': 30,
      });
    });

    test('Crear con 60 s manda segundosTurno 60', () async {
      expect(await cuerpoAlCrearCon(60), {
        'mapa': 1,
        'jugadores': 2,
        'segundosTurno': 60,
      });
    });

    test('Crear con 90 s manda segundosTurno 90', () async {
      expect(await cuerpoAlCrearCon(90), {
        'mapa': 1,
        'jugadores': 2,
        'segundosTurno': 90,
      });
    });

    test('Crear con tiempo acepta una respuesta vieja sin el campo', () async {
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson()..remove('segundosTurno'), 201),
      );

      final sala = await partidas.crear(
        mapa: 2,
        jugadores: 4,
        segundosTurno: 60,
      );

      expect(sala.segundosTurno, 0);
      expect(sala.reglaDeTiempo, 'Sin tiempo');
    });

    test('Unirse manda el código recortado', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(), 200),
        peticiones: peticiones,
      );

      await partidas.unirse('  k7m2qx \n');

      final peticion = peticiones.single;
      expect(peticion.method, 'POST');
      expect(peticion.url.path, '/api/v1/partidas/unirse');
      expect(cuerpoDe(peticion), {'codigo': 'k7m2qx'});
    });

    test('Consultar una sala pide su código con GET', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(), 200),
        peticiones: peticiones,
      );

      await partidas.consultar('K7M2QX');

      expect(peticiones.single.method, 'GET');
      expect(peticiones.single.url.path, '/api/v1/partidas/K7M2QX');
    });

    test('La partida actual es null cuando el servidor responde 204', () async {
      final partidas = await partidasQueResponden(
        (_) => http.Response('', 204),
      );

      expect(await partidas.actual(), isNull);
    });

    test(
      'La partida actual devuelve la sala cuando el usuario está en una',
      () async {
        final peticiones = <http.Request>[];
        final partidas = await partidasQueResponden(
          (_) => respuestaJson(salaJson(ronda: 3, comenzada: true), 200),
          peticiones: peticiones,
        );

        final sala = await partidas.actual();

        expect(peticiones.single.url.path, '/api/v1/partidas/actual');
        expect(sala?.ronda, 3);
        expect(sala?.comenzada, isTrue);
      },
    );
  });

  group('Sala de partida desde JSON', () {
    test('Lee una sala válida y tolera campos nuevos', () {
      final sala = SalaPartida.desdeJson(
        salaJson(
          ronda: 4,
          comenzada: true,
          cambios: {
            'zonas': {
              '3': {'ana': 2, 'luis': 4},
            },
            'puntos': {'ana': 12, 'luis': 6},
            'miTablero': [1, 2, 3, 4, 5, 6],
            'ganadores': ['ana'],
            'terminada': true,
            'motivoFin': 'meta',
            'campoNuevo': 'se ignora',
          },
        ),
      );

      expect(sala.codigo, 'K7M2QX');
      expect(sala.mapa, 2);
      expect(sala.capacidad, 4);
      expect(sala.anfitrion, 'ana');
      expect(sala.jugadores.map((jugador) => jugador.nombre), ['ana', 'luis']);
      expect(sala.jugadores.first.listo, isTrue);
      expect(sala.ronda, 4);
      expect(sala.dados, [3, 5]);
      expect(sala.miTablero, [1, 2, 3, 4, 5, 6]);
      expect(sala.zonas, {
        3: {'ana': 2, 'luis': 4},
      });
      expect(sala.puntos, {'ana': 12, 'luis': 6});
      expect(sala.meta, 26);
      expect(sala.ganadores, ['ana']);
      expect(sala.motivoFin, 'meta');
    });

    test('Lee el tiempo por turno, lo que queda y los tiempos agotados', () {
      final sala = SalaPartida.desdeJson(
        salaJson(
          ronda: 2,
          comenzada: true,
          cambios: {
            'segundosTurno': 60,
            'segundosRestantes': 42,
            'jugadores': [
              {
                'nombre': 'ana',
                'listo': true,
                'tableroListo': true,
                'conectado': true,
                'concedio': false,
                'jugoRonda': false,
                'tiemposAgotados': 2,
              },
              {
                'nombre': 'luis',
                'listo': true,
                'tableroListo': true,
                'conectado': true,
                'concedio': false,
                'jugoRonda': true,
                'tiemposAgotados': 0,
              },
            ],
          },
        ),
      );

      expect(sala.segundosTurno, 60);
      expect(sala.segundosRestantes, 42);
      expect(sala.reglaDeTiempo, '60 s por turno');
      expect(sala.jugadores.map((jugador) => jugador.tiemposAgotados), [2, 0]);
    });

    test('Una sala vieja sin campos de tiempo queda sin tiempo', () {
      final sala = SalaPartida.desdeJson(salaJson());

      expect(sala.segundosTurno, 0);
      expect(sala.segundosRestantes, isNull);
      expect(sala.reglaDeTiempo, 'Sin tiempo');
      expect(sala.jugadores.map((jugador) => jugador.tiemposAgotados), [0, 0]);
    });

    test('Campos de tiempo nulos o con otro tipo se toman como ausentes', () {
      final sala = SalaPartida.desdeJson(
        salaJson(
          cambios: {
            'segundosTurno': '60',
            'segundosRestantes': null,
            'jugadores': [
              {
                'nombre': 'ana',
                'listo': true,
                'tableroListo': false,
                'conectado': true,
                'concedio': false,
                'jugoRonda': false,
                'tiemposAgotados': null,
              },
            ],
          },
        ),
      );

      expect(sala.segundosTurno, 0);
      expect(sala.segundosRestantes, isNull);
      expect(sala.jugadores.single.tiemposAgotados, 0);
    });

    test('Dos salas que solo cambian en el tiempo restante no son iguales', () {
      SalaPartida conRestantes(int segundos) => SalaPartida.desdeJson(
        salaJson(cambios: {'segundosTurno': 30, 'segundosRestantes': segundos}),
      );

      expect(conRestantes(20), conRestantes(20));
      expect(conRestantes(20), isNot(conRestantes(19)));
    });

    test('Lee los tableros válidos de cada jugador', () {
      final casillasDeAna = List.generate(49, (indice) => indice % 7);
      final casillasDeLuis = List.filled(49, 0);
      final sala = SalaPartida.desdeJson(
        salaJson(
          comenzada: true,
          cambios: {
            'tableros': {'ana': casillasDeAna, 'luis': casillasDeLuis},
          },
        ),
      );

      expect(sala.tableros, {'ana': casillasDeAna, 'luis': casillasDeLuis});
    });

    test('Sin tableros en la sala quedan vacíos', () {
      expect(SalaPartida.desdeJson(salaJson()).tableros, isEmpty);
      expect(
        SalaPartida.desdeJson(salaJson(cambios: {'tableros': null})).tableros,
        isEmpty,
      );
    });

    test('Ignora sin error los tableros inválidos y conserva los válidos', () {
      final valido = List.filled(49, 3);
      final sala = SalaPartida.desdeJson(
        salaJson(
          comenzada: true,
          cambios: {
            'tableros': {
              'ana': valido,
              'corto': List.filled(48, 1),
              'largo': List.filled(50, 1),
              'fuera': [...List.filled(48, 1), 7],
              'negativo': [-1, ...List.filled(48, 1)],
              'texto': [...List.filled(48, 1), '2'],
              'decimal': [...List.filled(48, 1), 2.5],
              'nulo': null,
              'mapa': {'0': 1},
            },
          },
        ),
      );

      expect(sala.tableros, {'ana': valido});
    });

    test('Tableros que no son un mapa se ignoran sin error', () {
      expect(
        SalaPartida.desdeJson(
          salaJson(cambios: {'tableros': List.filled(49, 1)}),
        ).tableros,
        isEmpty,
      );
      expect(
        SalaPartida.desdeJson(salaJson(cambios: {'tableros': 'nada'})).tableros,
        isEmpty,
      );
    });

    test('Dos salas con los mismos datos son iguales', () {
      expect(
        SalaPartida.desdeJson(salaJson()),
        SalaPartida.desdeJson(salaJson()),
      );
      expect(
        SalaPartida.desdeJson(salaJson()),
        isNot(SalaPartida.desdeJson(salaJson(ronda: 1))),
      );
    });

    test('Un campo con el tipo equivocado da respuesta inesperada', () {
      expect(
        () => SalaPartida.desdeJson(salaJson(cambios: {'ronda': 'uno'})),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Un campo que falta da respuesta inesperada', () {
      final incompleta = salaJson()..remove('jugadores');

      expect(
        () => SalaPartida.desdeJson(incompleta),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Un jugador incompleto da respuesta inesperada', () {
      expect(
        () => SalaPartida.desdeJson(
          salaJson(
            cambios: {
              'jugadores': [
                {'nombre': 'ana'},
              ],
            },
          ),
        ),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Lee el final de la partida con empate y motivo meta', () {
      final sala = SalaPartida.desdeJson(
        salaJson(
          ronda: 9,
          comenzada: true,
          cambios: {
            'terminada': true,
            'puntos': {'ana': 27, 'luis': 27},
            'ganadores': ['ana', 'luis'],
            'motivoFin': 'meta',
          },
        ),
      );

      expect(sala.terminada, isTrue);
      expect(sala.ganadores, ['ana', 'luis']);
      expect(sala.motivoFin, SalaPartida.motivoMeta);
      expect(sala.meta, 26);
    });

    test('Acepta los motivos de fin sin_tableros y abandono', () {
      for (final motivo in ['sin_tableros', 'abandono']) {
        expect(
          SalaPartida.desdeJson(
            salaJson(cambios: {'motivoFin': motivo}),
          ).motivoFin,
          motivo,
        );
      }
    });

    test('Un motivo de fin desconocido da respuesta inesperada', () {
      expect(
        () => SalaPartida.desdeJson(salaJson(cambios: {'motivoFin': 'otro'})),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Puntos negativos o una meta negativa dan respuesta inesperada', () {
      expect(
        () => SalaPartida.desdeJson(
          salaJson(
            cambios: {
              'puntos': {'ana': -1},
            },
          ),
        ),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
      expect(
        () => SalaPartida.desdeJson(salaJson(cambios: {'meta': -5})),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Ganadores que no son texto dan respuesta inesperada', () {
      expect(
        () => SalaPartida.desdeJson(
          salaJson(
            cambios: {
              'ganadores': [1],
            },
          ),
        ),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Una zona con un número de zona inválido da respuesta inesperada', () {
      expect(
        () => SalaPartida.desdeJson(
          salaJson(
            cambios: {
              'zonas': {
                'tres': {'ana': 2},
              },
            },
          ),
        ),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test(
      'Una respuesta del servidor que no es JSON da respuesta inesperada',
      () async {
        final partidas = await partidasQueResponden(
          (_) => http.Response('<html>error</html>', 200),
        );

        await expectLater(
          partidas.consultar('K7M2QX'),
          throwsA(errorDePartida('Respuesta inesperada del servidor.')),
        );
      },
    );
  });

  group('Errores del servidor de partidas', () {
    Future<void> esperarError(
      http.Response respuesta,
      String mensaje,
      String? codigoServidor,
    ) async {
      final partidas = await partidasQueResponden((_) => respuesta);

      await expectLater(
        partidas.unirse('K7M2QX'),
        throwsA(errorDePartida(mensaje, codigoServidor: codigoServidor)),
      );
    }

    test('PARTIDA_NO_ENCONTRADA dice que la partida ya no existe', () async {
      await esperarError(
        errorDelServidor('PARTIDA_NO_ENCONTRADA', 404),
        'Esa partida ya no existe.',
        'PARTIDA_NO_ENCONTRADA',
      );
    });

    test('PARTIDA_LLENA dice que la partida ya está llena', () async {
      await esperarError(
        errorDelServidor('PARTIDA_LLENA', 409),
        'La partida ya está llena.',
        'PARTIDA_LLENA',
      );
    });

    test('PARTIDA_COMENZADA dice que la partida ya comenzó', () async {
      await esperarError(
        errorDelServidor('PARTIDA_COMENZADA', 409),
        'La partida ya comenzó.',
        'PARTIDA_COMENZADA',
      );
    });

    test('YA_EN_PARTIDA dice que ya estás en una partida en juego', () async {
      await esperarError(
        errorDelServidor('YA_EN_PARTIDA', 409),
        'Ya estás en una partida en juego.',
        'YA_EN_PARTIDA',
      );
    });

    test('MAPA_NO_DISPONIBLE dice que ese mapa no está disponible', () async {
      await esperarError(
        errorDelServidor('MAPA_NO_DISPONIBLE', 400),
        'Ese mapa no está disponible.',
        'MAPA_NO_DISPONIBLE',
      );
    });

    test(
      'DATOS_INVALIDOS dice que los datos de la partida no son válidos',
      () async {
        await esperarError(
          errorDelServidor('DATOS_INVALIDOS', 400),
          'Los datos de la partida no son válidos.',
          'DATOS_INVALIDOS',
        );
      },
    );

    test('DEMASIADOS_INTENTOS usa los segundos de Retry-After', () async {
      await esperarError(
        respuestaJson(
          {'codigo': 'DEMASIADOS_INTENTOS'},
          429,
          cabeceras: {'retry-after': '20'},
        ),
        'Demasiados intentos. Espera 20 segundos e inténtalo de nuevo.',
        'DEMASIADOS_INTENTOS',
      );
    });

    test('Sin conexión usa el mensaje de conexión', () async {
      final partidas = await partidasQueResponden(
        (_) => throw http.ClientException('Connection refused'),
      );

      await expectLater(
        partidas.unirse('K7M2QX'),
        throwsA(errorDePartida(ClienteAutenticacion.mensajeConexion)),
      );
    });

    test(
      'NO_AUTORIZADO dice que la sesión terminó y borra la sesión local',
      () async {
        final servidor = ServidorDePartidasFalso(
          (_) => errorDelServidor('NO_AUTORIZADO', 401),
        );
        final autenticacion = await servidor.clienteConSesion();

        await expectLater(
          ServicioPartidas(autenticacion).consultar('K7M2QX'),
          throwsA(
            errorDePartida(
              'Tu sesión terminó. Inicia sesión de nuevo.',
              codigoServidor: 'NO_AUTORIZADO',
            ),
          ),
        );
        expect(autenticacion.sesion, isNull);
      },
    );

    test(
      'Sin sesión no se llama al servidor y se pide iniciar sesión',
      () async {
        final servidor = ServidorDePartidasFalso(
          (_) => respuestaJson(salaJson(), 200),
        );
        final autenticacion = ClienteAutenticacion(
          servidor: servidorDePrueba,
          cliente: servidor.cliente,
        );

        await expectLater(
          ServicioPartidas(autenticacion).actual(),
          throwsA(
            errorDePartida(
              'Tu sesión terminó. Inicia sesión de nuevo.',
              codigoServidor: 'NO_AUTORIZADO',
            ),
          ),
        );
        expect(servidor.peticiones, isEmpty);
      },
    );
  });

  group('Marcar listo', () {
    test(
      'Marcar listo manda listo true a la ruta de la sala con el token',
      () async {
        final peticiones = <http.Request>[];
        final partidas = await partidasQueResponden(
          (_) => respuestaJson(salaJson(), 200),
          peticiones: peticiones,
        );

        await partidas.marcarListo('K7M2QX', listo: true);

        final peticion = peticiones.single;
        expect(peticion.method, 'POST');
        expect(
          peticion.url.toString(),
          '$servidorDePrueba/api/v1/partidas/K7M2QX/listo',
        );
        expect(peticion.headers['Authorization'], 'Bearer token-de-prueba');
        expect(cuerpoDe(peticion), {'listo': true});
      },
    );

    test('Dejar de estar listo manda listo false', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(), 200),
        peticiones: peticiones,
      );

      await partidas.marcarListo('K7M2QX', listo: false);

      expect(cuerpoDe(peticiones.single), {'listo': false});
    });

    test('El código se recorta antes de armar la ruta', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(), 200),
        peticiones: peticiones,
      );

      await partidas.marcarListo('  K7M2QX ', listo: true);

      expect(peticiones.single.url.path, '/api/v1/partidas/K7M2QX/listo');
    });

    test('Devuelve la sala que responde el servidor', () async {
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(comenzada: true), 200),
      );

      final sala = await partidas.marcarListo('K7M2QX', listo: true);

      expect(sala.codigo, 'K7M2QX');
      expect(sala.comenzada, isTrue);
      expect(sala.jugadores.first.listo, isTrue);
    });

    test('Si la partida ya no existe da PARTIDA_NO_ENCONTRADA', () async {
      final partidas = await partidasQueResponden(
        (_) => errorDelServidor('PARTIDA_NO_ENCONTRADA', 404),
      );

      await expectLater(
        partidas.marcarListo('K7M2QX', listo: true),
        throwsA(
          errorDePartida(
            'Esa partida ya no existe.',
            codigoServidor: 'PARTIDA_NO_ENCONTRADA',
          ),
        ),
      );
    });

    test('Si la partida ya comenzó da PARTIDA_COMENZADA', () async {
      final partidas = await partidasQueResponden(
        (_) => errorDelServidor('PARTIDA_COMENZADA', 409),
      );

      await expectLater(
        partidas.marcarListo('K7M2QX', listo: false),
        throwsA(
          errorDePartida(
            'La partida ya comenzó.',
            codigoServidor: 'PARTIDA_COMENZADA',
          ),
        ),
      );
    });

    test('Una respuesta sin cuerpo da respuesta inesperada', () async {
      final partidas = await partidasQueResponden(
        (_) => http.Response('', 204),
      );

      await expectLater(
        partidas.marcarListo('K7M2QX', listo: true),
        throwsA(errorDePartida('Respuesta inesperada del servidor.')),
      );
    });

    test('Sin sesión no se llama al servidor', () async {
      final servidor = ServidorDePartidasFalso(
        (_) => respuestaJson(salaJson(), 200),
      );
      final autenticacion = ClienteAutenticacion(
        servidor: servidorDePrueba,
        cliente: servidor.cliente,
      );

      await expectLater(
        ServicioPartidas(autenticacion).marcarListo('K7M2QX', listo: true),
        throwsA(
          errorDePartida(
            'Tu sesión terminó. Inicia sesión de nuevo.',
            codigoServidor: 'NO_AUTORIZADO',
          ),
        ),
      );
      expect(servidor.peticiones, isEmpty);
    });
  });

  group('Enviar el tablero inicial', () {
    test('Manda los números a la ruta del tablero con el token', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(comenzada: true), 200),
        peticiones: peticiones,
      );

      await partidas.enviarTablero('K7M2QX', [3, 1, 6, 2, 5, 4]);

      final peticion = peticiones.single;
      expect(peticion.method, 'POST');
      expect(
        peticion.url.toString(),
        '$servidorDePrueba/api/v1/partidas/K7M2QX/tablero',
      );
      expect(peticion.headers['Authorization'], 'Bearer token-de-prueba');
      expect(cuerpoDe(peticion), {
        'numeros': [3, 1, 6, 2, 5, 4],
      });
    });

    test('Manda las casillas del tablero junto a los números', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(comenzada: true), 200),
        peticiones: peticiones,
      );
      final casillas = List.generate(49, (indice) => indice % 7);

      await partidas.enviarTablero('K7M2QX', [
        3,
        1,
        6,
        2,
        5,
        4,
      ], casillas: casillas);

      expect(cuerpoDe(peticiones.single), {
        'numeros': [3, 1, 6, 2, 5, 4],
        'casillas': casillas,
      });
    });

    test('Devuelve la sala con mi tablero', () async {
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(
          salaJson(
            comenzada: true,
            cambios: {
              'miTablero': [3, 1, 6, 2, 5, 4],
            },
          ),
          200,
        ),
      );

      final sala = await partidas.enviarTablero('K7M2QX', [3, 1, 6, 2, 5, 4]);

      expect(sala.miTablero, [3, 1, 6, 2, 5, 4]);
    });

    test('Un tablero inválido da DATOS_INVALIDOS', () async {
      final partidas = await partidasQueResponden(
        (_) => errorDelServidor('DATOS_INVALIDOS', 400),
      );

      await expectLater(
        partidas.enviarTablero('K7M2QX', [1, 1, 1, 1, 1, 1]),
        throwsA(
          errorDePartida(
            'Los datos de la partida no son válidos.',
            codigoServidor: 'DATOS_INVALIDOS',
          ),
        ),
      );
    });

    test('Si la partida no ha comenzado da PARTIDA_NO_COMENZADA', () async {
      final partidas = await partidasQueResponden(
        (_) => errorDelServidor('PARTIDA_NO_COMENZADA', 409),
      );

      await expectLater(
        partidas.enviarTablero('K7M2QX', [1, 2, 3, 4, 5, 6]),
        throwsA(
          errorDePartida(
            'La partida todavía no comienza.',
            codigoServidor: 'PARTIDA_NO_COMENZADA',
          ),
        ),
      );
    });

    test('Enviar el tablero sin sesión no llama al servidor', () async {
      final servidor = ServidorDePartidasFalso(
        (_) => respuestaJson(salaJson(), 200),
      );
      final autenticacion = ClienteAutenticacion(
        servidor: servidorDePrueba,
        cliente: servidor.cliente,
      );

      await expectLater(
        ServicioPartidas(
          autenticacion,
        ).enviarTablero('K7M2QX', [1, 2, 3, 4, 5, 6]),
        throwsA(
          errorDePartida(
            'Tu sesión terminó. Inicia sesión de nuevo.',
            codigoServidor: 'NO_AUTORIZADO',
          ),
        ),
      );
      expect(servidor.peticiones, isEmpty);
    });
  });

  group('Terminar el turno', () {
    test(
      'Manda la ronda, el tablero lleno y la zona a la ruta del turno',
      () async {
        final peticiones = <http.Request>[];
        final partidas = await partidasQueResponden(
          (_) => respuestaJson(salaJson(ronda: 3, comenzada: true), 200),
          peticiones: peticiones,
        );

        await partidas.terminarTurno('K7M2QX', 3, tableroLleno: false, zona: 5);

        final peticion = peticiones.single;
        expect(peticion.method, 'POST');
        expect(
          peticion.url.toString(),
          '$servidorDePrueba/api/v1/partidas/K7M2QX/turno',
        );
        expect(peticion.headers['Authorization'], 'Bearer token-de-prueba');
        expect(cuerpoDe(peticion), {
          'ronda': 3,
          'tableroLleno': false,
          'zona': 5,
        });
      },
    );

    test('Manda las casillas del tablero al terminar el turno', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(ronda: 3, comenzada: true), 200),
        peticiones: peticiones,
      );
      final casillas = List.filled(49, 2);

      await partidas.terminarTurno(
        'K7M2QX',
        3,
        tableroLleno: true,
        casillas: casillas,
      );

      expect(cuerpoDe(peticiones.single), {
        'ronda': 3,
        'tableroLleno': true,
        'zona': null,
        'casillas': casillas,
      });
    });

    test('Sin zona completada manda zona null', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(ronda: 7, comenzada: true), 200),
        peticiones: peticiones,
      );

      await partidas.terminarTurno('K7M2QX', 7, tableroLleno: true);

      expect(cuerpoDe(peticiones.single), {
        'ronda': 7,
        'tableroLleno': true,
        'zona': null,
      });
    });

    test('Devuelve la sala de la ronda siguiente', () async {
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(ronda: 4, comenzada: true), 200),
      );

      final sala = await partidas.terminarTurno(
        'K7M2QX',
        3,
        tableroLleno: false,
      );

      expect(sala.ronda, 4);
      expect(sala.dados, [3, 5]);
    });

    test('Una zona fuera del mapa da DATOS_INVALIDOS', () async {
      final partidas = await partidasQueResponden(
        (_) => errorDelServidor('DATOS_INVALIDOS', 400),
      );

      await expectLater(
        partidas.terminarTurno('K7M2QX', 1, tableroLleno: false, zona: 99),
        throwsA(
          errorDePartida(
            'Los datos de la partida no son válidos.',
            codigoServidor: 'DATOS_INVALIDOS',
          ),
        ),
      );
    });

    test('Terminar el turno sin conexión usa el mensaje de conexión', () async {
      final partidas = await partidasQueResponden(
        (_) => throw http.ClientException('Connection refused'),
      );

      await expectLater(
        partidas.terminarTurno('K7M2QX', 1, tableroLleno: false),
        throwsA(errorDePartida(ClienteAutenticacion.mensajeConexion)),
      );
    });

    test('Terminar el turno sin sesión no llama al servidor', () async {
      final servidor = ServidorDePartidasFalso(
        (_) => respuestaJson(salaJson(), 200),
      );
      final autenticacion = ClienteAutenticacion(
        servidor: servidorDePrueba,
        cliente: servidor.cliente,
      );

      await expectLater(
        ServicioPartidas(
          autenticacion,
        ).terminarTurno('K7M2QX', 1, tableroLleno: false),
        throwsA(
          errorDePartida(
            'Tu sesión terminó. Inicia sesión de nuevo.',
            codigoServidor: 'NO_AUTORIZADO',
          ),
        ),
      );
      expect(servidor.peticiones, isEmpty);
    });
  });

  group('Conceder la partida', () {
    test(
      'Manda POST a la ruta de conceder con el token y sin cuerpo',
      () async {
        final peticiones = <http.Request>[];
        final partidas = await partidasQueResponden(
          (_) => respuestaJson(salaJson(ronda: 3, comenzada: true), 200),
          peticiones: peticiones,
        );

        await partidas.conceder(' K7M2QX ');

        final peticion = peticiones.single;
        expect(peticion.method, 'POST');
        expect(
          peticion.url.toString(),
          '$servidorDePrueba/api/v1/partidas/K7M2QX/conceder',
        );
        expect(peticion.headers['Authorization'], 'Bearer token-de-prueba');
        expect(peticion.bodyBytes, isEmpty);
      },
    );

    test('Devuelve la sala con el jugador marcado como que concedió', () async {
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(
          salaJson(
            ronda: 3,
            comenzada: true,
            cambios: {
              'jugadores': [
                {
                  'nombre': 'ana',
                  'listo': true,
                  'tableroListo': true,
                  'conectado': true,
                  'concedio': true,
                  'jugoRonda': false,
                },
              ],
              'terminada': true,
              'ganadores': ['luis'],
              'motivoFin': 'abandono',
            },
          ),
          200,
        ),
      );

      final sala = await partidas.conceder('K7M2QX');

      expect(sala.jugadores.single.concedio, isTrue);
      expect(sala.motivoFin, SalaPartida.motivoAbandono);
      expect(sala.ganadores, ['luis']);
    });

    test('Conceder antes de comenzar da PARTIDA_NO_COMENZADA', () async {
      final partidas = await partidasQueResponden(
        (_) => errorDelServidor('PARTIDA_NO_COMENZADA', 409),
      );

      await expectLater(
        partidas.conceder('K7M2QX'),
        throwsA(
          errorDePartida(
            'La partida todavía no comienza.',
            codigoServidor: 'PARTIDA_NO_COMENZADA',
          ),
        ),
      );
    });

    test(
      'Conceder una partida que ya no existe da PARTIDA_NO_ENCONTRADA',
      () async {
        final partidas = await partidasQueResponden(
          (_) => errorDelServidor('PARTIDA_NO_ENCONTRADA', 404),
        );

        await expectLater(
          partidas.conceder('K7M2QX'),
          throwsA(
            errorDePartida(
              'Esa partida ya no existe.',
              codigoServidor: 'PARTIDA_NO_ENCONTRADA',
            ),
          ),
        );
      },
    );

    test('Conceder sin conexión usa el mensaje de conexión', () async {
      final partidas = await partidasQueResponden(
        (_) => throw http.ClientException('Connection refused'),
      );

      await expectLater(
        partidas.conceder('K7M2QX'),
        throwsA(errorDePartida(ClienteAutenticacion.mensajeConexion)),
      );
    });

    test('Conceder sin sesión no llama al servidor', () async {
      final servidor = ServidorDePartidasFalso(
        (_) => respuestaJson(salaJson(), 200),
      );
      final autenticacion = ClienteAutenticacion(
        servidor: servidorDePrueba,
        cliente: servidor.cliente,
      );

      await expectLater(
        ServicioPartidas(autenticacion).conceder('K7M2QX'),
        throwsA(
          errorDePartida(
            'Tu sesión terminó. Inicia sesión de nuevo.',
            codigoServidor: 'NO_AUTORIZADO',
          ),
        ),
      );
      expect(servidor.peticiones, isEmpty);
    });
  });

  group('Salir de la sala', () {
    test(
      'Salir manda POST a la ruta de salir de la sala con el token',
      () async {
        final peticiones = <http.Request>[];
        final partidas = await partidasQueResponden(
          (_) => http.Response('', 204),
          peticiones: peticiones,
        );

        await partidas.salir('K7M2QX');

        final peticion = peticiones.single;
        expect(peticion.method, 'POST');
        expect(
          peticion.url.toString(),
          '$servidorDePrueba/api/v1/partidas/K7M2QX/salir',
        );
        expect(peticion.headers['Authorization'], 'Bearer token-de-prueba');
        expect(peticion.bodyBytes, isEmpty);
      },
    );

    test('El código se recorta antes de armar la ruta de salir', () async {
      final peticiones = <http.Request>[];
      final partidas = await partidasQueResponden(
        (_) => http.Response('', 204),
        peticiones: peticiones,
      );

      await partidas.salir(' K7M2QX  ');

      expect(peticiones.single.url.path, '/api/v1/partidas/K7M2QX/salir');
    });

    test('Salir termina sin error aunque el servidor mande una sala', () async {
      final partidas = await partidasQueResponden(
        (_) => respuestaJson(salaJson(), 200),
      );

      await expectLater(partidas.salir('K7M2QX'), completes);
    });

    test(
      'Salir de una partida que ya no existe da PARTIDA_NO_ENCONTRADA',
      () async {
        final partidas = await partidasQueResponden(
          (_) => errorDelServidor('PARTIDA_NO_ENCONTRADA', 404),
        );

        await expectLater(
          partidas.salir('K7M2QX'),
          throwsA(
            errorDePartida(
              'Esa partida ya no existe.',
              codigoServidor: 'PARTIDA_NO_ENCONTRADA',
            ),
          ),
        );
      },
    );

    test('Salir sin conexión usa el mensaje de conexión', () async {
      final partidas = await partidasQueResponden(
        (_) => throw http.ClientException('Connection refused'),
      );

      await expectLater(
        partidas.salir('K7M2QX'),
        throwsA(errorDePartida(ClienteAutenticacion.mensajeConexion)),
      );
    });

    test('Salir con la sesión vencida borra la sesión local', () async {
      final servidor = ServidorDePartidasFalso(
        (_) => errorDelServidor('NO_AUTORIZADO', 401),
      );
      final autenticacion = await servidor.clienteConSesion();

      await expectLater(
        ServicioPartidas(autenticacion).salir('K7M2QX'),
        throwsA(
          errorDePartida(
            'Tu sesión terminó. Inicia sesión de nuevo.',
            codigoServidor: 'NO_AUTORIZADO',
          ),
        ),
      );
      expect(autenticacion.sesion, isNull);
    });

    test('Salir sin sesión no llama al servidor', () async {
      final servidor = ServidorDePartidasFalso((_) => http.Response('', 204));
      final autenticacion = ClienteAutenticacion(
        servidor: servidorDePrueba,
        cliente: servidor.cliente,
      );

      await expectLater(
        ServicioPartidas(autenticacion).salir('K7M2QX'),
        throwsA(
          errorDePartida(
            'Tu sesión terminó. Inicia sesión de nuevo.',
            codigoServidor: 'NO_AUTORIZADO',
          ),
        ),
      );
      expect(servidor.peticiones, isEmpty);
    });
  });

  group('Validación del código de partida', () {
    test('Un código de 6 letras y números es válido aunque tenga espacios', () {
      expect(ServicioPartidas.errorCodigo('K7M2QX'), isNull);
      expect(ServicioPartidas.errorCodigo('  k7m2qx  '), isNull);
    });

    test('Un código de otra longitud dice que tiene 6 caracteres', () {
      expect(
        ServicioPartidas.errorCodigo('K7M2Q'),
        'El código tiene 6 caracteres.',
      );
      expect(
        ServicioPartidas.errorCodigo('K7M2QXY'),
        'El código tiene 6 caracteres.',
      );
      expect(ServicioPartidas.errorCodigo(''), 'El código tiene 6 caracteres.');
    });

    test('Un código con símbolos dice que solo lleva letras y números', () {
      expect(
        ServicioPartidas.errorCodigo('K7-2QX'),
        'El código solo lleva letras y números.',
      );
      expect(
        ServicioPartidas.errorCodigo('K7M2Ñ1'),
        'El código solo lleva letras y números.',
      );
    });
  });
}
