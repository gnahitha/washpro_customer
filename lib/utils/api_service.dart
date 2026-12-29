import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/material.dart';
import '../env.dart';
import 'auth_helper.dart';
import 'app_storage.dart';

/// API Service with automatic deactivation handling
/// Wraps HTTP calls and handles 403 (deactivated) responses automatically
class ApiService {
  /// GET request with auth handling
  static Future<http.Response> get(
    String endpoint,
    BuildContext? context,
  ) async {
    final token = await AppStorage.getString('token');
    final uri = Uri.parse('$apiBaseUrl$endpoint');

    final response = await http.get(
      uri,
      headers: {
        'Authorization': token ?? '',
        'Content-Type': 'application/json',
      },
    );

    await _handleDeactivation(response, context);
    return response;
  }

  /// POST request with auth handling
  static Future<http.Response> post(
    String endpoint,
    Map<String, dynamic> body,
    BuildContext? context,
  ) async {
    final token = await AppStorage.getString('token');
    final uri = Uri.parse('$apiBaseUrl$endpoint');

    final response = await http.post(
      uri,
      headers: {
        'Authorization': token ?? '',
        'Content-Type': 'application/json',
      },
      body: json.encode(body),
    );

    await _handleDeactivation(response, context);
    return response;
  }

  /// PUT request with auth handling
  static Future<http.Response> put(
    String endpoint,
    Map<String, dynamic> body,
    BuildContext? context,
  ) async {
    final token = await AppStorage.getString('token');
    final uri = Uri.parse('$apiBaseUrl$endpoint');

    final response = await http.put(
      uri,
      headers: {
        'Authorization': token ?? '',
        'Content-Type': 'application/json',
      },
      body: json.encode(body),
    );

    await _handleDeactivation(response, context);
    return response;
  }

  /// DELETE request with auth handling
  static Future<http.Response> delete(
    String endpoint,
    BuildContext? context,
  ) async {
    final token = await AppStorage.getString('token');
    final uri = Uri.parse('$apiBaseUrl$endpoint');

    final response = await http.delete(
      uri,
      headers: {
        'Authorization': token ?? '',
        'Content-Type': 'application/json',
      },
    );

    await _handleDeactivation(response, context);
    return response;
  }

  /// Handle deactivation responses
  static Future<void> _handleDeactivation(
    http.Response response,
    BuildContext? context,
  ) async {
    if (response.statusCode == 403) {
      try {
        final data = json.decode(response.body);
        if (data['message'] == 'ACCOUNT_DEACTIVATED') {
          // Account deactivated - force logout
          if (context != null && context.mounted) {
            await AuthHelper.logout(context);

            // Show error message
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Your account has been deactivated. Please contact support.',
                  style: TextStyle(color: Colors.white),
                ),
                backgroundColor: Colors.red,
                duration: Duration(seconds: 5),
              ),
            );
          }
        }
      } catch (e) {
        // Could not parse response
      }
    } else if (response.statusCode == 401) {
      // Unauthorized - token invalid or expired
      try {
        final data = json.decode(response.body);
        if (data['message'] == 'UNAUTHORIZED' &&
            context != null &&
            context.mounted) {
          await AuthHelper.logout(context);
        }
      } catch (e) {
        // Could not parse response
      }
    }
  }
}
