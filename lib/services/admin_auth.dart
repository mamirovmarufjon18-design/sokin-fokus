import 'dart:convert';

/// Cross-platform (Dart VM + Web JS safe 32-bit) admin passcode verifier.
///
/// Never stores plaintext passwords in source code; compares a salted,
/// stretched digest against the configured hex digest.
class AdminAuthConfig {
  AdminAuthConfig._();

  static const String _salt = 'sokin-fokus-admin-v1:';
  static const String _envPassDigest = String.fromEnvironment(
    'ADMIN_PASS_HASH',
  );

  // Salted stretched digest of the default owner passcode (replaced if
  // ADMIN_PASS_HASH is supplied via --dart-define).
  static const String _defaultPassDigest =
      '21f2b5ee3ad4845dea4f586baebeed0315643188663d544dc93ef5971efa7e87';

  static String get expectedDigest =>
      _envPassDigest.trim().isNotEmpty ? _envPassDigest.trim() : _defaultPassDigest;

  /// Verifies [candidate] using the active digest or an optional [overrideVerifier].
  static bool verify(
    String candidate, {
    bool Function(String password)? overrideVerifier,
  }) {
    if (overrideVerifier != null) {
      return overrideVerifier(candidate);
    }
    if (candidate.isEmpty) return false;
    return constantTimeEquals(digestFor(candidate), expectedDigest);
  }

  /// Computes a deterministic 256-bit (64-hex-char) stretched digest for [input].
  /// Uses strictly 32-bit unsigned masking so Dart VM and Web JS behave identically.
  static String digestFor(String input) {
    final bytes = utf8.encode('$_salt$input');
    final state = <int>[
      0x243F6A88,
      0x85A308D3,
      0x13198A2E,
      0x03707344,
      0xA4093822,
      0x299F31D0,
      0x082EFA98,
      0xEC4E6C89,
    ];

    void mixRound(int laneSeed) {
      for (var i = 0; i < 8; i++) {
        final next = state[(i + 1) & 7];
        final prev = state[(i + 7) & 7];
        var v = (state[i] + next + laneSeed + (i * 0x9E37)) & 0xFFFFFFFF;
        v ^= ((v << 7) & 0xFFFFFFFF) | ((v & 0xFFFFFFFF) >> 25);
        v = (v + ((v & 0xFFFF) * 0x85EB)) & 0xFFFFFFFF;
        v ^= ((v << 11) & 0xFFFFFFFF) | ((v & 0xFFFFFFFF) >> 21);
        v ^= (prev ^ ((prev & 0xFFFFFFFF) >> 13)) & 0xFFFFFFFF;
        state[i] = v & 0xFFFFFFFF;
      }
    }

    for (var i = 0; i < bytes.length; i++) {
      final idx = i & 7;
      state[idx] = (state[idx] ^ ((bytes[i] + (i * 31)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
      mixRound(bytes[i] + i + 1);
    }

    // Key stretching passes to slow brute-force attempts on local clients.
    for (var round = 0; round < 2048; round++) {
      mixRound(round ^ bytes.length);
    }

    final buffer = StringBuffer();
    for (final lane in state) {
      buffer.write((lane & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0'));
    }
    return buffer.toString();
  }

  /// Compares two strings without short-circuiting on the first mismatch.
  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
