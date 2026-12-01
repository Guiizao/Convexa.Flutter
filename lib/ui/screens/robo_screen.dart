import 'dart:convert';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../models/bot_settings.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../components/buttons.dart';
import '../components/inputs.dart';
import '../components/primitives.dart';

// Tela do robô de WhatsApp: liga e desliga, conecta o número e edita o que
// ele fala (apresentação, dados da loja, promoções e perguntas frequentes).
class RoboScreen extends StatefulWidget {
  const RoboScreen({super.key});

  @override
  State<RoboScreen> createState() => _RoboScreenState();
}

const _textKeys = [
  'assistantName',
  'ownerName',
  'greeting',
  'address',
  'addressReference',
  'openingHoursText',
  'payment',
  'parking',
  'instagram',
  'discountPolicy',
];

const _weekdays = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];

class _RoboScreenState extends State<RoboScreen> {
  BotSettings? _saved;
  BotSettings? _draft;
  BotConnection? _connection;
  String? _error;
  bool _saving = false;
  bool _busy = false;
  final _fields = {for (final k in _textKeys) k: TextEditingController()};

  @override
  void initState() {
    super.initState();
    for (final c in _fields.values) {
      c.addListener(() => setState(() {}));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final repo = AppScope.read(context).bot;
    try {
      final s = await repo.load();
      if (!mounted) return;
      setState(() {
        _saved = s;
        _draft = s;
        _error = null;
        for (final k in _textKeys) {
          _fields[k]!.text = s.text(k);
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    try {
      final c = await repo.connection();
      if (mounted) setState(() => _connection = c);
    } on ApiException {
      if (mounted) setState(() => _connection = const BotConnection(provider: 'none', state: 'unknown'));
    }
  }

  // O que vai no PUT: o rascunho com os campos de texto (vazio vira null).
  BotSettings get _current {
    final texts = {
      for (final k in _textKeys) k: _fields[k]!.text.trim().isEmpty ? null : _fields[k]!.text.trim(),
    };
    texts['assistantName'] ??= 'Lia';
    return _draft!.copyWith(texts);
  }

  bool get _dirty => _saved != null && jsonEncode(_saved!.raw) != jsonEncode(_current.raw);

  void _patch(Map<String, dynamic> changes) => setState(() => _draft = _draft!.copyWith(changes));

  void _toast(String message, {bool error = false}) {
    final c = context.colors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message, style: AppType.small.copyWith(color: c.t1)),
      backgroundColor: error ? c.redWash : c.surf,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: BorderSide(color: error ? c.red : c.border),
      ),
    ));
  }

  Future<void> _save({BotSettings? only}) async {
    setState(() => _saving = true);
    final state = AppScope.read(context);
    try {
      final s = await state.bot.save(only ?? _current);
      if (!mounted) return;
      setState(() {
        _saved = s;
        _draft = only == null ? s : _draft!.copyWith({'enabled': s.enabled});
        _saving = false;
      });
      await state.reloadSettings();
      if (!mounted) return;
      _toast(only != null
          ? (s.enabled ? 'Robô ligado. Ele volta a responder os clientes.' : 'Robô desligado. Ninguém recebe resposta automática.')
          : 'Robô salvo. As próximas conversas já usam as mudanças.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.statusCode == 403 ? 'Só o dono da conta pode mudar o robô.' : e.message, error: true);
    }
  }

  // Ligar e desligar salva na hora, sem levar junto o resto do rascunho.
  Future<void> _toggle(bool on) => _save(only: _saved!.copyWith({'enabled': on}));

  Future<void> _connectionAction(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.code == 'BOT_PROVIDER_NOT_CONFIGURED' ? 'A conexão do WhatsApp não está configurada neste servidor.' : e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // O número do robô é digitado na hora: nunca vem fixo do servidor.
  Future<String?> _askPhone() {
    final ctrl = TextEditingController();
    String? erro;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          void confirmar() {
            final d = ctrl.text.replaceAll(RegExp(r'\D'), '');
            // Em branco: conecta pelo QR Code.
            if (d.isNotEmpty && (d.length < 12 || d.length > 13)) return setD(() => erro = 'Use DDI + DDD + número, ex.: 5514999990000');
            Navigator.pop(ctx, d);
          }

          return AlertDialog(
            title: const Text('Número do robô'),
            content: SizedBox(
              width: 360,
              child: AppTextField(
                label: 'WhatsApp que vai virar o robô',
                controller: ctrl,
                hint: '5514999990000',
                helper: 'Em branco: conecta pelo QR Code. Com número: 55 + DDD (não use o do dono).',
                error: erro,
                keyboardType: TextInputType.phone,
                onSubmitted: (_) => confirmar(),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              TextButton(onPressed: confirmar, child: const Text('Conectar')),
            ],
          );
        },
      ),
    ).whenComplete(ctrl.dispose);
  }

  Future<void> _pair() async {
    final phone = await _askPhone();
    if (phone == null || !mounted) return;
    await _connectionAction(() async {
        final bot = AppScope.read(context).bot;
        final r = await bot.pair(phone: phone.isEmpty ? null : phone);
        if (!mounted) return;
        await showDialog<void>(context: context, builder: (_) => _PairDialog(code: r.code, qr: r.qr));
        final c = await bot.connection();
        if (mounted) setState(() => _connection = c);
      });
  }

  Future<void> _restart() => _connectionAction(() async {
        final c = await AppScope.read(context).bot.restart();
        if (!mounted) return;
        setState(() => _connection = c);
        _toast('Conexão reiniciada.');
      });

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desconectar o número do robô?'),
        content: const Text('O robô para de receber mensagens até você conectar de novo com um código novo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Desconectar')),
        ],
      ),
    );
    if (ok != true) return;
    await _connectionAction(() async {
      final c = await AppScope.read(context).bot.logout();
      if (mounted) setState(() => _connection = c);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return InfoBanner(
        tone: BannerTone.danger,
        message: 'Não consegui carregar o robô: $_error',
        action: AppButton(label: 'Tentar de novo', size: ButtonSize.small, onPressed: _load),
      );
    }
    if (_draft == null) return const Center(child: Padding(padding: EdgeInsets.all(Space.xxl), child: CircularProgressIndicator()));
    final s = _draft!;
    final business = AppScope.of(context).session?.businessName ?? 'sua empresa';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_dirty) ...[
          InfoBanner(
            tone: BannerTone.warning,
            message: 'Você tem alterações não salvas.',
            action: AppButton(label: 'Salvar agora', size: ButtonSize.small, loading: _saving, onPressed: _save),
          ),
          const SizedBox(height: Space.lg),
        ],
        _StatusCard(
          enabled: _saved!.enabled,
          connection: _connection,
          busy: _busy || _saving,
          onToggle: _toggle,
          onPair: _pair,
          onRestart: _restart,
          onLogout: _logout,
        ),
        const SizedBox(height: Space.lg),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                title: 'Como o robô se apresenta',
                subtitle: 'É a primeira mensagem que o cliente recebe.',
              ),
              _Pair(
                AppTextField(label: 'Nome da assistente', controller: _fields['assistantName']!, hint: 'Ex.: Navi, Lia, Zeca', icon: Icons.smart_toy_outlined),
                AppTextField(label: 'Seu nome (dono ou profissional)', controller: _fields['ownerName']!, hint: 'Ex.: Miguel', icon: Icons.person_outline_rounded),
              ),
              const SizedBox(height: Space.md),
              _Pair(
                AppSelect<String>(
                  label: 'Tipo de negócio',
                  value: s.segment,
                  options: BotSettings.segments,
                  onChanged: (v) => _patch({'segment': v ?? 'barbearia'}),
                ),
                AppTextField(label: 'Frase extra na saudação (opcional)', controller: _fields['greeting']!, hint: 'Ex.: Hoje tem café por conta da casa!'),
              ),
              const SizedBox(height: Space.lg),
              _Preview(
                text: 'Olá, João! Eu sou ${_fields['assistantName']!.text.trim().isEmpty ? 'Lia' : _fields['assistantName']!.text.trim()}, '
                    'assistente virtual ${_fields['ownerName']!.text.trim().isEmpty ? 'da $business' : 'de ${_fields['ownerName']!.text.trim()} na $business'}.'
                    '${_fields['greeting']!.text.trim().isEmpty ? '' : '\n\n${_fields['greeting']!.text.trim()}'}',
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                title: 'O que o robô responde',
                subtitle: 'Quando o cliente pergunta endereço, pagamento, estacionamento ou horário.',
              ),
              _Pair(
                AppTextField(label: 'Endereço', controller: _fields['address']!, hint: 'Rua, número, bairro, cidade', icon: Icons.place_outlined),
                AppTextField(label: 'Ponto de referência', controller: _fields['addressReference']!, hint: 'Ex.: ao lado da padaria'),
              ),
              const SizedBox(height: Space.md),
              _Pair(
                AppTextField(label: 'Formas de pagamento', controller: _fields['payment']!, hint: 'Ex.: Pix, cartão e dinheiro', icon: Icons.payments_outlined),
                AppTextField(label: 'Estacionamento', controller: _fields['parking']!, hint: 'Ex.: vaga na rua em frente', icon: Icons.local_parking_outlined),
              ),
              const SizedBox(height: Space.md),
              _Pair(
                AppTextField(label: 'Instagram', controller: _fields['instagram']!, hint: '@suaempresa', icon: Icons.alternate_email_rounded),
                AppTextField(
                  label: 'Horário de funcionamento (texto)',
                  controller: _fields['openingHoursText']!,
                  hint: 'Vazio: o robô usa o expediente cadastrado',
                  icon: Icons.schedule_rounded,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        _SalesCard(
          settings: s,
          discountPolicy: _fields['discountPolicy']!,
          onChanged: _patch,
        ),
        const SizedBox(height: Space.lg),
        _FaqCard(settings: s, onChanged: _patch),
        const SizedBox(height: Space.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              label: 'Descartar',
              variant: ButtonVariant.secondary,
              onPressed: _dirty
                  ? () => setState(() {
                        _draft = _saved;
                        for (final k in _textKeys) {
                          _fields[k]!.text = _saved!.text(k);
                        }
                      })
                  : null,
            ),
            const SizedBox(width: Space.md),
            AppButton(label: 'Salvar robô', icon: Icons.check_rounded, loading: _saving, onPressed: _dirty ? _save : null),
          ],
        ),
      ],
    );
  }
}

