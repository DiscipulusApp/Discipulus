import 'package:discipulus/api/models/studiewijzers.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TvStudiewijzers extends StatelessWidget {
  const TvStudiewijzers(
      {super.key,
      required this.guides,
      required this.onRefresh,
      required this.loadGuide,
      required this.loadPart,
      this.loading = false,
      this.error});

  final List<Studiewijzer> guides;
  final VoidCallback onRefresh;
  final Future<void> Function(Studiewijzer) loadGuide;
  final Future<void> Function(StudiewijzerOnderdeel) loadPart;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) => TvSection(
        title: 'Studiewijzers',
        onRefresh: onRefresh,
        error: error,
        loading: loading,
        children: [
          if (guides.isEmpty && !loading && error == null)
            const TvNotice('Geen studiewijzers gevonden.'),
          for (final guide in guides)
            TvListTile(
              title: guide.titel,
              subtitle: _dateRange(guide.van, guide.totEnMet),
              leading: const Icon(Icons.menu_book_rounded),
              onPressed: () => _showGuide(context, guide),
            ),
        ],
      );

  String? _dateRange(DateTime? start, DateTime? end) {
    final format = DateFormat('d MMM', 'nl_NL');
    final dates = [start, end]
        .nonNulls
        .where((date) => date.year > 2000)
        .map((date) => format.format(date.toLocal()))
        .toSet();
    return dates.isEmpty ? null : dates.join(' – ');
  }

  void _showGuide(BuildContext context, Studiewijzer guide) {
    final loading =
        guide.selfUrl == null ? Future<void>.value() : loadGuide(guide);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => TvDetails(
        title: guide.titel,
        subtitle: _dateRange(guide.van, guide.totEnMet),
        child: FutureBuilder<void>(
          future: loading,
          builder: (context, snapshot) {
            final parts = guide.onderdelen
                .where((part) => part.isZichtbaar)
                .toList()
              ..sort((a, b) => a.volgnummer.compareTo(b.volgnummer));
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (snapshot.connectionState != ConnectionState.done)
                    const TvProgress(label: 'Studiewijzer ophalen')
                  else if (snapshot.hasError)
                    const TvNotice('Studiewijzer ophalen is niet gelukt.')
                  else if (parts.isEmpty)
                    const TvNotice('Deze studiewijzer heeft geen onderdelen.'),
                  for (final part in parts)
                    TvListTile(
                        title: part.titel,
                        subtitle: _dateRange(part.van, part.totEnMet),
                        leading: const Icon(Icons.description_outlined),
                        onPressed: () => _showPart(context, part)),
                ]);
          },
        ),
      ),
    ));
  }

  void _showPart(BuildContext context, StudiewijzerOnderdeel part) {
    final text = Theme.of(context).textTheme;
    final loading = part.links?.any((link) => link.rel == 'Self') == true
        ? loadPart(part)
        : Future<void>.value();
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => TvDetails(
        title: part.titel,
        subtitle: _dateRange(part.van, part.totEnMet),
        child: FutureBuilder<void>(
          future: loading,
          builder: (context, snapshot) {
            final body =
                tvPlainText(part.omschrijving ?? part.omschrijvingShort);
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (snapshot.connectionState != ConnectionState.done)
                    const TvProgress(label: 'Onderdeel ophalen')
                  else if (snapshot.hasError)
                    const TvNotice('Onderdeel ophalen is niet gelukt.'),
                  if (body.isNotEmpty ||
                      snapshot.connectionState == ConnectionState.done &&
                          !snapshot.hasError)
                    TvPanel(
                        child: Text(
                            body.isEmpty
                                ? 'Geen omschrijving beschikbaar.'
                                : body,
                            style: text.titleMedium?.copyWith(height: 1.55))),
                ]);
          },
        ),
      ),
    ));
  }
}
