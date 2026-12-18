import 'package:discipulus/api/models/messages.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TvMessages extends StatelessWidget {
  const TvMessages(
      {super.key,
      required this.messages,
      required this.onRefresh,
      required this.loadMessage,
      this.loading = false,
      this.error});

  final List<Bericht> messages;
  final VoidCallback onRefresh;
  final Future<void> Function(Bericht) loadMessage;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) => TvSection(
        title: 'Berichten',
        subtitle: 'Postvak IN',
        onRefresh: onRefresh,
        loading: loading,
        error: error,
        children: [
          if (messages.isEmpty && !loading && error == null)
            const TvNotice('Geen berichten in Postvak IN.'),
          for (final message in messages)
            TvListTile(
              title: message.onderwerp ?? 'Geen onderwerp',
              subtitle: [
                if (!message.isGelezen) 'Ongelezen',
                if (message.afzender?.naam.isNotEmpty ?? false)
                  message.afzender!.naam,
                DateFormat('d MMM yyyy', 'nl_NL')
                    .format(message.verzondenOp.toLocal()),
              ].join(' · '),
              leading: Icon(message.isGelezen
                  ? Icons.drafts_outlined
                  : Icons.mail_outline_rounded),
              onPressed: () => _showMessage(context, message),
            ),
        ],
      );

  void _showMessage(BuildContext context, Bericht message) {
    final text = Theme.of(context).textTheme;
    final loading = message.inhoud != null || message.id.isNegative
        ? Future<void>.value()
        : loadMessage(message);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => TvDetails(
        title: message.onderwerp ?? 'Geen onderwerp',
        subtitle: [
          if (message.afzender?.naam.isNotEmpty ?? false)
            message.afzender!.naam,
          DateFormat('d MMMM yyyy · HH:mm', 'nl_NL')
              .format(message.verzondenOp.toLocal()),
        ].join(' · '),
        child: FutureBuilder<void>(
          future: loading,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const TvProgress(label: 'Bericht ophalen');
            }
            final body = tvPlainText(message.inhoud);
            if (snapshot.hasError && body.isEmpty) {
              return const TvNotice('Bericht ophalen is niet gelukt.');
            }
            return TvPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(body.isEmpty ? 'Dit bericht heeft geen tekst.' : body,
                      style: text.titleMedium?.copyWith(height: 1.55)),
                  if (message.heeftBijlagen) ...[
                    const SizedBox(height: 16),
                    Text('Bekijk de bijlagen op je telefoon.',
                        style: text.bodyLarge),
                  ],
                ]));
          },
        ),
      ),
    ));
  }
}
