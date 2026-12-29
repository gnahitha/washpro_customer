import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/api_service.dart';
import '../utils/app_storage.dart';
import '../utils/razorpay_checkout.dart';


enum PaymentStep {
  methodSelect,
  razorpayLoading,
  codConfirmed,
  success,
  failed,
}

class CustomerPaymentModal extends StatefulWidget {
  final String? paymentId;
  final String? bookingId;
  final String? jobId;
  final String registrationNo;
  final double amount;
  final String? initialPreference;
  final VoidCallback? onPaymentSettled;
  final VoidCallback? onPreferenceUpdated;

  const CustomerPaymentModal({
    super.key,
    this.paymentId,
    this.bookingId,
    this.jobId,
    required this.registrationNo,
    required this.amount,
    this.initialPreference,
    this.onPaymentSettled,
    this.onPreferenceUpdated,
  });

  static Future<void> show({
    required BuildContext context,
    String? paymentId,
    String? bookingId,
    String? jobId,
    required String registrationNo,
    required double amount,
    String? currentPreference,
    VoidCallback? onPaymentSettled,
    VoidCallback? onPreferenceUpdated,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CustomerPaymentModal(
        paymentId: paymentId,
        bookingId: bookingId,
        jobId: jobId,
        registrationNo: registrationNo,
        amount: amount,
        initialPreference: currentPreference,
        onPaymentSettled: onPaymentSettled,
        onPreferenceUpdated: onPreferenceUpdated,
      ),
    );
  }

  @override
  State<CustomerPaymentModal> createState() => _CustomerPaymentModalState();
}

class _CustomerPaymentModalState extends State<CustomerPaymentModal> {
  String? _activePaymentId;
  late String _selectedMode; // 'razorpay' or 'cash'
  PaymentStep _currentStep = PaymentStep.methodSelect;

  bool _isSaving = false;
  bool _isProcessingRazorpay = false;
  bool _isPaymentSettled = false;
  String? _settledReceiptNo;
  String? _settledMode;
  String? _errorMessage;

  Timer? _statusPollingTimer;

  // Modern Zomato / Razorpay Colors
  static const Color _razorpayBlue = Color(0xFF0C2340); // Razorpay dark navy
  static const Color _primaryBlue = Color(0xFF072654);
  static const Color _accentBlue = Color(0xFF3395FF);
  static const Color _brandGreen = Color(0xFF059669);
  static const Color _coralRed = Color(0xFFE11D48);

  @override
  void initState() {
    super.initState();
    _activePaymentId = widget.paymentId;
    if (widget.initialPreference == 'cash') {
      _selectedMode = 'cash';
    } else {
      _selectedMode = 'razorpay';
    }

    _ensurePaymentRecord();
  }

