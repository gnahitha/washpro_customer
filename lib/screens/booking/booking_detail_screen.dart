import 'dart:convert';

import 'package:flutter/material.dart';

import '../../utils/api_service.dart';
import '../../widgets/rich_scaffold.dart';
import '../../widgets/customer_payment_modal.dart';

class BookingDetailScreen extends StatefulWidget {
  final Map<String, dynamic> booking;

  const BookingDetailScreen({super.key, required this.booking});

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  bool _isCancelling = false;

  Map<String, dynamic> get booking => widget.booking;

  Future<void> _cancelBooking() async {
  final bookingId = booking['_id'] ?? booking['id'];

  if (bookingId == null || bookingId.toString().isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Unable to cancel this booking.'),
      ),
    );
    return;
  }

  setState(() {
    _isCancelling = true;
  });

  try {
    final response = await ApiService.post(
      'customer/bookings/${bookingId.toString()}/cancel',
      {},
      context,
    );

    if (!mounted) return;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      setState(() {
        booking['status'] = 'cancelled';
        booking['worker'] = null;
        _isCancelling = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Service cancelled successfully.'),
        ),
      );
    } else {
      setState(() {
        _isCancelling = false;
      });

      String message = 'Unable to cancel the service.';

      try {
        final data = jsonDecode(response.body);

        if (data is Map && data['message'] != null) {
          message = data['message'].toString();
        }
      } catch (_) {}

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  } catch (_) {
    if (!mounted) return;

    setState(() {
      _isCancelling = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Something went wrong. Please try again.'),
      ),
    );
  }
}

  Future<void> _showCancelConfirmation() async {
    if (_isCancelling) return;

    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Cancel Service?'),
          content: const Text(
            'Are you sure you want to cancel this service?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Keep Service'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Cancel Service'),
            ),
          ],
        );
      },
    );

    if (shouldCancel == true && mounted) {
      await _cancelBooking();
    }
  }

  Map<String, dynamic> _map(dynamic raw) {
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return <String, dynamic>{};
  }

  String _safeText(dynamic value, {String fallback = 'Not available'}) {
    if (value == null) return fallback;

    final text = value.toString().trim();

    if (text.isEmpty || text.toLowerCase() == 'null') {
      return fallback;
    }

    return text;
  }

  String _titleCase(dynamic value) {
    final text = _safeText(
      value,
      fallback: '',
    ).replaceAll('_', ' ').trim();

    if (text.isEmpty) return 'Not available';

    return text
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map(
          (word) =>
              '${word[0].toUpperCase()}${word.length > 1 ? word.substring(1).toLowerCase() : ''}',
        )
        .join(' ');
  }

  String _formatDate(dynamic value, {bool includeTime = true}) {
    final raw = _safeText(
      value,
      fallback: '',
    );

    if (raw.isEmpty) return 'Not available';

    try {
      final dt = DateTime.parse(raw).toLocal();

      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final year = dt.year.toString();

      if (!includeTime) {
        return '$day/$month/$year';
      }

      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');

      return '$day/$month/$year   $hour:$minute';
    } catch (_) {
      return raw;
    }
  }

  String _timeFromDate(dynamic value) {
    final raw = _safeText(
      value,
      fallback: '',
    );

    if (raw.isEmpty) return '';

    try {
      final dt = DateTime.parse(raw).toLocal();

      final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';

      return '$hour:$minute $period';
    } catch (_) {
      return '';
    }
  }

  String _formatAmount(dynamic value) {
    if (value == null) return '₹0';

    if (value is num) {
      final fixed = value % 1 == 0
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(2);

      return '₹$fixed';
    }

    final text = value.toString().trim();

    if (text.isEmpty) return '₹0';

    final parsed = num.tryParse(text);

    if (parsed == null) return '₹$text';

    final fixed = parsed % 1 == 0
        ? parsed.toStringAsFixed(0)
        : parsed.toStringAsFixed(2);

    return '₹$fixed';
  }

  String _statusLabel(dynamic status) {
    final text = _safeText(
      status,
      fallback: 'pending',
    ).toLowerCase();

    if (text == 'in_progress') return 'In Progress';
    if (text == 'inprogress') return 'In Progress';
    if (text == 'cancelled') return 'Cancelled';
    if (text == 'canceled') return 'Cancelled';
    if (text == 'completed') return 'Completed';
    if (text == 'active') return 'Active';

    return _titleCase(text);
  }

  Color _statusColor(dynamic status) {
    final text = _safeText(
      status,
      fallback: 'pending',
    ).toLowerCase();

    if (text == 'completed') {
      return _BookingUiTokens.statusCompleted;
    }

    if (text == 'active') {
      return _BookingUiTokens.statusActive;
    }

    if (text == 'in_progress' || text == 'inprogress') {
      return _BookingUiTokens.statusInProgress;
    }

    if (text == 'cancelled' || text == 'canceled') {
      return _BookingUiTokens.statusCancelled;
    }

    return _BookingUiTokens.statusPending;
  }

  String _joinDays(dynamic value) {
    if (value == null) return 'Not available';

    if (value is String) {
      final fromString = value
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();

      if (fromString.isEmpty) return 'Not available';

      return fromString.join(', ');
    }

    if (value is! List) return 'Not available';

    final names = value
        .map((item) => item?.toString() ?? '')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();

    if (names.isEmpty) return 'Not available';

    return names.join(', ');
  }

  bool _isMissing(String value) {
    final text = value.trim().toLowerCase();

    return text.isEmpty ||
        text == 'not available' ||
        text == 'not assigned';
  }

  bool _looksLikeInternalId(String value) {
    final text = value.trim();

    if (text.isEmpty) return false;

    if (RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(text)) {
      return true;
    }

    final lower = text.toLowerCase();

    if (lower.startsWith('objectid(') && lower.endsWith(')')) {
      final openIndex = text.indexOf('(');

      final inner = openIndex >= 0
          ? text.substring(openIndex + 1, text.length - 1).trim()
          : '';

      final candidate = inner.replaceAll("'", '').replaceAll('"', '');

      if (RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(candidate)) {
        return true;
      }
    }

    return false;
  }

  String _customerDisplayText(
    dynamic value, {
    String fallback = 'Not available',
  }) {
    if (value == null) return fallback;

    if (value is Map || value is List) {
      return fallback;
    }

    final text = value.toString().trim();

    if (text.isEmpty || text.toLowerCase() == 'null') {
      return fallback;
    }

    if (_looksLikeInternalId(text)) {
      return fallback;
    }

    return text;
  }

  String _pickLocationName(
    Map<String, dynamic> building,
    Map<String, dynamic> mall,
  ) {
    final buildingData = _map(booking['buildingData']);
    final mallData = _map(booking['mallData']);
    final locationData = _map(booking['locationData']);
    final locationMap = _map(booking['location']);

    final candidates = [
      _customerDisplayText(
        building['name'],
        fallback: '',
      ),
      _customerDisplayText(
        building['building_name'],
        fallback: '',
      ),
      _customerDisplayText(
        buildingData['name'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['building_name'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['buildingName'],
        fallback: '',
      ),
      _customerDisplayText(
        mall['name'],
        fallback: '',
      ),
      _customerDisplayText(
        mallData['name'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['mall_name'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['mallName'],
        fallback: '',
      ),
      _customerDisplayText(
        locationData['name'],
        fallback: '',
      ),
      _customerDisplayText(
        locationData['address'],
        fallback: '',
      ),
      _customerDisplayText(
        locationMap['name'],
        fallback: '',
      ),
      _customerDisplayText(
        locationMap['address'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['location_name'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['locationName'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['address'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['customer']?['address'],
        fallback: '',
      ),
      _customerDisplayText(
        booking['location'],
        fallback: '',
      ),
    ];

    for (final value in candidates) {
      if (value.isNotEmpty) {
        return value;
      }
    }

    return 'Not available';
  }

  String _vehicleLabel(Map<String, dynamic> vehicle) {
    final reg = _safeText(
      vehicle['registration_no'],
      fallback: '',
    );

    final type = _safeText(
      vehicle['vehicle_type'],
      fallback: '',
    );

    if (reg.isNotEmpty && type.isNotEmpty) {
      return '$reg • ${_titleCase(type)}';
    }

    if (reg.isNotEmpty) {
      return reg;
    }

    if (type.isNotEmpty) {
      return _titleCase(type);
    }

    return 'Not available';
  }

  List<_DetailItem> _requiredDetails({
    required String locationName,
    required String serviceType,
    required String bookingType,
    required String scheduleText,
    required String vehicleText,
    required String amountText,
    required String paymentText,
    required String dateText,
    required String createdText,
    required String frequencyText,
    required String startDateText,
    required String timeText,
    required String parkingText,
    required String addressText,
    required bool showAddress,
  }) {
    final items = <_DetailItem>[
      _DetailItem(
        label: 'Service Type',
        value: serviceType,
        icon: Icons.cleaning_services_rounded,
      ),
      _DetailItem(
        label: 'Booking Type',
        value: bookingType,
        icon: Icons.layers_rounded,
      ),
      _DetailItem(
        label: 'Frequency',
        value: frequencyText,
        icon: Icons.repeat_rounded,
      ),
      if (!_isMissing(scheduleText))
        _DetailItem(
          label: 'Schedule Days',
          value: scheduleText,
          icon: Icons.calendar_month_rounded,
        ),
      if (!_isMissing(startDateText))
        _DetailItem(
          label: 'Start Date',
          value: startDateText,
          icon: Icons.event_available_rounded,
        ),
      if (!_isMissing(timeText))
        _DetailItem(
          label: 'Preferred Time',
          value: timeText,
          icon: Icons.schedule_rounded,
        ),
      _DetailItem(
        label: 'Booking Date',
        value: dateText,
        icon: Icons.date_range_rounded,
      ),
      _DetailItem(
        label: 'Created On',
        value: createdText,
        icon: Icons.history_rounded,
      ),
      _DetailItem(
        label: 'Vehicle',
        value: vehicleText,
        icon: Icons.directions_car_filled_rounded,
      ),
      _DetailItem(
        label: 'Parking Number',
        value: parkingText,
        icon: Icons.local_parking_rounded,
      ),
      _DetailItem(
        label: 'Location',
        value: locationName,
        icon: Icons.place_rounded,
      ),
      if (showAddress && !_isMissing(addressText))
        _DetailItem(
          label: 'Address',
          value: addressText,
          icon: Icons.home_rounded,
        ),
      _DetailItem(
        label: 'Payment Method',
        value: paymentText,
        icon: Icons.payments_rounded,
      ),
      _DetailItem(
        label: 'Total Amount',
        value: amountText,
        icon: Icons.currency_rupee_rounded,
      ),
    ];

    return items;
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = _map(booking['vehicle']);
    final mall = _map(booking['mall']);
    final building = _map(booking['building']);

    final statusLabel = _statusLabel(booking['status']);
    final statusColor = _statusColor(booking['status']);

    final currentStatus = _safeText(
      booking['status'],
      fallback: 'pending',
    ).toLowerCase();

    final canCancel =
        !_isCancelling &&
        currentStatus != 'completed' &&
        currentStatus != 'cancelled' &&
        currentStatus != 'canceled';

    final rawServiceType = _safeText(
      booking['service_type'],
      fallback: '',
    ).toLowerCase();

    final serviceType = _titleCase(
      booking['service_type'],
    );

    final bookingType = _titleCase(
      booking['type'],
    );

    final frequencyText = _titleCase(
      booking['frequency'] ??
          booking['schedule_type'] ??
          vehicle['schedule_type'],
    );

    final scheduleText = _joinDays(
      booking['schedule_days'] ?? vehicle['schedule_days'],
    );

    final startDateText = _formatDate(
      booking['start_date'] ??
          vehicle['start_date'] ??
          booking['date'],
      includeTime: false,
    );

    final timeText = _safeText(
      booking['time'] ??
          vehicle['time'] ??
          _timeFromDate(booking['date']),
    );

    final vehicleText = _vehicleLabel(vehicle);

    final locationName = _pickLocationName(
      building,
      mall,
    );

    final addressText = _customerDisplayText(
      booking['address'] ??
          booking['customer']?['address'],
    );

    final showAddress =
        rawServiceType == 'mobile' ||
        rawServiceType == 'residence';

    final parkingText = _safeText(
      booking['parking_no'] ??
          vehicle['parking_no'],
    );

    final amountText = _formatAmount(
      booking['amount'],
    );

    final paymentText = _titleCase(
      booking['payment_method'],
    );

    final dateText = _formatDate(
      booking['date'],
    );

    final createdText = _formatDate(
      booking['createdAt'],
    );

    final details = _requiredDetails(
      locationName: locationName,
      serviceType: serviceType,
      bookingType: bookingType,
      scheduleText: scheduleText,
      vehicleText: vehicleText,
      amountText: amountText,
      paymentText: paymentText,
      dateText: dateText,
      createdText: createdText,
      frequencyText: frequencyText,
      startDateText: startDateText,
      timeText: timeText,
      parkingText: parkingText,
      addressText: addressText,
      showAddress: showAddress,
    );

    return RichScaffold(
      backgroundColor: _BookingUiTokens.pageBackground,
      appBar: AppBar(
        title: const Text('Booking Details'),
        backgroundColor: _BookingUiTokens.appBar,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Stack(
        children: [
          const _BackgroundLayer(),
          SafeArea(
            child: SingleChildScrollView(
              padding: _BookingUiTokens.pagePadding,
              child: _MainSingleCard(
                booking: booking,
                onPaymentUpdated: () {
                  setState(() {});
                },
                statusLabel: statusLabel,
                statusColor: statusColor,
                amountText: amountText,
                serviceType: serviceType,
                locationText: locationName,
                details: details,
                beforePhotoUrl: booking['beforePhotoUrl']?.toString(),
                afterPhotoUrl: booking['afterPhotoUrl']?.toString(),
                canCancel: canCancel,
                isCancelling: _isCancelling,
                onCancel: _showCancelConfirmation,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MainSingleCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  final VoidCallback onPaymentUpdated;
  final String statusLabel;
  final Color statusColor;
  final String amountText;
  final String serviceType;
  final String locationText;
  final List<_DetailItem> details;
  final String? beforePhotoUrl;
  final String? afterPhotoUrl;
  final bool canCancel;
  final bool isCancelling;
  final VoidCallback onCancel;

  const _MainSingleCard({
    required this.booking,
    required this.onPaymentUpdated,
    required this.statusLabel,
    required this.statusColor,
    required this.amountText,
    required this.serviceType,
    required this.locationText,
    required this.details,
    this.beforePhotoUrl,
    this.afterPhotoUrl,
    required this.canCancel,
    required this.isCancelling,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhotos = (beforePhotoUrl ?? '').isNotEmpty ||
        (afterPhotoUrl ?? '').isNotEmpty;

    return Container(
      width: double.infinity,
      decoration: _BookingUiTokens.mainCardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TopRibbon(
            statusLabel: statusLabel,
            statusColor: statusColor,
            amountText: amountText,
          ),
          const _SectionDivider(),
          _PaymentActionSection(
            booking: booking,
            onPaymentUpdated: onPaymentUpdated,
          ),
          const _SectionDivider(),
          _HighlightRow(
            serviceType: serviceType,
            locationText: locationText,
          ),
          const _SectionDivider(),
          _DetailsGrid(details: details),
          if (hasPhotos) ...[
            const _SectionDivider(),
            _WashProofPhotosSection(
              beforePhotoUrl: beforePhotoUrl,
              afterPhotoUrl: afterPhotoUrl,
            ),
          ],
          const _SectionDivider(),
          if (canCancel)
            _CancelServiceSection(
              isCancelling: isCancelling,
              onCancel: onCancel,
            )
          else
            const _BottomMessage(),
        ],
      ),
    );
  }
}

class _PaymentActionSection extends StatelessWidget {
  final Map<String, dynamic> booking;
  final VoidCallback onPaymentUpdated;

  const _PaymentActionSection({
    required this.booking,
    required this.onPaymentUpdated,
  });

  @override
  Widget build(BuildContext context) {
    final payment = booking['payment'] is Map
        ? Map<String, dynamic>.from(booking['payment'])
        : null;
    final paymentStatus = (payment?['status'] ?? booking['payment_status'] ?? 'pending')
        .toString()
        .toLowerCase();
    final isPaid = paymentStatus == 'completed' ||
        (payment?['settled'] ?? '').toString().toLowerCase() == 'completed';
    final preference = (payment?['payment_preference'] ?? '').toString().toLowerCase();

    final rawAmount = payment?['total_amount'] ?? booking['amount'] ?? 0;
    final double amount = (rawAmount is num)
        ? rawAmount.toDouble()
        : (double.tryParse(rawAmount.toString()) ?? 0.0);

    final effectiveAmount = amount > 0 ? amount : 300.0;
    final vehicle = booking['vehicle'] is Map ? booking['vehicle'] : {};
    final regNo = (vehicle['registration_no'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isPaid
            ? const Color(0xFFF0FDF4)
            : (preference == 'cash'
                ? const Color(0xFFFFFBEB)
                : const Color(0xFFEFF6FF)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPaid
              ? const Color(0xFFBBF7D0)
              : (preference == 'cash'
                  ? const Color(0xFFFDE68A)
                  : const Color(0xFFBFDBFE)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isPaid
                        ? Icons.check_circle_rounded
                        : (preference == 'cash'
                            ? Icons.handshake_outlined
                            : Icons.account_balance_wallet_rounded),
                    size: 20,
                    color: isPaid
                        ? const Color(0xFF16A34A)
                        : (preference == 'cash'
                            ? const Color(0xFFD97706)
                            : const Color(0xFF2563EB)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isPaid
                        ? 'Payment Settled'
                        : (preference == 'cash'
                            ? 'Cash on Delivery Selected'
                            : 'Payment Due'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isPaid
                          ? const Color(0xFF15803D)
                          : (preference == 'cash'
                              ? const Color(0xFFB45309)
                              : const Color(0xFF1E40AF)),
                    ),
                  ),
                ],
              ),
              Text(
                '₹${effectiveAmount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: isPaid
                      ? const Color(0xFF15803D)
                      : (preference == 'cash'
                          ? const Color(0xFFB45309)
                          : const Color(0xFF1E40AF)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isPaid
                ? 'Receipt: ${payment?['receipt_no'] ?? 'Settled'} • Mode: ${(payment?['payment_mode'] ?? 'Completed').toString().toUpperCase()}'
                : (preference == 'cash'
                    ? 'Please hand cash to the cleaner when they wash your vehicle. The cleaner will claim it in their staff app.'
                    : 'Pay now securely online via Razorpay (UPI, Cards, Netbanking) or choose Cash on Delivery.'),
            style: TextStyle(
              fontSize: 12,
              color: isPaid
                  ? const Color(0xFF166534)
                  : (preference == 'cash'
                      ? const Color(0xFF92400E)
                      : const Color(0xFF1D4ED8)),
            ),
          ),
          if (!isPaid) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: preference == 'cash'
                      ? const Color(0xFFD97706)
                      : const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  CustomerPaymentModal.show(
                    context: context,
                    paymentId: payment?['_id']?.toString(),
                    bookingId: (booking['_id'] ?? booking['id'])?.toString(),
                    registrationNo: regNo.isNotEmpty ? regNo : 'Vehicle',
                    amount: effectiveAmount,
                    currentPreference: preference,
                    onPaymentSettled: onPaymentUpdated,
                    onPreferenceUpdated: onPaymentUpdated,
                  );
                },
                icon: const Icon(Icons.payment_rounded, size: 18),
                label: Text(
                  preference == 'cash'
                      ? 'Change Payment Mode / Pay Online'
                      : 'Pay Now (Razorpay / Cash)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WashProofPhotosSection extends StatelessWidget {
  final String? beforePhotoUrl;
  final String? afterPhotoUrl;

  const _WashProofPhotosSection({
    this.beforePhotoUrl,
    this.afterPhotoUrl,
  });

  void _showImage(BuildContext context, String url, String title) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: InteractiveViewer(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    height: 300,
                    width: double.infinity,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const SizedBox(
                        height: 200,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Colors.white,
                          ),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => Container(
                      height: 180,
                      color: Colors.grey.shade900,
                      child: const Center(
                        child: Text(
                          'Failed to load photo',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final beforeStr = (beforePhotoUrl ?? '').trim();
    final afterStr = (afterPhotoUrl ?? '').trim();
    if (beforeStr.isEmpty && afterStr.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: _BookingUiTokens.bottomMessagePadding,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFD),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF0FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.photo_library_rounded,
                    size: 18,
                    color: Color(0xFF1A237E),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Wash Proof Photos',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A237E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (beforeStr.isNotEmpty)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showImage(
                        context,
                        beforeStr,
                        'Before Wash Photo',
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          children: [
                            Image.network(
                              beforeStr,
                              height: 100,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                height: 100,
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.7),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'BEFORE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (beforeStr.isNotEmpty && afterStr.isNotEmpty)
                  const SizedBox(width: 10),
                if (afterStr.isNotEmpty)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showImage(
                        context,
                        afterStr,
                        'After Wash Photo',
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          children: [
                            Image.network(
                              afterStr,
                              height: 100,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                height: 100,
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.withOpacity(0.85),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'AFTER',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


class _CancelServiceSection extends StatelessWidget {
  final bool isCancelling;
  final VoidCallback onCancel;

  const _CancelServiceSection({
    required this.isCancelling,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _BookingUiTokens.bottomMessagePadding,
      child: Container(
        width: double.infinity,
        padding: _BookingUiTokens.bottomCardPadding,
        decoration: _BookingUiTokens.cancelCardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _BookingUiTokens.cancelIconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.event_busy_rounded,
                    size: 18,
                    color: _BookingUiTokens.cancelIcon,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Cancel Service',
                    style: _BookingUiTokens.cancelTitle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'If you no longer need this service, you can cancel it here.',
              style: _BookingUiTokens.helpBody,
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                onPressed: isCancelling ? null : onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _BookingUiTokens.cancelButton,
                  side: BorderSide(
                    color: _BookingUiTokens.cancelButton.withValues(
                      alpha: 0.65,
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: isCancelling
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                        ),
                      )
                    : const Text(
                        'Cancel Service',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopRibbon extends StatelessWidget {
  final String statusLabel;
  final Color statusColor;
  final String amountText;

  const _TopRibbon({
    required this.statusLabel,
    required this.statusColor,
    required this.amountText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: _BookingUiTokens.ribbonPadding,
      decoration: _BookingUiTokens.ribbonDecoration,
      child: Stack(
        children: [
          Positioned(
            top: -30,
            right: -14,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            bottom: -34,
            left: -18,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your Booking',
                          style: _BookingUiTokens.ribbonTitle,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Details',
                          style: _BookingUiTokens.ribbonBookingNumber,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusChip(
                    label: statusLabel,
                    color: statusColor,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: _BookingUiTokens.amountChipPadding,
                decoration: _BookingUiTokens.amountChipDecoration,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      amountText,
                      style: _BookingUiTokens.amountText,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: _BookingUiTokens.statusChipPadding,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: color.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: _BookingUiTokens.statusText.copyWith(
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightRow extends StatelessWidget {
  final String serviceType;
  final String locationText;

  const _HighlightRow({
    required this.serviceType,
    required this.locationText,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _BookingUiTokens.contentPadding,
      child: Row(
        children: [
          Expanded(
            child: _HighlightTile(
              icon: Icons.cleaning_services_rounded,
              title: 'Service',
              value: serviceType,
              color: _BookingUiTokens.highlightBlue,
              softColor: _BookingUiTokens.highlightBlueSoft,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _HighlightTile(
              icon: Icons.place_rounded,
              title: 'Location',
              value: locationText,
              color: _BookingUiTokens.highlightGreen,
              softColor: _BookingUiTokens.highlightGreenSoft,
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  final Color softColor;

  const _HighlightTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
    required this.softColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 118),
      padding: _BookingUiTokens.highlightTilePadding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [softColor, Colors.white],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: color,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: _BookingUiTokens.highlightTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: _BookingUiTokens.highlightValue,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _DetailsGrid extends StatelessWidget {
  final List<_DetailItem> details;

  const _DetailsGrid({
    required this.details,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _BookingUiTokens.contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Required Information',
            style: _BookingUiTokens.sectionHeading,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 640;
              final columns = isWide ? 2 : 1;

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: details.length,
                gridDelegate:
                    SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: isWide ? 2.55 : 2.15,
                ),
                itemBuilder: (context, index) {
                  final item = details[index];

                  return _DetailTile(
                    item: item,
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DetailTile extends StatelessWidget {
  final _DetailItem item;

  const _DetailTile({
    required this.item,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: _BookingUiTokens.detailTilePadding,
      decoration: _BookingUiTokens.detailTileDecoration,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 1),
            padding: const EdgeInsets.all(7),
            decoration: _BookingUiTokens.detailIconDecoration,
            child: Icon(
              item.icon,
              size: 16,
              color: _BookingUiTokens.detailIcon,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.label,
                  style: _BookingUiTokens.detailLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  item.value,
                  style: _BookingUiTokens.detailValue,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomMessage extends StatelessWidget {
  const _BottomMessage();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _BookingUiTokens.bottomMessagePadding,
      child: Container(
        width: double.infinity,
        padding: _BookingUiTokens.bottomCardPadding,
        decoration: _BookingUiTokens.bottomCardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _BookingUiTokens.helpIconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.support_agent_rounded,
                    size: 18,
                    color: _BookingUiTokens.helpIcon,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Need Help?',
                  style: _BookingUiTokens.helpTitle,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'We only show essential booking details here. For changes, cancellation, or support, contact Wash Pro support from the Help section.',
              style: _BookingUiTokens.helpBody,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      height: 1,
      color: _BookingUiTokens.divider,
    );
  }
}

class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: -120,
            right: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    _BookingUiTokens.bubbleOne.withValues(
                      alpha: 0.32,
                    ),
                    _BookingUiTokens.bubbleOne.withValues(
                      alpha: 0.02,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 140,
            left: -80,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    _BookingUiTokens.bubbleTwo.withValues(
                      alpha: 0.22,
                    ),
                    _BookingUiTokens.bubbleTwo.withValues(
                      alpha: 0.02,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            right: -40,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    _BookingUiTokens.bubbleThree.withValues(
                      alpha: 0.18,
                    ),
                    _BookingUiTokens.bubbleThree.withValues(
                      alpha: 0.01,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailItem {
  final String label;
  final String value;
  final IconData icon;

  const _DetailItem({
    required this.label,
    required this.value,
    required this.icon,
  });
}

class _BookingUiTokens {
  const _BookingUiTokens._();

  static const Color pageBackground = Color(0xFFF3F5FB);
  static const Color appBar = Color(0xFF312F67);

  static const Color statusCompleted = Color(0xFF2E7D32);
  static const Color statusActive = Color(0xFF1565C0);
  static const Color statusInProgress = Color(0xFF00838F);
  static const Color statusCancelled = Color(0xFFC62828);
  static const Color statusPending = Color(0xFFEF6C00);

  static const Color highlightBlue = Color(0xFF2552D6);
  static const Color highlightBlueSoft = Color(0xFFE9F0FF);
  static const Color highlightGreen = Color(0xFF127A58);
  static const Color highlightGreenSoft = Color(0xFFE8F8F1);

  static const Color divider = Color(0xFFEBEFF6);

  static const Color detailIcon = Color(0xFF2A3B7E);

  static const Color bubbleOne = Color(0xFF4F6DFF);
  static const Color bubbleTwo = Color(0xFF24B47E);
  static const Color bubbleThree = Color(0xFFFFA726);

  static const Color helpIcon = Color(0xFF2A3B7E);
  static const Color helpIconBg = Color(0xFFE8EDFF);

  // Cancellation UI
  static const Color cancelButton = Color(0xFFC62828);
  static const Color cancelIcon = Color(0xFFC62828);
  static const Color cancelIconBg = Color(0xFFFFEBEE);

  static const TextStyle cancelTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: Color(0xFFC62828),
  );

  static final Decoration cancelCardDecoration = BoxDecoration(
    color: const Color(0xFFFFF8F8),
    borderRadius: BorderRadius.circular(14),
    border: Border.all(
      color: const Color(0xFFFFD9DD),
      width: 1,
    ),
  );

  static const EdgeInsets pagePadding = EdgeInsets.fromLTRB(
    16,
    16,
    16,
    26,
  );

  static const EdgeInsets ribbonPadding = EdgeInsets.fromLTRB(
    16,
    16,
    16,
    18,
  );

  static const EdgeInsets amountChipPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 8,
  );

  static const EdgeInsets statusChipPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 7,
  );

  static const EdgeInsets contentPadding = EdgeInsets.fromLTRB(
    14,
    14,
    14,
    16,
  );

  static const EdgeInsets highlightTilePadding = EdgeInsets.fromLTRB(
    11,
    10,
    11,
    10,
  );

  static const EdgeInsets detailTilePadding = EdgeInsets.fromLTRB(
    10,
    10,
    10,
    10,
  );

  static const EdgeInsets bottomMessagePadding = EdgeInsets.fromLTRB(
    14,
    14,
    14,
    14,
  );

  static const EdgeInsets bottomCardPadding = EdgeInsets.fromLTRB(
    12,
    12,
    12,
    12,
  );

  static final Decoration mainCardDecoration = BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(
      color: const Color(0xFFDDE3F2),
      width: 1,
    ),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF1B2B63).withValues(alpha: 0.06),
        blurRadius: 24,
        offset: const Offset(0, 12),
      ),
      BoxShadow(
        color: const Color(0xFF1B2B63).withValues(alpha: 0.03),
        blurRadius: 8,
        offset: const Offset(0, 3),
      ),
    ],
  );

  static final Decoration ribbonDecoration = BoxDecoration(
    borderRadius: const BorderRadius.vertical(
      top: Radius.circular(20),
    ),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        const Color(0xFF2F2C68),
        const Color(0xFF35347E),
      ],
    ),
  );

  static final Decoration amountChipDecoration = BoxDecoration(
    color: Colors.white.withValues(alpha: 0.16),
    borderRadius: BorderRadius.circular(100),
    border: Border.all(
      color: Colors.white.withValues(alpha: 0.24),
      width: 1,
    ),
  );

  static final Decoration detailTileDecoration = BoxDecoration(
    color: const Color(0xFFF9FAFE),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(
      color: const Color(0xFFE5EAF8),
      width: 1,
    ),
  );

  static final Decoration detailIconDecoration = BoxDecoration(
    color: const Color(0xFFE8EEFF),
    borderRadius: BorderRadius.circular(9),
  );

  static final Decoration bottomCardDecoration = BoxDecoration(
    color: const Color(0xFFF8FAFF),
    borderRadius: BorderRadius.circular(14),
    border: Border.all(
      color: const Color(0xFFE6EBFA),
      width: 1,
    ),
  );

  static const TextStyle ribbonTitle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: Color(0xFFBFC8FF),
    letterSpacing: 0.2,
  );

  static const TextStyle ribbonBookingNumber = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w800,
    color: Colors.white,
    height: 1.1,
    letterSpacing: 0.4,
  );

  static const TextStyle amountText = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: Colors.white,
    letterSpacing: 0.2,
  );

  static const TextStyle statusText = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
  );

  static const TextStyle highlightTitle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: Color(0xFF627196),
    letterSpacing: 0.2,
  );

  static const TextStyle highlightValue = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: Color(0xFF1D2A52),
    height: 1.25,
  );

  static const TextStyle sectionHeading = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: Color(0xFF23325D),
    letterSpacing: 0.2,
  );

  static const TextStyle detailLabel = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: Color(0xFF6A7698),
    letterSpacing: 0.2,
  );

  static const TextStyle detailValue = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: Color(0xFF1D2B54),
    height: 1.2,
  );

  static const TextStyle helpTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: Color(0xFF2A3B7E),
  );

  static const TextStyle helpBody = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: Color(0xFF5F6D92),
    height: 1.35,
  );
}
