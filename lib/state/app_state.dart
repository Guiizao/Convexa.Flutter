import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../api/prefs_store.dart';
import '../api/repositories.dart';
import '../api/sample_data.dart';
import '../models/models.dart';
import '../theme/palettes.dart';
import '../theme/tokens.dart';

enum LoadStatus { idle, loading, ready, failed }

class AppState extends ChangeNotifier {
  AppState({
    ApiClient? client,
    ScheduleRepository? schedule,
    ShiftRepository? shifts,
  })
      : _ctx = RepositoryContext(api: client ?? ApiClient()) {
    auth = AuthRepository(_ctx);
    services = ServiceRepository(_ctx);
    this.schedule = schedule ?? ScheduleRepository(_ctx);
    this.shifts = shifts ?? ShiftRepository(_ctx);
    metricsRepo = MetricsRepository(_ctx);
    settingsRepo = SettingsRepository(_ctx);
    notificationsRepo = NotificationRepository(_ctx);
    bot = BotRepository(_ctx);
    // Se há sessão guardada, mostro um splash até o restore terminar, para a
    // tela de login não piscar.
    _restoring = _ctx.api.hasStoredSession;
    // Tema escolhido neste aparelho volta ao abrir o painel.
    final salvo = _prefs.read(_kPalette);
    for (final p in AppPalette.values) {
      if (p.name == salvo) _palette = p;
    }
    _isDark = _prefs.read(_kDark) != 'false';
  }

  static const _kPalette = 'convexa.theme.palette';
  static const _kDark = 'convexa.theme.dark';
  final PrefsStore _prefs = PrefsStore();

  final RepositoryContext _ctx;
  late final AuthRepository auth;
  late final ServiceRepository services;
  late final ScheduleRepository schedule;
  late final ShiftRepository shifts;
  late final MetricsRepository metricsRepo;
  late final SettingsRepository settingsRepo;
  late final NotificationRepository notificationsRepo;
  late final BotRepository bot;

  // Notificação nova (cliente marcou, cancelou ou remarcou pelo WhatsApp)
  // aparece sozinha: confiro a API a cada 30 segundos enquanto há sessão.
  static const notificationPollInterval = Duration(seconds: 30);
  Timer? _notificationPoll;

  bool _isDark = true;
  AppPalette _palette = AppPalette.convexa;
  Session? _session;
  bool _demoMode = false;
  bool _restoring = false;

  LoadStatus _status = LoadStatus.idle;
  String? _errorMessage;
  bool _sessionExpired = false;
  bool _refreshing = false;
  DateTime? _lastSyncedAt;

  DateTime _selectedDate = _today();
  DateTime _visibleMonth = DateTime(_today().year, _today().month);

  List<ServiceItem> _serviceList = const [];
  List<Appointment> _appointments = const [];
  Set<int> _bookedDays = const {};
  WorkShift _shift = WorkShift.initial(_today());
  WorkShift? _tomorrowPlan;
  AgentSettings _settings = const AgentSettings();
  DashboardMetrics _metrics = const DashboardMetrics();
  List<AppNotification> _notifications = const [];

  bool get isDark => _isDark;
  AppPalette get palette => _palette;
  AppColors get colors => _palette.colors(_isDark);
  bool get isSignedIn => _session != null;
  bool get demoMode => _demoMode;
  bool get isRestoringSession => _restoring;
  Session? get session => _session;
  LoadStatus get status => _status;
  String? get errorMessage => _errorMessage;
  bool get isRefreshing => _refreshing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get isLoading => _status == LoadStatus.loading;

  DateTime get selectedDate => _selectedDate;
  DateTime get visibleMonth => _visibleMonth;
  List<ServiceItem> get serviceList => _serviceList;
  List<ServiceItem> get activeServices =>
      _serviceList.where((s) => s.active).toList();
  List<Appointment> get appointments => _appointments;
  Set<int> get bookedDays => _bookedDays;
  WorkShift get shift => _shift;
  WorkShift? get tomorrowPlan => _tomorrowPlan;
  AgentSettings get settings => _settings;
  DashboardMetrics get metrics => _metrics;
  List<AppNotification> get notifications => _notifications;
  int get unreadCount => _notifications.where((n) => !n.read).length;

