import 'package:flutter/material.dart';
import 'app_storage.dart';
import 'push_notification_service.dart';

/// Authentication Helper
/// Provides utilities for authentication-related operations
class AuthHelper {
  /// Check if user is authenticated
  static Future<bool> isAuthenticated() async {
    final token = await AppStorage.getString('token');
    final loginKey = await AppStorage.getString('login_key');
    return token != null && token.isNotEmpty && loginKey == 'true';
  }

  /// Logout user and clear all stored data
  static Future<void> logout(BuildContext context) async {
    await PushNotificationService.unregisterTokenFromBackend();

    // Clear all authentication data
    await AppStorage.remove('token');
    await AppStorage.remove('login_key');
    await AppStorage.remove('user');
    await AppStorage.remove('user_name');
    await AppStorage.remove('mobile');
    await AppStorage.remove('email');
    await AppStorage.remove('rememberMe');

    // Navigate to login screen and clear navigation stack
    if (context.mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }
  }

  /// Verify authentication and redirect to login if not authenticated
  /// Use this in initState of protected screens
  static Future<void> requireAuth(BuildContext context) async {
    final isAuth = await isAuthenticated();
    if (!isAuth && context.mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }
  }

  /// Get current user token
  static Future<String?> getToken() async {
    return await AppStorage.getString('token');
  }

  /// Get current user data
  static Future<String?> getUserData() async {
    return await AppStorage.getString('user');
  }
}
