import 'package:flutter/material.dart';

class PaymentMonthSummaryList extends StatelessWidget {
  final List<dynamic> payments;
  final bool isLoadingMore;
  final ScrollController scrollController;
  final String emptyTitle;
  final String emptySubtitle;
  final String Function(String key) monthLabelBuilder;
  final void Function(String monthKey, List<Map<String, dynamic>> monthPayments)
  onOpenMonth;

  const PaymentMonthSummaryList({
    super.key,
    required this.payments,
    required this.isLoadingMore,
    required this.scrollController,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.monthLabelBuilder,
    required this.onOpenMonth,
  });

  static const Color _blue = Color(0xFF2AABEE);
  static const Color _textPrimary = Color(0xFF1A1A2E);
  static const Color _textSecondary = Color(0xFF8E8E93);
  static const Color _green = Color(0xFF34C759);
  static const Color _orange = Color(0xFFFF9500);

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty || text == 'null' || text == 'undefined') return null;

    try {
      return DateTime.parse(text);
    } catch (_) {
      return null;
    }
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime? _extractBillDate(Map<String, dynamic> payment) {
    return _parseDate(
      payment['createdAt'] ??
          payment['bill_date'] ??
          payment['billDate'] ??
          payment['billing_date'],
    );
  }

  DateTime? _extractBillingCycleDate(Map<String, dynamic> payment) {
    final billingMonth = (payment['billing_month'] ?? '').toString().trim();
    if (RegExp(r'^\d{4}-\d{2}$').hasMatch(billingMonth)) {
      final parts = billingMonth.split('-');
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year != null && month != null && month >= 1 && month <= 12) {
        return DateTime(year, month, 1);
      }
    }

    final billDate = _extractBillDate(payment) ?? _extractPaymentDate(payment);
    if (billDate == null) return null;

    return DateTime(billDate.year, billDate.month, 1);
  }

  DateTime? _extractPaymentDate(Map<String, dynamic> payment) {
    final raw = payment['collectedDate'] ?? payment['createdAt'];
    if (raw == null) return null;
    try {
      return DateTime.parse(raw.toString());
    } catch (_) {
      return null;
    }
  }

  DateTime? _extractLastPaidDate(Map<String, dynamic> payment) {
    final candidates = [
      payment['collectedDate'],
      payment['payment_date'],
      payment['updatedAt'],
      payment['createdAt'],
    ];

    for (final raw in candidates) {
      final date = _parseDate(raw);
      if (date != null) return date;
    }

    return null;
  }

  String _formatShortDate(DateTime date) {
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final day = date.day.toString().padLeft(2, '0');
    return '$day ${months[date.month]} ${date.year}';
  }

  Map<String, List<Map<String, dynamic>>> _groupPaymentsByMonth(
    List<dynamic> source,
  ) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final item in source) {
      final payment = Map<String, dynamic>.from(item as Map);
      final dt = _extractBillingCycleDate(payment);
      final monthKey = dt == null
          ? 'Unknown'
          : '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      grouped.putIfAbsent(monthKey, () => []).add(payment);
    }

    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == 'Unknown') return 1;
        if (b == 'Unknown') return -1;
        return b.compareTo(a);
      });

    return {for (final key in sortedKeys) key: grouped[key]!};
  }

  @override
  Widget build(BuildContext context) {
    if (payments.isEmpty) {
      return ListView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.receipt_long_rounded, size: 56, color: Colors.grey[300]),
                const SizedBox(height: 12),
                Text(
                  emptyTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    color: _textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  emptySubtitle,
                  style: const TextStyle(fontSize: 13, color: Color(0xFFBBBBBB)),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final grouped = _groupPaymentsByMonth(payments);
    final monthKeys = grouped.keys.toList();

    return ListView.builder(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      itemCount: monthKeys.length + (isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= monthKeys.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(color: _blue)),
          );
        }

        final monthKey = monthKeys[index];
        final monthPayments =
            grouped[monthKey] ?? const <Map<String, dynamic>>[];
        final due = monthPayments.fold<double>(
          0,
          (sum, p) => sum + _toDouble(p['balance']),
        );
        final previousDue = monthPayments.fold<double>(
          0,
          (sum, p) => sum + _toDouble(p['old_balance']),
        );
        final paid = monthPayments.fold<double>(
          0,
          (sum, p) => sum + _toDouble(p['amount_paid']),
        );
        final latestPaidDate = monthPayments
            .map(_extractLastPaidDate)
            .whereType<DateTime>()
            .fold<DateTime?>(
              null,
              (latest, next) =>
                  latest == null || next.isAfter(latest) ? next : latest,
            );

        return GestureDetector(
          onTap: () => onOpenMonth(monthKey, monthPayments),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        monthLabelBuilder(monthKey),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${monthPayments.length} payments',
                        style: const TextStyle(
                          fontSize: 12,
                          color: _textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _miniBadge(
                            label: 'Paid ₹${paid.toStringAsFixed(0)}',
                            bg: _green.withValues(alpha: 0.12),
                            fg: _green,
                          ),
                          _miniBadge(
                            label: 'Due ₹${due.toStringAsFixed(0)}',
                            bg: due > 0
                                ? _orange.withValues(alpha: 0.12)
                                : _green.withValues(alpha: 0.12),
                            fg: due > 0 ? _orange : _green,
                          ),
                          if (previousDue > 0)
                            _miniBadge(
                              label:
                                  'Prev ₹${previousDue.toStringAsFixed(0)}',
                              bg: _orange.withValues(alpha: 0.10),
                              fg: _orange,
                            ),
                          if (latestPaidDate != null && paid > 0)
                            _miniBadge(
                              label:
                                  '${due <= 0 ? 'Paid' : 'Last Paid'} ${_formatShortDate(latestPaidDate)}',
                              bg: const Color(
                                0xFF2AABEE,
                              ).withValues(alpha: 0.12),
                              fg: const Color(0xFF2AABEE),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _textSecondary,
                  size: 26,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _miniBadge({
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
