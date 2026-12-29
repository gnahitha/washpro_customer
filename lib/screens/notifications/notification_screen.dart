import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:provider/provider.dart';
import '../../providers/notification_provider.dart';
import '../../utils/api_service.dart';
import '../../utils/activity_tracker.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = false;

  static const Color _darkBlue = Color(0xFF1A237E); // ignore: unused_field

  @override
  void initState() {
    super.initState();
    activityTracker.enterScreen('Notifications', path: '/notifications');
    _loadNotifications();
  }

  @override
  void dispose() {
    super.dispose();
  }

  DateTime? _parseNotificationDate(dynamic value) {
    final text = (value ?? '').toString().trim();
    if (text.isEmpty || text == 'null' || text == 'undefined') return null;
    try {
      return DateTime.parse(text).toUtc();
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _safeDataMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    final text = (value ?? '').toString().trim();
    if (text.isEmpty) return {};

    try {
      final parsed = jsonDecode(text);
      if (parsed is Map) {
        return Map<String, dynamic>.from(parsed);
      }
    } catch (_) {}

    return {};
  }

  Color _parseColor(dynamic value, Color fallback) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return fallback;

    var hex = raw.replaceAll('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    if (hex.length != 8) return fallback;

    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) return fallback;
    return Color(parsed);
  }

  Map<String, dynamic> _mapInAppNotification(Map<String, dynamic> raw) {
    final type = (raw['type'] ?? '').toString().toLowerCase();
    final isCampaign = type == 'campaign';
    final data = _safeDataMap(raw['data']);
    final openBehavior = (data['openBehavior'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final route = (raw['route'] ?? '/notifications').toString().trim();

    final accent = _parseColor(
      data['accentColor'],
      isCampaign ? const Color(0xFF1F4ED8) : const Color(0xFF1A237E),
    );
    final backgroundColor = _parseColor(
      data['backgroundColor'],
      const Color(0xFFEEF3FF),
    );
    final textColor = _parseColor(data['textColor'], const Color(0xFF1A1A2E));

    return {
      'id': (raw['_id'] ?? raw['id'] ?? '').toString(),
      'type': isCampaign ? 'campaign' : 'inApp',
      'title': (raw['title'] ?? '').toString().trim().isNotEmpty
          ? raw['title']
          : (isCampaign ? 'Campaign Notification' : 'Notification'),
      'message': (raw['message'] ?? '').toString().trim().isNotEmpty
          ? raw['message']
          : 'You have a new notification.',
      'date': raw['createdAt'] ?? raw['sentAt'] ?? '',
      'route': route,
      'imageUrl': (raw['imageUrl'] ?? '').toString().trim(),
      'logoUrl': (data['logoUrl'] ?? '').toString().trim(),
      'emoji': (data['emoji'] ?? '').toString().trim(),
      'ctaLabel': (data['ctaLabel'] ?? '').toString().trim(),
      'ctaRoute': (data['ctaRoute'] ?? '').toString().trim(),
      'openBehavior': openBehavior.isNotEmpty ? openBehavior : 'details',
      'isRead': raw['isRead'] == true,
      'openedAt': raw['openedAt'] ?? raw['readAt'],
      'icon': isCampaign
          ? Icons.campaign_rounded
          : Icons.notifications_active_rounded,
      'color': accent,
      'bgColor': backgroundColor,
      'textColor': textColor,
      'data': data,
    };
  }

  Future<void> _markInAppNotificationRead(Map<String, dynamic> notif) async {
    final id = (notif['id'] ?? '').toString().trim();
    if (id.isEmpty) return;

    try {
      await ApiService.post(
        'customer/notifications/in-app/$id/read',
        {},
        context,
      );
    } catch (e) {
      debugPrint('Failed to mark notification as read: $e');
    }

    if (!mounted) return;

    setState(() {
      _notifications = _notifications
          .map((item) {
            final itemId = (item['id'] ?? '').toString();
            if (itemId == id) {
              return {
                ...item,
                'isRead': true,
                'openedAt': DateTime.now().toIso8601String(),
              };
            }
            return item;
          })
          .toList(growable: false);
    });

    try {
      Provider.of<NotificationProvider>(context, listen: false).fetchCount();
    } catch (_) {}
  }

  Future<void> _handleNotificationTap(Map<String, dynamic> notif) async {
    final isInApp = (notif['type'] == 'campaign' || notif['type'] == 'inApp');
    final isRead = notif['isRead'] == true;

    if (isInApp && !isRead) {
      await _markInAppNotificationRead(notif);
    }

    if (!mounted) return;

    final openBehavior = (notif['openBehavior'] ?? 'details')
        .toString()
        .trim()
        .toLowerCase();
    final route = (notif['route'] ?? '').toString().trim();

    if (openBehavior == 'page' && route.isNotEmpty && route.startsWith('/')) {
      Navigator.pushNamed(context, route);
      return;
    }

    _showNotificationDetails(notif);
  }

  void _showNotificationDetails(Map<String, dynamic> notif) {
    if (!mounted) return;

    final title = (notif['title'] ?? '').toString();
    final message = (notif['message'] ?? '').toString();
    final imageUrl = (notif['imageUrl'] ?? '').toString().trim();
    final logoUrl = (notif['logoUrl'] ?? '').toString().trim();
    final emoji = (notif['emoji'] ?? '').toString().trim();
    final ctaLabel = (notif['ctaLabel'] ?? '').toString().trim();
    final ctaRoute = (notif['ctaRoute'] ?? '').toString().trim();
    final route = (notif['route'] ?? '').toString().trim();
    final accent = notif['color'] is Color
        ? notif['color'] as Color
        : const Color(0xFF1F4ED8);
    final bgColor = notif['bgColor'] is Color
        ? notif['bgColor'] as Color
        : const Color(0xFFEEF3FF);
    final textColor = notif['textColor'] is Color
        ? notif['textColor'] as Color
        : const Color(0xFF1A1A2E);
    final dateValue = _parseNotificationDate(notif['date']);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (logoUrl.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          logoUrl,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.notifications_active_rounded,
                                  color: accent,
                                ),
                              ),
                        ),
                      )
                    else
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            emoji.isEmpty ? '🔔' : emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (dateValue != null)
                            Text(
                              '${dateValue.day.toString().padLeft(2, '0')}/${dateValue.month.toString().padLeft(2, '0')}/${dateValue.year} ${dateValue.hour.toString().padLeft(2, '0')}:${dateValue.minute.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                color: textColor.withValues(alpha: 0.65),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.9),
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (imageUrl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 280),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: 0.18)),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Image.network(
                          imageUrl,
                          width: double.infinity,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: accent.withValues(alpha: 0.08),
                                ),
                                child: Center(
                                  child: Text(
                                    'Image unavailable',
                                    style: TextStyle(
                                      color: accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ),
                  ),
                ],
                if ((ctaRoute.isNotEmpty && ctaRoute.startsWith('/')) ||
                    (route.isNotEmpty && route.startsWith('/'))) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        final targetRoute = ctaRoute.isNotEmpty
                            ? ctaRoute
                            : route;
                        if (targetRoute.startsWith('/')) {
                          Navigator.pushNamed(context, targetRoute);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        ctaLabel.isNotEmpty ? ctaLabel : 'Open',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadNotifications() async {
    setState(() => _isLoading = true);

    // Build notifications from in-app feed + recent bookings/payments.
    List<Map<String, dynamic>> notifs = [];

    try {
      // Load in-app notifications sent by campaigns.
      final inAppRes = await ApiService.get(
        'customer/notifications/in-app?pageNo=0&pageSize=50',
        context,
      );
      if (inAppRes.statusCode == 200) {
        final payload = jsonDecode(inAppRes.body);
        final data = payload['data'];
        final inAppList = data is Map
            ? List<dynamic>.from(data['data'] ?? const [])
            : List<dynamic>.from(data ?? const []);

        for (final item in inAppList) {
          if (item is! Map) continue;
          notifs.add(_mapInAppNotification(Map<String, dynamic>.from(item)));
        }
      }

      // Get recent bookings as notifications
      final bookingsRes = await ApiService.get(
        'customer/bookings/?page=1&limit=10',
        context,
      );
      if (bookingsRes.statusCode == 200) {
        final data = jsonDecode(bookingsRes.body);
        final bookings = data['data'] ?? [];
        for (var b in bookings) {
          final status = (b['status'] ?? 'pending').toString();
          final createdAt = b['createdAt'] ?? '';
          notifs.add({
            'id': '',
            'type': 'booking',
            'title':
                'Booking ${status == 'active' ? 'Confirmed' : status[0].toUpperCase() + status.substring(1)}',
            'message': 'Your booking #${b['booking'] ?? ''} is $status',
            'date': createdAt,
            'route': '/scheduleJobs',
            'openBehavior': 'page',
            'isRead': true,
            'icon': Icons.calendar_month,
            'color': status == 'active'
                ? const Color(0xFF4CAF50)
                : const Color(0xFFFF9800),
          });
        }
      }

      // Get recent payments as notifications
      final paymentsRes = await ApiService.get(
        'customer/payments/?page=1&limit=10',
        context,
      );
      if (paymentsRes.statusCode == 200) {
        final data = jsonDecode(paymentsRes.body);
        final payments = data['data'] ?? [];
        for (var p in payments) {
          final amount = (p['total_amount'] ?? p['amount_charged'] ?? 0)
              .toDouble();
          final settled = (p['settled'] ?? 'pending').toString().toLowerCase();
          notifs.add({
            'id': '',
            'type': 'payment',
            'title': settled == 'settled'
                ? 'Payment Settled'
                : 'Payment Pending',
            'message':
                '₹${amount.toStringAsFixed(0)} - Receipt #${p['receipt_no'] ?? ''}',
            'date': p['collectedDate'] ?? p['createdAt'] ?? '',
            'route': '/payments',
            'openBehavior': 'page',
            'isRead': true,
            'icon': Icons.payment,
            'color': settled == 'settled'
                ? const Color(0xFF4CAF50)
                : const Color(0xFFFF9800),
          });
        }
      }

      // Sort by date descending
      notifs.sort((a, b) {
        final dateA = _parseNotificationDate(a['date']);
        final dateB = _parseNotificationDate(b['date']);

        if (dateA == null && dateB == null) return 0;
        if (dateA == null) return 1;
        if (dateB == null) return -1;

        return dateB.compareTo(dateA);
      });
    } catch (e) {
      debugPrint('Notifications load error: $e');
    }

    if (mounted) {
      setState(() {
        _notifications = notifs;
        _isLoading = false;
      });
      // Keep unread count synced with backend state.
      try {
        Provider.of<NotificationProvider>(context, listen: false).fetchCount();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF1A237E)),
                  )
                : _notifications.isEmpty
                ? _buildEmpty()
                : RefreshIndicator(
                    onRefresh: _loadNotifications,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _notifications.length,
                      itemBuilder: (ctx, i) =>
                          _buildNotificationCard(_notifications[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A237E), Color(0xFF283593), Color(0xFF3949AB)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Icon(
                  Icons.arrow_back_ios,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Notifications',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_notifications.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_none_outlined,
            size: 64,
            color: Colors.grey[300],
          ),
          const SizedBox(height: 16),
          const Text(
            'No notifications',
            style: TextStyle(
              fontSize: 16,
              color: Color(0xFF999999),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'You\'re all caught up!',
            style: TextStyle(fontSize: 13, color: Color(0xFFBBBBBB)),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> notif) {
    final icon = notif['icon'] as IconData;
    final color = notif['color'] as Color;
    final title = notif['title'] ?? '';
    final message = notif['message'] ?? '';
    final dateStr = notif['date'] ?? '';
    final isRead = notif['isRead'] == true;
    final imageUrl = (notif['imageUrl'] ?? '').toString().trim();

    String timeAgo = '';
    if (dateStr.isNotEmpty) {
      try {
        final dt = DateTime.parse(dateStr);
        final diff = DateTime.now().difference(dt);
        if (diff.inDays > 0) {
          timeAgo = '${diff.inDays}d ago';
        } else if (diff.inHours > 0) {
          timeAgo = '${diff.inHours}h ago';
        } else if (diff.inMinutes > 0) {
          timeAgo = '${diff.inMinutes}m ago';
        } else {
          timeAgo = 'Just now';
        }
      } catch (_) {}
    }

    return GestureDetector(
      onTap: () => _handleNotificationTap(notif),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isRead
                ? const Color(0xFFF0F2F8)
                : color.withValues(alpha: 0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1A1A2E),
                          ),
                        ),
                      ),
                      if (!isRead)
                        Container(
                          width: 9,
                          height: 9,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      if (timeAgo.isNotEmpty)
                        Text(
                          timeAgo,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFBBBBBB),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF666666),
                    ),
                  ),
                  if (imageUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F7FF),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE3E8F6)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.network(
                            imageUrl,
                            width: double.infinity,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
