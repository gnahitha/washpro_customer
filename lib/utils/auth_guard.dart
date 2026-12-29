import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'auth_helper.dart';
import 'app_storage.dart';
import '../env.dart';
import '../widgets/branded_splash_loader.dart';

/// AuthGuard Widget
/// Wraps protected screens and ensures user is authenticated and active
/// Redirects to login if not authenticated or account deactivated
class AuthGuard extends StatefulWidget {
  final Widget child;

  const AuthGuard({super.key, required this.child});

  @override
  State<AuthGuard> createState() => _AuthGuardState();
}

class _AuthGuardState extends State<AuthGuard> {
  bool _isChecking = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkAuthentication();
  }

  Future<void> _checkAuthentication() async {
    final isAuth = await AuthHelper.isAuthenticated();

    if (!isAuth) {
      // Not authenticated, redirect to login
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
      }
      return;
    }

    // Check if account is still active by making a test API call
    final token = await AppStorage.getString('token');
    if (token != null) {
      try {
        final response = await http
            .get(
              Uri.parse('${apiBaseUrl}customer/auth/me'),
              headers: {
                'Authorization': token,
                'Content-Type': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 403) {
          // Account deactivated
          final data = json.decode(response.body);
          if (data['message'] == 'ACCOUNT_DEACTIVATED') {
            _errorMessage =
                'Your account has been deactivated. Please contact support.';
            if (mounted) {
              await AuthHelper.logout(context);
              _showDeactivationDialog();
            }
            return;
          }
        } else if (response.statusCode == 401) {
          // Token invalid or expired
          if (mounted) {
            await AuthHelper.logout(context);
          }
          return;
        }
      } catch (e) {
        // Network error - allow access but log error
        print('Auth check failed: $e');
      }
    }

    // All checks passed, show content
    if (mounted) {
      setState(() {
        _isChecking = false;
      });
    }
  }

  void _showDeactivationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Account Deactivated'),
        content: Text(_errorMessage ?? 'Your account has been deactivated.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      // Show seamless branded splash loader while checking auth
      return const BrandedSplashLoader(
        title: 'WASH PRO',
        subtitle: 'PREMIUM CAR CARE',
      );
    }

    // Show protected content
    return widget.child;
  }
}
