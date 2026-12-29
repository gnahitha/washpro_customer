import 'dart:convert';
import 'package:http/http.dart' as http;
import '../env.dart';
import '../utils/app_storage.dart';
import '../utils/activity_tracker.dart';
import '../utils/push_notification_service.dart';

/// Authentication Service for Customer App
/// Handles all authentication-related API calls including:
/// - Sign in
/// - Sign up
/// - Get current user profile
class AuthService {
  // Base URL from environment configuration
  static const String _baseUrl = apiBaseUrl;

  /// Sign in with mobile number and password
  ///
  /// Parameters:
  /// - [mobile]: Customer's mobile number
  /// - [password]: Customer's password
  ///
  /// Returns:
  /// - Map containing token and user data on success
  ///
  /// Throws:
  /// - Exception with error message on failure
  static Future<Map<String, dynamic>> signIn({
    required String mobile,
    required String password,
  }) async {
    try {
      final url = Uri.parse('${_baseUrl}customer/auth/signin');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'mobile': mobile, 'password': password}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['statusCode'] == 200) {
        return data['data'];
      } else {
        throw Exception(data['message'] ?? 'Invalid mobile or password');
      }
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Network error. Please check your connection.');
    }
  }

  /// Sign up new customer account
  ///
  /// Parameters:
  /// - [name]: Customer's full name
  /// - [mobile]: Customer's mobile number
  /// - [email]: Customer's email address
  /// - [password]: Customer's password
  ///
  /// Returns:
  /// - Map containing token and user data on success
  ///
  /// Throws:
  /// - Exception with error message on failure
  static Future<Map<String, dynamic>> signUp({
    required String name,
    required String mobile,
    required String email,
    required String password,
  }) async {
    try {
      final url = Uri.parse('${_baseUrl}customer/auth/signup');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'mobile': mobile,
          'email': email,
          'password': password,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['statusCode'] == 200) {
        return data['data'];
      } else {
        throw Exception(data['message'] ?? 'Registration failed');
      }
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Network error. Please check your connection.');
    }
  }

  /// Get current user profile
  ///
  /// Requires authentication token in storage
  ///
  /// Returns:
  /// - Map containing user data and bookings count
  ///
  /// Throws:
  /// - Exception with error message on failure
  static Future<Map<String, dynamic>> getCurrentUser() async {
    try {
      final token = await AppStorage.getString('token');

      if (token == null || token.isEmpty) {
        throw Exception('Not authenticated');
      }

      final url = Uri.parse('${_baseUrl}customer/auth/me');

      final response = await http.get(
        url,
        headers: {'Content-Type': 'application/json', 'Authorization': token},
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['statusCode'] == 200) {
        return data['data'];
      } else {
        throw Exception(data['message'] ?? 'Failed to fetch user data');
      }
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Network error. Please check your connection.');
    }
  }

  /// Save user data to local storage after successful login/signup
  ///
  /// Parameters:
  /// - [userData]: Map containing user data and token
  static Future<void> saveUserData(Map<String, dynamic> userData) async {
    final token = userData['token'];
    await AppStorage.setString('token', token ?? '');
    await AppStorage.setString('user_name', userData['name'] ?? '');
    await AppStorage.setString('mobile', userData['mobile'] ?? '');
    await AppStorage.setString('email', userData['email'] ?? '');
    await AppStorage.setString('user_id', userData['_id'] ?? '');
    await AppStorage.setString('login_key', 'true');

    // Initialize activity tracker and track login
    activityTracker.initialize();
    activityTracker.trackLogin();

    // Register current device token for push notifications.
    await PushNotificationService.syncTokenWithBackend();
  }

  /// Clear user data from local storage on logout
  static Future<void> clearUserData() async {
    await AppStorage.remove('token');
    await AppStorage.remove('user_name');
    await AppStorage.remove('mobile');
    await AppStorage.remove('email');
    await AppStorage.remove('user_id');
    await AppStorage.remove('login_key');
  }

  /// Check if user is authenticated
  ///
  /// Returns:
  /// - true if user has valid token, false otherwise
  static Future<bool> isAuthenticated() async {
    final token = await AppStorage.getString('token');
    final loginKey = await AppStorage.getString('login_key');
    return token != null && token.isNotEmpty && loginKey == 'true';
  }

  /// Logout user
  /// Clears all user data from storage
  static Future<void> logout() async {
    // Track logout before clearing data
    activityTracker.trackLogout();
    activityTracker.dispose();

    // Remove this device token from backend before clearing auth token.
    await PushNotificationService.unregisterTokenFromBackend();

    await clearUserData();
  }
}
