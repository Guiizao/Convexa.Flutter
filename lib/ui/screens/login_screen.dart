import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/responsive.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../brand/circuit_backdrop.dart';
import '../brand/logo.dart';
import '../components/buttons.dart';
import '../components/inputs.dart';
import '../components/motion.dart';
import '../components/primitives.dart';

// Login no padrão dos painéis de empresa (Linear, Vercel, Stripe): formulário
// enxuto à direita e, no computador, uma prévia viva do produto à esquerda,
// tudo sobre as trilhas de circuito com cometas, a marca visual do Convexa.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _keepSignedIn = true;
  bool _showPassword = false;
  bool _submitting = false;
  String? _emailError;
  String? _passwordError;
  int _failures = 0;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool _validate() {
    final email = _email.text.trim();
    setState(() {
      _emailError = email.isEmpty
          ? 'Informe o e-mail cadastrado.'
          : (!email.contains('@') ? 'E-mail em formato inválido.' : null);
      _passwordError = _password.text.isEmpty ? 'Informe a senha.' : null;
    });
    return _emailError == null && _passwordError == null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_validate()) {
      setState(() => _failures++);
      return;
    }
    setState(() => _submitting = true);
    // Marcado, o ApiClient grava os tokens no localStorage e o app restaura a
    // sessão ao abrir.
    final state = AppScope.read(context);
    await state.signIn(_email.text, _password.text, keepSignedIn: _keepSignedIn);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (state.errorMessage != null) _failures++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final wide = Responsive.width(context) >= 980;

    final form = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(wide ? Space.xxxl : Space.xl),
        child: _Shake(trigger: _failures, child: _form(context, compact: !wide)),
      ),
    );

    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(child: CircuitBackdrop(subdued: !wide)),
          Positioned.fill(
            child: wide
                ? const BackdropScrim(stops: [0.0, 0.38, 0.5], opacities: [0.96, 0.9, 0.0])
                : const BackdropScrim.centered(),
          ),
          SafeArea(
            child: wide
                ? Row(
                    children: [
                      const Expanded(flex: 11, child: _ShowcasePanel()),
                      Expanded(flex: 9, child: form),
                    ],
                  )
                : form,
          ),
        ],
      ),
    );
  }

  Widget _form(BuildContext context, {required bool compact}) {
    final c = context.colors;
    final state = AppScope.of(context);
    var i = 0;
    Widget enter(Widget child) => StaggeredEntrance(position: i++, child: child);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact) ...[
              enter(const Align(alignment: Alignment.centerLeft, child: ConvexaLogo(size: 28))),
              const SizedBox(height: Space.xxxl),
            ],
            enter(Text('Entrar no Convexa',
                style: AppType.display.copyWith(color: c.t1, fontSize: 28, height: 1.15))),
            const SizedBox(height: Space.sm),
            enter(Text('Use o e-mail e a senha do seu estabelecimento.',
                style: AppType.body.copyWith(color: c.t2))),
            const SizedBox(height: Space.xxl),
            if (state.errorMessage != null) ...[
              InfoBanner(message: state.errorMessage!, tone: BannerTone.danger),
              const SizedBox(height: Space.lg),
            ],
            enter(AppTextField(
              label: 'E-mail',
              controller: _email,
              hint: 'voce@estabelecimento.com.br',
              icon: Icons.alternate_email_rounded,
              keyboardType: TextInputType.emailAddress,
              error: _emailError,
              onSubmitted: (_) => _submit(),
            )),
            const SizedBox(height: Space.lg),
            enter(AppTextField(
              label: 'Senha',
              controller: _password,
              hint: 'Sua senha',
              icon: Icons.lock_outline_rounded,
              obscure: !_showPassword,
              error: _passwordError,
              onSubmitted: (_) => _submit(),
              suffix: IconButton(
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 17,
                  color: c.t2,
                ),
                splashRadius: 18,
                tooltip: _showPassword ? 'Ocultar senha' : 'Mostrar senha',
              ),
            )),
            const SizedBox(height: Space.lg),
            enter(Align(
              alignment: Alignment.centerLeft,
              child: _Checkbox(
                value: _keepSignedIn,
                onChanged: (v) => setState(() => _keepSignedIn = v),
                label: 'Continuar conectado',
              ),
            )),
            const SizedBox(height: Space.xl),
            enter(AppButton(
              label: 'Entrar',
              size: ButtonSize.large,
              expand: true,
              loading: _submitting,
              onPressed: _submit,
            )),
            const SizedBox(height: Space.lg),
            enter(Center(
              child: AppButton(
                label: 'Ver demonstração com dados de exemplo',
                variant: ButtonVariant.ghost,
                size: ButtonSize.small,
                icon: Icons.play_circle_outline_rounded,
                onPressed: () => AppScope.read(context).enterDemoMode(),
              ),
            )),
          ],
        ),
      ),
    );
  }
}

// Balanço curto quando o login falha: o erro chama o olho sem precisar de cor.
class _Shake extends StatelessWidget {
  final int trigger;
  final Widget child;
  const _Shake({required this.trigger, required this.child});

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (trigger == 0 || reduced) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(trigger),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      builder: (context, t, child) => Transform.translate(
        offset: Offset(math.sin(t * math.pi * 4) * 7 * (1 - t), 0),
        child: child,
      ),
      child: child,
    );
  }
}

class _Checkbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  const _Checkbox({required this.value, required this.onChanged, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      checked: value,
      label: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => onChanged(!value),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: context.reactDuration,
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: value ? c.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: value ? c.primary : c.borderStrong),
                ),
                child: value ? Icon(Icons.check_rounded, size: 12, color: c.onPrimary) : null,
              ),
              const SizedBox(width: 9),
              Text(label, style: AppType.small.copyWith(color: c.t2)),
            ],
          ),
        ),
      ),
    );
  }
}

