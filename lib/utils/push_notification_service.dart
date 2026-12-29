import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../api/notification_service.dart';
import '../firebase_options.dart';

final FlutterLocalNotificationsPlugin localNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint(
    'Background message received: ${message.messageId} | ${message.notification?.title}',
  );
}

class PushNotificationService {
  static GlobalKey<NavigatorState>? _navigatorKey;
  static Map<String, dynamic>? _pendingNavigation;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'wash_pro_customer_high_importance',
    'Wash Pro Customer Notifications',
    description:
        'High importance notifications for booking and service updates',
    importance: Importance.max,
  );

  static Future<void> initialize() async {
    try {
      if (kIsWeb) {
        if (!FirebaseWebOptions.isConfigured) {
          debugPrint(
            'Push notifications are skipped on web: missing FIREBASE_WEB_* --dart-define values.',
          );
          return;
        }

        await Firebase.initializeApp(options: FirebaseWebOptions.current);
      } else {
        await Firebase.initializeApp();
      }

      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
        await _initLocalNotifications();
      }

      // Request permissions (mainly for iOS; safe call for Android).
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      debugPrint('Notification permission: ${settings.authorizationStatus}');

      final token = await _getFcmToken();
      if (token != null) {
        debugPrint('FCM token: $token');
        await syncTokenWithBackend(tokenOverride: token);
      }

      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
        debugPrint('FCM token refreshed: $newToken');
        await syncTokenWithBackend(tokenOverride: newToken);
      });

      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        final title = message.notification?.title ?? 'Wash Pro Notification';
        final body = message.notification?.body ?? '';
        final imageUrl = _extractImageUrl(message);
        if (kIsWeb) {
          debugPrint('Foreground web message: $title | $body | ${message.data}');
        } else {
          await _showLocalNotification(
            title: title,
            body: body,
            payloadRoute: message.data['route'],
            imageUrl: imageUrl,
          );
        }
      });

      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('Notification tapped: ${message.data}');
        _routeFromPayload(message.data);
      });

      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        _routeFromPayload(initialMessage.data);
      }
    } catch (e) {
      debugPrint('Push notifications initialization error (non-fatal): $e');
    }
  }

  static Future<String?> _getFcmToken() async {
    if (kIsWeb) {
      const vapidKey = String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');
      if (vapidKey.isEmpty) {
        debugPrint(
          'Web push token not created: missing FIREBASE_WEB_VAPID_KEY --dart-define value.',
        );
        return null;
      }
      return FirebaseMessaging.instance.getToken(vapidKey: vapidKey);
    }

    return FirebaseMessaging.instance.getToken();
  }

  static Future<void> _initLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await localNotificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == null || response.payload!.isEmpty) return;
        _routeFromPayload(<String, dynamic>{'route': response.payload});
      },
    );

    await localNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
  }

  static Future<void> _showLocalNotification({
    required String title,
    required String body,
    String? payloadRoute,
    String? imageUrl,
  }) async {
    BigPictureStyleInformation? styleInformation;
    final normalizedImage = (imageUrl ?? '').trim();

    if (normalizedImage.isNotEmpty) {
      final bitmap = await _downloadBitmap(normalizedImage);
      if (bitmap != null) {
        styleInformation = BigPictureStyleInformation(
          bitmap,
          contentTitle: title,
          summaryText: body,
        );
      }
    }

    final androidDetails = AndroidNotificationDetails(
      'wash_pro_customer_high_importance',
      'Wash Pro Customer Notifications',
      channelDescription:
          'High importance notifications for booking and service updates',
      importance: Importance.max,
      priority: Priority.high,
      styleInformation: styleInformation,
    );

    final details = NotificationDetails(android: androidDetails);

    await localNotificationsPlugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
      payload: payloadRoute,
    );
  }

  static String? _extractImageUrl(RemoteMessage message) {
    final candidates = [
      message.data['imageUrl'],
      message.data['image_url'],
      message.data['image'],
    ];

    for (final candidate in candidates) {
      final value = '${candidate ?? ''}'.trim();
      if (value.isNotEmpty) return value;
    }

    return null;
  }

  static Future<ByteArrayAndroidBitmap?> _downloadBitmap(
    String imageUrl,
  ) async {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null || !uri.hasScheme) return null;

    try {
      final response = await http.get(uri);
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }

      return ByteArrayAndroidBitmap.fromBase64String(
        base64Encode(response.bodyBytes),
      );
    } catch (error) {
      debugPrint('Notification image fetch failed: $error');
      return null;
    }
  }

  static void attachNavigatorKey(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;

    if (_pendingNavigation != null) {
      final payload = _pendingNavigation!;
      _pendingNavigation = null;
      _routeFromPayload(payload);
    }
  }

  static void _routeFromPayload(Map<String, dynamic> payload) {
    final route = (payload['route'] ?? '/notifications').toString().trim();
    final bookingId = (payload['bookingId'] ?? payload['booking'] ?? '')
        .toString()
        .trim();

    final nav = _navigatorKey?.currentState;
    if (nav == null) {
      _pendingNavigation = payload;
      return;
    }

    if (route == '/bookingDetail' && bookingId.isNotEmpty) {
      nav.pushNamed(route, arguments: {'_id': bookingId});
      return;
    }

    nav.pushNamed(route);
  }

  static Future<void> syncTokenWithBackend({String? tokenOverride}) async {
    try {
      final token = tokenOverride ?? await _getFcmToken();
      if (token == null || token.isEmpty) return;

      await NotificationService.registerDeviceToken(
        token: token,
        platform: kIsWeb
            ? 'web'
            : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android'),
      );
    } catch (error) {
      debugPrint('Failed to sync FCM token with backend: $error');
    }
  }

  static Future<void> unregisterTokenFromBackend() async {
    try {
      final token = await _getFcmToken();
      if (token == null || token.isEmpty) return;
      await NotificationService.removeDeviceToken(token: token);
    } catch (error) {
      debugPrint('Failed to unregister FCM token from backend: $error');
    }
  }
}
