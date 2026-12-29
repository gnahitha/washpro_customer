// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

import 'config_sse_client.dart';

class _WebConfigSseClient implements ConfigSseClient {
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  html.EventSource? _eventSource;
  StreamSubscription<html.MessageEvent>? _messageSub;
  StreamSubscription<html.Event>? _errorSub;
  void Function(html.Event)? _snapshotHandler;
  void Function(html.Event)? _updatedHandler;
  bool _disposed = false;

  @override
  Stream<Map<String, dynamic>> connect({required String url, String? token}) {
    _closeEventSource();

    final parsed = Uri.parse(url);
    final queryParams = Map<String, String>.from(parsed.queryParameters);
    if (token != null && token.isNotEmpty) {
      queryParams['token'] = token;
    }

    final streamUrl = parsed
        .replace(queryParameters: queryParams.isEmpty ? null : queryParams)
        .toString();

    final source = html.EventSource(streamUrl);
    _eventSource = source;

    _messageSub = source.onMessage.listen((event) {
      _emitData(event.data);
    });

    _snapshotHandler = (event) {
      if (event is html.MessageEvent) {
        _emitData(event.data);
      }
    };
    _updatedHandler = (event) {
      if (event is html.MessageEvent) {
        _emitData(event.data);
      }
    };

    source.addEventListener('configurations.snapshot', _snapshotHandler);
    source.addEventListener('configurations.updated', _updatedHandler);

    _errorSub = source.onError.listen((_) {
      if (!_disposed && !_controller.isClosed) {
        _controller.addError(Exception('configuration_sse_error'));
      }
    });

    return _controller.stream;
  }

  void _emitData(dynamic raw) {
    if (_disposed || _controller.isClosed) return;

    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is Map<String, dynamic>) {
        _controller.add(decoded);
        return;
      }
      if (decoded is Map) {
        _controller.add(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Ignore malformed stream events.
    }
  }

  void _closeEventSource() {
    final source = _eventSource;

    if (source != null) {
      if (_snapshotHandler != null) {
        source.removeEventListener('configurations.snapshot', _snapshotHandler);
      }
      if (_updatedHandler != null) {
        source.removeEventListener('configurations.updated', _updatedHandler);
      }
    }

    _snapshotHandler = null;
    _updatedHandler = null;

    _messageSub?.cancel();
    _errorSub?.cancel();
    _messageSub = null;
    _errorSub = null;

    source?.close();
    _eventSource = null;
  }

  @override
  void dispose() {
    _closeEventSource();
    _disposed = true;
    if (!_controller.isClosed) {
      _controller.close();
    }
  }
}

ConfigSseClient createConfigSseClientImpl() => _WebConfigSseClient();
