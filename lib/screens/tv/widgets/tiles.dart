import 'package:discipulus/widgets/global/card.dart';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html;

class TvTile extends StatelessWidget {
  const TvTile({
    super.key,
    required this.onPressed,
    required this.child,
    this.focusNode,
    this.autofocus = false,
    this.selected = false,
    this.color,
    this.foregroundColor,
    this.shape,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
  });

  final VoidCallback? onPressed;
  final Widget child;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool selected;
  final Color? color;
  final Color? foregroundColor;
  final OutlinedBorder? shape;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      selected: selected ? true : null,
      child: TextButton(
        onPressed: onPressed,
        autofocus: autofocus,
        focusNode: focusNode,
        style: ButtonStyle(
          alignment: AlignmentDirectional.centerStart,
          padding: WidgetStatePropertyAll(padding),
          minimumSize: const WidgetStatePropertyAll(Size(48, 46)),
          shape: WidgetStatePropertyAll(shape ??
              const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)))),
          foregroundColor: WidgetStatePropertyAll(foregroundColor ??
              (selected ? colors.onSecondaryContainer : colors.onSurface)),
          backgroundColor: WidgetStatePropertyAll(
              selected ? colors.secondaryContainer : color),
          side: WidgetStateProperty.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.focused)
                  ? colors.primary
                  : Colors.transparent,
              width: 3)),
        ),
        child: child,
      ),
    );
  }
}

class TvListTile extends StatelessWidget {
  const TvListTile({
    super.key,
    required this.title,
    required this.onPressed,
    this.subtitle,
    this.leading,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Focus(
        canRequestFocus: false,
        child: Builder(builder: (context) {
          final shape = RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: Focus.of(context).hasFocus
                ? BorderSide(color: theme.colorScheme.primary, width: 3)
                : BorderSide.none,
          );
          return CustomCard(
            margin: EdgeInsets.zero,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              shape: shape,
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: subtitle == null
                  ? null
                  : Text(subtitle!,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
              leading: leading,
              trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
              onTap: onPressed,
            ),
          );
        }),
      ),
    );
  }
}

class TvPanel extends StatelessWidget {
  const TvPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: CustomCard(
          margin: EdgeInsets.zero,
          child: Padding(padding: const EdgeInsets.all(20), child: child),
        ),
      );
}

class TvNotice extends StatelessWidget {
  const TvNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => TvPanel(
        child: Text(message, style: Theme.of(context).textTheme.bodyLarge),
      );
}

class TvProgress extends StatelessWidget {
  const TvProgress({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(semanticsLabel: label),
      );
}

String tvPlainText(String? markup) {
  final fragment = html.parseFragment((markup ?? '')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n'));
  for (final element in fragment.querySelectorAll('script, style')) {
    element.remove();
  }
  for (final element
      in fragment.querySelectorAll('p, div, li, tr, h1, h2, h3')) {
    element.append(html.parseFragment('\n'));
  }
  return (fragment.text ?? '').trim();
}
