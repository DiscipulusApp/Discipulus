import 'package:discipulus/screens/calendar/calendar_statistics/widgets/appie_receipt_export.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class TvScaffold extends StatelessWidget {
  const TvScaffold({super.key, required this.child});

  final Widget child;

  static Widget withRemoteFocus(BuildContext context, Widget child) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    ButtonStyle focusOutline(ButtonStyle? style, Color color) {
      return (style ?? const ButtonStyle()).copyWith(
        side: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.focused)
                ? BorderSide(color: color, width: 3)
                : style?.side?.resolve(states)),
      );
    }

    return Theme(
      data: theme.copyWith(
        filledButtonTheme: FilledButtonThemeData(
            style:
                focusOutline(theme.filledButtonTheme.style, colors.onPrimary)),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style:
                focusOutline(theme.outlinedButtonTheme.style, colors.primary)),
        textButtonTheme: TextButtonThemeData(
            style: focusOutline(theme.textButtonTheme.style, colors.primary)),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: LayoutBuilder(builder: (context, constraints) {
          return SafeArea(
            minimum: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth * .05,
                vertical: constraints.maxHeight * .05),
            child: FocusTraversalGroup(child: child),
          );
        }),
      );
}

class TvPageHeader extends StatelessWidget {
  const TvPageHeader(this.title, {super.key, this.subtitle, this.action});

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.headlineLarge),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 12), action!],
      ],
    );
  }
}

class TvLogo extends StatelessWidget {
  const TvLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: DiscipulusLogoPainter(),
      );
}

class TvDetails extends StatefulWidget {
  const TvDetails({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  State<TvDetails> createState() => _TvDetailsState();
}

class _TvDetailsState extends State<TvDetails> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _scrollText(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !_scroll.hasClients) {
      return KeyEventResult.ignored;
    }
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.pageDown => 84.0,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.pageUp => -84.0,
      _ => 0.0,
    };
    // Let focusable items take precedence on interactive detail pages.
    if (delta == 0 || node.traversalDescendants.length > 1) {
      return KeyEventResult.ignored;
    }
    final next =
        (_scroll.offset + delta).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => TvScaffold(
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: _scrollText,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                autofocus: true,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Terug'),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: Scrollbar(
                  controller: _scroll,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TvPageHeader(widget.title,
                                subtitle: widget.subtitle),
                            const SizedBox(height: 20),
                            widget.child,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
