import 'package:discipulus/core/tv_pairing.dart';
import 'package:discipulus/screens/introduction/login.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class TvSetupScreen extends StatefulWidget {
  const TvSetupScreen({super.key, required this.link});

  final TvPairingLink link;

  @override
  State<TvSetupScreen> createState() => _TvSetupScreenState();
}

class _TvSetupScreenState extends State<TvSetupScreen> {
  final _code = TextEditingController();
  String? _ticket;
  String? _message;
  bool _busy = false;
  bool _acceptedTerms = false;
  bool _sent = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final client = TvPairingClient(widget.link);
      _ticket ??= await client.verify(_code.text);
      if (!mounted) return;
      final session = await showMagisterLoginDialog(context);
      if (!mounted || session == null) return;
      await client.sendSession(_ticket!, session);
      if (mounted) setState(() => _sent = true);
    } on TvPairingException catch (error) {
      _message = switch (error.reason) {
        TvPairingFailure.invalidCode => 'Controleer de zes cijfers op je tv.',
        TvPairingFailure.expired =>
          'Maak op je tv een nieuwe QR-code en scan die opnieuw.',
        TvPairingFailure.connection =>
          'Controleer of je telefoon en tv op hetzelfde netwerk zitten en lokale netwerktoegang is toegestaan. Scan zo nodig een nieuwe code.',
      };
    } on Exception {
      _message =
          'Magister kon geen sessie voor je tv maken. Probeer het opnieuw.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tv koppelen')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  if (_sent) ...[
                    const Icon(Icons.check_circle_outline, size: 48),
                    const SizedBox(height: 16),
                    const Text('Aanmelding verstuurd. Ga verder op je tv.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Gereed')),
                  ] else ...[
                    const Text(
                        'Vul de zes cijfers op je tv in. Daarna open je Magister om een nieuwe sessie voor deze tv te maken.'),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _code,
                      enabled: !_busy && _ticket == null,
                      decoration: const InputDecoration(
                          labelText: 'Koppelcode',
                          border: OutlineInputBorder()),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6)
                      ],
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    Wrap(children: [
                      TextButton(
                        onPressed: () => launchUrl(Uri.parse(
                            'https://magister.nl/over-ons/juridische-zaken/')),
                        child: const Text('Voorwaarden van Magister'),
                      ),
                      TextButton(
                        onPressed: () => launchUrl(Uri.parse(
                            'https://harrydekat.dev/Discipulus/voorwaarden')),
                        child: const Text('Voorwaarden van Discipulus'),
                      ),
                    ]),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Ik ga akkoord met beide voorwaarden'),
                      value: _acceptedTerms,
                      onChanged: _busy
                          ? null
                          : (value) =>
                              setState(() => _acceptedTerms = value ?? false),
                    ),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child:
                            Semantics(liveRegion: true, child: Text(_message!)),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed:
                          _busy || !_acceptedTerms || _code.text.length != 6
                              ? null
                              : _pair,
                      child: Text(_busy ? 'Bezig…' : 'Inloggen bij Magister'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
