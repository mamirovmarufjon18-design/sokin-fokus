import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'http_transport.dart';

class WebHttpTransport implements HttpTransport {
  @override
  Future<SimpleHttpResponse> request(
    String method,
    String url, {
    Map<String, String>? headers,
    String? body,
  }) async {
    final headersObj = web.Headers();
    if (headers != null) {
      for (final entry in headers.entries) {
        headersObj.set(entry.key, entry.value);
      }
    }

    final init = body == null
        ? web.RequestInit(
            method: method,
            headers: headersObj,
            mode: 'cors',
          )
        : web.RequestInit(
            method: method,
            headers: headersObj,
            body: body.toJS,
            mode: 'cors',
          );

    final response = await web.window.fetch(url.toJS, init).toDart;
    final text = (await response.text().toDart).toDart;
    return SimpleHttpResponse(statusCode: response.status, body: text);
  }
}

HttpTransport createHttpTransport() => WebHttpTransport();
