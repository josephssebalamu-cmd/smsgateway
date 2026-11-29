import 'app_logger.dart';

class SmsFormatter {
  static const int _gsmLimit = 155;
  static const int _ucs2Limit = 65;

  static bool hasSpecialCharacters(String text) {
    for (final rune in text.runes) {
      // Basic GSM-7 single-char range approximation: printable ASCII plus common
      // punctuation/newline. Emojis and most symbols outside this set require
      // UCS-2 encoding on basic phones/gateways.
      if (rune == 0x0A || rune == 0x0D) continue;
      if (rune >= 0x20 && rune <= 0x7E) continue;
      return true;
    }
    return false;
  }

  static int safeLimitFor(String text) =>
      hasSpecialCharacters(text) ? _ucs2Limit : _gsmLimit;

  static String truncate(String text, int maxLength) {
    if (maxLength <= 0) return '';
    if (text.length <= maxLength) return text;
    if (maxLength <= 3) return text.substring(0, maxLength);
    return '${text.substring(0, maxLength - 3)}...';
  }

  static String enforceLimit(String text) {
    final limit = safeLimitFor(text);
    if (text.length <= limit) return text;

    AppLogger.instance.error(
      'SMS truncated from ${text.length} to $limit chars',
    );

    // Prefer truncating long product/location-like segments before hard cut.
    var compact = text
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (compact.length <= limit) return compact;

    // Remove extra blank lines and compress menu spacing.
    compact = compact.replaceAll('\n\n', '\n');
    if (compact.length <= limit) return compact;

    return truncate(compact, limit);
  }
}
