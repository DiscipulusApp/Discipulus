import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:discipulus/core/tv_session.dart';
import 'package:discipulus/models/account.dart';
import 'package:pointycastle/export.dart';

class TvPairingLink {
  static const host = 'tv-pair';
  final InternetAddress address;
  final int port;
  final String fingerprint;
  final String requestId;

  const TvPairingLink._(
      this.address, this.port, this.fingerprint, this.requestId);

  static bool matches(Uri uri) =>
      uri.scheme == 'discipulus' && uri.host == host;

  factory TvPairingLink.fromUri(Uri uri) {
    final params = uri.queryParameters;
    final address = InternetAddress.tryParse(params['ip'] ?? '');
    final port = int.tryParse(params['port'] ?? '');
    final pin = params['pin'] ?? '';
    final request = params['request'] ?? '';
    if (!matches(uri) ||
        uri.path.isNotEmpty ||
        uri.hasFragment ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        params['v'] != '1' ||
        uri.queryParametersAll.length != 5 ||
        uri.queryParametersAll.values.any((values) => values.length != 1) ||
        address == null ||
        !isLocalAddress(address) ||
        port == null ||
        port < 1024 ||
        port > 65535 ||
        !_base64Url.hasMatch(pin) ||
        pin.length != 43 ||
        !_base64Url.hasMatch(request) ||
        request.length != 22) {
      throw const FormatException('Ongeldige tv-koppelcode.');
    }
    return TvPairingLink._(address, port, pin, request);
  }

  Uri get uri => Uri(scheme: 'discipulus', host: host, queryParameters: {
        'v': '1',
        'ip': address.address,
        'port': '$port',
        'pin': fingerprint,
        'request': requestId,
      });

  Uri _endpoint(String action) => Uri(
      scheme: 'https',
      host: address.address,
      port: port,
      path: '/pair/$action');

  static bool isLocalAddress(InternetAddress address) {
    if (address.type != InternetAddressType.IPv4) return false;
    final bytes = address.rawAddress;
    return bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168) ||
        (bytes[0] == 169 && bytes[1] == 254);
  }
}

enum TvPairingFailure { invalidCode, expired, connection }

class TvPairingException implements Exception {
  final TvPairingFailure reason;
  const TvPairingException(this.reason);
}

final _base64Url = RegExp(r'^[A-Za-z0-9_-]+$');
final _random = Random.secure();
const _requestTimeout = Duration(seconds: 8);
const _maxSessionBytes = 16 * 1024;

String _randomId(int size) => _encodeBase64(
      List<int>.generate(size, (_) => _random.nextInt(256)),
    );

