import 'dart:io';

const Map<String, String> _mimeTypes = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml; charset=utf-8',
  '.apk': 'application/vnd.android.package-archive',
};

Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? int.tryParse(args.first) ?? 5050 : 5050;
  final webRoot = Directory('build${Platform.pathSeparator}web');
  if (!await webRoot.exists()) {
    stderr.writeln('build/web papkasi topilmadi.');
    exit(1);
  }

  late final HttpServer server;
  try {
    server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  } on SocketException {
    stdout.writeln('Sokin Fokus serveri allaqachon ishlab turibdi: http://localhost:$port');
    return;
  }
  stdout.writeln('Sokin Fokus serveri ishga tushdi: http://localhost:$port');

  await for (final request in server) {
    final path = request.uri.path;
    if (path == '/SokinFokus.apk') {
      final apk = File('SokinFokus.apk');
      if (await apk.exists()) {
        request.response.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/vnd.android.package-archive',
        );
        request.response.headers.set(
          'Content-Disposition',
          'attachment; filename="SokinFokus.apk"',
        );
        await request.response.addStream(apk.openRead());
        await request.response.close();
        continue;
      }
    }

    var relative = path == '/' ? 'index.html' : path.replaceFirst(RegExp(r'^/+'), '');
    relative = relative.replaceAll('/', Platform.pathSeparator);
    var file = File('${webRoot.path}${Platform.pathSeparator}$relative');
    if (!await file.exists() || await FileSystemEntity.isDirectory(file.path)) {
      file = File('${webRoot.path}${Platform.pathSeparator}index.html');
    }

    final ext = file.path.contains('.')
        ? '.${file.path.split('.').last.toLowerCase()}'
        : '';
    final mime = _mimeTypes[ext] ?? 'application/octet-stream';
    request.response.headers.set(HttpHeaders.contentTypeHeader, mime);
    request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    await request.response.addStream(file.openRead());
    await request.response.close();
  }
}
