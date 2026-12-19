class SimpleHttpResponse {
  final int statusCode;
  final String body;

  const SimpleHttpResponse({
    required this.statusCode,
    required this.body,
  });

  bool get isOk => statusCode >= 200 && statusCode < 300;
}

abstract class HttpTransport {
  Future<SimpleHttpResponse> request(
    String method,
    String url, {
    Map<String, String>? headers,
    String? body,
  });
}