  bool get isToday => _isSameDay(_selectedDate, _today());
  bool get shiftOpen => _shift.state == ShiftState.open;

  List<Appointment> get bookedAppointments => _appointments
      .where((a) => a.status != AppointmentStatus.cancelled)
      .toList()
    ..sort((a, b) => a.startAt.compareTo(b.startAt));

  int get expectedRevenueCents => bookedAppointments
      .where((a) => a.status != AppointmentStatus.noShow)
      .fold(0, (sum, a) => sum + a.priceCents);

  int get confirmedRevenueCents => bookedAppointments
      .where((a) => a.status == AppointmentStatus.completed)
      .fold(0, (sum, a) => sum + a.priceCents);

  // Marca da conta (Configurações > Aparência): nome, logo e paleta que todo
  // mundo desta empresa vê ao entrar.
  String? _brandName;
  String? _brandLogoUrl;
  String? get brandName => _brandName;
  String? get brandLogoUrl => _brandLogoUrl;

  void _applyBrand(Map<String, dynamic> appearance) {
    final name = (appearance['displayName'] as String?)?.trim();
    final logo = (appearance['logoUrl'] as String?)?.trim();
    _brandName = name == null || name.isEmpty ? null : name;
    _brandLogoUrl = logo == null || logo.isEmpty ? null : logo;
    // A paleta da marca vale para quem ainda não escolheu uma neste aparelho.
    if (_prefs.read(_kPalette) != null) return;
    for (final p in AppPalette.values) {
      if (p.name == appearance['palette']) _palette = p;
    }
  }

  // Só o dono salva; devolve a mensagem de erro ou null.
  Future<String?> saveBrand({String? name, String? logoUrl}) async {
    try {
      final current = await bot.load();
      final appearance = {
        ...current.appearance,
        'palette': _palette.name,
        'displayName': (name ?? '').trim().isEmpty ? null : name!.trim(),
        'logoUrl': (logoUrl ?? '').trim().isEmpty ? null : logoUrl!.trim(),
      };
      final saved = await bot.save(current.copyWith({'appearance': appearance}));
      _applyBrand(saved.appearance);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.statusCode == 403 ? 'Só o dono da conta muda a marca.' : _mutationError(e);
    }
  }

  void setPalette(AppPalette next) {
    if (next == _palette) return;
    _palette = next;
    _prefs.write(_kPalette, next.name);
    notifyListeners();
  }

  void setDark(bool dark) {
    if (dark == _isDark) return;
    _isDark = dark;
    _prefs.write(_kDark, '$dark');
    notifyListeners();
  }

  void toggleTheme() => setDark(!_isDark);

  Future<void> signIn(
    String email,
    String password, {
    bool keepSignedIn = true,
  }) async {
    _status = LoadStatus.loading;
    _errorMessage = null;
    notifyListeners();
    try {
      _ctx.demoMode = false;
      _demoMode = false;
      _session = await auth.signIn(email, password, keepSignedIn: keepSignedIn);
      await _loadWorkspace();
      _status = LoadStatus.ready;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _status = LoadStatus.failed;
      _session = null;
    }
    notifyListeners();
  }

