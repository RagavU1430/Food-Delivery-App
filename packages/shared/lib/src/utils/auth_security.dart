import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Client-side SHA-256 hashing helpers so plaintext passwords are never sent
/// over the network; the server layers an additional per-user salted SHA-256.
class AuthSecurity {
  const AuthSecurity._();

  static String sha256Hex(String input) {
    final bytes = utf8.encode(input);
    return sha256.convert(bytes).toString();
  }

  static String hashLoginCredentials({
    required String phoneE164,
    required String password,
  }) {
    final normalizedPhone = phoneE164.trim();
    return sha256Hex('pgfood_v1|$normalizedPhone|$password');
  }
}
