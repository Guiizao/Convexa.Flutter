import 'dart:convert';

import 'package:convexa/api/api_client.dart';
import 'package:convexa/main.dart';
import 'package:convexa/state/app_state.dart';
import 'package:convexa/ui/screens/servicos_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:convexa/theme/palettes.dart';
import 'package:convexa/ui/screens/shell_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:convexa/ui/components/inputs.dart';
import 'package:convexa/ui/components/primitives.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Uma API de mentira que responde no mesmo formato da API real (conferido no
// openapi.json do ConvexaAPI). Ela guarda estado, então dá para ver o painel
// reagir: confirmar um horário muda o status aqui e a próxima leitura já vem
// atualizada. Toda requisição fica registrada em `log` para o teste conferir
// o que o painel mandou.
class FakeBackend {
  final log = <http.Request>[];
  final _now = DateTime.now();

  String accessToken = 'access-1';
  bool expireNextCall = false;
  Map<String, dynamic>? failNext;

  late final services = <Map<String, dynamic>>[
    _service('svc-corte', 'Corte masculino', 30, 4500),
    _service('svc-barba', 'Barba', 20, 3000),
    _service('svc-combo', 'Corte + barba', 50, 7000),
  ];

  late final appointments = <Map<String, dynamic>>[
    _appointment('apt-1', 'Carlos Souza', '+5511987654321', 'svc-corte',
        'Corte masculino', 9, 0, 30, 4500, 'SCHEDULED'),
    _appointment('apt-2', 'Rafael Lima', '+5511912345678', 'svc-combo',
        'Corte + barba', 10, 0, 50, 7000, 'CONFIRMED'),
    _appointment('apt-3', 'Bruno Alves', '+5511955554444', 'svc-barba', 'Barba',
        11, 30, 20, 3000, 'CANCELLED'),
  ];

  final closedDays = <Map<String, dynamic>>[];
  final timeBlocks = <Map<String, dynamic>>[];
  Map<String, dynamic> bot = {'enabled': true, 'assistantName': 'Lia', 'ownerName': null, 'segment': 'barbearia', 'upsell': true, 'promotions': [], 'faq': [], 'appearance': {'palette': null, 'primaryColor': null, 'logoUrl': null, 'displayName': null}};

  Map<String, dynamic> _service(String id, String name, int min, int cents) => {
        'id': id,
        'name': name,
        'durationMinutes': min,
        'priceCents': cents,
        'active': true,
        'createdAt': '2026-09-01T12:00:00.000Z',
        'updatedAt': '2026-09-01T12:00:00.000Z',
      };

  Map<String, dynamic> _appointment(
    String id,
    String customer,
    String phone,
    String serviceId,
    String serviceName,
    int hour,
    int minute,
    int duration,
    int cents,
    String status,
  ) {
    final start = DateTime(_now.year, _now.month, _now.day, hour, minute);
    return {
      'id': id,
      'customerId': 'cus-$id',
      'employeeId': 'emp-1',
      'serviceId': serviceId,
      'startAt': start.toUtc().toIso8601String(),
      'endAt': start.add(Duration(minutes: duration)).toUtc().toIso8601String(),
      'status': status,
      'priceCents': cents,
      'durationMinutes': duration,
      'notes': null,
      'createdAt': '2026-09-01T12:00:00.000Z',
      'updatedAt': '2026-09-01T12:00:00.000Z',
      'customer': {'id': 'cus-$id', 'name': customer, 'phone': phone},
      'employee': {'id': 'emp-1', 'name': 'Diego'},
      'service': {
        'id': serviceId,
        'name': serviceName,
        'durationMinutes': duration
      },
    };
  }

  Map<String, dynamic> get business => {
        'id': 'biz-1',
        'name': 'Barbearia Teste',
        'slug': 'barbearia-teste',
        'timezone': 'America/Sao_Paulo',
        'phone': '+5511999990000',
        'metaPhoneNumberId': '100200300',
        'slotIntervalMinutes': 30,
        'bufferMinutes': 0,
        'hours': [
          for (var d = 0; d < 7; d++)
            {'id': 'h-$d', 'dayOfWeek': d, 'opensAt': 540, 'closesAt': 1140},
        ],
        'closedDays': closedDays,
        'vacations': const [],
      };

