import 'dart:convert';

import 'package:discipulus/models/account.dart';
import 'package:discipulus/utils/app_platform.dart';

class TvSessionMissing implements Exception {
  const TvSessionMissing();
}

/// A separate Magister session issued on the phone for use on the TV.
class TvSession {
  static TokenSet decode(String value) {
    final data = jsonDecode(value);
    if (data is! Map<String, dynamic>) throw const FormatException();
    final access = data['accessToken'];
    final refresh = data['refreshToken'];
    final expiry = data['expiresAt'];
    final expiresAt = expiry is String ? DateTime.tryParse(expiry) : null;
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        expiresAt == null) {
      throw const FormatException();
    }
    return TokenSet(
        accessToken: access, refreshToken: refresh, expiredDate: expiresAt);
  }

  static String encode(TokenSet session) {
    final expiresAt = session.expiredDate;
    if (session.accessToken.isEmpty ||
        (session.refreshToken?.isEmpty ?? true) ||
        expiresAt == null) {
      throw const FormatException();
    }
    return jsonEncode({
      'accessToken': session.accessToken,
      'refreshToken': session.refreshToken,
      'expiresAt': expiresAt.toUtc().toIso8601String(),
    });
  }

  static Future<TokenSet?> read(int account) async {
    final session = await AppPlatform.androidTvChannel.invokeMethod<String>(
      'readSession',
      {'account': account},
    );
    return session == null ? null : decode(session);
  }

  static Future<void> store(int account, TokenSet session) =>
      AppPlatform.androidTvChannel.invokeMethod<void>('writeSession', {
        'account': account,
        'session': encode(session),
      });

  static Future<void> remove(int account) =>
      AppPlatform.androidTvChannel.invokeMethod<void>('deleteSession', {
        'account': account,
      });
}
