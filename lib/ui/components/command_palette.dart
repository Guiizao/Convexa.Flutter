import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

// Busca rápida (Ctrl+K): ir para uma tela, trocar o tema ou rodar uma ação
// sem procurar no menu. Abre sem animação porque nasce do teclado.
class PaletteCommand {
  final String label;
  final String group;
  final IconData icon;
  final VoidCallback run;
  final String keywords;

  const PaletteCommand({
    required this.label,
    required this.group,
    required this.icon,
    required this.run,
    this.keywords = '',
  });
}

String _semAcento(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áàâã]'), 'a')
    .replaceAll(RegExp('[éê]'), 'e')
    .replaceAll('í', 'i')
    .replaceAll(RegExp('[óôõ]'), 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ç', 'c');

Future<void> showCommandPalette(BuildContext context, List<PaletteCommand> commands) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar busca',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => _CommandPalette(commands: commands),
  );
}

class _CommandPalette extends StatefulWidget {
  final List<PaletteCommand> commands;
  const _CommandPalette({required this.commands});

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  int _selected = 0;

  List<PaletteCommand> get _results {
    final words = _semAcento(_query.text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return widget.commands.where((cmd) {
      final alvo = _semAcento('${cmd.label} ${cmd.group} ${cmd.keywords}');
      return words.every(alvo.contains);
    }).toList();
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _run(PaletteCommand cmd) {
    Navigator.of(context).pop();
    cmd.run();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final results = _results;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = results.isEmpty ? 0 : (_selected + 1) % results.length);
      _ensureVisible();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected = results.isEmpty ? 0 : (_selected - 1 + results.length) % results.length);
      _ensureVisible();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && results.isNotEmpty) {
      _run(results[_selected.clamp(0, results.length - 1)]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _ensureVisible() {
    if (!_scroll.hasClients) return;
    const row = 44.0;
    final top = _selected * row;
    if (top < _scroll.offset) _scroll.jumpTo(top);
    if (top + row > _scroll.offset + _scroll.position.viewportDimension) {
      _scroll.jumpTo(top + row - _scroll.position.viewportDimension);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final results = _results;
    final width = MediaQuery.sizeOf(context).width;

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: width < 720 ? Space.lg : 88, left: Space.lg, right: Space.lg),
        child: Material(
          color: c.card,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.xl),
            side: BorderSide(color: c.borderStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
            child: Focus(
              onKeyEvent: _onKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.md),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 20, color: c.t2),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: TextField(
                            controller: _query,
                            autofocus: true,
                            onChanged: (_) => setState(() => _selected = 0),
                            style: AppType.body.copyWith(color: c.t1),
                            cursorColor: c.primary,
                            decoration: InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              hintText: 'Buscar tela, ação ou tema…',
                              hintStyle: AppType.body.copyWith(color: c.t3),
                            ),
                          ),
                        ),
                        _Kbd('Esc'),
                      ],
                    ),
                  ),
                  Container(height: 1, color: c.border),
                  Flexible(
                    child: results.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(Space.xl),
                            child: Text('Nada encontrado para "${_query.text}".',
                                style: AppType.small.copyWith(color: c.t2)),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            shrinkWrap: true,
                            padding: const EdgeInsets.all(Space.xs),
                            itemCount: results.length,
                            itemExtent: 44,
                            itemBuilder: (context, i) {
                              final cmd = results[i];
                              final active = i == _selected;
                              return MouseRegion(
                                cursor: SystemMouseCursors.click,
                                onHover: (_) {
                                  if (_selected != i) setState(() => _selected = i);
                                },
                                child: GestureDetector(
                                  onTap: () => _run(cmd),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                                    decoration: BoxDecoration(
                                      color: active ? c.primaryWash : Colors.transparent,
                                      borderRadius: BorderRadius.circular(Radii.md),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(cmd.icon, size: 17, color: active ? c.primaryText : c.t2),
                                        const SizedBox(width: Space.md),
                                        Expanded(
                                          child: Text(cmd.label,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.body.copyWith(color: c.t1)),
                                        ),
                                        Text(cmd.group, style: AppType.caption.copyWith(color: c.t3)),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  Container(height: 1, color: c.border),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                    child: Row(
                      children: [
                        _Kbd('↑↓'),
                        const SizedBox(width: 6),
                        Text('navegar', style: AppType.caption.copyWith(color: c.t3)),
                        const SizedBox(width: Space.md),
                        _Kbd('Enter'),
                        const SizedBox(width: 6),
                        Text('abrir', style: AppType.caption.copyWith(color: c.t3)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  final String text;
  const _Kbd(this.text);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.surf,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: c.border),
      ),
      child: Text(text, style: AppType.caption.copyWith(color: c.t2, fontWeight: FontWeight.w600)),
    );
  }
}

// O botão "Buscar…" do topo, que mostra o atalho.
class SearchLauncher extends StatefulWidget {
  final VoidCallback onTap;
  const SearchLauncher({super.key, required this.onTap});

  @override
  State<SearchLauncher> createState() => _SearchLauncherState();
}

class _SearchLauncherState extends State<SearchLauncher> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Buscar ou ir para (Ctrl+K)',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: context.reactDuration,
            height: 38,
            width: 260,
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            decoration: BoxDecoration(
              color: _hovered ? c.surfHover : c.surf,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: _hovered ? c.borderStrong : c.border),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 16, color: c.t2),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text('Buscar ou ir para…',
                      overflow: TextOverflow.ellipsis, style: AppType.small.copyWith(color: c.t3)),
                ),
                _Kbd('Ctrl K'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