// Lado esquerdo no computador: o produto funcionando. Uma conversa no WhatsApp
// vira um horário confirmado na agenda, em ciclo calmo de 10 s.
class _ShowcasePanel extends StatefulWidget {
  const _ShowcasePanel();

  @override
  State<_ShowcasePanel> createState() => _ShowcasePanelState();
}

class _ShowcasePanelState extends State<_ShowcasePanel> with SingleTickerProviderStateMixin {
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(seconds: 10));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _loop.value = 0.7; // estado completo, parado
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        // Translúcido para as trilhas de circuito aparecerem por trás.
        color: c.bgElevated.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(Radii.xl + 4),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: _loop,
        builder: (context, _) {
          final t = _loop.value;
          // Brilho do acento deriva devagar ao fundo.
          final drift = math.sin(t * math.pi * 2);
          return Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.4 + drift * 0.25, 0.35 - drift * 0.15),
                      radius: 1.1,
                      colors: [c.primary.withValues(alpha: 0.14), c.primary.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Space.xxxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ConvexaLogo(size: 26),
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Text('A agenda que atende sozinha.',
                          style: AppType.display.copyWith(color: c.t1, fontSize: 32, height: 1.15)),
                    ),
                    const SizedBox(height: Space.md),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Text('O cliente marca pelo WhatsApp e o horário cai direto na sua agenda.',
                          style: AppType.body.copyWith(color: c.t2, height: 1.6)),
                    ),
                    const SizedBox(height: Space.xxl),
                    _Scene(t: t),
                    const Spacer(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// A cena da prévia. `t` vai de 0 a 1 em cada ciclo.
class _Scene extends StatelessWidget {
  final double t;
  const _Scene({required this.t});

  // 0 antes de `from`, 1 depois de `from + len`, com saída suave no fim do ciclo.
  double _at(double from, [double len = 0.06]) {
    final fadeOut = t > 0.92 ? 1 - ((t - 0.92) / 0.08) : 1.0;
    return Curves.easeOutCubic.transform(((t - from) / len).clamp(0.0, 1.0)) * fadeOut;
  }

  @override
  Widget build(BuildContext context) {
    final typing = t > 0.14 && t < 0.24;
    final booked = _at(0.48, 0.08);
    return LayoutBuilder(builder: (context, box) {
      final chat = _Card(
        title: 'WhatsApp · Barbearia',
        icon: Icons.chat_bubble_outline_rounded,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bubble(text: 'Tem corte amanhã às 15h?', mine: false, v: _at(0.04)),
            if (typing) const _Typing() else _Bubble(text: 'Tenho sim! 15:00 com Diego. Confirmo?', mine: true, v: _at(0.24)),
            _Bubble(text: 'Sim', mine: false, v: _at(0.36)),
            _Bubble(text: 'Prontinho, João! Te lembro um dia antes.', mine: true, v: _at(0.44)),
          ],
        ),
      );
      final agenda = _Card(
        title: 'Agenda · amanhã',
        icon: Icons.calendar_today_outlined,
        child: Column(
          children: [
            const _Slot(time: '14:00', who: 'Ana Clara', what: 'Barba'),
            Opacity(
              opacity: booked,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - booked)),
                child: _Slot(time: '15:00', who: 'João', what: 'Corte', fresh: true, glow: (1 - _at(0.58, 0.2)) * booked),
              ),
            ),
            const _Slot(time: '16:30', who: 'Rafael', what: 'Corte + barba'),
          ],
        ),
      );
      if (box.maxWidth < 560) return Column(children: [chat, const SizedBox(height: Space.md), agenda]);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: chat),
          const SizedBox(width: Space.md),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: Space.xxl), child: agenda)),
        ],
      );
    });
  }
}

class _Card extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _Card({required this.title, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
        boxShadow: [BoxShadow(color: c.shadow, blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icon, size: 14, color: c.t3),
            const SizedBox(width: 6),
            Text(title, style: AppType.caption.copyWith(color: c.t3, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: Space.md),
          // Altura fixa: a cena anima sem a página pular; texto que sobrar é cortado.
          SizedBox(
            height: 196,
            child: ClipRect(child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: child)),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final bool mine; // mensagem do robô
  final double v;
  const _Bubble({required this.text, required this.mine, required this.v});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Opacity(
      opacity: v,
      child: Transform.translate(
        offset: Offset(0, 6 * (1 - v)),
        child: Align(
          alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            constraints: const BoxConstraints(maxWidth: 220),
            decoration: BoxDecoration(
              color: mine ? c.surf : c.primaryWash,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Text(text, style: AppType.small.copyWith(color: c.t1)),
          ),
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: c.surf, borderRadius: BorderRadius.circular(Radii.md)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(color: c.t3, shape: BoxShape.circle),
            ),
        ]),
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  final String time;
  final String who;
  final String what;
  final bool fresh;
  final double glow;
  const _Slot({required this.time, required this.who, required this.what, this.fresh = false, this.glow = 0});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: fresh ? Color.lerp(c.surf, c.primaryWash, 0.6 + 0.4 * glow) : c.surf,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: fresh ? c.primary.withValues(alpha: 0.25 + 0.5 * glow) : c.border),
      ),
      child: Row(
        children: [
          Text(time, style: AppType.small.copyWith(color: c.t1, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(width: Space.md),
          Expanded(
            child: Text('$who · $what', overflow: TextOverflow.ellipsis, style: AppType.small.copyWith(color: c.t2)),
          ),
          if (fresh) const StatusBadge('Confirmado', tone: BadgeTone.success),
        ],
      ),
    );
  }
}
