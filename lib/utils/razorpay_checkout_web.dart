// ignore_for_file: avoid_web_libraries_in_flutter, uri_does_not_exist
import 'dart:convert';
import 'dart:js_util' as js_util;
import 'razorpay_checkout.dart';


Future<RazorpayPaymentResult> openRazorpay(Map<String, dynamic> options) async {
  try {
    final globalThis = js_util.globalThis;
    if (!js_util.hasProperty(globalThis, 'openRazorpayCheckout')) {
      return RazorpayPaymentResult(
        success: false,
        error: 'Razorpay SDK not loaded in browser. Please reload the page.',
      );
    }

    final optionsJson = jsonEncode(options);
    final promise = js_util.callMethod(globalThis, 'openRazorpayCheckout', [optionsJson]);
    final rawResult = await js_util.promiseToFuture(promise);

    if (rawResult != null) {
      final decoded = jsonDecode(rawResult.toString());
      if (decoded is Map) {
        return RazorpayPaymentResult(
          success: true,
          paymentId: decoded['razorpay_payment_id']?.toString(),
          orderId: decoded['razorpay_order_id']?.toString(),
          signature: decoded['razorpay_signature']?.toString(),
        );
      }
    }

    return RazorpayPaymentResult(success: true);
  } catch (e) {
    String errorMsg = e.toString();
    try {
      final decodedErr = jsonDecode(e.toString());
      if (decodedErr is Map) {
        if (decodedErr['error'] == 'DISMISSED') {
          return RazorpayPaymentResult(success: false, error: 'DISMISSED');
        }
        errorMsg = decodedErr['description']?.toString() ??
            decodedErr['error']?.toString() ??
            errorMsg;
      }
    } catch (_) {}

    return RazorpayPaymentResult(
      success: false,
      error: errorMsg,
    );
  }
}
