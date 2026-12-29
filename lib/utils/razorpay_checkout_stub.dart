import 'razorpay_checkout.dart';

Future<RazorpayPaymentResult> openRazorpay(Map<String, dynamic> options) async {
  return RazorpayPaymentResult(
    success: false,
    error: 'Razorpay checkout is available on Web and supported devices.',
  );
}
