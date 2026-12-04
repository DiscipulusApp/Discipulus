import 'dart:async';

import 'package:dio/dio.dart';
import 'package:discipulus/core/tv_gateway.dart';
import 'package:discipulus/models/account.dart';
import 'package:discipulus/screens/tv/pairing.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:discipulus/screens/tv/widgets/welcome.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class TvGatewayPairingPage extends StatefulWidget {
  const TvGatewayPairingPage({super.key});

  @override
  State<TvGatewayPairingPage> createState() => _TvGatewayPairingPageState();
}

class _TvGatewayPairingPageState extends State<TvGatewayPairingPage>
    with WidgetsBindingObserver {
  TvGateway? _gateway;
  CancelToken? _operation;
  Timer? _countdown;
  TvGatewayRequest? _request;
  TokenSet? _session;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    _gateway?.close();
    super.dispose();
  }

  void _stop() {
    _operation?.cancel();
    _operation = null;
    _countdown?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        (_operation != null || _session != null)) {
      _finish(message: 'Koppeling onderbroken. Maak een nieuwe QR-code.');
    }
  }

  void _finish({String? message, TokenSet? session}) {
    _stop();
    setState(() {
      _request = null;
      _session = session;
      _message = message;
    });
  }

  Future<void> _start() async {
    _finish();
    final operation = _operation = CancelToken();
    bool active() => mounted && identical(_operation, operation);

    try {
      final gateway = _gateway ??= TvGateway();
      final request = await gateway.start(operation);
      if (!active()) return;
      setState(() => _request = request);
      _countdown =
          Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

      while (active()) {
        await Future<void>.delayed(TvGateway.interval);
        if (!active()) return;
        if (!DateTime.now().isBefore(request.expiresAt)) {
          _finish(message: 'De QR-code is verlopen. Maak een nieuwe code.');
          return;
        }
        final session = await gateway.poll(request, operation);
        if (!active()) return;
        if (session != null) {
          _finish(session: session);
          return;
        }
      }
    } on TvGatewayException catch (error) {
      if (!active()) return;
      _finish(
          message: switch (error.reason) {
        TvGatewayFailure.expired =>
          'De QR-code is verlopen. Maak een nieuwe code.',
        TvGatewayFailure.differentGateway =>
          'Je telefoon gebruikt een eigen authserver. Kies de standaardserver op je telefoon of koppel lokaal.',
      });
    } on DioException catch (error) {
      if (!active()) return;
      _finish(
          message: _request != null && error.response?.statusCode == 404
              ? 'De QR-code is verlopen. Maak een nieuwe code.'
              : 'De authserver is tijdelijk onbereikbaar. Probeer het opnieuw.');
    } on Exception {
      if (active()) {
        _finish(message: 'De authserver gaf een ongeldig antwoord.');
      }
    }
  }

  Future<void> _pairLocally() async {
    final session = await Navigator.of(context).push<TokenSet>(
      MaterialPageRoute(builder: (_) => const TvPairingPage()),
    );
    if (mounted && session != null) Navigator.of(context).pop(session);
  }

  String _remaining(DateTime expiry) {
    final seconds = expiry.difference(DateTime.now()).inSeconds.clamp(0, 300);
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final request = _request;
    final session = _session;
    final choosing = _operation == null && _message == null && session == null;
    return TvWelcome(
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Koppel je telefoon', style: text.displaySmall),
        const SizedBox(height: 14),
        if (request != null) ...[
          Text(
              'Open op je telefoon Instellingen → Login met Discipulus en scan de QR-code. Rond daarna de Magister-aanmelding af.',
              style: text.titleMedium),
          const SizedBox(height: 12),
          Text('Houd deze QR-code privé.', style: text.bodyLarge),
          Text('Geldig voor ${_remaining(request.expiresAt)}',
              style: text.bodyLarge),
        ] else if (session != null)
          Semantics(
              liveRegion: true,
              child: TvNotice(
                  'Aanmelding ontvangen. Bevestig de koppeling op je tv.'))
        else if (_message != null)
          Semantics(liveRegion: true, child: TvNotice(_message!))
        else if (choosing)
          Text(
              'Via de authserver mogen je telefoon en tv op verschillende netwerken zitten.',
              style: text.titleMedium)
        else
          const TvProgress(label: 'QR-code maken'),
        const SizedBox(height: 17),
        Wrap(spacing: 10, runSpacing: 8, children: [
          OutlinedButton.icon(
              autofocus: true,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Terug')),
          if (session != null)
            FilledButton(
                onPressed: () => Navigator.pop(context, session),
                child: const Text('Koppeling bevestigen'))
          else if (choosing)
            FilledButton(onPressed: _start, child: const Text('Via authserver'))
          else if (request != null || _message != null)
            OutlinedButton(
                onPressed: _start, child: const Text('Nieuwe QR-code')),
          if (choosing || _message != null)
            OutlinedButton(
                onPressed: _pairLocally,
                child: const Text('Koppel via lokaal netwerk')),
        ]),
      ]),
      trailing: request == null
          ? null
          : Center(
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: QrImageView(
                    data: request.qr.toString(),
                    size: 285,
                    padding: const EdgeInsets.all(25),
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    backgroundColor: Colors.white,
                    semanticsLabel: 'QR-code voor het koppelen van je telefoon',
                  )),
            ),
    );
  }
}
