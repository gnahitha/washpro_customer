import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'app_storage.dart';
import 'api_service.dart';

/// Activity Tracking Service for Wash Pro Customer App
/// Tracks user activities and sends them to the backend in batches
/// Works on Web, Android, iOS — no dart:io dependency
class ActivityTracker {
  static final ActivityTracker _instance = ActivityTracker._internal();
  factory ActivityTracker() => _instance;
  ActivityTracker._internal();

  final List<Map<String, dynamic>> _activityQueue = [];
  Timer? _batchTimer;
  String? _sessionId;
  bool _initialized = false;
  bool _isFlushing = false;

  // Screen time tracking
  String? _currentScreen;
  String? _currentScreenPath;
  DateTime? _screenEnteredAt;
  final Map<String, int> _screenScrollDepths = {};
  DateTime? _lastForegroundTime;

  /// Initialize the tracker (call once after login)
  void initialize() {
    if (_initialized) return;
    _sessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';
    _initialized = true;

    // Flush queue every 10 seconds for near real-time updates
    _batchTimer?.cancel();
    _batchTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _flushQueue();
    });

    debugPrint('[ActivityTracker] ✅ Initialized | session: $_sessionId');
  }

  /// Dispose / stop tracking (call on logout)
  void dispose() {
    _recordScreenDuration();
    _batchTimer?.cancel();
    _flushQueue();
    _activityQueue.clear();
    _sessionId = null;
    _initialized = false;
    _currentScreen = null;
    _currentScreenPath = null;
    _screenEnteredAt = null;
    _screenScrollDepths.clear();
    _lastForegroundTime = null;
    debugPrint('[ActivityTracker] Disposed');
  }

  /// Get device info — works on all platforms including Web
  Map<String, dynamic> _getDeviceInfo() {
    String platform;
    if (kIsWeb) {
      platform = 'Web';
    } else {
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          platform = 'Android';
          break;
        case TargetPlatform.iOS:
          platform = 'iOS';
          break;
        case TargetPlatform.macOS:
          platform = 'macOS';
          break;
        case TargetPlatform.windows:
          platform = 'Windows';
          break;
        case TargetPlatform.linux:
          platform = 'Linux';
          break;
        default:
          platform = 'Unknown';
      }
    }
    return {
      'platform': platform,
      'isMobile': !kIsWeb,
      'osVersion': platform,
      'deviceModel': kIsWeb ? 'Browser' : platform,
    };
  }

  /// Track a single activity (queued for batch send)
  void track({
    required String activityType,
    String? pagePath,
    String? pageTitle,
    String? actionElement,
    String? actionValue,
    int? scrollDepth,
    int? scrollMaxDepth,
    int? duration,
    Map<String, dynamic>? metadata,
  }) {
    if (!_initialized) {
      debugPrint('[ActivityTracker] Not initialized, skipping: $activityType');
      return;
    }

    final activity = <String, dynamic>{
      'sessionId': _sessionId,
      'activityType': activityType,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    };

    if (pagePath != null || pageTitle != null) {
      activity['page'] = {'path': ?pagePath, 'title': ?pageTitle};
    }

    if (actionElement != null || actionValue != null) {
      activity['action'] = {'element': ?actionElement, 'value': ?actionValue};
    }

    if (scrollDepth != null) {
      activity['scroll'] = {'depth': scrollDepth, 'maxDepth': ?scrollMaxDepth};
    }

    if (duration != null) activity['duration'] = duration;
    if (metadata != null) activity['metadata'] = metadata;

    activity['device'] = _getDeviceInfo();

    _activityQueue.add(activity);
    debugPrint(
      '[ActivityTracker] Queued: $activityType | queue: ${_activityQueue.length}',
    );

    // Auto-flush if queue is large
    if (_activityQueue.length >= 10) {
      _flushQueue();
    }
  }

  // ─── Screen Time Tracking ─────────────────────────────

  /// Called when user enters a screen
  /// NOTE: Don't call trackScreenView here - the route observer handles it
  void enterScreen(String screenName, {String? path}) {
    _recordScreenDuration();
    _currentScreen = screenName;
    _currentScreenPath = path;
    _screenEnteredAt = DateTime.now();
    _screenScrollDepths[screenName] = 0;
  }

  /// Called when user leaves a screen
  void leaveScreen() {
    _recordScreenDuration();
    _currentScreen = null;
    _currentScreenPath = null;
    _screenEnteredAt = null;
  }

  /// Record time spent on current screen
  void _recordScreenDuration() {
    if (_currentScreen != null && _screenEnteredAt != null) {
      final duration = DateTime.now()
          .difference(_screenEnteredAt!)
          .inMilliseconds;
      if (duration > 1000) {
        final scrollDepth = _screenScrollDepths[_currentScreen] ?? 0;
        final path = _currentScreenPath ?? '/$_currentScreen';
        track(
          activityType: 'screen_time',
          pagePath: path,
          pageTitle: _currentScreen,
          duration: duration,
          scrollDepth: scrollDepth > 0 ? scrollDepth : null,
        );
      }
    }
  }

  // ─── Scroll Tracking ──────────────────────────────────

  /// Track scroll on current screen
  void trackScroll(String screenName, double scrollPercent) {
    final percent = (scrollPercent * 100).clamp(0, 100).toInt();
    final prevMax = _screenScrollDepths[screenName] ?? 0;
    final path = _currentScreenPath ?? '/$screenName';

    if (percent > prevMax) {
      _screenScrollDepths[screenName] = percent;
      // Track scroll at 25% milestones
      if ((percent >= 25 && prevMax < 25) ||
          (percent >= 50 && prevMax < 50) ||
          (percent >= 75 && prevMax < 75) ||
          (percent >= 100 && prevMax < 100)) {
        track(
          activityType: 'scroll',
          pagePath: path,
          pageTitle: screenName,
          scrollDepth: percent,
          scrollMaxDepth: 100,
        );
      }
    }
  }

  // ─── Convenience Tracking Methods ─────────────────────

  void trackScreenView(String screenName, {String? path}) {
    track(
      activityType: 'screen_view',
      pagePath: path ?? '/$screenName',
      pageTitle: screenName,
    );
  }

  void trackLogin() {
    track(activityType: 'login');
    _flushQueue();
  }

  void trackLogout() {
    _recordScreenDuration();
    track(activityType: 'logout');
    _flushQueue();
  }

  void trackButtonClick(String buttonName, {String? value, String? screen}) {
    track(
      activityType: 'button_click',
      actionElement: buttonName,
      actionValue: value,
      pagePath:
          screen ??
          _currentScreenPath ??
          (_currentScreen != null ? '/$_currentScreen' : null),
      pageTitle: screen ?? _currentScreen,
    );
  }

  void trackNavigation(String destination, {String? from, String? path}) {
    track(
      activityType: 'navigation',
      actionElement: destination,
      actionValue:
          from ??
          _currentScreenPath ??
          (_currentScreen != null ? '/$_currentScreen' : null),
      pagePath: path ?? _currentScreenPath ?? '/$destination',
      pageTitle: destination,
    );
  }

  void trackBooking(String action, {Map<String, dynamic>? details}) {
    track(activityType: action, metadata: details);
  }

  void trackPayment(String action, {Map<String, dynamic>? details}) {
    track(activityType: action, metadata: details);
  }

  void trackVehicle(String action, {Map<String, dynamic>? details}) {
    track(activityType: action, metadata: details);
  }

  void trackEnquiry({String? subject}) {
    track(
      activityType: 'enquiry_submit',
      actionElement: 'enquiry_form',
      actionValue: subject,
    );
  }

  void trackFormSubmit(String formName, {Map<String, dynamic>? data}) {
    track(activityType: 'form_submit', actionElement: formName, metadata: data);
  }

  // ─── App Lifecycle ────────────────────────────────────

  void trackAppOpen() {
    track(activityType: 'app_open');
    _flushQueue();
  }

  void trackAppClose() {
    _recordScreenDuration();
    track(activityType: 'app_close');
    _flushQueue();
  }

  void trackAppBackground() {
    _recordScreenDuration();
    track(activityType: 'app_background');
    _flushQueue();
  }

  void trackAppForeground() {
    // Throttle: ignore if last foreground was < 5 seconds ago (web fires this on every focus)
    final now = DateTime.now();
    if (_lastForegroundTime != null &&
        now.difference(_lastForegroundTime!).inSeconds < 5) {
      return;
    }
    _lastForegroundTime = now;
    track(activityType: 'app_foreground');
    if (_currentScreen != null) {
      _screenEnteredAt = DateTime.now();
    }
  }

  // ─── Queue Management ─────────────────────────────────

  Future<void> _flushQueue() async {
    if (_activityQueue.isEmpty || _isFlushing) return;
    _isFlushing = true;

    final activitiesToSend = List<Map<String, dynamic>>.from(_activityQueue);
    _activityQueue.clear();

    try {
      final token = await AppStorage.getString('token');
      if (token == null || token.isEmpty) {
        debugPrint(
          '[ActivityTracker] No token, discarding ${activitiesToSend.length} activities',
        );
        _isFlushing = false;
        return;
      }

      debugPrint(
        '[ActivityTracker] Flushing ${activitiesToSend.length} activities...',
      );

      final response = await ApiService.post('customer/activity/batch', {
        'activities': activitiesToSend,
      }, null);

      if (response.statusCode == 201) {
        debugPrint(
          '[ActivityTracker] ✅ Sent ${activitiesToSend.length} activities',
        );
      } else {
        debugPrint(
          '[ActivityTracker] ❌ Server ${response.statusCode}: ${response.body}',
        );
        if (_activityQueue.length < 100) {
          _activityQueue.addAll(activitiesToSend);
        }
      }
    } catch (e) {
      debugPrint('[ActivityTracker] ❌ Flush error: $e');
      if (_activityQueue.length < 100) {
        _activityQueue.addAll(activitiesToSend);
      }
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> flush() async {
    await _flushQueue();
  }
}

/// Global activity tracker instance
final activityTracker = ActivityTracker();
