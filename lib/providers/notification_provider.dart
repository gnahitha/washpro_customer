import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../env.dart';
import '../utils/app_storage.dart';
import 'dart:convert';

class NotificationProvider extends ChangeNotifier {
  int _count = 0;
  int get count => _count;

  Future<void> fetchCount() async {
    final token = await AppStorage.getString('token');
    final uri = Uri.parse('${apiBaseUrl}customer/notifications/in-app/count');
    try {
      final response = await http.get(
        uri,
        headers: token != null ? {'Authorization': token} : {},
      );
      if (response.statusCode == 200) {
        final decoded = response.body.isNotEmpty ? response.body : '{}';
        final payload = decoded.isNotEmpty
            ? (decoded.startsWith('{')
                  ? (jsonDecode(decoded) as Map<String, dynamic>)
                  : <String, dynamic>{})
            : <String, dynamic>{};

        final data = payload['data'];
        if (data is Map<String, dynamic>) {
          final value = data['count'];
          if (value is num) {
            _count = value.toInt();
          } else {
            _count = int.tryParse('${value ?? 0}') ?? 0;
          }
        } else if (data is num) {
          _count = data.toInt();
        } else if (payload['count'] is num) {
          _count = (payload['count'] as num).toInt();
        } else {
          _count = 0;
        }
        notifyListeners();
      }
    } catch (_) {
      // Optionally handle error
    }
  }

  void resetCount() {
    _count = 0;
    notifyListeners();
  }
}

// Simple center-screen notification dialog
void showNotificationCenter(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => const NotificationCenterDialog(),
  );
}

class NotificationCenterDialog extends StatelessWidget {
  const NotificationCenterDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.7,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Notifications',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(),
            // Content
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_outlined,
                      size: 64,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No notifications yet',
                      style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
