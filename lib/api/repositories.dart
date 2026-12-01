import '../models/bot_settings.dart';
import '../models/models.dart';
import 'api_client.dart';
import 'sample_data.dart';

// Com demoMode ligado eu respondo com dados locais e não chamo a API. Ele liga
// pelo botão "Explorar em modo demonstração" do login.
class RepositoryContext {
  final ApiClient api;
  bool demoMode;

  RepositoryContext({required this.api, this.demoMode = false});
}

class AuthRepository {
  final RepositoryContext ctx;
  AuthRepository(this.ctx);

  // POST /api/auth/login. Com keepSignedIn os tokens vão para o localStorage.
  Future<Session> signIn(
    String email,
    String password, {
    bool keepSignedIn = true,
  }) async {
    final data = await ctx.api.post(
      '/api/auth/login',
      body: {'email': email.trim(), 'password': password},
      allowRefresh: false,
    );
    final session = Session.fromJson(_asMap(data));
    if (session.token.isEmpty) {
      throw const ApiException(500, 'A API não devolveu um token de acesso.');
    }
    ctx.api.setSession(
      session.token,
      session.refreshToken,
      persist: keepSignedIn,
    );
    return session;
  }

  // POST /api/auth/register
  Future<Session> register({
    required String businessName,
    required String businessSlug,
    required String ownerName,
    required String email,
    required String password,
    String timezone = 'America/Sao_Paulo',
  }) async {
    final data = await ctx.api.post(
      '/api/auth/register',
      body: {
        'business': {
          'name': businessName,
          'slug': businessSlug,
          'timezone': timezone,
        },
        'owner': {
          'name': ownerName,
          'email': email.trim(),
          'password': password,
        },
      },
      allowRefresh: false,
    );
    final session = Session.fromJson(_asMap(data));
    if (session.token.isNotEmpty) {
      ctx.api.setSession(session.token, session.refreshToken);
    }
    return session;
  }

  // GET /api/auth/me
  Future<Session> me() async {
    final data = await ctx.api.get('/api/auth/me');
    return Session.fromJson(_asMap(data));
  }

  // Ao abrir o painel eu tento reaproveitar a sessão guardada. Se o access
  // já venceu, o ApiClient renova sozinho na chamada ao /me.
  Future<Session?> restore() async {
    if (!ctx.api.hasStoredSession) return null;
    try {
      final me = _asMap(await ctx.api.get('/api/auth/me'));
      return Session.fromJson({
        ...me,
        'accessToken': ctx.api.token,
        'refreshToken': ctx.api.refreshTokenValue,
      });
    } on ApiException {
      ctx.api.clearSession();
      return null;
    }
  }

  // POST /api/auth/logout
  Future<void> signOutRemote() async {
    final rt = ctx.api.refreshTokenValue;
    if (rt == null || rt.isEmpty) return;
    try {
      await ctx.api.post(
        '/api/auth/logout',
        body: {'refreshToken': rt},
        allowRefresh: false,
      );
    } on ApiException {
      // Se o servidor não responder, saio localmente do mesmo jeito.
    }
  }

  void signOut() => ctx.api.clearSession();
}

class ServiceRepository {
  final RepositoryContext ctx;
  ServiceRepository(this.ctx);

  // GET /api/services
  Future<List<ServiceItem>> list() async {
    if (ctx.demoMode) return SampleData.services();
    final data = await ctx.api.get('/api/services');
    return _asList(data).map(ServiceItem.fromJson).toList();
  }

  // POST /api/services
  Future<ServiceItem> create(ServiceItem service) async {
    if (ctx.demoMode) {
      return service.copyWith(
          id: 'demo-${DateTime.now().microsecondsSinceEpoch}');
    }
    final data = await ctx.api.post('/api/services', body: service.toJson());
    return ServiceItem.fromJson(_asMap(data));
  }

  // PATCH /api/services/:id
  Future<ServiceItem> update(ServiceItem service) async {
    if (ctx.demoMode) return service;
    final data = await ctx.api
        .patch('/api/services/${service.id}', body: service.toJson());
    return ServiceItem.fromJson(_asMap(data));
  }

  // DELETE /api/services/:id (na API isso desativa o serviço, não apaga)
  Future<void> remove(String id) async {
    if (ctx.demoMode) return;
    await ctx.api.delete('/api/services/$id');
  }
}

class ScheduleRepository {
  final RepositoryContext ctx;
  ScheduleRepository(this.ctx);

