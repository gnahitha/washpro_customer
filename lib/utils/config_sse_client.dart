import 'config_sse_client_stub.dart'
    if (dart.library.html) 'config_sse_client_web.dart';

abstract class ConfigSseClient {
  Stream<Map<String, dynamic>> connect({required String url, String? token});

  void dispose();
}

ConfigSseClient createConfigSseClient() => createConfigSseClientImpl();