// Dois campos lado a lado no computador, um embaixo do outro no celular.
class _Pair extends StatelessWidget {
  final Widget a;
  final Widget b;
  const _Pair(this.a, this.b);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 560) return Column(children: [a, const SizedBox(height: Space.md), b]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: a),
        const SizedBox(width: Space.md),
        Expanded(child: b),
      ]);
    });
  }
}

class _Preview extends StatelessWidget {
  final String text;
  const _Preview({required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Prévia no WhatsApp', style: AppType.caption.copyWith(color: c.t3)),
        const SizedBox(height: Space.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            color: c.surf,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: c.border),
          ),
          child: Text(text, style: AppType.body.copyWith(color: c.t1)),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  final bool enabled;
  final BotConnection? connection;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPair;
  final VoidCallback onRestart;
  final VoidCallback onLogout;

  const _StatusCard({
    required this.enabled,
    required this.connection,
    required this.busy,
    required this.onToggle,
    required this.onPair,
    required this.onRestart,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final conn = connection;
    final tone = conn == null
        ? BadgeTone.neutral
        : conn.connected
            ? BadgeTone.success
            : conn.configured && conn.state != 'unreachable'
                ? BadgeTone.warning
                : BadgeTone.neutral;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Robô de WhatsApp',
            subtitle: 'Atende, marca, remarca e cancela sozinho, 24 horas.',
            trailing: StatusBadge(enabled ? 'Ligado' : 'Desligado', tone: enabled ? BadgeTone.success : BadgeTone.danger, solid: true),
          ),
          SettingRow(
            title: 'Robô ligado',
            description: enabled
                ? 'Responde os clientes e manda lembretes. Desligue quando uma pessoa for atender por este número.'
                : 'Desligado: nenhum cliente recebe resposta automática nem lembrete. Você continua mandando comandos pelo seu WhatsApp.',
            value: enabled,
            onChanged: busy ? null : onToggle,
          ),
          const AppDivider(),
          Row(
            children: [
              Icon(Icons.phone_android_rounded, size: 18, color: c.t2),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  conn?.number != null ? 'Número do robô: +${conn!.number}' : 'Número do robô',
                  style: AppType.bodyStrong.copyWith(color: c.t1),
                ),
              ),
              StatusBadge(conn?.label ?? 'Conferindo...', tone: tone),
            ],
          ),
          const SizedBox(height: Space.md),
          if (conn != null && !conn.configured)
            const InfoBanner(
              tone: BannerTone.info,
              message: 'A conexão do WhatsApp é configurada no servidor. Depois disso, os botões para conectar o número aparecem aqui.',
            )
          else
            LayoutBuilder(builder: (context, box) {
              final buttons = [
                AppButton(
                  label: conn?.connected == true ? 'Gerar novo código' : 'Conectar número',
                  icon: Icons.link_rounded,
                  size: ButtonSize.small,
                  loading: busy,
                  onPressed: busy ? null : onPair,
                ),
                AppButton(label: 'Reiniciar', icon: Icons.restart_alt_rounded, size: ButtonSize.small, variant: ButtonVariant.secondary, onPressed: busy ? null : onRestart),
                AppButton(label: 'Desconectar', icon: Icons.link_off_rounded, size: ButtonSize.small, variant: ButtonVariant.danger, onPressed: busy ? null : onLogout),
              ];
              // No celular um embaixo do outro; na tela larga, lado a lado.
              if (box.maxWidth < 560) {
                return Column(children: [
                  for (final b in buttons) ...[b, if (b != buttons.last) const SizedBox(height: Space.md)],
                ]);
              }
              return Row(children: [
                for (final b in buttons) ...[b, if (b != buttons.last) const SizedBox(width: Space.md)],
              ]);
            }),
        ],
      ),
    );
  }
}

