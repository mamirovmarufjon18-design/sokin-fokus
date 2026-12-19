class ProLicenseValidator {
  static const String defaultPromoCode = 'SOKIN-PRO-2026';

  static String normalize(String raw) => raw.trim().toUpperCase();

  static bool isValidCode(String? raw) {
    if (raw == null) return false;
    final code = normalize(raw);
    if (code == defaultPromoCode || code == 'FOKUS-VIP-777') return true;

    final match = RegExp(r'^SFPRO-([0-9]{4})-([0-9]{4})$').firstMatch(code);
    if (match == null) return false;

    final body = match.group(1)!;
    final checksum = int.parse(match.group(2)!);
    return _checksumFor(body) == checksum;
  }

  static String generateCode(int seed) {
    final numPart = (1000 + (seed.abs() % 9000)).toString().padLeft(4, '0');
    final check = _checksumFor(numPart).toString().padLeft(4, '0');
    return 'SFPRO-$numPart-$check';
  }

  static int _checksumFor(String fourDigits) {
    var acc = 73;
    for (var i = 0; i < fourDigits.length; i++) {
      acc = (acc * 31 + fourDigits.codeUnitAt(i) * (i + 3)) % 10000;
    }
    return acc;
  }
}
