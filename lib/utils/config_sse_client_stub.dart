import 'config_sse_client.dart';

class _StubConfigSseClient implements ConfigSseClient {
  @override
  Stream<Map<String, dynamic>> connect({required String url, String? token}) {
    return const Stream.empty();
  }

  @override
  void dispose() {}
}

ConfigSseClient createConfigSseClientImpl() => _StubConfigSseClient();