class _PairDialog extends StatelessWidget {
  final String? code;
  final String? qr; // data:image/png;base64,...
  const _PairDialog({required this.code, this.qr});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: const Text('Conectar o número do robô'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('No celular do robô: WhatsApp → Aparelhos conectados → Conectar aparelho → Conectar com número de telefone. Digite:',
              style: AppType.body.copyWith(color: c.t2)),
          const SizedBox(height: Space.lg),
          if (code != null)
            Center(child: SelectableText(code!, style: AppType.display.copyWith(color: c.t1, letterSpacing: 6)))
          else if (qr != null && qr!.contains(','))
            Center(child: Image.memory(base64Decode(qr!.split(',').last), width: 220, height: 220))
          else
            Text('A Evolution não devolveu código nem QR. Tente de novo em instantes.', style: AppType.body.copyWith(color: c.t2)),
          const SizedBox(height: Space.lg),
          Text('O código vale poucos minutos. Pedir outro invalida este.', style: AppType.caption.copyWith(color: c.t3)),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Pronto'))],
    );
  }
}

class _SalesCard extends StatelessWidget {
  final BotSettings settings;
  final TextEditingController discountPolicy;
  final ValueChanged<Map<String, dynamic>> onChanged;

  const _SalesCard({required this.settings, required this.discountPolicy, required this.onChanged});

