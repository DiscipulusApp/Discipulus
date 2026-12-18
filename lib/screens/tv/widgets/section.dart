import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';

class TvSection extends StatelessWidget {
  const TvSection({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.onRefresh,
    this.loading = false,
    this.error,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onRefresh;
  final bool loading;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TvPageHeader(title,
                    subtitle: subtitle,
                    action: onRefresh == null
                        ? null
                        : OutlinedButton.icon(
                            onPressed: onRefresh,
                            icon: const Icon(Icons.refresh_rounded, size: 20),
                            label: const Text('Ververs'))),
                const SizedBox(height: 16),
                if (loading) TvProgress(label: '$title ophalen'),
                if (error != null) ...[
                  Semantics(liveRegion: true, child: TvNotice(error!)),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
          SliverList.list(children: children),
        ],
      );
}

class TvChoice extends StatelessWidget {
  const TvChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ChoiceChip(
      label: Text(label),
      labelStyle: theme.textTheme.titleSmall,
      selected: selected,
      onSelected: onPressed == null ? null : (_) => onPressed!(),
      side: WidgetStateBorderSide.resolveWith((states) {
        final colors = theme.colorScheme;
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: colors.primary, width: 3);
        }
        return selected
            ? BorderSide.none
            : BorderSide(color: colors.outlineVariant);
      }),
    );
  }
}
