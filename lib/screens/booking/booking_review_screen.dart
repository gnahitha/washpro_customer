import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/booking_storage.dart';
import '../../widgets/customer_payment_modal.dart';
import 'booking_success_screen.dart';

class BookingReviewScreen extends StatefulWidget {
  const BookingReviewScreen({super.key});

  @override
  State<BookingReviewScreen> createState() => _BookingReviewScreenState();
}

class _BookingReviewScreenState extends State<BookingReviewScreen> {
  Map<String, dynamic>? _vehicleData;
  Map<String, dynamic>? _bookingData;
  bool _termsAccepted = false;
  bool _isLoading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final vehicle = await BookingStorage.getSelectedVehicle();
    final booking = await BookingStorage.getBookingData();
    setState(() {
      _vehicleData = vehicle;
      _bookingData = booking;
      _isLoading = false;
    });
  }

  String get _vehicleRegNo =>
      _vehicleData?['registration_no']?.toString() ??
      _vehicleData?['registration_number']?.toString() ??
      _vehicleData?['registrationNumber']?.toString() ??
      _vehicleData?['vehicle_no']?.toString() ??
      'N/A';

  String get _vehicleType =>
      _vehicleData?['vehicle_type']?.toString() ??
      _vehicleData?['vehicleType']?.toString() ??
      'N/A';

  String get _serviceType => _bookingData?['service_type']?.toString() ?? '';

  String get _amount => _bookingData?['amount']?.toString() ?? '0';

  String get _packageName =>
      _bookingData?['package_name']?.toString() ??
      _bookingData?['selected_package']?.toString() ??
      '';

  String get _packageDisplayName =>
      _packageName == 'Once' ? 'Once/Week' : _packageName;

  String get _dateDisplay {
    final raw = _bookingData?['date']?.toString() ?? '';
    if (raw.isEmpty) return 'N/A';
    try {
      final dt = DateTime.parse(raw);
      final d =
          '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';
      if (dt.hour != 0 || dt.minute != 0) {
        return '$d ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      }
      return d;
    } catch (_) {
      return raw;
    }
  }

  String get _location {
    final address = _bookingData?['address']?.toString() ?? '';
    final location = _bookingData?['location']?.toString() ?? '';
    return address.isNotEmpty ? address : location;
  }

  Future<void> _confirmBooking() async {
    if (!_termsAccepted || _bookingData == null || _vehicleData == null) return;

    setState(() => _isSubmitting = true);

    try {
      final vehicleId =
          _vehicleData!['_id']?.toString() ??
          _vehicleData!['id']?.toString() ??
          '';

      final body = <String, dynamic>{
        'vehicle': vehicleId,
        'service_type': _serviceType,
        'amount': _amount,
        'payment_method': 'cash',
        'type': _bookingData!['type']?.toString() ?? 'onetime',
        'frequency': _bookingData!['frequency']?.toString() ?? 'one_time',
        'date': _bookingData!['date']?.toString() ?? '',
        'read_terms': true,
      };

      // Conditional fields based on service type
      final st = _serviceType.toLowerCase();

      if (st == 'residence' || st == 'commercial') {
        body['residence_type'] = _bookingData!['residence_type'] ?? st;
        if (_bookingData!['location'] != null &&
            _bookingData!['location'].toString().trim().isNotEmpty) {
          body['location'] = _bookingData!['location'];
        }
        if (_bookingData!['address'] != null) {
          body['address'] = _bookingData!['address'];
        }
        if (_bookingData!['location_name'] != null) {
          body['location_name'] = _bookingData!['location_name'];
        }
        if (_bookingData!['building'] != null) {
          body['building'] = _bookingData!['building'];
        }
        if (_bookingData!['building_name'] != null) {
          body['building_name'] = _bookingData!['building_name'];
        }
        if (_bookingData!['community'] != null) {
          body['community'] = _bookingData!['community'];
        }
        if (_bookingData!['flat_no'] != null) {
          body['flat_no'] = _bookingData!['flat_no'];
        }
        if (_bookingData!['parking_no'] != null) {
          body['parking_no'] = _bookingData!['parking_no'];
        }
        if (_bookingData!['schedule_type'] != null) {
          body['schedule_type'] = _bookingData!['schedule_type'];
        }
        if (_bookingData!['start_date'] != null) {
          body['start_date'] = _bookingData!['start_date'];
        }
        if (_bookingData!['schedule_days'] != null) {
          body['schedule_days'] = _bookingData!['schedule_days'];
        }
        if (_bookingData!['time'] != null) body['time'] = _bookingData!['time'];
      }

      if (st == 'mall') {
        if (_bookingData!['mall'] != null) body['mall'] = _bookingData!['mall'];
        if (_bookingData!['parking_floor'] != null) {
          body['parking_floor'] = _bookingData!['parking_floor'];
        }
        if (_bookingData!['parking_no'] != null) {
          body['parking_no'] = _bookingData!['parking_no'];
        }
      }

      if (st == 'mobile') {
        if (_bookingData!['address'] != null) {
          body['address'] = _bookingData!['address'];
        }
        if (_bookingData!['location'] != null) {
          body['location'] = _bookingData!['location'];
        }
        if (_bookingData!['parking_no'] != null) {
          body['parking_no'] = _bookingData!['parking_no'];
        }
      }

      final res = await ApiService.post('customer/bookings/', body, context);
      final decoded = json.decode(res.body);

      if (res.statusCode == 200 || res.statusCode == 201) {
        await BookingStorage.clearBookingData();
        if (mounted) {
          final bookingData = decoded['data'];
          final bookingId = (bookingData is Map)
              ? (bookingData['_id'] ?? bookingData['id'])?.toString()
              : null;
          final regNo = _vehicleData?['registration_no']?.toString() ??
              _vehicleData?['vehicle_number']?.toString() ??
              'Vehicle';
          final double amountVal = double.tryParse(_amount) ?? 0.0;

          await CustomerPaymentModal.show(
            context: context,
            bookingId: bookingId,
            registrationNo: regNo,
            amount: amountVal,
            currentPreference: 'razorpay',
          );

          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const BookingSuccessScreen()),
            );
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                decoded['message']?.toString() ?? 'Failed to create booking',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error creating booking: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RichScaffold(
        backgroundColor: Colors.white,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight + 28),
          child: AppBar(
            elevation: 0,
            backgroundColor: const Color(0xFF312F67),
            automaticallyImplyLeading: false,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            flexibleSpace: Padding(
              padding: const EdgeInsets.only(
                left: 16,
                right: 16,
                top: 15,
                bottom: 14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.chevron_left, color: Colors.white, size: 20),
                        Text(
                          'Back',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Booking Review',
                    style: TextStyle(fontSize: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _bookingData == null
            ? const Center(child: Text('No booking data found'))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Vehicle info card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE0E0F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Vehicle',
                            style: TextStyle(fontSize: 13, color: Colors.grey),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _vehicleRegNo,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF312F67),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Type: ${_vehicleType.toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Booking details card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE8E8E8)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          _infoRow('Service Type', _capitalize(_serviceType)),
                          if (_packageName.isNotEmpty)
                            _infoRow('Package', _packageDisplayName),
                          if (_location.isNotEmpty)
                            _infoRow('Location', _location),
                          _infoRow('Date', _dateDisplay),
                          const Divider(height: 24),
                          _infoRow(
                            'Amount',
                            '₹$_amount',
                            valueStyle: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF312F67),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Payment note
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.2),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.orange,
                            size: 20,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Payment can be made directly to the Staff after service completion.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Terms & Conditions
                    InkWell(
                      onTap: () =>
                          setState(() => _termsAccepted = !_termsAccepted),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: _termsAccepted,
                            onChanged: (v) =>
                                setState(() => _termsAccepted = v ?? false),
                            activeColor: const Color(0xFF312F67),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'I agree with the Terms and Conditions',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Confirm button
                    SizedBox(
                      height: 50,
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: (_termsAccepted && !_isSubmitting)
                            ? _confirmBooking
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF312F67),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey.shade300,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Text(
                                'Confirm Booking',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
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

  Widget _infoRow(String label, String value, {TextStyle? valueStyle}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style:
                  valueStyle ??
                  const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}