  void _setPromos(List<Promotion> list) => onChanged({'promotions': [for (final p in list) p.toJson()]});

  Future<void> _edit(BuildContext context, {Promotion? current, int? index}) async {
    final services = AppScope.read(context).activeServices;
    final result = await showDialog<Promotion>(
      context: context,
      builder: (_) => _PromotionDialog(current: current, services: [for (final s in services) (id: s.id, name: s.name)]),
    );
    if (result == null) return;
    final list = [...settings.promotions];
    index == null ? list.add(result) : list[index] = result;
    _setPromos(list);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final promos = settings.promotions;
    final names = {for (final s in AppScope.of(context).serviceList) s.id: s.name};
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Vendas',
            subtitle: 'Promoções e combos que o robô oferece quando o cliente pergunta por desconto ou marca um serviço.',
          ),
          SettingRow(
            title: 'Sugerir combo',
            description: 'Antes de confirmar um corte, o robô mostra o combo que sai mais em conta (ex.: corte + barba).',
            value: settings.upsell,
            onChanged: (v) => onChanged({'upsell': v}),
          ),
          const AppDivider(),
          AppTextField(
            label: 'O que responder quando pedem desconto (opcional)',
            controller: discountPolicy,
            hint: 'Ex.: Não damos desconto avulso, mas o combo sai mais barato.',
          ),
          const SizedBox(height: Space.lg),
          Text('Promoções', style: AppType.h3.copyWith(color: c.t1)),
          const SizedBox(height: Space.sm),
          if (promos.isEmpty)
            Text('Nenhuma promoção. Ex.: 10% no combo às terças.', style: AppType.small.copyWith(color: c.t3)),
          for (var i = 0; i < promos.length; i++)
            _ItemRow(
              title: '${promos[i].title} · ${promos[i].discountPercent}% off',
              subtitle: [
                promos[i].weekdays.isEmpty ? 'Todos os dias' : promos[i].weekdays.map((d) => _weekdays[d]).join(', '),
                promos[i].serviceIds.isEmpty ? 'todos os serviços' : promos[i].serviceIds.map((id) => names[id] ?? 'serviço removido').join(', '),
              ].join(' · '),
              active: promos[i].active,
              onActive: (v) => _setPromos([...promos]..[i] = promos[i].copyWith(active: v)),
              onEdit: () => _edit(context, current: promos[i], index: i),
              onDelete: () => _setPromos([...promos]..removeAt(i)),
            ),
          const SizedBox(height: Space.md),
          Row(children: [AppButton(
            label: 'Nova promoção',
            icon: Icons.add_rounded,
            size: ButtonSize.small,
            variant: ButtonVariant.secondary,
            onPressed: promos.length >= 20 ? null : () => _edit(context),
          )]),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool? active;
  final ValueChanged<bool>? onActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ItemRow({required this.title, required this.subtitle, this.active, this.onActive, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppType.bodyStrong.copyWith(color: c.t1), maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(subtitle, style: AppType.small.copyWith(color: c.t2), maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (active != null) AppSwitch(value: active!, onChanged: onActive),
          AppIconButton(icon: Icons.edit_outlined, tooltip: 'Editar', onPressed: onEdit),
          AppIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Remover', onPressed: onDelete),
        ],
      ),
    );
  }
}

