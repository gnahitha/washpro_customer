import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../widgets/customer_payment_modal.dart';
import '../../env.dart';

class PaymentMonthDetailScreen extends StatelessWidget {
  final String monthLabel;
  final List<Map<String, dynamic>> payments;

  const PaymentMonthDetailScreen({
    super.key,
    required this.monthLabel,
    required this.payments,
  });

  // ignore: unused_field
  // Kept for hot-reload compatibility with older running class shape.
  static const Color _blue = Color(0xFF2AABEE);
  static const Color _bg = Color(0xFFF0F2F5);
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

  DateTime? _extractBillDate(Map<String, dynamic> payment) {
    return _parseDate(
      payment['createdAt'] ??
          payment['bill_date'] ??
          payment['billDate'] ??
          payment['billing_date'],
    );
  }

  DateTime? _extractPaidDate(Map<String, dynamic> payment) {
    return _parseDate(
      payment['collectedDate'] ??
          payment['payment_date'] ??
          payment['settledDate'],
    );
  }

  String _extractReceiptNo(
    Map<String, dynamic> payment, {
    required bool isSettled,
  }) {
    if (!isSettled) return '';

    final directReceipt = (payment['receipt_no'] ?? payment['receiptNo'] ?? '')
        .toString()
        .trim();
    if (directReceipt.isNotEmpty &&
        directReceipt.toLowerCase() != 'null' &&
        directReceipt.toLowerCase() != 'undefined') {
      return directReceipt;
    }

    final idValue = payment['id'];
    if (idValue is num) {
      return 'RCP${idValue.toInt().toString().padLeft(6, '0')}';
    }

    final parsedId = int.tryParse(idValue?.toString().trim() ?? '');
    if (parsedId != null) {
      return 'RCP${parsedId.toString().padLeft(6, '0')}';
    }

    return '';
  }

  String _formatDateForCard(String dateString) {
    if (dateString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateString);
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
      return '${months[date.month]} ${date.day}, ${date.year % 100}';
    } catch (_) {
      return dateString;
    }
  }

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  String _getVehicleAsset(Map<String, dynamic>? vehicle) {
    if (vehicle == null) return 'assets/images/sedan.png';
    final cat = (vehicle['category']?.toString() ?? '').toLowerCase();
    if (cat.contains('suv') ||
        cat.contains('xuv') ||
        cat.contains('muv') ||
        cat.contains('4x4') ||
        cat.contains('jeep')) {
      return 'assets/images/XUV.png';
    }
    if (cat.contains('hatchback')) return 'assets/images/hatchpack.png';
    return 'assets/images/sedan.png';
  }

  @override
  Widget build(BuildContext context) {
    final sortedPayments = [...payments]
      ..sort((a, b) {
        final aDate =
            _extractBillDate(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate =
            _extractBillDate(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });

    return RichScaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: Text(monthLabel),
        backgroundColor: Colors.white,
        foregroundColor: _textPrimary,
        elevation: 0,
      ),
      body: payments.isEmpty
          ? const Center(
              child: Text(
                'No payments found',
                style: TextStyle(
                  fontSize: 16,
                  color: _textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              itemCount: sortedPayments.length,
              itemBuilder: (context, index) {
                final payment = sortedPayments[index];
                final vehicle = payment['vehicle'] is Map
                    ? payment['vehicle'] as Map<String, dynamic>
                    : <String, dynamic>{};
                final registrationNo =
                    (vehicle['registration_no'] ??
                            payment['registration_no'] ??
                            '')
                        .toString();
                final serviceType = (payment['service_type'] ?? '').toString();
                final status = (payment['status'] ?? 'pending')
                    .toString()
                    .toLowerCase();
                final amountCharged = (payment['amount_charged'] ?? 0)
                    .toDouble();
                final totalAmount = (payment['total_amount'] ?? 0).toDouble();
                final balanceAmount = (payment['balance'] ?? 0).toDouble();
                final oldBalance = (payment['old_balance'] ?? 0).toDouble();
                final isSettled =
                    status == 'completed' ||
                    status == 'success' ||
                    status == 'settled';
                final displayAmount = !isSettled && balanceAmount > 0
                    ? balanceAmount
                    : (totalAmount > 0 ? totalAmount : amountCharged);
                final amountLabel = !isSettled && balanceAmount > 0
                    ? 'Due'
                    : 'Total';
                final billDate = _extractBillDate(payment);
                final paidDate = _extractPaidDate(payment);
                final formattedBillDate = billDate == null
                    ? ''
                    : _formatDateForCard(billDate.toIso8601String());
                final formattedPaidDate = paidDate == null
                    ? ''
                    : _formatDateForCard(paidDate.toIso8601String());
                final receiptNo = _extractReceiptNo(
                  payment,
                  isSettled: isSettled,
                );

                final modelImageUrl = _getImageUrl(
                  vehicle['modelImage']?.toString(),
                );
                final fallbackAsset = _getVehicleAsset(
                  vehicle.isEmpty ? null : vehicle,
                );

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 64,
                          height: 54,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F7FA),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: modelImageUrl.isNotEmpty
                                ? Image.network(
                                    modelImageUrl,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Image.asset(
                                      fallbackAsset,
                                      fit: BoxFit.contain,
                                    ),
                                  )
                                : Image.asset(
                                    fallbackAsset,
                                    fit: BoxFit.contain,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                registrationNo.isEmpty
                                    ? (serviceType.isEmpty
                                          ? 'Payment'
                                          : serviceType.toUpperCase())
                                    : registrationNo.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _textPrimary,
                                ),
                              ),
                              if (formattedBillDate.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Bill: $formattedBillDate',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              if (isSettled &&
                                  formattedPaidDate.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Paid: $formattedPaidDate',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                              if (isSettled && receiptNo.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Receipt: $receiptNo',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                '$amountLabel ₹${displayAmount.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _textPrimary,
                                ),
                              ),
                              if (oldBalance > 0)
                                Text(
                                  'Previous due ₹${oldBalance.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _orange,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!isSettled) ...[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _orange.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  payment['payment_preference'] == 'cash'
                                      ? 'HAND CASH'
                                      : (payment['payment_preference'] == 'razorpay' ||
                                              payment['payment_preference'] == 'upi'
                                          ? 'ONLINE PENDING'
                                          : 'DUE'),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: _orange,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1E3A8A),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  elevation: 0,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  final pId = payment['_id']?.toString() ??
                                      payment['id']?.toString() ??
                                      '';
                                  CustomerPaymentModal.show(
                                    context: context,
                                    paymentId: pId,
                                    registrationNo: registrationNo,
                                    amount: displayAmount,
                                    currentPreference:
                                        payment['payment_preference']
                                            ?.toString(),
                                  );
                                },
                                icon: const Icon(Icons.payment, size: 13),
                                label: const Text(
                                  'Pay Now',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ] else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'SETTLED',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _green,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
