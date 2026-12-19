import 'dart:convert';
import 'dart:io';

import 'http_transport.dart';

class IoHttpTransport implements HttpTransport {
  @override
  Future<SimpleHttpResponse> request(
    String method,
    String url, {
    Map<String, String>? headers,
    String? body,
  }) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse(url);
      final req = await client.openUrl(method, uri);
      headers?.forEach(req.headers.set);
      if (body != null) {
        req.write(body);
      }
      final res = await req.close();
      final responseBody = await utf8.decoder.bind(res).join();
      return SimpleHttpResponse(statusCode: res.statusCode, body: responseBody);
    } finally {
      client.close(force: true);
    }
  }
}

HttpTransport createHttpTransport() => IoHttpTransport();