String _encodeBase64(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

String _fingerprint(Uint8List certificate) =>
    _encodeBase64(SHA256Digest().process(certificate));

bool _sameSecret(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

class TvPairingServer {
  final HttpServer _server;
  final TvPairingLink link;
  final String code;
  final DateTime expiresAt;
  final _session = Completer<TokenSet?>();
  late final Timer _timer;
  String? _ticket;
  int _remainingAttempts = 5;
  bool _completed = false;
  bool _closed = false;

  TvPairingServer._(this._server, this.link, this.code, Duration lifetime)
      : expiresAt = DateTime.now().add(lifetime) {
    _timer = Timer(lifetime, () => unawaited(close()));
    _server.listen(
      _handle,
      onError: (Object
          _) {}, // A failed TLS connection can come from any LAN client.
      onDone: () => unawaited(close()),
    );
  }

  Future<TokenSet?> get session => _session.future;

  static Future<TvPairingServer> start(
    InternetAddress address, {
    Duration lifetime = const Duration(minutes: 5),
  }) async {
    if (!TvPairingLink.isLocalAddress(address)) {
      throw const TvPairingException(TvPairingFailure.connection);
    }
    final keys = CryptoUtils.generateEcKeyPair();
    final privateKey = keys.privateKey as ECPrivateKey;
    final csr = X509Utils.generateEccCsrPem(
      {'CN': 'Discipulus TV'},
      privateKey,
      keys.publicKey as ECPublicKey,
    );
    final cert = X509Utils.generateSelfSignedCertificate(privateKey, csr, 1);
    final der = CryptoUtils.getBytesFromPEMString(cert);
    final context = SecurityContext()
      ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
      ..useCertificateChainBytes(ascii.encode(cert))
      ..usePrivateKeyBytes(
          ascii.encode(CryptoUtils.encodeEcPrivateKeyToPem(privateKey)));
    final server = await HttpServer.bindSecure(address, 0, context, backlog: 8);
    server.idleTimeout = _requestTimeout;
    return TvPairingServer._(
      server,
      TvPairingLink._(address, server.port, _fingerprint(der), _randomId(16)),
      _random.nextInt(1000000).toString().padLeft(6, '0'),
      lifetime,
    );
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer.cancel();
    if (!_session.isCompleted && !_completed) _session.complete(null);
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..persistentConnection = false;
    try {
      if (_closed || _completed || !DateTime.now().isBefore(expiresAt)) {
        response.statusCode = HttpStatus.gone;
        return;
      }
      final path = request.uri.path;
      if (request.method != 'POST' ||
          request.uri.hasQuery ||
          (path != '/pair/verify' && path != '/pair/session')) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      if (request.headers.contentType?.mimeType != ContentType.json.mimeType) {
        response.statusCode = HttpStatus.unsupportedMediaType;
        return;
      }
      final auth = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
      if (path == '/pair/verify') {
        if (!_sameSecret(auth, 'Bearer ${link.requestId}')) {
          response.statusCode = HttpStatus.forbidden;
          return;
        }
        final value = jsonDecode(await _body(request, 128));
        if (_closed || _ticket != null || _remainingAttempts == 0) {
          response.statusCode = HttpStatus.gone;
          return;
        }
        if (value is! Map ||
            value['code'] is! String ||
            !_sameSecret(value['code'] as String, code)) {
          _remainingAttempts--;
          response.statusCode = HttpStatus.forbidden;
          return;
        }
        _ticket = _randomId(32);
        final payload = jsonEncode({'ticket': _ticket});
        response.headers.contentType = ContentType.json;
        response.contentLength = payload.length;
        response.write(payload);
      } else {
        final ticket = _ticket;
        if (ticket == null || !_sameSecret(auth, 'Bearer $ticket')) {
          response.statusCode = HttpStatus.forbidden;
          return;
        }
        final token = TvSession.decode(await _body(request, _maxSessionBytes));
        if (_closed || _completed || !DateTime.now().isBefore(expiresAt)) {
          response.statusCode = HttpStatus.gone;
          return;
        }
        if (!token.expiredDate!.isAfter(DateTime.now())) {
          response.statusCode = HttpStatus.badRequest;
          return;
        }
        _completed = true;
        response.statusCode = HttpStatus.noContent;
        try {
          await response.close().timeout(_requestTimeout);
        } finally {
          _session.complete(token);
          await close();
        }
        return;
      }
    } on Exception {
      if (!_completed) response.statusCode = HttpStatus.badRequest;
    } finally {
      try {
        await response.close().timeout(_requestTimeout);
      } on Exception {
        // The peer can disconnect or the pairing screen can close at any point.
      }
      if (_remainingAttempts == 0) await close();
    }
  }

  Future<String> _body(HttpRequest request, int limit) async {
    if (request.contentLength < 0 || request.contentLength > limit) {
      throw const FormatException();
    }
    final bytes =
        await request.fold(BytesBuilder(copy: false), (buffer, chunk) {
      if (buffer.length + chunk.length > limit) throw const FormatException();
      return buffer..add(chunk);
    }).timeout(_requestTimeout);
    return utf8.decode(bytes.takeBytes());
  }
}

class TvPairingClient {
  final TvPairingLink link;
  const TvPairingClient(this.link);

  Future<String> verify(String code) async {
    final response =
        await _post('verify', link.requestId, jsonEncode({'code': code}));
    final ticket = response is Map ? response['ticket'] : null;
    if (ticket is! String ||
        ticket.length != 43 ||
        !_base64Url.hasMatch(ticket)) {
      throw const TvPairingException(TvPairingFailure.connection);
    }
    return ticket;
  }

  Future<void> sendSession(String ticket, TokenSet session) async {
    await _post('session', ticket, TvSession.encode(session));
  }

  Future<Object?> _post(String action, String secret, String body) async {
    // An empty trust store makes the scanned certificate pin the only trust anchor.
    final context = SecurityContext(withTrustedRoots: false)
      ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;
    final client = HttpClient(context: context)
      ..connectionTimeout = _requestTimeout
      ..badCertificateCallback = (cert, host, port) =>
          host == link.address.address &&
          port == link.port &&
          cert.endValidity.isAfter(DateTime.now()) &&
          _sameSecret(_fingerprint(cert.der), link.fingerprint);
    client.findProxy = (_) => 'DIRECT';
    try {
      final request =
          await client.postUrl(link._endpoint(action)).timeout(_requestTimeout);
      final bytes = utf8.encode(body);
      request
        ..followRedirects = false
        ..contentLength = bytes.length
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.authorizationHeader, 'Bearer $secret')
        ..add(bytes);
      final response = await request.close().timeout(_requestTimeout);
      if (action == 'verify' && response.statusCode == HttpStatus.forbidden) {
        throw const TvPairingException(TvPairingFailure.invalidCode);
      }
      if (response.statusCode == HttpStatus.gone) {
        throw const TvPairingException(TvPairingFailure.expired);
      }
      if (action == 'session' && response.statusCode == HttpStatus.noContent) {
        return null;
      }
      if (action == 'verify' &&
          response.statusCode == HttpStatus.ok &&
          response.contentLength >= 0 &&
          response.contentLength <= 1024) {
        return jsonDecode(
            await utf8.decoder.bind(response).join().timeout(_requestTimeout));
      }
      throw const TvPairingException(TvPairingFailure.connection);
    } on TvPairingException {
      rethrow;
    } on Exception {
      throw const TvPairingException(TvPairingFailure.connection);
    } finally {
      client.close(force: true);
    }
  }
}
