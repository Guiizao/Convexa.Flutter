import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../components/buttons.dart';
import '../components/inputs.dart';
import '../components/primitives.dart';
import '../components/theme_gallery.dart';

class ConfiguracoesScreen extends StatefulWidget {
  const ConfiguracoesScreen({super.key});

  @override
  State<ConfiguracoesScreen> createState() => _ConfiguracoesScreenState();
}

class _ConfiguracoesScreenState extends State<ConfiguracoesScreen> {
  AgentSettings? _draft;
  bool _saving = false;

  late final TextEditingController _ownerPhone;
  late final TextEditingController _agentPhone;
  late final TextEditingController _reviewUrl;

  @override
  void initState() {
    super.initState();
    // Escuto os campos para o aviso de "alterações não salvas" aparecer enquanto
    // a pessoa digita.
    _ownerPhone = TextEditingController()..addListener(_onPhoneEdited);
    _agentPhone = TextEditingController()..addListener(_onPhoneEdited);
    _reviewUrl = TextEditingController()..addListener(_onPhoneEdited);
  }

  void _onPhoneEdited() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draft != null) return;
    final settings = AppScope.of(context).settings;
    _draft = settings;
    _ownerPhone.text = settings.ownerPhone;
    _agentPhone.text = settings.agentPhone;
    _reviewUrl.text = settings.reviewUrl;
  }

  @override
  void dispose() {
    _ownerPhone
      ..removeListener(_onPhoneEdited)
      ..dispose();
    _agentPhone
      ..removeListener(_onPhoneEdited)
      ..dispose();
    _reviewUrl
      ..removeListener(_onPhoneEdited)
      ..dispose();
    super.dispose();
  }

  AgentSettings get _current => _draft!;

  void _patch(AgentSettings next) => setState(() => _draft = next);

  bool get _dirty {
    final saved = AppScope.of(context).settings;
    final d = _current;
    return saved.agentEnabled != d.agentEnabled ||
        saved.voiceToText != d.voiceToText ||
        saved.ownerChatCommands != d.ownerChatCommands ||
        saved.googleCalendarSync != d.googleCalendarSync ||
        saved.openingBroadcast != d.openingBroadcast ||
        saved.reminderEnabled != d.reminderEnabled ||
        saved.reminderMinutesBefore != d.reminderMinutesBefore ||
        saved.prepaymentEnabled != d.prepaymentEnabled ||
        saved.prepaymentDiscountPercent != d.prepaymentDiscountPercent ||
        saved.upsellEnabled != d.upsellEnabled ||
        saved.voiceAssistantEnabled != d.voiceAssistantEnabled ||
        saved.upsellServiceIds.join(',') != d.upsellServiceIds.join(',') ||
        saved.ownerPhone != _ownerPhone.text.trim() ||
        saved.agentPhone != _agentPhone.text.trim() ||
        saved.reviewUrl != _reviewUrl.text.trim() ||
        saved.notifyNewBooking != d.notifyNewBooking ||
        saved.notifyCancellation != d.notifyCancellation ||
        saved.notifyReschedule != d.notifyReschedule ||
        saved.dailySummary != d.dailySummary ||
        saved.afterServiceMessage != d.afterServiceMessage ||
        saved.returnReminderDays != d.returnReminderDays;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final error = await AppScope.read(context).saveSettings(
      _current.copyWith(
        ownerPhone: _ownerPhone.text.trim(),
        agentPhone: _agentPhone.text.trim(),
        reviewUrl: _reviewUrl.text.trim(),
      ),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _draft = AppScope.read(context).settings;
    });
    final c = context.colors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ?? 'Configurações salvas. O agente já opera com as novas regras.',
          style: AppType.small.copyWith(color: c.t1),
        ),
        backgroundColor: error != null ? c.redWash : c.surf,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: error != null ? c.red : c.border),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _current;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_dirty) ...[
          InfoBanner(
            tone: BannerTone.warning,
            message: 'Você tem alterações não salvas.',
            action: AppButton(
              label: 'Salvar agora',
              size: ButtonSize.small,
              loading: _saving,
              onPressed: _save,
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
        const AppearanceCard(),
        const SizedBox(height: Space.lg),
        _AgentCard(
          settings: s,
          ownerPhone: _ownerPhone,
          agentPhone: _agentPhone,
          onChanged: _patch,
        ),
        const SizedBox(height: Space.lg),
        _AutomationCard(settings: s, reviewUrl: _reviewUrl, onChanged: _patch),
        const SizedBox(height: Space.lg),
        _RevenueCard(settings: s, onChanged: _patch),
        const SizedBox(height: Space.lg),
        _IntegrationsCard(settings: s, onChanged: _patch),
        const SizedBox(height: Space.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              label: 'Descartar',
              variant: ButtonVariant.secondary,
              onPressed: _dirty
                  ? () {
                      final saved = AppScope.read(context).settings;
                      setState(() {
                        _draft = saved;
                        _ownerPhone.text = saved.ownerPhone;
                        _agentPhone.text = saved.agentPhone;
                        _reviewUrl.text = saved.reviewUrl;
                      });
                    }
                  : null,
            ),
            const SizedBox(width: Space.md),
            AppButton(
              label: 'Salvar configurações',
              icon: Icons.check_rounded,
              loading: _saving,
              onPressed: _dirty ? _save : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _AgentCard extends StatelessWidget {
  final AgentSettings settings;
  final TextEditingController ownerPhone;
  final TextEditingController agentPhone;
  final ValueChanged<AgentSettings> onChanged;

  const _AgentCard({
    required this.settings,
    required this.ownerPhone,
    required this.agentPhone,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Agente de WhatsApp',
            subtitle:
                'O número do agente atende os clientes. O seu número serve para você comandar o sistema.',
          ),
          SettingRow(
            title: 'Agente ativo',
            description:
                'Quando desligado, o agente para de responder e nenhum horário novo é marcado sozinho.',
            value: settings.agentEnabled,
            onChanged: (v) => onChanged(settings.copyWith(agentEnabled: v)),
          ),
          const AppDivider(),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Número do agente (atende clientes)',
                  controller: agentPhone,
                  hint: '55 11 90000-0000',
                  icon: Icons.smart_toy_outlined,
                  keyboardType: TextInputType.phone,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppTextField(
                  label: 'Seu WhatsApp (recebe os avisos)',
                  controller: ownerPhone,
                  hint: '55 11 90000-0000',
                  icon: Icons.person_outline_rounded,
                  keyboardType: TextInputType.phone,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          // Quem manda e recebe mensagem é o n8n, pela API da Meta. O painel não
          // guarda token da Meta.
          InfoBanner(
            tone: BannerTone.info,
            message:
                'Os tokens da Meta e da IA ficam apenas no servidor. O painel só grava os números e as regras de atendimento.',
          ),
          const AppDivider(),
          SettingRow(
            title: 'Entender áudio do cliente',
            description:
                'Mensagens de voz são transcritas antes de o agente interpretar o pedido.',
            value: settings.voiceToText,
            onChanged: (v) => onChanged(settings.copyWith(voiceToText: v)),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Comandos do dono por conversa',
            description:
                'Você pergunta "quantos cortes tenho hoje?" ou manda remarcar o dia, por texto ou áudio, direto no WhatsApp.',
            value: settings.ownerChatCommands,
            onChanged: (v) =>
                onChanged(settings.copyWith(ownerChatCommands: v)),
          ),
        ],
      ),
    );
  }
}

class _AutomationCard extends StatelessWidget {
  final AgentSettings settings;
  final TextEditingController reviewUrl;
  final ValueChanged<AgentSettings> onChanged;

  const _AutomationCard({
    required this.settings,
    required this.reviewUrl,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Avisos para você no WhatsApp',
            subtitle:
                'Chegam no "Seu WhatsApp", acima. Responda 1, 2 ou 3 ao aviso de um pedido novo para confirmar, recusar ou remarcar. Entre 22h e 7h nada é enviado.',
          ),
          SettingRow(
            title: 'Novo agendamento',
            description: 'Cliente marcou pelo WhatsApp.',
            value: settings.notifyNewBooking,
            onChanged: (v) => onChanged(settings.copyWith(notifyNewBooking: v)),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Cancelamento',
            description: 'Cliente cancelou. O horário volta para a agenda.',
            value: settings.notifyCancellation,
            onChanged: (v) =>
                onChanged(settings.copyWith(notifyCancellation: v)),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Remarcação',
            description: 'Cliente trocou o dia ou o horário.',
            value: settings.notifyReschedule,
            onChanged: (v) => onChanged(settings.copyWith(notifyReschedule: v)),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Resumo da manhã e fechamento do dia',
            description:
                'Às 8h, a agenda do dia. Às 19h30, atendidos, valor recebido e quantos vêm amanhã.',
            value: settings.dailySummary,
            onChanged: (v) => onChanged(settings.copyWith(dailySummary: v)),
          ),
          const AppDivider(),
          const SizedBox(height: Space.lg),
          const SectionHeader(
            title: 'Mensagens para o cliente',
            subtitle:
                'Mudança que você faz no painel (remarcar, cancelar, confirmar) sempre avisa o cliente.',
          ),
          SettingRow(
            title: 'Lembrete antes do horário',
            description:
                'Na véspera, com opção de confirmar, remarcar ou cancelar, e de novo 2 horas antes. Reduz falta.',
            value: settings.reminderEnabled,
            onChanged: (v) => onChanged(settings.copyWith(reminderEnabled: v)),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Agradecimento depois do atendimento',
            description:
                'Sai quando você marca o horário como atendido. Com o link, pede uma avaliação.',
            value: settings.afterServiceMessage,
            onChanged: (v) =>
                onChanged(settings.copyWith(afterServiceMessage: v)),
          ),
          if (settings.afterServiceMessage) ...[
            const SizedBox(height: Space.sm),
            AppTextField(
              label: 'Link de avaliação (Google ou Instagram)',
              controller: reviewUrl,
              hint: 'https://g.page/r/...',
              icon: Icons.star_outline_rounded,
              keyboardType: TextInputType.url,
            ),
          ],
          const AppDivider(),
          SettingRow(
            title: 'Convite para voltar',
            description:
                'Se o cliente não marcou de novo, recebe um convite depois de alguns dias do último atendimento.',
            value: settings.returnReminderDays > 0,
            onChanged: (v) => onChanged(
                settings.copyWith(returnReminderDays: v ? 30 : 0)),
            child: settings.returnReminderDays > 0
                ? SizedBox(
                    width: 220,
                    child: NumberStepper(
                      label: 'Depois de',
                      value: settings.returnReminderDays,
                      suffix: ' dias',
                      step: 5,
                      min: 5,
                      max: 120,
                      onChanged: (v) =>
                          onChanged(settings.copyWith(returnReminderDays: v)),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _RevenueCard extends StatelessWidget {
  final AgentSettings settings;
  final ValueChanged<AgentSettings> onChanged;

  const _RevenueCard({required this.settings, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final services = state.serviceList;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Receita e presença',
            subtitle:
                'Duas alavancas: garantir que o cliente apareça e aumentar o valor do atendimento.',
          ),
          SettingRow(
            title: 'Pagamento antecipado com desconto',
            description:
                'O agente oferece um desconto para quem paga na hora de agendar. É a forma mais direta de reduzir faltas.',
            value: settings.prepaymentEnabled,
            onChanged: (v) =>
                onChanged(settings.copyWith(prepaymentEnabled: v)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 220,
                  child: NumberStepper(
                    label: 'Desconto oferecido',
                    value: settings.prepaymentDiscountPercent,
                    suffix: '%',
                    step: 1,
                    min: 1,
                    max: 50,
                    onChanged: (v) => onChanged(
                        settings.copyWith(prepaymentDiscountPercent: v)),
                  ),
                ),
                const SizedBox(height: Space.md),
                // O link de pagamento vai ser gerado no servidor. Chave do Stripe ou do
                // Mercado Pago nunca vem para o painel.
                InfoBanner(
                  tone: BannerTone.warning,
                  message:
                      'O link de cobrança é gerado no servidor. Configure o provedor de pagamento antes de ativar em produção.',
                ),
              ],
            ),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Sugerir serviço adicional',
            description:
                'Ao fechar um corte, o agente oferece barba ou acabamento no mesmo horário.',
            value: settings.upsellEnabled,
            onChanged: (v) => onChanged(settings.copyWith(upsellEnabled: v)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Serviços que o agente pode sugerir',
                    style: AppType.caption.copyWith(color: c.t2)),
                const SizedBox(height: Space.sm),
                if (services.isEmpty)
                  Text(
                    'Cadastre serviços na aba Serviços para escolher aqui.',
                    style: AppType.small.copyWith(color: c.t3),
                  )
                else
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: services.map((service) {
                      final selected =
                          settings.upsellServiceIds.contains(service.id);
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            final next =
                                List<String>.from(settings.upsellServiceIds);
                            if (!next.remove(service.id)) next.add(service.id);
                            onChanged(
                                settings.copyWith(upsellServiceIds: next));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: Space.md, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? c.primaryWash : c.surf,
                              borderRadius: BorderRadius.circular(Radii.sm),
                              border: Border.all(
                                color: selected
                                    ? c.primary.withValues(alpha: 0.35)
                                    : c.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  selected
                                      ? Icons.check_rounded
                                      : Icons.add_rounded,
                                  size: 13,
                                  color: selected ? c.primaryText : c.t2,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${service.name} · ${formatCurrency(service.priceCents)}',
                                  style: AppType.caption.copyWith(
                                    color: selected ? c.primaryText : c.t2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IntegrationsCard extends StatelessWidget {
  final AgentSettings settings;
  final ValueChanged<AgentSettings> onChanged;

  const _IntegrationsCard({required this.settings, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Integrações',
            subtitle: 'Onde mais a agenda do Convexa aparece.',
          ),
          SettingRow(
            title: 'Google Agenda',
            description:
                'Cada agendamento vira um evento com alerta no seu Google Agenda.',
            value: settings.googleCalendarSync,
            onChanged: (v) =>
                onChanged(settings.copyWith(googleCalendarSync: v)),
            // O login com o Google (OAuth) tem que acontecer no servidor. Aqui só liga e
            // desliga a sincronização.
            child: InfoBanner(
              tone: BannerTone.info,
              message:
                  'A conexão com a conta Google é autorizada no servidor, uma vez por estabelecimento.',
            ),
          ),
          const AppDivider(),
          SettingRow(
            title: 'Assistentes de voz',
            description:
                'Perguntar "quantos horários tenho hoje?" pela Alexa, Google Assistente ou Siri.',
            value: settings.voiceAssistantEnabled,
            onChanged: (v) =>
                onChanged(settings.copyWith(voiceAssistantEnabled: v)),
            child: InfoBanner(
              tone: BannerTone.warning,
              message:
                  'Depende de publicar uma skill/action em cada plataforma. Deixe desligado até isso existir.',
            ),
          ),
        ],
      ),
    );
  }
}

// Tema e paleta são preferência deste navegador e aplicam na hora, por isso
// ficam fora do botão salvar.
class AppearanceCard extends StatefulWidget {
  const AppearanceCard({super.key});

  @override
  State<AppearanceCard> createState() => _AppearanceCardState();
}

class _AppearanceCardState extends State<AppearanceCard> {
  late final TextEditingController _name;
  late final TextEditingController _logo;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _name = TextEditingController(text: state.brandName ?? '');
    _logo = TextEditingController(text: state.brandLogoUrl ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _logo.dispose();
    super.dispose();
  }

  Future<void> _saveBrand() async {
    setState(() => _saving = true);
    final error = await AppScope.read(context).saveBrand(name: _name.text, logoUrl: _logo.text);
    if (!mounted) return;
    setState(() => _saving = false);
    final c = context.colors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(error ?? 'Marca salva. Quem entrar nesta conta já vê o nome, o logo e a paleta.',
          style: AppType.small.copyWith(color: c.t1)),
      backgroundColor: error != null ? c.redWash : c.surf,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Aparência',
            subtitle: 'Modo e paleta mudam na hora neste navegador. Para valer para toda a conta, salve a marca no fim.',
          ),
          Row(
            children: [
              Expanded(
                child: Text('Modo',
                    style: AppType.h3.copyWith(color: c.t1)),
              ),
              SegmentedControl<bool>(
                selected: state.isDark,
                onChanged: (dark) {
                  state.setDark(dark);
                },
                options: const [
                  (value: false, label: 'Claro', icon: Icons.light_mode_outlined),
                  (value: true, label: 'Escuro', icon: Icons.dark_mode_outlined),
                ],
              ),
            ],
          ),
          const AppDivider(),
          Text('Paleta', style: AppType.h3.copyWith(color: c.t1)),
          const SizedBox(height: 3),
          Text(
            'Verde continua significando concluído e âmbar continua significando atenção em todas elas.',
            style: AppType.small.copyWith(color: c.t2, height: 1.5),
          ),
          const SizedBox(height: Space.lg),
          const ThemeGallery(),
          const AppDivider(),
          Text('Marca desta conta', style: AppType.h3.copyWith(color: c.t1)),
          const SizedBox(height: 3),
          Text(
            'Nome e logo que aparecem no menu, com a paleta escolhida acima, para todos que entram nesta conta.',
            style: AppType.small.copyWith(color: c.t2, height: 1.5),
          ),
          const SizedBox(height: Space.lg),
          AppTextField(label: 'Nome exibido', controller: _name, hint: 'Ex.: Barbearia do Miguel', icon: Icons.storefront_outlined),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Link do logo (imagem quadrada)',
            controller: _logo,
            hint: 'https://...',
            helper: 'Cole o link de uma imagem PNG ou JPG. Vazio usa o logo do Convexa.',
            icon: Icons.image_outlined,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: Space.md),
          Align(
            alignment: Alignment.centerRight,
            child: AppButton(label: 'Salvar marca da conta', icon: Icons.check_rounded, size: ButtonSize.small, loading: _saving, onPressed: _saveBrand),
          ),
        ],
      ),
    );
  }
}
