/// The QR code carries only the herd code, as a link, so any phone camera can
/// also recognise it as "Herd Instinct".
String herdQrPayload(String code) =>
    'herdinstinct://join?code=${Uri.encodeQueryComponent(code.trim())}';

/// Returns the herd code from a scanned QR, or null if it isn't ours.
String? parseHerdQr(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'herdinstinct' || uri.host != 'join') {
    return null;
  }
  final code = uri.queryParameters['code']?.trim();
  return (code == null || code.isEmpty) ? null : code;
}