  // GET /api/appointments?from=&to= (instante ISO com fuso, não data solta)
  Future<List<Appointment>> byDate(DateTime date) async {
    if (ctx.demoMode) return SampleData.appointmentsFor(date);
    final start = DateTime(date.year, date.month, date.day);
    return _range(start, start.add(const Duration(days: 1)));
  }

  Future<List<Appointment>> _range(DateTime from, DateTime to) async {
    final data = await ctx.api.get('/api/appointments', query: {
      'from': _instant(from),
      'to': _instant(to),
    });
    return _asList(data).map(Appointment.fromJson).toList();
  }

  // Mesma rota com o mês inteiro, para marcar no calendário os dias com horário.
  Future<Set<int>> bookedDaysOfMonth(DateTime month) async {
    if (ctx.demoMode) return SampleData.bookedDays(month);
    final first = DateTime(month.year, month.month, 1);
    final afterLast = DateTime(month.year, month.month + 1, 1);
    final appointments = await _range(first, afterLast);
    return appointments.map((a) => a.startAt.day).toSet();
  }

  // Cada mudança de status tem a sua rota no backend:
  // POST /api/appointments/:id/confirm | complete | cancel
  // Falta (NO_SHOW) ainda não existe na API, então eu recuso aqui em vez de
  // chamar uma rota que não existe.
  Future<void> setStatus(String id, AppointmentStatus status) async {
    if (ctx.demoMode) return;
    final action = switch (status) {
      AppointmentStatus.confirmed => 'confirm',
      AppointmentStatus.completed => 'complete',
      AppointmentStatus.cancelled => 'cancel',
      AppointmentStatus.noShow => null,
      AppointmentStatus.scheduled => null,
    };
    if (action == null) {
      throw ApiException(
        501,
        status == AppointmentStatus.noShow
            ? 'Registrar falta ainda não existe na API. Use "Cancelar horário" por enquanto.'
            : 'Não há ação para voltar um horário a "aguardando".',
      );
    }
    await ctx.api.post('/api/appointments/$id/$action');
  }

  // PATCH /api/appointments/:id/reschedule. Quem confere se o horário novo
  // está livre é o backend.
  Future<Appointment> reschedule(
    String id,
    DateTime startAt, {
    String? employeeId,
  }) async {
    final data = await ctx.api.patch(
      '/api/appointments/$id/reschedule',
      body: {
        'startAt': _instant(startAt),
        if (employeeId != null) 'employeeId': employeeId,
      },
    );
    return Appointment.fromJson(_asMap(data));
  }

  // POST /api/appointments. Os três IDs são UUID; para partir de um telefone,
  // resolvo o cliente antes em /api/customers/resolve.
  Future<Appointment> create({
    required String customerId,
    required String serviceId,
    required String employeeId,
    required DateTime startAt,
    String? notes,
  }) async {
    final data = await ctx.api.post('/api/appointments', body: {
      'customerId': customerId,
      'serviceId': serviceId,
      'employeeId': employeeId,
      'startAt': _instant(startAt),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    });
    return Appointment.fromJson(_asMap(data));
  }

  // GET /api/availability. De cada slot eu só uso o startAt.
  Future<List<DateTime>> availability(
    DateTime date,
    String serviceId, {
    String? employeeId,
    int limit = 20,
  }) async {
    if (ctx.demoMode) return const [];
    final data = _asMap(await ctx.api.get('/api/availability', query: {
      'serviceId': serviceId,
      'date': _isoDate(date),
      if (employeeId != null) 'employeeId': employeeId,
      'limit': limit,
    }));
    final slots = data['slots'];
    if (slots is! List) return const [];
    return slots
        .whereType<Map>()
        .map((e) =>
            DateTime.tryParse((e['startAt'] ?? e['start'] ?? '').toString())
                ?.toLocal())
        .whereType<DateTime>()
        .toList();
  }
}

class CustomerRepository {
  final RepositoryContext ctx;
  CustomerRepository(this.ctx);

  // POST /api/customers/resolve: acha o cliente pelo telefone ou cria um novo.
  Future<String> resolveByPhone(String phone, {String? name}) async {
    final data = await ctx.api.post('/api/customers/resolve', body: {
      'phone': phone.trim(),
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
    });
    return (_asMap(data)['id'] ?? '').toString();
  }
}

class ShiftRepository {
  final RepositoryContext ctx;
  ShiftRepository(this.ctx);

