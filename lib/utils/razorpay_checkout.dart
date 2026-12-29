import 'razorpay_checkout_stub.dart'
    if (dart.library.js_util) 'razorpay_checkout_web.dart' as impl;

class RazorpayPaymentResult {
  final bool success;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final String? error;

  RazorpayPaymentResult({
    required this.success,
    this.paymentId,
    this.orderId,
    this.signature,
    this.error,
  });
}

class RazorpayCheckoutService {
  static Future<RazorpayPaymentResult> openCheckout(Map<String, dynamic> options) {
    return impl.openRazorpay(options);
  }
}