class _PromotionDialog extends StatefulWidget {
  final Promotion? current;
  final List<({String id, String name})> services;
  const _PromotionDialog({this.current, required this.services});

  @override
  State<_PromotionDialog> createState() => _PromotionDialogState();
}

class _PromotionDialogState extends State<_PromotionDialog> {
  late final TextEditingController _title = TextEditingController(text: widget.current?.title ?? '');
  late int _percent = widget.current?.discountPercent ?? 10;
  late final Set<int> _days = {...?widget.current?.weekdays};
  late final Set<String> _services = {...?widget.current?.serviceIds};

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final valid = _title.text.trim().isNotEmpty && _title.text.trim().length <= 60;
    return AlertDialog(
      title: Text(widget.current == null ? 'Nova promoção' : 'Editar promoção'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppTextField(label: 'Nome', controller: _title, hint: 'Ex.: Terça do combo', onChanged: (_) => setState(() {})),
              const SizedBox(height: Space.md),
              NumberStepper(label: 'Desconto', value: _percent, suffix: '%', step: 5, min: 5, max: 90, onChanged: (v) => setState(() => _percent = v)),
              const SizedBox(height: Space.md),
              Text('Dias (nenhum = todos)', style: AppType.caption.copyWith(color: c.t2)),
              const SizedBox(height: Space.xs),
              Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
                for (var d = 0; d < 7; d++)
                  FilterChip(
                    label: Text(_weekdays[d]),
                    selected: _days.contains(d),
                    onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
                  ),
              ]),
              const SizedBox(height: Space.md),
              Text('Serviços (nenhum = todos)', style: AppType.caption.copyWith(color: c.t2)),
              const SizedBox(height: Space.xs),
              Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
                for (final s in widget.services)
                  FilterChip(
                    label: Text(s.name),
                    selected: _services.contains(s.id),
                    onSelected: (v) => setState(() => v ? _services.add(s.id) : _services.remove(s.id)),
                  ),
              ]),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        TextButton(
          onPressed: valid
              ? () => Navigator.pop(
                    context,
                    Promotion(
                      title: _title.text.trim(),
                      discountPercent: _percent,
                      weekdays: _days.toList()..sort(),
                      serviceIds: _services.toList(),
                      active: widget.current?.active ?? true,
                    ),
                  )
              : null,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

class _FaqCard extends StatelessWidget {
  final BotSettings settings;
  final ValueChanged<Map<String, dynamic>> onChanged;
  const _FaqCard({required this.settings, required this.onChanged});

  void _set(List<FaqItem> list) => onChanged({'faq': [for (final f in list) f.toJson()]});

  Future<void> _edit(BuildContext context, {FaqItem? current, int? index}) async {
    final result = await showDialog<FaqItem>(context: context, builder: (_) => _FaqDialog(current: current));
    if (result == null) return;
    final list = [...settings.faq];
    index == null ? list.add(result) : list[index] = result;
    _set(list);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final faq = settings.faq;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Perguntas frequentes',
            subtitle: 'Quando a mensagem tiver uma das palavras, o robô manda a sua resposta. O que ele não souber, ele passa para você.',
          ),
          if (faq.isEmpty)
            Text('Nenhuma pergunta. Ex.: "criança, infantil" → "Atendemos crianças a partir de 3 anos."', style: AppType.small.copyWith(color: c.t3)),
          for (var i = 0; i < faq.length; i++)
            _ItemRow(
              title: faq[i].keywords,
              subtitle: faq[i].answer,
              onEdit: () => _edit(context, current: faq[i], index: i),
              onDelete: () => _set([...faq]..removeAt(i)),
            ),
          const SizedBox(height: Space.md),
          Row(children: [AppButton(
            label: 'Nova pergunta',
            icon: Icons.add_rounded,
            size: ButtonSize.small,
            variant: ButtonVariant.secondary,
            onPressed: faq.length >= 30 ? null : () => _edit(context),
          )]),
        ],
      ),
    );
  }
}

class _FaqDialog extends StatefulWidget {
  final FaqItem? current;
  const _FaqDialog({this.current});

  @override
  State<_FaqDialog> createState() => _FaqDialogState();
}

class _FaqDialogState extends State<_FaqDialog> {
  late final _keywords = TextEditingController(text: widget.current?.keywords ?? '');
  late final _answer = TextEditingController(text: widget.current?.answer ?? '');

  @override
  void dispose() {
    _keywords.dispose();
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _keywords.text.trim().isNotEmpty && _answer.text.trim().isNotEmpty && _answer.text.trim().length <= 500;
    return AlertDialog(
      title: Text(widget.current == null ? 'Nova pergunta' : 'Editar pergunta'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(label: 'Palavras (separe por vírgula)', controller: _keywords, hint: 'crianca, infantil, filho', onChanged: (_) => setState(() {})),
            const SizedBox(height: Space.md),
            AppTextField(label: 'Resposta do robô', controller: _answer, hint: 'Atendemos crianças a partir de 3 anos.', onChanged: (_) => setState(() {})),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        TextButton(
          onPressed: valid ? () => Navigator.pop(context, FaqItem(keywords: _keywords.text.trim(), answer: _answer.text.trim())) : null,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