  http.Response _json(Object? body, [int status = 200]) => http.Response(
        body == null ? '' : jsonEncode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  http.Response _error(int status, String code, String message) =>
      _json({'status': 'error', 'code': code, 'message': message}, status);

  late final client = MockClient((request) async {
    log.add(request);
    final path = request.url.path;
    final method = request.method;
    // Igual ao express.json() da API: só aceita objeto ou lista.
    if (request.body.isNotEmpty && !RegExp(r'^\s*[\[{]').hasMatch(request.body)) {
      return _error(500, 'INTERNAL_ERROR', 'corpo JSON inválido: ${request.body}');
    }
    final body = request.body.isEmpty ? null : jsonDecode(request.body);

    if (path == '/api/auth/login') {
      if (body['password'] != 'senha-correta') {
        return _error(401, 'INVALID_CREDENTIALS', 'E-mail ou senha incorretos');
      }
      return _json({
        'accessToken': accessToken,
        'refreshToken': 'refresh-1',
        'expiresIn': 900,
        'user': {
          'id': 'usr-1',
          'name': 'Ana Dona',
          'email': body['email'],
          'role': 'OWNER'
        },
        'business': {
          'id': 'biz-1',
          'name': 'Barbearia Teste',
          'slug': 'barbearia-teste'
        },
      });
    }

    if (path == '/api/auth/refresh') {
      accessToken = 'access-2';
      return _json({
        'accessToken': accessToken,
        'refreshToken': 'refresh-2',
        'expiresIn': 900
      });
    }

    if (request.headers['Authorization'] != 'Bearer $accessToken') {
      return _error(401, 'UNAUTHORIZED', 'Token ausente ou inválido');
    }
    if (expireNextCall) {
      expireNextCall = false;
      accessToken = 'access-expirado';
      return _error(401, 'UNAUTHORIZED', 'Token expirado');
    }
    final forced = failNext;
    if (forced != null && method != 'GET') {
      failNext = null;
      return _error(
          forced['status'] as int, forced['code'] as String, 'falha simulada');
    }

    if (path == '/api/services' && method == 'GET') {
      return _json({
        'data': services,
        'meta': {
          'page': 1,
          'perPage': 20,
          'total': services.length,
          'totalPages': 1
        },
      });
    }
    if (path == '/api/services' && method == 'POST') {
      final created = {
        ..._service('svc-${services.length + 1}', body['name'],
            body['durationMinutes'], body['priceCents']),
        'active': body['active'] ?? true,
      };
      services.add(created);
      return _json(created, 201);
    }
    final serviceMatch = RegExp(r'^/api/services/([\w-]+)$').firstMatch(path);
    if (serviceMatch != null) {
      final i = services.indexWhere((s) => s['id'] == serviceMatch.group(1));
      if (i < 0) return _error(404, 'NOT_FOUND', 'Serviço não encontrado');
      if (method == 'PATCH') {
        services[i] = {...services[i], ...body as Map<String, dynamic>};
        return _json(services[i]);
      }
      if (method == 'DELETE') {
        services[i] = {...services[i], 'active': false};
        return _json(null, 204);
      }
    }

    if (path == '/api/appointments' && method == 'GET') {
      final from = DateTime.parse(request.url.queryParameters['from']!);
      final to = DateTime.parse(request.url.queryParameters['to']!);
      return _json(appointments.where((a) {
        final start = DateTime.parse(a['startAt'] as String);
        return !start.isBefore(from) && start.isBefore(to);
      }).toList());
    }
    final action =
        RegExp(r'^/api/appointments/([\w-]+)/(confirm|complete|cancel)$')
            .firstMatch(path);
    if (action != null) {
      final i = appointments.indexWhere((a) => a['id'] == action.group(1));
      final status = {
        'confirm': 'CONFIRMED',
        'complete': 'COMPLETED',
        'cancel': 'CANCELLED'
      }[action.group(2)];
      appointments[i] = {...appointments[i], 'status': status};
      return _json(appointments[i]);
    }

    if (path == '/api/business' && method == 'GET') return _json(business);
    if (path == '/api/business' && method == 'PATCH')
      return _json({...business, ...body as Map<String, dynamic>});
    if (path == '/api/business/hours' && method == 'PUT')
      return _json(business['hours']);
    if (path == '/api/business/closed-days' && method == 'POST') {
      final day = {
        'id': 'cd-${closedDays.length + 1}',
        'date': body['date'],
        'reason': body['reason']
      };
      closedDays.add(day);
      return _json(day, 201);
    }
    if (path == '/api/time-blocks' && method == 'POST') {
      final block = {
        'id': 'tb-${timeBlocks.length + 1}',
        ...body as Map<String, dynamic>
      };
      timeBlocks.add(block);
      return _json(block, 201);
    }
    if (path == '/api/time-blocks' && method == 'GET') return _json(timeBlocks);
    if (path == '/api/business/bot-settings' && method == 'GET') return _json(bot);
    if (path == '/api/business/bot-settings' && method == 'PUT') {
      bot = body as Map<String, dynamic>;
      return _json(bot);
    }
    if (path == '/api/bot/connection' && method == 'GET') {
      return _json({'provider': 'none', 'state': 'not_configured', 'number': null});
    }

    return _error(404, 'NOT_FOUND', 'Rota não encontrada: $method $path');
  });

  List<http.Request> calls(String method, String path) =>
      log.where((r) => r.method == method && r.url.path == path).toList();

  Map<String, dynamic> lastBody(String method, String path) =>
      jsonDecode(calls(method, path).last.body) as Map<String, dynamic>;
}

// O painel tem animações que nunca param (o fundo de circuito do login), então
// pumpAndSettle travaria. Avanço o relógio em passos fixos.
Future<void> settle(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<FakeBackend> openPanel(WidgetTester tester,
    {Size size = const Size(1440, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend();
  final state = AppState(client: ApiClient(httpClient: backend.client));
  await tester.pumpWidget(ConvexaApp(state: state));
  await settle(tester);
  return backend;
}

Future<void> login(WidgetTester tester,
    {String password = 'senha-correta'}) async {
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'ana@barbeariateste.com');
  await tester.enterText(fields.at(1), password);
  await tester.tap(find.text('Entrar'));
  await settle(tester, 20);
}

Future<void> goTo(WidgetTester tester, String tab) async {
  await tester.tap(find.text(tab).first);
  await settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Login', () {
    testWidgets('senha errada mostra o erro da API e não entra',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester, password: 'errada');

      expect(api.calls('POST', '/api/auth/login'), hasLength(1));
      expect(find.text('E-mail ou senha incorretos'), findsOneWidget);
      expect(find.text('Entrar'), findsOneWidget);
    });

    testWidgets('campos vazios nem chegam na API', (tester) async {
      final api = await openPanel(tester);
      await tester.tap(find.text('Entrar'));
      await settle(tester);

      expect(api.log, isEmpty);
      expect(find.text('Informe o e-mail cadastrado.'), findsOneWidget);
    });

    testWidgets('login certo carrega o painel com os dados da API',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);

      expect(api.lastBody('POST', '/api/auth/login'),
          {'email': 'ana@barbeariateste.com', 'password': 'senha-correta'});
      // Depois do login o painel busca tudo de uma vez, já com o token.
      expect(api.calls('GET', '/api/services'), isNotEmpty);
      expect(api.calls('GET', '/api/appointments'), isNotEmpty);
      expect(api.calls('GET', '/api/business'), isNotEmpty);
      expect(api.log.last.headers['Authorization'], 'Bearer access-1');
    });
  });

  group('Agenda', () {
    testWidgets('mostra os horários do dia vindos da API', (tester) async {
      await openPanel(tester);
      await login(tester);

      expect(find.text('Carlos Souza'), findsOneWidget);
      expect(find.text('Rafael Lima'), findsOneWidget);
      expect(find.text('Corte masculino'), findsWidgets);
      expect(find.text(r'R$ 45,00'), findsWidgets);
      expect(find.text(r'R$ 70,00'), findsWidgets);
      expect(find.text('09:00'), findsWidgets);
    });

    testWidgets('Confirmar chama a rota certa e atualiza o status',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);

      await tester.tap(find.text('Carlos Souza'));
      await settle(tester);
      // A API agora grava o telefone em E.164 (+55...), o painel formata.
      expect(find.text('+55 (11) 98765-4321'), findsOneWidget);

      await tester.tap(find.text('Confirmar'));
      await settle(tester);

      expect(
          api.calls('POST', '/api/appointments/apt-1/confirm'), hasLength(1));
      expect(api.appointments.first['status'], 'CONFIRMED');
    });

    testWidgets('Atendido chama complete', (tester) async {
      final api = await openPanel(tester);
      await login(tester);

      await tester.tap(find.text('Rafael Lima'));
      await settle(tester);
      await tester.tap(find.text('Atendido'));
      await settle(tester);

      expect(
          api.calls('POST', '/api/appointments/apt-2/complete'), hasLength(1));
    });

    testWidgets('Cancelar horário chama cancel', (tester) async {
      final api = await openPanel(tester);
      await login(tester);

      await tester.tap(find.text('Carlos Souza'));
      await settle(tester);
      await tester.tap(find.text('Cancelar horário'));
      await settle(tester);

      expect(api.calls('POST', '/api/appointments/apt-1/cancel'), hasLength(1));
    });

    testWidgets('se a API recusar, o status volta e o erro aparece',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      api.failNext = {'status': 409, 'code': 'SLOT_CONFLICT'};

      await tester.tap(find.text('Carlos Souza'));
      await settle(tester);
      await tester.tap(find.text('Confirmar'));
      await settle(tester);

      expect(find.text('Esse horário acabou de ser ocupado. Escolha outro.'),
          findsOneWidget);
      expect(api.appointments.first['status'], 'SCHEDULED');
    });

    testWidgets('Não compareceu avisa que a API ainda não tem a rota',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);

      await tester.tap(find.text('Carlos Souza'));
      await settle(tester);
      await tester.tap(find.text('Não compareceu'));
      await settle(tester);

      expect(api.log.where((r) => r.url.path.contains('no-show')), isEmpty);
      expect(find.textContaining('Registrar falta ainda não existe na API'),
          findsOneWidget);
    });
  });

  group('Serviços', () {
    testWidgets('lista a resposta paginada { data, meta }', (tester) async {
      await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Serviços');

      expect(find.text('Barba'), findsWidgets);
      expect(find.text('Corte + barba'), findsWidgets);
    });

    testWidgets('cadastrar manda nome, preço em centavos e duração',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Serviços');

      await tester.tap(find.text('Novo serviço'));
      await settle(tester);
      final editor = find.byType(ServiceEditorDialog);
      final dialogFields =
          find.descendant(of: editor, matching: find.byType(TextField));
      await tester.enterText(dialogFields.at(0), 'Sobrancelha');
      await tester.enterText(dialogFields.at(1), '25,50');
      await tester
          .tap(find.descendant(of: editor, matching: find.text('Cadastrar')));
      await settle(tester);

      final sent = api.lastBody('POST', '/api/services');
      expect(sent['name'], 'Sobrancelha');
      expect(sent['priceCents'], 2550);
      expect(sent['durationMinutes'], isA<int>());
      expect(find.text('Sobrancelha'), findsWidgets);
    });

    testWidgets('remover pede confirmação e chama DELETE', (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Serviços');

      await tester.tap(find.byTooltip('Remover').first);
      await settle(tester);
      expect(find.textContaining('Remover "'), findsOneWidget);
      await tester.tap(find.text('Remover').last);
      await settle(tester);

      expect(api.calls('DELETE', '/api/services/svc-corte'), hasLength(1));
    });
  });

  group('Expediente', () {
    testWidgets('lê a jornada do GET /api/business', (tester) async {
      await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Expediente');

      expect(find.text('09:00'), findsWidgets);
      expect(find.text('19:00'), findsWidgets);
    });

    testWidgets('abrir expediente grava a jornada do dia da semana',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Expediente');

      await tester.tap(find.text('Abrir expediente'));
      await settle(tester);

      final hours = api.lastBody('PUT', '/api/business/hours')['hours'] as List;
      // O PUT troca a semana inteira: os outros dias precisam ir junto.
      expect(hours, hasLength(7));
      expect(hours, contains(equals({
        'dayOfWeek': DateTime.now().weekday % 7,
        'opensAt': 540,
        'closesAt': 1140,
      })));
      expect(find.text('Encerrar expediente'), findsWidgets);
    });
  });

  group('Visual', () {
    test('texto em cima do acento tem contraste de leitura em todos os temas', () {
      double contraste(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
      }
      for (final p in AppPalette.values) {
        for (final dark in [true, false]) {
          final c = p.colors(dark);
          expect(contraste(c.primary, c.onPrimary), greaterThanOrEqualTo(4.5),
              reason: '${p.label} ${dark ? 'escuro' : 'claro'}');
          expect(contraste(c.bg, c.t1), greaterThanOrEqualTo(7), reason: 'texto ${p.label}');
        }
      }
      // Cinza escuro: botão branco com texto escuro.
      expect(AppPalette.cinza.colors(true).primary.computeLuminance(), greaterThan(0.9));
    });

    testWidgets('Ctrl+K busca e abre a tela; o tema escolhido fica valendo', (tester) async {
      await openPanel(tester);
      await login(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle(tester);
      expect(find.text('Buscar tela, ação ou tema…'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'servi');
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(find.text('Buscar tela, ação ou tema…'), findsNothing);
      expect(find.text('Serviços'), findsWidgets);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, 'tema cinza');
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      final state = tester.state<State>(find.byType(ShellScreen)).context;
      expect(AppScope.read(state).palette, AppPalette.cinza);
    });
  });
  group('Configurações', () {
    testWidgets('sem conseguir ler as configurações, salvar não apaga nada', (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Configurações');
      // O backend de teste não tem notification-settings: a leitura falha.
      await tester.ensureVisible(find.byType(AppSwitch).first);
      await settle(tester);
      await tester.tap(find.byType(AppSwitch).first);
      await settle(tester);
      await tester.ensureVisible(find.text('Salvar configurações'));
      await settle(tester);
      await tester.tap(find.text('Salvar configurações'));
      await settle(tester);
      expect(find.textContaining('Não consegui carregar as configurações'), findsOneWidget);
      expect(api.calls('PUT', '/api/business/notification-settings'), isEmpty);
      expect(api.calls('PUT', '/api/business/bot-settings'), isEmpty);
    });
  });

  group('Robô', () {
    testWidgets('desligar o robô salva na hora e o nome da assistente vai na prévia',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      await goTo(tester, 'Robô');

      expect(find.text('Robô de WhatsApp'), findsOneWidget);
      expect(find.text('Não configurado neste servidor'), findsOneWidget);
      await tester.tap(find.byType(AppSwitch).first);
      await settle(tester);
      expect(api.lastBody('PUT', '/api/business/bot-settings')['enabled'], false);
      expect(find.text('Desligado'), findsOneWidget);

      await tester.enterText(
          find.descendant(
              of: find.widgetWithText(AppTextField, 'Nome da assistente'),
              matching: find.byType(TextField)),
          'Navi');
      await settle(tester);
      expect(find.textContaining('Eu sou Navi'), findsOneWidget);
      await tester.tap(find.text('Salvar agora'));
      await settle(tester);
      expect(api.lastBody('PUT', '/api/business/bot-settings')['assistantName'], 'Navi');
    });
  });

  group('Sessão', () {
    testWidgets('token vencido é renovado sozinho e a ação continua',
        (tester) async {
      final api = await openPanel(tester);
      await login(tester);
      api.expireNextCall = true;

      await tester.tap(find.text('Carlos Souza'));
      await settle(tester);
      await tester.tap(find.text('Confirmar'));
      await settle(tester);

      expect(api.calls('POST', '/api/auth/refresh'), hasLength(1));
      expect(api.lastBody('POST', '/api/auth/refresh'),
          {'refreshToken': 'refresh-1'});
      final confirms = api.calls('POST', '/api/appointments/apt-1/confirm');
      expect(confirms.last.headers['Authorization'], 'Bearer access-2');
      expect(api.appointments.first['status'], 'CONFIRMED');
    });
  });

  group('Celular', () {
    testWidgets('no celular o detalhe abre por baixo e os botões funcionam',
        (tester) async {
      final api = await openPanel(tester, size: const Size(390, 844));
      await login(tester);

      await tester.tap(find.text('Carlos Souza'));
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await settle(tester);

      expect(
          api.calls('POST', '/api/appointments/apt-1/confirm'), hasLength(1));
    });
  });
}
