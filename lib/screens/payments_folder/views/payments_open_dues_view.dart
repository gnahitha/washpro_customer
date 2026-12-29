import 'package:flutter/material.dart';
import '../widgets/payment_month_summary_list.dart';

class PaymentsOpenDuesView extends StatelessWidget {
  final List<dynamic> payments;
  final bool isLoadingMore;
  final ScrollController scrollController;
  final String Function(String key) monthLabelBuilder;
  final void Function(String monthKey, List<Map<String, dynamic>> monthPayments)
  onOpenMonth;

  const PaymentsOpenDuesView({
    super.key,
    required this.payments,
    required this.isLoadingMore,
    required this.scrollController,
    required this.monthLabelBuilder,
    required this.onOpenMonth,
  });

  @override
  Widget build(BuildContext context) {
    return PaymentMonthSummaryList(
      payments: payments,
      isLoadingMore: isLoadingMore,
      scrollController: scrollController,
      emptyTitle: 'No open dues',
      emptySubtitle: 'All your dues are settled',
      monthLabelBuilder: monthLabelBuilder,
      onOpenMonth: onOpenMonth,
    );
  }
}
