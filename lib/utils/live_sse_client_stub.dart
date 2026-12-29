import 'live_sse_client.dart';

class _StubLiveSseClient implements LiveSseClient {
  @override
  Stream<Map<String, dynamic>> connect({
    required String url,
    String? token,
    List<String> eventNames = const [],
  }) {
    return const Stream.empty();
  }

  @override
  void dispose() {}
}

LiveSseClient createLiveSseClientImpl() => _StubLiveSseClient();
