import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:flutter/material.dart';

class TvWelcome extends StatelessWidget {
  const TvWelcome({super.key, required this.content, this.trailing});

  final Widget content;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => TvScaffold(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: LayoutBuilder(builder: (context, constraints) {
                final side = trailing;
                if (side == null) return content;
                if (constraints.maxWidth < 590) {
                  return Column(
                      children: [content, const SizedBox(height: 22), side]);
                }
                return Row(children: [
                  Expanded(flex: 5, child: content),
                  const SizedBox(width: 30),
                  Expanded(flex: 4, child: side),
                ]);
              }),
            ),
          ),
        ),
      );
}
