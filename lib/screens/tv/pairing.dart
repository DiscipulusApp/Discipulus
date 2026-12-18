import 'dart:async';
import 'dart:io';

import 'package:discipulus/core/tv_pairing.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:discipulus/screens/tv/widgets/welcome.dart';
import 'package:discipulus/utils/app_platform.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class TvPairingPage extends StatefulWidget {
  const TvPairingPage({super.key});

  @override
  State<TvPairingPage> createState() => _TvPairingPageState();
}

class _TvPairingPageState extends State<TvPairingPage>
    with WidgetsBindingObserver {
  TvPairingServer? _server;
  Timer? _countdown;
  String? _message;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  void _stop() {
    _request++;
    _countdown?.cancel();
    final server = _server;
    _server = null;
    if (server != null) unawaited(server.close());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _stop();
      setState(
          () => _message = 'Koppeling onderbroken. Maak een nieuwe QR-code.');
    }
  }

  Future<void> _start() async {
    _stop();
    final request = _request;
    setState(() => _message = null);
    try {
      final ip = await AppPlatform.androidTvChannel
          .invokeMethod<String>('localAddress');
      final address = InternetAddress.tryParse(ip ?? '');
      if (address == null) {
        throw const TvPairingException(TvPairingFailure.connection);
      }
      final server = await TvPairingServer.start(address);
      if (!mounted || request != _request) {
        await server.close();
        return;
      }
      setState(() => _server = server);
      _countdown =
          Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
      final session = await server.session;
      if (!mounted || request != _request) return;
      _stop();
      if (session != null) {
        Navigator.of(context).pop(session);
        return;
      }
      setState(() =>
          _message = 'Deze QR-code is niet meer geldig. Maak een nieuwe code.');
    } on Exception {
      if (!mounted || request != _request) return;
      setState(() => _message =
          'Koppelen lukt nu niet. Verbind de tv met wifi of ethernet en probeer opnieuw.');
    }
  }

  String _remaining(DateTime expiry) {
    final seconds = expiry.difference(DateTime.now()).inSeconds.clamp(0, 300);
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final server = _server;
    return TvWelcome(
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Koppel je telefoon', style: text.displaySmall),
        const SizedBox(height: 14),
        if (server != null) ...[
          Text('Verbind je telefoon en tv met hetzelfde netwerk.',
              style: text.titleMedium),
          const SizedBox(height: 8),
          Text(
              'Open op je telefoon Instellingen → Login met Discipulus en scan de QR-code. Vul daarna de koppelcode in.',
              style: text.bodyLarge?.copyWith(
                  height: 1.5, color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 17),
          TvPanel(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Koppelcode', style: text.titleMedium),
                Text(server.code,
                    style: text.headlineLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        letterSpacing: 6,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                Text('Geldig voor ${_remaining(server.expiresAt)}',
                    style: text.bodyLarge),
              ])),
        ] else if (_message != null)
          Semantics(liveRegion: true, child: TvNotice(_message!))
        else
          const TvProgress(label: 'QR-code maken'),
        const SizedBox(height: 17),
        Wrap(spacing: 10, runSpacing: 8, children: [
          OutlinedButton.icon(
              autofocus: true,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Terug')),
          if (server != null || _message != null)
            OutlinedButton(
                onPressed: _start, child: const Text('Nieuwe QR-code')),
        ]),
      ]),
      trailing: server == null
          ? null
          : Center(
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: QrImageView(
                    data: server.link.uri.toString(),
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