  Future<void> restoreSession() async {
    if (!_restoring) return;
    try {
      final restored = await auth.restore();
      if (restored != null && restored.token.isNotEmpty) {
        _session = restored;
        _status = LoadStatus.loading;
        notifyListeners();
        await _loadWorkspace();
        _status = LoadStatus.ready;
      }
    } on ApiException {
      _session = null;
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  Future<void> enterDemoMode() async {
    _ctx.demoMode = true;
    _demoMode = true;
    _errorMessage = null;
    _session = const Session(
      token: '',
      businessId: 'demo',
      businessName: 'Barbearia Demonstração',
      userName: 'Operador',
      userEmail: 'demo@convexa.app',
    );
    _status = LoadStatus.loading;
    notifyListeners();
    await _loadWorkspace();
    _notifications = SampleData.notifications(_selectedDate);
    _status = LoadStatus.ready;
    notifyListeners();
  }

  void signOut({String? message}) {
    _settingsLoaded = false;
    // Quando é a própria pessoa que sai, aviso o servidor para revogar o
    // refresh token. Se a rede falhar, a saída acontece igual.
    if (message == null && !_demoMode) {
      unawaited(auth.signOutRemote());
    }
    auth.signOut();
    _ctx.demoMode = false;
    _demoMode = false;
    _restoring = false;
    _notificationPoll?.cancel();
    _notificationPoll = null;
    _session = null;
    _status = message == null ? LoadStatus.idle : LoadStatus.failed;
    _errorMessage = message;
    _sessionExpired = false;
    _refreshing = false;
    _lastSyncedAt = null;
    _serviceList = const [];
    _appointments = const [];
    _bookedDays = const {};
    _notifications = const [];
    _shift = WorkShift.initial(_today());
    _tomorrowPlan = null;
    _selectedDate = _today();
    _visibleMonth = DateTime(_today().year, _today().month);
    notifyListeners();
  }

  // Token recusado no meio do uso: derrubo a sessão com aviso, em vez de
  // deixar a tela vazia como se não houvesse dado.
  bool _handleAuthFailure(ApiException e) {
    if (!e.isUnauthorized || _demoMode) return false;
    _sessionExpired = true;
    return true;
  }

  String _mutationError(ApiException e) {
    if (e.isUnauthorized && !_demoMode) {
      signOut(message: 'Sua sessão expirou. Entre novamente.');
    }
    return e.message;
  }

  void _finishLoadCycle() {
    if (_sessionExpired) {
      _sessionExpired = false;
      signOut(message: 'Sua sessão expirou. Entre novamente.');
      return;
    }
    _lastSyncedAt = DateTime.now();
  }

  Future<void> _loadWorkspace() async {
    await Future.wait([
      _loadServices(),
      _loadDay(_selectedDate),
      _loadMonth(_visibleMonth),
      _loadSettings(),
      _loadMetrics(),
      _loadNotifications(),
    ]);
    _finishLoadCycle();
    _startNotificationPoll();
  }

  // Dispensada some da lista nesta sessão, mesmo que a API ainda a devolva como lida.
  final Set<String> _dismissed = {};

  Future<void> _loadNotifications() async {
    if (_demoMode) return;
    try {
      _notifications = (await notificationsRepo.feed())
          .where((n) => !_dismissed.contains(n.id))
          .toList();
    } on ApiException catch (e) {
      _handleAuthFailure(e);
    }
  }

  void _startNotificationPoll() {
    if (_demoMode || _session == null || _notificationPoll != null) return;
    _notificationPoll = Timer.periodic(notificationPollInterval, (_) async {
      if (_session == null) return;
      final before = _notifications.where((n) => !n.read).length;
      await _loadNotifications();
      // Chegou pedido novo: a agenda do dia também muda.
      if (_notifications.where((n) => !n.read).length > before) {
        await _loadDay(_selectedDate);
      }
      if (_sessionExpired) return _finishLoadCycle();
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _notificationPoll?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    notifyListeners();
    await _loadWorkspace();
    _refreshing = false;
    if (_session != null) _status = LoadStatus.ready;
    notifyListeners();
  }

  Future<void> _loadServices() async {
    try {
      _serviceList = await services.list();
    } on ApiException catch (e) {
      _handleAuthFailure(e);
      _serviceList = const [];
    }
  }

  int _dayLoadGeneration = 0;
  int _monthLoadGeneration = 0;

  Future<void> _loadDay(DateTime date) async {
    final generation = ++_dayLoadGeneration;
    bool isCurrent() =>
        generation == _dayLoadGeneration && _isSameDay(date, _selectedDate);
    try {
      final loaded = await schedule.byDate(date);
      if (!isCurrent()) return;
      _appointments = loaded;
    } on ApiException catch (e) {
      if (!isCurrent()) return;
      _handleAuthFailure(e);
      _appointments = const [];
    }
    try {
      final loaded = await shifts.forDate(date);
      if (!isCurrent()) return;
      _shift = loaded.copyWith(
        activeServiceIds: loaded.activeServiceIds.isEmpty
            ? _serviceList.where((s) => s.active).map((s) => s.id).toSet()
            : loaded.activeServiceIds,
      );
    } on ApiException catch (e) {
      if (!isCurrent()) return;
      _handleAuthFailure(e);
      _shift = WorkShift.initial(date).copyWith(
        activeServiceIds:
            _serviceList.where((s) => s.active).map((s) => s.id).toSet(),
      );
    }
  }

  Future<void> _loadMonth(DateTime month) async {
    final generation = ++_monthLoadGeneration;
    bool isCurrent() =>
        generation == _monthLoadGeneration &&
        month.year == _visibleMonth.year &&
        month.month == _visibleMonth.month;
    try {
      final loaded = await schedule.bookedDaysOfMonth(month);
      if (!isCurrent()) return;
      _bookedDays = loaded;
    } on ApiException catch (e) {
      if (!isCurrent()) return;
      _handleAuthFailure(e);
      _bookedDays = const {};
    }
  }

  // A tela Robô salva por fora; recarrego para Configurações não mostrar o antigo.
  Future<void> reloadSettings() async {
    await _loadSettings();
    notifyListeners();
  }

  // Só pode salvar o que foi lido da API: com a leitura falha, a tela mostra os
  // valores padrão e salvar apagaria o WhatsApp do dono e religaria o robô.
  bool _settingsLoaded = false;

  Future<void> _loadSettings() async {
    try {
      _settings = await settingsRepo.load();
      _settingsLoaded = true;
      _applyBrand((await bot.load()).appearance);
    } on ApiException catch (e) {
      _handleAuthFailure(e);
      if (!_settingsLoaded) _settings = const AgentSettings();
    }
  }

  Future<void> _loadMetrics() async {
    final now = DateTime.now();
    try {
      _metrics = await metricsRepo.monthly(
        DateTime(now.year, now.month),
        DateTime(now.year, now.month - 1),
      );
    } on ApiException catch (e) {
      _handleAuthFailure(e);
      _metrics = const DashboardMetrics();
    }
  }

  // Se o dia escolhido é de outro mês, o calendário vai junto.
  Future<void> selectDate(DateTime date) async {
    _selectedDate = DateTime(date.year, date.month, date.day);
    final monthChanged = _visibleMonth.year != date.year ||
        _visibleMonth.month != date.month;
    if (monthChanged) _visibleMonth = DateTime(date.year, date.month);
    notifyListeners();
    await _loadDay(_selectedDate);
    if (monthChanged) await _loadMonth(_visibleMonth);
    _finishLoadCycle();
    notifyListeners();
  }

  Future<void> showMonth(DateTime month) async {
    _visibleMonth = DateTime(month.year, month.month);
    notifyListeners();
    await _loadMonth(_visibleMonth);
    _finishLoadCycle();
    notifyListeners();
  }

  bool get canOpenShift =>
      _shift.hours.isValid &&
      _shift.activeServiceIds.isNotEmpty &&
      _shift.state != ShiftState.open;

  String? get openBlockReason {
    if (_shift.state == ShiftState.open) return 'O expediente já está aberto.';
    if (!_shift.hours.isValid) {
      return 'O horário de encerramento precisa ser depois do de abertura.';
    }
    if (_shift.activeServiceIds.isEmpty) {
      return 'Ative pelo menos um serviço antes de abrir.';
    }
    return null;
  }

  void updateShiftHours(TimeRange hours) {
    _shift = _shift.copyWith(hours: hours);
    notifyListeners();
  }

  void updateSlotMinutes(int minutes) {
    _shift = _shift.copyWith(slotMinutes: minutes);
    notifyListeners();
  }

  void toggleShiftService(String serviceId) {
    final next = Set<String>.from(_shift.activeServiceIds);
    if (!next.remove(serviceId)) next.add(serviceId);
    _shift = _shift.copyWith(activeServiceIds: next);
    notifyListeners();
  }

  // Devolvo o motivo da recusa, ou null se a pausa couber. Confiro a janela do
  // dia, as outras pausas e os horários já marcados.
  String? validateBreak(TimeRange range) {
    if (!range.isValid) return 'O fim precisa ser depois do início.';
    if (range.startMinutes < _shift.hours.startMinutes ||
        range.endMinutes > _shift.hours.endMinutes) {
      return 'A pausa precisa caber dentro do horário de atendimento.';
    }
    for (final b in _shift.breaks) {
      if (range.startMinutes < b.range.endMinutes &&
          b.range.startMinutes < range.endMinutes) {
        return 'Esse intervalo já está ocupado pela pausa "${b.label}".';
      }
    }
    for (final a in bookedAppointments) {
      final start = a.startAt.hour * 60 + a.startAt.minute;
      final end = start + a.durationMinutes;
      if (range.startMinutes < end && start < range.endMinutes) {
        return '${a.customerName} tem horário marcado nesse intervalo.';
      }
    }
    return null;
  }

  String? addBreak(TimeRange range, String label) {
    final problem = validateBreak(range);
    if (problem != null) return problem;
    final next = List<ShiftBreak>.from(_shift.breaks)
      ..add(ShiftBreak(
        id: 'brk-${DateTime.now().microsecondsSinceEpoch}',
        range: range,
        label: label,
      ))
      ..sort((a, b) => a.range.startMinutes.compareTo(b.range.startMinutes));
    _shift = _shift.copyWith(breaks: next);
    notifyListeners();
    return null;
  }

  void removeBreak(String id) {
    _shift = _shift.copyWith(
      breaks: _shift.breaks.where((b) => b.id != id).toList(),
    );
    notifyListeners();
  }

  // Abrir o expediente grava a janela como jornada daquele dia da semana, que é
  // como o backend guarda horário, e manda cada pausa como bloqueio.
  Future<void> _persistHours(WorkShift shift) async {
    await shifts.saveWeeklyHours([
      {
        'dayOfWeek': shift.date.weekday % 7,
        'opensAt': shift.hours.startMinutes,
        'closesAt': shift.hours.endMinutes,
      },
    ]);
    for (final b in shift.breaks) {
      final day = shift.date;
      await shifts.addTimeBlock(
        day.add(Duration(minutes: b.range.startMinutes)),
        day.add(Duration(minutes: b.range.endMinutes)),
        reason: b.label,
      );
    }
  }

  Future<String?> openShift() async {
    final blocked = openBlockReason;
    if (blocked != null) return blocked;
    final next = _shift.copyWith(
      state: ShiftState.open,
      openedAt: DateTime.now(),
    );
    _shift = next;
    notifyListeners();
    try {
      await _persistHours(next);
      return null;
    } on ApiException catch (e) {
      _shift = next.copyWith(state: ShiftState.closed);
      notifyListeners();
      return _mutationError(e);
    }
  }

  Future<String?> closeShift({WorkShift? tomorrow}) async {
    final previous = _shift;
    final next = _shift.copyWith(
      state: ShiftState.finished,
      closedAt: DateTime.now(),
    );
    _shift = next;
    _tomorrowPlan = tomorrow;
    notifyListeners();
    try {
      if (tomorrow != null) {
        if (tomorrow.state == ShiftState.closed) {
          await shifts.closeDay(tomorrow.date, reason: 'Folga');
        } else {
          await _persistHours(tomorrow);
        }
      }
      return null;
    } on ApiException catch (e) {
      _shift = previous;
      notifyListeners();
      return _mutationError(e);
    }
  }

  Future<String?> reopenShift() async {
    final previous = _shift;
    final next = _shift.copyWith(state: ShiftState.open, closedAt: null);
    _shift = next;
    notifyListeners();
    try {
      await _persistHours(next);
      return null;
    } on ApiException catch (e) {
      _shift = previous;
      notifyListeners();
      return _mutationError(e);
    }
  }

  // Atualizo a tela na hora e só depois chamo a API. Se ela recusar, volto ao
  // estado anterior e devolvo a mensagem para a tela mostrar.
  Future<String?> setAppointmentStatus(
      String id, AppointmentStatus status) async {
    final index = _appointments.indexWhere((a) => a.id == id);
    if (index < 0) return null;
    final previous = _appointments;
    final next = List<Appointment>.from(_appointments);
    next[index] = next[index].copyWith(status: status);
    _appointments = next;
    notifyListeners();
    try {
      await schedule.setStatus(id, status);
      return null;
    } on ApiException catch (e) {
      _appointments = previous;
      notifyListeners();
      return _mutationError(e);
    }
  }

  Future<String?> saveService(ServiceItem service) async {
    try {
      if (service.id.isEmpty) {
        final created = await services.create(service);
        _serviceList = [..._serviceList, created];
      } else {
        final updated = await services.update(service);
        _serviceList = _serviceList
            .map((s) => s.id == updated.id ? updated : s)
            .toList();
      }
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return _mutationError(e);
    }
  }

  Future<String?> deleteService(String id) async {
    final previous = _serviceList;
    _serviceList = _serviceList.where((s) => s.id != id).toList();
    notifyListeners();
    try {
      await services.remove(id);
      return null;
    } on ApiException catch (e) {
      _serviceList = previous;
      notifyListeners();
      return _mutationError(e);
    }
  }

  Future<String?> saveSettings(AgentSettings next) async {
    if (!_settingsLoaded && !_demoMode) {
      return 'Não consegui carregar as configurações. Atualize a página antes de salvar.';
    }
    final previous = _settings;
    _settings = next;
    notifyListeners();
    try {
      _settings = await settingsRepo.save(next);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      _settings = previous;
      notifyListeners();
      return _mutationError(e);
    }
  }

  void markNotificationsRead() {
    if (unreadCount == 0) return;
    _notifications = _notifications.map((n) => n.markedRead()).toList();
    notifyListeners();
    unawaited(notificationsRepo.markRead().catchError((_) {}));
  }

  void dismissNotification(String id) {
    _dismissed.add(id);
    _notifications = _notifications.where((n) => n.id != id).toList();
    notifyListeners();
    unawaited(notificationsRepo.markRead([id]).catchError((_) {}));
  }

  // Confirmar ou recusar pela notificação. O horário pode ser de outro dia, que
  // não está carregado na agenda; por isso chamo a API direto. A API grava o
  // evento e o n8n avisa o cliente pelo WhatsApp.
  Future<String?> answerBooking(
      AppNotification notification, AppointmentStatus status) async {
    final appointment = notification.appointment;
    if (appointment == null) return null;
    try {
      await schedule.setStatus(appointment.id, status);
      dismissNotification(notification.id);
      await _loadDay(_selectedDate);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return _mutationError(e);
    }
  }

  // Com o profissional do horário: a lista não repete hora e a remarcação
  // fica com a mesma pessoa.
  Future<List<DateTime>> freeSlots(DateTime date, String serviceId,
      {String? employeeId}) async {
    try {
      return await schedule.availability(date, serviceId,
          employeeId: employeeId, limit: 100);
    } on ApiException catch (e) {
      _mutationError(e);
      return const [];
    }
  }

  Future<String?> rescheduleAppointment(String id, DateTime startAt) async {
    try {
      await schedule.reschedule(id, startAt);
      // O pedido foi resolvido: some da lista, como ao confirmar ou recusar.
      for (final n in _notifications.where((n) =>
          n.appointment?.id == id && n.kind == NotificationKind.newBooking)) {
        _dismissed.add(n.id);
      }
      _notifications =
          _notifications.where((n) => !_dismissed.contains(n.id)).toList();
      await Future.wait([_loadDay(_selectedDate), _loadMonth(_visibleMonth)]);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return _mutationError(e);
    }
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado na árvore de widgets.');
    return scope!.notifier!;
  }

  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado na árvore de widgets.');
    return scope!.notifier!;
  }
}