  // GET /api/business. A API guarda a jornada por dia da semana, então monto
  // o expediente do dia a partir dela e confiro se a data é dia fechado.
  Future<WorkShift> forDate(DateTime date) async {
    if (ctx.demoMode) return SampleData.shiftFor(date);

    final data = _asMap(await ctx.api.get('/api/business'));
    final slot = (data['slotIntervalMinutes'] as num?)?.toInt() ?? 30;

    final closed = (data['closedDays'] as List? ?? const []).any((d) {
      final raw = (d is Map ? d['date'] : null)?.toString() ?? '';
      final parsed = DateTime.tryParse(raw)?.toLocal();
      return parsed != null &&
          parsed.year == date.year &&
          parsed.month == date.month &&
          parsed.day == date.day;
    });

    final weekday = date.weekday % 7;
    final today = (data['hours'] as List? ?? const []).cast<dynamic>().firstWhere(
          (h) => h is Map && (h['dayOfWeek'] as num?)?.toInt() == weekday,
          orElse: () => null,
        );

    if (closed || today == null) {
      return WorkShift.initial(date).copyWith(slotMinutes: slot);
    }

    return WorkShift(
      date: DateTime(date.year, date.month, date.day),
      state: ShiftState.closed,
      hours: TimeRange(
        (today['opensAt'] as num?)?.toInt() ?? 9 * 60,
        (today['closesAt'] as num?)?.toInt() ?? 19 * 60,
      ),
      slotMinutes: slot,
    );
  }

  // PUT /api/business/hours. A jornada é semanal: salvar a segunda muda todas
  // as segundas. Para fechar uma data uso closed-days; para um intervalo,
  // time-blocks. O PUT troca a semana inteira, então junto os dias enviados
  // com os que já estão salvos (antes, abrir a quinta apagava os outros dias).
  Future<void> saveWeeklyHours(List<Map<String, int>> hours) async {
    if (ctx.demoMode) return;
    final current = _asMap(await ctx.api.get('/api/business'))['hours'];
    final changed = hours.map((h) => h['dayOfWeek']).toSet();
    final merged = <Map<String, int>>[
      for (final h in (current is List ? current : const []))
        if (h is Map && !changed.contains((h['dayOfWeek'] as num?)?.toInt()))
          {
            'dayOfWeek': (h['dayOfWeek'] as num).toInt(),
            'opensAt': (h['opensAt'] as num).toInt(),
            'closesAt': (h['closesAt'] as num).toInt(),
          },
      ...hours,
    ]..sort((a, b) => a['dayOfWeek']!.compareTo(b['dayOfWeek']!));
    await ctx.api.put('/api/business/hours', body: {'hours': merged});
  }