  @override
  void dispose() {
    _statusPollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _ensurePaymentRecord() async {
    try {
      final res = await ApiService.post(
        'customer/payments/ensure',
        {
          'booking_id': widget.bookingId,
          'job_id': widget.jobId,
          'amount': widget.amount,
          'registration_no': widget.registrationNo,
        },
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final p = (data is Map && data['payment'] != null)
            ? data['payment']
            : (data is Map && data['data'] != null ? data['data'] : data);

        if (p != null && mounted) {
          setState(() {
            _activePaymentId = p['_id']?.toString() ?? p['id']?.toString();
            final pref = p['payment_preference']?.toString();
            if (pref != null && pref.isNotEmpty) {
              if (pref == 'cash') {
                _selectedMode = 'cash';
              } else {
                _selectedMode = 'razorpay';
              }
            }
            if (p['status'] == 'completed' || p['settled'] == 'completed') {
              _isPaymentSettled = true;
              _settledReceiptNo = p['receipt_no']?.toString();
              _settledMode = p['payment_mode']?.toString() ?? 'Razorpay';
              _currentStep = PaymentStep.success;
            }
          });

          if (!_isPaymentSettled && _activePaymentId != null) {
            _startStatusPolling();
          }
        }
      }
    } catch (_) {}
  }

  void _startStatusPolling() {
    _statusPollingTimer?.cancel();
    if (_isPaymentSettled) return;

    _statusPollingTimer = Timer.periodic(const Duration(milliseconds: 2000), (timer) async {
      if (!mounted || _isPaymentSettled) {
        timer.cancel();
        return;
      }
      await _checkStatusSilently();
    });
  }

  Future<void> _checkStatusSilently() async {
    if (_activePaymentId == null || _activePaymentId!.isEmpty || _isPaymentSettled) return;
    try {
      final res = await ApiService.get(
        'customer/payments/$_activePaymentId/status',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final status = (data['status'] ?? '').toString().toLowerCase();
        final settled = (data['settled'] ?? '').toString().toLowerCase();

        if (status == 'completed' || settled == 'completed') {
          _statusPollingTimer?.cancel();
          if (mounted) {
            setState(() {
              _isPaymentSettled = true;
              _settledReceiptNo = data['receipt_no']?.toString() ??
                  'RCP-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
              _settledMode = data['method']?.toString() ?? 'Razorpay';
              _currentStep = PaymentStep.success;
            });
            widget.onPaymentSettled?.call();
            widget.onPreferenceUpdated?.call();
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _updatePreference(String mode) async {
    if (_activePaymentId == null) {
      await _ensurePaymentRecord();
    }
    if (_activePaymentId == null) return;

    setState(() => _isSaving = true);
    try {
      if (!mounted) return;
      final currentContext = context;
      final res = await ApiService.put(
        'customer/payments/$_activePaymentId/preference',
        {'preference': mode},
        currentContext,
      );
      if (res.statusCode == 200) {
        setState(() => _isSaving = false);
        widget.onPreferenceUpdated?.call();
      } else {
        setState(() => _isSaving = false);
      }
    } catch (_) {
      setState(() => _isSaving = false);
    }
  }

  Future<void> _startRazorpayCheckout() async {
    if (_isProcessingRazorpay || _isSaving) return;

    if (_isPaymentSettled) {
      if (mounted) {
        setState(() => _currentStep = PaymentStep.success);
      }
      return;
    }

    if (_activePaymentId == null) {
      await _ensurePaymentRecord();
    }
    if (!mounted) return;
    if (_activePaymentId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to initialize payment record. Please try again.')),
      );
      return;
    }

    setState(() {
      _isProcessingRazorpay = true;
      _errorMessage = null;
    });

    try {
      if (!mounted) return;
      final currentContext = context;

      // 1. Create Razorpay Order on Backend
      final orderRes = await ApiService.post(
        'customer/payments/$_activePaymentId/razorpay-order',
        {},
        currentContext,
      );

      if (orderRes.statusCode != 200) {
        String errorMsg = 'Failed to initialize Razorpay order (${orderRes.statusCode})';
        try {
          final errData = jsonDecode(orderRes.body);
          if (errData is Map && errData['message'] != null) {
            errorMsg = errData['message'].toString();
          }
        } catch (_) {
          if (orderRes.statusCode == 404) {
            errorMsg = 'Payment service route not found (404). Please ensure the backend is running.';
          }
        }
        throw errorMsg;
      }

      Map<String, dynamic>? orderData;
      try {
        final decoded = jsonDecode(orderRes.body);
        if (decoded is Map && decoded['data'] is Map) {
          orderData = Map<String, dynamic>.from(decoded['data']);
        }
      } catch (_) {}

      if (orderData == null) {
        throw 'Invalid response format from payment server.';
      }

      final bool isConfigured = orderData['configured'] == true;

      if (!isConfigured) {
        if (mounted) {
          setState(() => _isProcessingRazorpay = false);
          _showRazorpaySetupRequiredDialog(orderData['message']?.toString());
        }
        return;
      }

      final String keyId = orderData['keyId']?.toString() ?? '';
      final String orderId = orderData['orderId']?.toString() ?? '';
      final String? paymentLink = orderData['paymentLink']?.toString();
      final double amount = (orderData['amount'] as num?)?.toDouble() ?? widget.amount;

      final userPhone = await AppStorage.getString('mobile');
      final userEmail = await AppStorage.getString('email');
      final userName = await AppStorage.getString('user_name');

      // 2. Open Official Razorpay Checkout Modal
      final options = {
        'key': keyId,
        'amount': (amount * 100).toInt(),
        'currency': 'INR',
        'name': 'WashPro',
        'description': 'Vehicle Wash - ${widget.registrationNo.toUpperCase()}',
        'order_id': orderId,
        'prefill': {
          'name': userName ?? '',
          'contact': userPhone ?? '',
          'email': userEmail ?? '',
        },
        'theme': {
          'color': '#0C2340',
        },
        'modal': {
          'confirm_close': true,
        },
      };

      final result = await RazorpayCheckoutService.openCheckout(options);

      if (result.success && result.paymentId != null) {
        // 3. Verify Payment Signature on Backend
        if (!mounted) return;
        final verifyRes = await ApiService.post(
          'customer/payments/$_activePaymentId/razorpay-verify',
          {
            'razorpay_order_id': result.orderId ?? orderId,
            'razorpay_payment_id': result.paymentId,
            'razorpay_signature': result.signature ?? '',
          },
          context,
        );

        if (verifyRes.statusCode == 200) {
          Map<String, dynamic>? vData;
          try {
            final decoded = jsonDecode(verifyRes.body);
            if (decoded is Map) {
              vData = Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
          _statusPollingTimer?.cancel();
          if (mounted) {
            setState(() {
              _isProcessingRazorpay = false;
              _isPaymentSettled = true;
              _settledReceiptNo = vData?['data']?['receipt_no']?.toString() ??
                  result.paymentId ??
                  'RCP-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
              _settledMode = 'Razorpay (Verified)';
              _currentStep = PaymentStep.success;
            });
            widget.onPaymentSettled?.call();
            widget.onPreferenceUpdated?.call();
          }
        } else {
          String errorMsg = 'Payment signature verification failed (${verifyRes.statusCode})';
          try {
            final errBody = jsonDecode(verifyRes.body);
            if (errBody is Map && errBody['message'] != null) {
              errorMsg = errBody['message'].toString();
            }
          } catch (_) {}
          throw errorMsg;
        }
      } else if (!result.success && paymentLink != null && paymentLink.isNotEmpty && result.error != 'DISMISSED') {
        // Fallback to opening Razorpay's official hosted checkout page
        try {
          await launchUrl(Uri.parse(paymentLink), mode: LaunchMode.externalApplication);
          _startStatusPolling();
          if (mounted) {
            setState(() {
              _isProcessingRazorpay = false;
            });
          }
          return;
        } catch (_) {}
      } else {
        if (mounted) {
          setState(() {
            _isProcessingRazorpay = false;
            _errorMessage = result.error == 'DISMISSED'
                ? 'Payment was cancelled or closed.'
                : result.error ?? 'Transaction could not be completed.';
            _currentStep = PaymentStep.failed;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        final errorText = e.toString();
        if (errorText.toLowerCase().contains('already been completed') ||
            errorText.toLowerCase().contains('already settled')) {
          setState(() {
            _isProcessingRazorpay = false;
            _isPaymentSettled = true;
            _currentStep = PaymentStep.success;
          });
          widget.onPaymentSettled?.call();
          widget.onPreferenceUpdated?.call();
          return;
        }
        setState(() {
          _isProcessingRazorpay = false;
          _errorMessage = errorText;
          _currentStep = PaymentStep.failed;
        });
      }
    }
  }

  void _showRazorpaySetupRequiredDialog(String? message) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: const [
              Icon(Icons.payment_rounded, color: Color(0xFF0C2340), size: 24),
              SizedBox(width: 8),
              Text('Online Payments', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message ??
                    'Online payments are temporarily unavailable. Please choose Cash on Delivery or contact support.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF374151), height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: const Text(
                  'Payment gateway is initializing. You can continue using Cash on Delivery.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Understood'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Drag Handle
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (_currentStep == PaymentStep.success)
              _buildSuccessScreen()
            else if (_currentStep == PaymentStep.failed)
              _buildFailedScreen()
            else if (_currentStep == PaymentStep.codConfirmed)
              _buildCodConfirmedScreen()
            else
              _buildMethodSelectionScreen(),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // Clean Payment Method Selection: Razorpay vs Cash on Delivery
  // -------------------------------------------------------------
  Widget _buildMethodSelectionScreen() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _razorpayBlue.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.security_rounded,
                    color: _razorpayBlue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Select Payment Method',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF111827),
                  ),
                ),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.grey),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Total Payable Header Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Payable',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.directions_car_filled_rounded,
                        size: 15,
                        color: _primaryBlue,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.registrationNo.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: _primaryBlue,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                '₹${widget.amount.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // SECTION: RECOMMENDED ONLINE PAYMENT
        Row(
          children: [
            Text(
              'ONLINE PAYMENT (INSTANT CONFIRMATION)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.grey.shade500,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Option 1: Razorpay Payment Gateway Option
        InkWell(
          onTap: () {
            setState(() => _selectedMode = 'razorpay');
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _selectedMode == 'razorpay'
                  ? const Color(0xFFF0F7FF)
                  : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _selectedMode == 'razorpay'
                    ? _accentBlue
                    : Colors.grey.shade200,
                width: _selectedMode == 'razorpay' ? 2 : 1,
              ),
              boxShadow: _selectedMode == 'razorpay'
                  ? [
                      BoxShadow(
                        color: _accentBlue.withOpacity(0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                // Razorpay Icon Container
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _razorpayBlue,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Razorpay Gateway',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF111827),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: const Text(
                              'AUTOMATED',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1D4ED8),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'UPI (GPay / PhonePe / Paytm), QR, Cards & Netbanking',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Radio indicator
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _selectedMode == 'razorpay'
                          ? _accentBlue
                          : Colors.grey.shade400,
                      width: 2,
                    ),
                    color: _selectedMode == 'razorpay'
                        ? _accentBlue
                        : Colors.transparent,
                  ),
                  child: _selectedMode == 'razorpay'
                      ? const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // SECTION: PAY ON DELIVERY / SERVICE
        Row(
          children: [
            Text(
              'PAY ON DELIVERY (COD)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.grey.shade500,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Option 2: Cash on Delivery Option
        InkWell(
          onTap: () {
            setState(() => _selectedMode = 'cash');
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _selectedMode == 'cash'
                  ? const Color(0xFFF0FDF4)
                  : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _selectedMode == 'cash'
                    ? _brandGreen
                    : Colors.grey.shade200,
                width: _selectedMode == 'cash' ? 2 : 1,
              ),
              boxShadow: _selectedMode == 'cash'
                  ? [
                      BoxShadow(
                        color: _brandGreen.withOpacity(0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                // Cash Icon Container
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _brandGreen.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.payments_outlined,
                    color: _brandGreen,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Cash on Delivery',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF111827),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.blue.shade200),
                            ),
                            child: const Text(
                              'HAND CASH',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: _primaryBlue,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Pay exact cash in hand to cleaner after car wash',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Radio indicator
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _selectedMode == 'cash'
                          ? _brandGreen
                          : Colors.grey.shade400,
                      width: 2,
                    ),
                    color: _selectedMode == 'cash'
                        ? _brandGreen
                        : Colors.transparent,
                  ),
                  child: _selectedMode == 'cash'
                      ? const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Action CTA Button
        if (_selectedMode == 'razorpay')
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _razorpayBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 3,
              shadowColor: _razorpayBlue.withOpacity(0.4),
            ),
            onPressed: _isProcessingRazorpay ? null : _startRazorpayCheckout,
            child: _isProcessingRazorpay
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Connecting to Razorpay...',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Pay ₹${widget.amount.toStringAsFixed(2)} with Razorpay',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
          )
        else
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _brandGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 3,
              shadowColor: _brandGreen.withOpacity(0.4),
            ),
            onPressed: _isSaving
                ? null
                : () async {
                    await _updatePreference('cash');
                    if (mounted) {
                      setState(() {
                        _currentStep = PaymentStep.codConfirmed;
                      });
                    }
                  },
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_outline, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Confirm Cash on Delivery',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }

  // -------------------------------------------------------------
  // Payment Success Screen
  // -------------------------------------------------------------
  Widget _buildSuccessScreen() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFA7F3D0), width: 1.5),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: _brandGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 42,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Payment Successful & Verified!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF065F46),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                '₹${widget.amount.toStringAsFixed(2)} confirmed via ${_settledMode ?? "Razorpay"}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF047857),
                ),
              ),
              if (_settledReceiptNo != null && _settledReceiptNo!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(
                    'Receipt: $_settledReceiptNo',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF065F46),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Staff cleaner app has been updated automatically. Your vehicle is ready.',
                style: TextStyle(fontSize: 13, color: Color(0xFF047857)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _brandGreen,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text(
            'Done / View Service',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // Payment Failed Screen with Retry
  // -------------------------------------------------------------
  Widget _buildFailedScreen() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1F2),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFFECDD3), width: 1.5),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: _coralRed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 42,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Payment Incomplete / Cancelled',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF9F1239),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ??
                    'The transaction was not completed. If any amount was debited, it will be refunded automatically by your bank within 2-3 business days.',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF881337),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Highlighted Retry Button
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _razorpayBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: () {
            setState(() {
              _currentStep = PaymentStep.methodSelect;
            });
            _startRazorpayCheckout();
          },
          icon: const Icon(Icons.refresh_rounded),
          label: const Text(
            'Retry with Razorpay',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 10),

        // Switch to COD Button
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _brandGreen,
            padding: const EdgeInsets.symmetric(vertical: 14),
            side: const BorderSide(color: _brandGreen, width: 1.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: () async {
            await _updatePreference('cash');
            if (mounted) {
              setState(() {
                _currentStep = PaymentStep.codConfirmed;
              });
            }
          },
          icon: const Icon(Icons.payments_outlined),
          label: const Text(
            'Switch to Cash on Delivery (COD)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 8),

        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // Cash on Delivery Confirmed Screen
  // -------------------------------------------------------------
  Widget _buildCodConfirmedScreen() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFBBF7D0), width: 1.5),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: _brandGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.handshake_rounded,
                  color: Colors.white,
                  size: 42,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Cash on Delivery Confirmed!',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF14532D),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Keep exact cash ready: ₹${widget.amount.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF166534),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDCFCE7)),
                ),
                child: const Text(
                  'Please hand the cash to your WashPro cleaner when they complete washing your vehicle.\n\nThe cleaner will record this cash collection in their staff app and your service payment will be marked settled automatically.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF166534),
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _brandGreen,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text(
            'Done / Understood',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
