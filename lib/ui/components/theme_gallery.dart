import 'package:flutter/material.dart';

import '../../core/responsive.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/palettes.dart';
import '../../theme/tokens.dart';
import 'inputs.dart';
import 'primitives.dart';

// Galeria de temas: cada cartão é uma miniatura do painel pintada com a
// paleta, no modo (claro/escuro) que está em uso. Um toque aplica.
class ThemeGallery extends StatelessWidget {
  final double minItemWidth;
  const ThemeGallery({super.key, this.minItemWidth = 168});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ResponsiveGrid(
      minItemWidth: minItemWidth,
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final p in AppPalette.values)
          _ThemePreview(
            palette: p,
            dark: state.isDark,
            selected: p == state.palette,
            onTap: () => state.setPalette(p),
          ),
      ],
    );
  }
}

class _ThemePreview extends StatefulWidget {
  final AppPalette palette;
  final bool dark;
  final bool selected;
  final VoidCallback onTap;

  const _ThemePreview({
    required this.palette,
    required this.dark,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_ThemePreview> createState() => _ThemePreviewState();
}

class _ThemePreviewState extends State<_ThemePreview> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = widget.palette.colors(widget.dark);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final lift = _hovered && !reduced ? -2.0 : 0.0;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: 'Tema ${widget.palette.label}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: reduced ? Duration.zero : const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, lift, 0),
            padding: const EdgeInsets.all(Space.sm),
            decoration: BoxDecoration(
              color: widget.selected ? c.primaryWash : c.surf,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(
                color: widget.selected ? c.primary : (_hovered ? c.borderStrong : c.border),
                width: widget.selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Miniature(colors: p),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: Text(widget.palette.label,
                          style: AppType.bodyStrong.copyWith(color: c.t1)),
                    ),
                    AnimatedOpacity(
                      duration: reduced ? Duration.zero : const Duration(milliseconds: 140),
                      opacity: widget.selected ? 1 : 0,
                      child: Icon(Icons.check_circle_rounded, size: 16, color: c.primaryText),
                    ),
                  ],
                ),
                // Altura de duas linhas: os cartões ficam alinhados na grade.
                SizedBox(
                  height: 32,
                  child: Text(widget.palette.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(color: c.t2)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// O painel em miniatura: menu, barra do topo e um cartão com botão.
class _Miniature extends StatelessWidget {
  final AppColors colors;
  const _Miniature({required this.colors});

  @override
  Widget build(BuildContext context) {
    final p = colors;
    Widget bar(double w, Color color, [double h = 5]) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.md),
      child: Container(
        height: 86,
        color: p.bg,
        child: Row(
          children: [
            Container(
              width: 26,
              color: p.bgElevated,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              child: Column(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                  ),
                  const SizedBox(height: 8),
                  bar(14, p.primary.withValues(alpha: 0.35), 6),
                  const SizedBox(height: 5),
                  bar(14, p.t3, 6),
                  const SizedBox(height: 5),
                  bar(14, p.t3, 6),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      bar(34, p.t1),
                      const Spacer(),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(color: p.success, shape: BoxShape.circle),
                      ),
                    ]),
                    const SizedBox(height: 7),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: p.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            bar(48, p.t1, 4),
                            const SizedBox(height: 4),
                            bar(30, p.t3, 4),
                            const Spacer(),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                width: 32,
                                height: 11,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: p.primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: bar(14, p.onPrimary, 2.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Atalho de tema (botão do menu e Ctrl+K): modo e galeria num lugar só.
Future<void> showThemePicker(BuildContext context) {
  final content = Builder(builder: (context) {
    final c = context.colors;
    final state = AppScope.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Tema', style: AppType.h2.copyWith(color: c.t1))),
            SegmentedControl<bool>(
              selected: state.isDark,
              onChanged: state.setDark,
              options: const [
                (value: false, label: 'Claro', icon: Icons.light_mode_outlined),
                (value: true, label: 'Escuro', icon: Icons.dark_mode_outlined),
              ],
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text('Vale neste aparelho e muda na hora.', style: AppType.small.copyWith(color: c.t2)),
        const SizedBox(height: Space.lg),
        const Flexible(child: SingleChildScrollView(child: ThemeGallery(minItemWidth: 150))),
      ],
    );
  });

  if (Responsive.hasSidebar(context)) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogContext) => Dialog(
        backgroundColor: dialogContext.colors.card,
        insetPadding: const EdgeInsets.all(Space.xl),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
          side: BorderSide(color: dialogContext.colors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
          child: Padding(padding: const EdgeInsets.all(Space.xl), child: content),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      margin: const EdgeInsets.all(Space.md),
      padding: const EdgeInsets.all(Space.lg),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
      decoration: BoxDecoration(
        color: sheetContext.colors.card,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: sheetContext.colors.border),
      ),
      child: SafeArea(top: false, child: content),
    ),
  );
}
