import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:discipulus/core/tv_session.dart';
import 'package:discipulus/models/account.dart';

class TvGatewayRequest {
  const TvGatewayRequest._(this.qr, this.expiresAt, this._id);

  final Uri qr;
  final DateTime expiresAt;
  final String _id;
}

enum TvGatewayFailure { expired, differentGateway }

class TvGatewayException implements Exception {
  const TvGatewayException(this.reason);

  final TvGatewayFailure reason;
}

class TvGateway {
  TvGateway({HttpClientAdapter? adapter}) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  static const _origin = 'https://auth.harrydekat.dev';
  static const _loginPath = '/api/auth/custom-login';
  static const interval = Duration(seconds: 5);
  static final _requestId =
      RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

  final _dio = Dio(BaseOptions(
    baseUrl: _origin,
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 10),
    followRedirects: false,
    headers: {'Cache-Control': 'no-cache, no-store'},
  ));

  Future<TvGatewayRequest> start(CancelToken cancel) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$_loginPath/initiate',
      cancelToken: cancel,
    );
    final body = response.data;
    final id = body?['requestId'];
    final expiry = body?['expiresAt'];
    final expiresAt = expiry is String ? DateTime.tryParse(expiry) : null;
    if (id is! String ||
        !_requestId.hasMatch(id) ||
        expiresAt == null ||
        !expiresAt.isAfter(DateTime.now())) {
      throw const FormatException('Ongeldig antwoord van de authserver.');
    }

    return TvGatewayRequest._(
      Uri.https('harrydekat.dev', '/login', {
        'requestId': id,
        'backendUrl': _origin,
        'scope': 'openid profile magister.mobile offline_access',
        'requireRefreshToken': 'true',
      }),
      expiresAt,
      id,
    );
  }

  Future<TokenSet?> poll(TvGatewayRequest request, CancelToken cancel) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_loginPath/status/${request._id}',
      cancelToken: cancel,
    );
    final body = response.data;
    switch (body?['status']) {
      case 'pending':
        return null;
      case 'expired':
        throw const TvGatewayException(TvGatewayFailure.expired);
      case 'switch_gateway':
        throw const TvGatewayException(TvGatewayFailure.differentGateway);
      case 'completed':
        final session = TvSession.decode(jsonEncode(body?['tokenSet'] ?? body));
        // Older phone builds send seconds remaining in expires_at. The gateway
        // interprets that value as a Unix timestamp and returns a date in 1970.
        final expiry = session.expiredDate!;
        final relative = Duration(milliseconds: expiry.millisecondsSinceEpoch);
        if (relative > Duration.zero && relative <= const Duration(days: 1)) {
          session.expiredDate = DateTime.now().add(relative);
        }
        return session;
      default:
        throw const FormatException('Ongeldig antwoord van de authserver.');
    }
  }

  void close() => _dio.close(force: true);
}
