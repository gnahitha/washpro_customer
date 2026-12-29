import 'live_sse_client_stub.dart'
    if (dart.library.html) 'live_sse_client_web.dart';

abstract class LiveSseClient {
  Stream<Map<String, dynamic>> connect({
    required String url,
    String? token,
    List<String> eventNames = const [],
  });

  void dispose();
}

LiveSseClient createLiveSseClient() => createLiveSseClientImpl();
