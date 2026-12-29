import 'dart:convert';
import 'package:http/http.dart' as http;

import '../env.dart';
import '../utils/app_storage.dart';

class NotificationService {
  static const String _baseUrl = apiBaseUrl;

  static Future<void> registerDeviceToken({
    required String token,
    String platform = 'android',
    String appVersion = '',
    String deviceInfo = '',
  }) async {
    final authToken = await AppStorage.getString('token');
    if (authToken == null || authToken.isEmpty) return;

    final url = Uri.parse('${_baseUrl}customer/notifications/device-token');

    await http.post(
      url,
      headers: {'Content-Type': 'application/json', 'Authorization': authToken},
      body: jsonEncode({
        'token': token,
        'platform': platform,
        'appVersion': appVersion,
        'deviceInfo': deviceInfo,
      }),
    );
  }

  static Future<void> removeDeviceToken({required String token}) async {
    final authToken = await AppStorage.getString('token');
    if (authToken == null || authToken.isEmpty) return;

    final url = Uri.parse('${_baseUrl}customer/notifications/device-token');

    await http.delete(
      url,
      headers: {'Content-Type': 'application/json', 'Authorization': authToken},
      body: jsonEncode({'token': token}),
    );
  }
}
