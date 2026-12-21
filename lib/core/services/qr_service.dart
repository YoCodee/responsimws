import 'dart:typed_data';
import 'package:http/http.dart' as http;

class QrService {
  QrService(this.client);
  final http.Client client;
  Future<({Uint8List? image, String code})> ticket(String code) async {
    if (code.trim().isEmpty) throw ArgumentError('Kode booking kosong');
    final uri = Uri.https('api.qrserver.com', '/v1/create-qr-code/', {
      'size': '300x300',
      'data': code,
    });
    try {
      final r = await client.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode == 200 &&
          r.headers['content-type']?.startsWith('image/png') == true &&
          r.bodyBytes.isNotEmpty)
        return (image: r.bodyBytes, code: code);
    } on Exception {
      /* Gunakan kode untuk check-in manual. */
    }
    return (image: null, code: code);
  }
}