  // POST /api/business/closed-days. É o "amanhã é folga" da tela Encerrar.
  Future<void> closeDay(DateTime date, {String? reason}) async {
    if (ctx.demoMode) return;
    await ctx.api.post('/api/business/closed-days', body: {
      'date': _isoDate(date),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
  }

  // POST /api/time-blocks. As pausas do dia (almoço, café) viram bloqueio aqui,
  // e o agente para de oferecer esses horários.
  Future<void> addTimeBlock(
    DateTime startAt,
    DateTime endAt, {
    String? reason,
  }) async {
    if (ctx.demoMode) return;
    await ctx.api.post('/api/time-blocks', body: {
      'startAt': _instant(startAt),
      'endAt': _instant(endAt),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
  }

  // GET /api/time-blocks?from=&to=
  Future<List<Map<String, dynamic>>> timeBlocks(
      DateTime from, DateTime to) async {
    if (ctx.demoMode) return const [];
    final data = await ctx.api.get('/api/time-blocks', query: {
      'from': _instant(from),
      'to': _instant(to),
    });
    return _asList(data);
  }

  // DELETE /api/time-blocks/:id
  Future<void> removeTimeBlock(String id) async {
    if (ctx.demoMode) return;
    await ctx.api.delete('/api/time-blocks/$id');
  }
}

class MetricsRepository {
  final RepositoryContext ctx;
  MetricsRepository(this.ctx);

  // shortcut: a API ainda não tem rota de métricas; o painel soma os agendamentos
  // reais dos últimos 30 dias e dos 30 anteriores. Trocar pela rota quando existir.
  Future<DashboardMetrics> monthly(DateTime month, DateTime compareTo) async {
    if (ctx.demoMode) return SampleData.metrics();
    final hoje = DateTime.now();
    final fim = DateTime(hoje.year, hoje.month, hoje.day + 1);
    final ini = fim.subtract(const Duration(days: 30));
    final iniAnterior = ini.subtract(const Duration(days: 30));
    final todos = await ScheduleRepository(ctx)._range(iniAnterior, fim);
    final atual = todos.where((a) => !a.startAt.isBefore(ini)).toList();
    final anterior = todos.where((a) => a.startAt.isBefore(ini)).toList();

    bool feito(Appointment a) => a.status == AppointmentStatus.completed;
    int receita(Iterable<Appointment> l) => l.where(feito).fold(0, (s, a) => s + a.priceCents);
    int clientes(List<Appointment> l) => l.where(feito).map((a) => a.customerPhone ?? a.customerName).toSet().length;
    int semana(List<Appointment> l, DateTime de) {
      final ate = de.add(const Duration(days: 7));
      return receita(l.where((a) => !a.startAt.isBefore(de) && a.startAt.isBefore(ate)));
    }

    final feitos = atual.where(feito).toList();
    final r = receita(atual);
    final rAnterior = receita(anterior);
    final porServico = <String, int>{};
    for (final a in feitos) {
      porServico[a.serviceName] = (porServico[a.serviceName] ?? 0) + 1;
    }
    final ranking = porServico.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return DashboardMetrics(
      customersCount: clientes(atual),
      customersDelta: clientes(atual) - clientes(anterior),
      revenueCents: r,
      revenueDeltaPercent: rAnterior == 0 ? 0 : ((r - rAnterior) * 100 / rAnterior).round(),
      averageTicketCents: feitos.isEmpty ? 0 : r ~/ feitos.length,
      cancellationsCount: atual.where((a) => a.status == AppointmentStatus.cancelled).length,
      noShowCount: atual.where((a) => a.status == AppointmentStatus.noShow).length,
      revenueByWeek: [
        for (var i = 0; i < 4; i++)
          PeriodRevenue('Semana ${i + 1}', semana(anterior, iniAnterior.add(Duration(days: 7 * i))), semana(atual, ini.add(Duration(days: 7 * i)))),
      ],
      serviceShares: [
        for (final e in ranking.take(5)) ServiceShare(e.key, e.value, (e.value * 1000 / feitos.length).round() / 10),
      ],
    );
  }
}

class SettingsRepository {
  final RepositoryContext ctx;
  SettingsRepository(this.ctx);

  // GET /api/business
  // As configurações moram no próprio negócio. Token e segredo da Meta não vêm
  // nessa resposta, e o painel também nunca grava esses campos.
  Future<AgentSettings> load() async {
    if (ctx.demoMode) return const AgentSettings();
    final data = _asMap(await ctx.api.get('/api/business'));
    // GET /api/business/notification-settings: o número do dono que recebe os
    // avisos e o que o robô manda sozinho. O que nunca foi salvo vem no padrão.
    final n = _asMap(await ctx.api.get('/api/business/notification-settings'));
    // GET /api/business/bot-settings: robô ligado e sugestão de combo.
    final b = _asMap(await ctx.api.get('/api/business/bot-settings'));
    return AgentSettings(
      agentEnabled: b['enabled'] as bool? ?? true,
      upsellEnabled: b['upsell'] as bool? ?? true,
      agentPhone: (data['metaPhoneNumberId'] ?? '').toString(),
      ownerPhone: (n['ownerWhatsapp'] ?? '').toString(),
      notifyNewBooking: n['notifyNewBooking'] as bool? ?? true,
      notifyCancellation: n['notifyCancellation'] as bool? ?? true,
      notifyReschedule: n['notifyReschedule'] as bool? ?? true,
      dailySummary: n['dailySummary'] as bool? ?? true,
      reminderEnabled: n['customerReminders'] as bool? ?? true,
      afterServiceMessage: n['afterServiceMessage'] as bool? ?? true,
      reviewUrl: (n['reviewUrl'] ?? '').toString(),
      returnReminderDays: (n['returnReminderDays'] as num?)?.toInt() ?? 30,
    );
  }

  // PUT /api/business/notification-settings recebe o objeto inteiro: leio o
  // atual para manter horários de resumo e silêncio, que o painel não edita.
  // Robô ligado e sugestão de combo vão para bot-settings; pagamento antecipado e integrações ainda não têm campo na API.
  Future<AgentSettings> save(AgentSettings settings) async {
    if (ctx.demoMode) return settings;
    final current =
        _asMap(await ctx.api.get('/api/business/notification-settings'));
    final phone = settings.ownerPhone.trim();
    final link = settings.reviewUrl.trim();
    await ctx.api.put('/api/business/notification-settings', body: {
      ...current,
      'ownerWhatsapp': phone.isEmpty ? null : phone,
      'notifyNewBooking': settings.notifyNewBooking,
      'notifyCancellation': settings.notifyCancellation,
      'notifyReschedule': settings.notifyReschedule,
      'dailySummary': settings.dailySummary,
      'customerReminders': settings.reminderEnabled,
      'afterServiceMessage': settings.afterServiceMessage,
      'reviewUrl': link.isEmpty ? null : link,
      'returnReminderDays': settings.returnReminderDays,
    });
    final bot = _asMap(await ctx.api.get('/api/business/bot-settings'));
    if (bot['enabled'] != settings.agentEnabled || bot['upsell'] != settings.upsellEnabled) {
      await ctx.api.put('/api/business/bot-settings', body: {
        ...bot,
        'enabled': settings.agentEnabled,
        'upsell': settings.upsellEnabled,
      });
    }
    return load();
  }
}

class NotificationRepository {
  final RepositoryContext ctx;
  NotificationRepository(this.ctx);

  // GET /api/notifications: o que os clientes fizeram pelo WhatsApp, 14 dias.
  Future<List<AppNotification>> feed() async {
    if (ctx.demoMode) return const [];
    final data = await ctx.api.get('/api/notifications');
    return _asList(data).map(AppNotification.fromEvent).toList();
  }

  // POST /api/notifications/read. Sem ids, marca todas.
  Future<void> markRead([List<String>? ids]) async {
    if (ctx.demoMode) return;
    await ctx.api.post('/api/notifications/read',
        body: ids == null ? <String, dynamic>{} : {'ids': ids});
  }
}

Map<String, dynamic> _asMap(dynamic data) {
  if (data is Map<String, dynamic>) {
    final inner = data['data'];
    if (inner is Map<String, dynamic>) return inner;
    return data;
  }
  return const {};
}

List<Map<String, dynamic>> _asList(dynamic data) {
  if (data is List) return data.whereType<Map<String, dynamic>>().toList();
  if (data is Map<String, dynamic>) {
    for (final key in ['data', 'items', 'results']) {
      final inner = data[key];
      if (inner is List) return inner.whereType<Map<String, dynamic>>().toList();
    }
  }
  return const [];
}

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// A API exige ISO-8601 com fuso. Em UTC a data já sai com Z no final.
String _instant(DateTime d) => d.toUtc().toIso8601String();

class BotRepository {
  final RepositoryContext ctx;
  BotRepository(this.ctx);

  // GET /api/business/bot-settings: o que não foi salvo vem no padrão.
  Future<BotSettings> load() async {
    if (ctx.demoMode) return const BotSettings({'enabled': true, 'assistantName': 'Lia', 'segment': 'barbearia', 'upsell': true, 'promotions': [], 'faq': []});
    return BotSettings(_asMap(await ctx.api.get('/api/business/bot-settings')));
  }

  // PUT com o objeto inteiro: só o dono salva.
  Future<BotSettings> save(BotSettings settings) async {
    if (ctx.demoMode) return settings;
    return BotSettings(_asMap(await ctx.api.put('/api/business/bot-settings', body: settings.raw)));
  }

  Future<BotConnection> connection() async {
    if (ctx.demoMode) return const BotConnection(provider: 'none', state: 'not_configured');
    return BotConnection.fromJson(_asMap(await ctx.api.get('/api/bot/connection')));
  }

  Future<BotConnection> restart() async =>
      BotConnection.fromJson(_asMap(await ctx.api.post('/api/bot/connection/restart')));

  Future<BotConnection> logout() async =>
      BotConnection.fromJson(_asMap(await ctx.api.post('/api/bot/connection/logout')));

  // Código de 8 letras para digitar no celular do robô (Aparelhos conectados)
  // e o QR para escanear, quando a Evolution devolve.
  // `phone`: número do robô com DDI e DDD; sem ele, a Evolution devolve só o QR.
  Future<({String? code, String? qr})> pair({String? phone}) async {
    final r = _asMap(await ctx.api.post('/api/bot/connection/pair', body: {if (phone != null) 'phone': phone}));
    return (code: r['pairingCode'] as String?, qr: r['qrBase64'] as String?);
  }
}