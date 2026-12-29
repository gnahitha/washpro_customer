import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../env.dart';
import '../../utils/app_storage.dart';

import '../../utils/activity_tracker.dart';
import '../home/main_shell.dart';

/// OTP Verification Screen
/// Matches the exact design from the reference image
/// Features:
/// - 4 digit OTP input boxes
/// - Auto-focus next box
/// - Resend OTP with countdown timer
/// - Edit phone number option
/// - Auto-verify when all digits entered
class OTPLoginScreen extends StatefulWidget {
  final String phoneNumber;
  final String? displayNumber;
  final String? testOtp;

  const OTPLoginScreen({
    super.key,
    required this.phoneNumber,
    this.displayNumber,
    this.testOtp,
  });

  @override
  State<OTPLoginScreen> createState() => _OTPLoginScreenState();
}

class _OTPLoginScreenState extends State<OTPLoginScreen>
    with SingleTickerProviderStateMixin {
  static const int _otpLength = 4;

  // OTP Controllers - 4 boxes
  final List<TextEditingController> _otpControllers = List.generate(
    _otpLength,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(
    _otpLength,
    (_) => FocusNode(),
  );

  // Animation controller
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // State variables
  bool _isLoading = false;
  bool _isVerifying = false;
  String? _errorMessage;
  String? _testOtp;
  int _resendCountdown = 30;
  Timer? _resendTimer;
  bool _canResend = false;

  // Constants
  static const Color primaryBlue = Color(0xFF3949AB);

  @override
  void initState() {
    super.initState();
    _testOtp = widget.testOtp;
    _initAnimations();
    _startResendTimer();

    // Auto-focus first box
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNodes[0].requestFocus();
    });
  }

  void _initAnimations() {
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
        );

    _animationController.forward();
  }

  void _startResendTimer() {
    setState(() {
      _resendCountdown = 30;
      _canResend = false;
    });

    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCountdown > 0) {
        setState(() => _resendCountdown--);
      } else {
        setState(() => _canResend = true);
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    for (var controller in _otpControllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    _animationController.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  /// Get complete OTP from all boxes
  String get _completeOTP {
    return _otpControllers.map((c) => c.text).join();
  }

  /// Check if OTP is complete
  bool get _isOTPComplete {
    return _completeOTP.length == _otpLength;
  }

  /// Handle OTP input change
  void _onOTPChanged(int index, String value) {
    setState(() => _errorMessage = null);

    if (value.isNotEmpty) {
      // Move to next box
      if (index < _otpLength - 1) {
        _focusNodes[index + 1].requestFocus();
      } else {
        // Last box - unfocus and verify
        _focusNodes[index].unfocus();
        if (_isOTPComplete) {
          _verifyOTP();
        }
      }
    }
  }

  /// Handle backspace
  void _onKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.backspace) {
        if (_otpControllers[index].text.isEmpty && index > 0) {
          // Move to previous box
          _otpControllers[index - 1].clear();
          _focusNodes[index - 1].requestFocus();
        }
      }
    }
  }

  /// Verify OTP with backend
  Future<void> _verifyOTP() async {
    if (!_isOTPComplete) {
      setState(() => _errorMessage = 'Please enter complete OTP');
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final response = await http.post(
        Uri.parse('${apiBaseUrl}customer/auth/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'mobile': widget.phoneNumber, 'otp': _completeOTP}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        // Login successful - save token and user data
        final responseData =
            (data is Map<String, dynamic> && data['data'] is Map)
            ? data['data'] as Map<String, dynamic>
            : (data is Map<String, dynamic> ? data : <String, dynamic>{});

        // Save token
        if (responseData['token'] != null) {
          await AppStorage.setString('token', responseData['token']);
        }

        // Save login status
        await AppStorage.setString('login_key', 'true');

        // Save user data
        final customerData = responseData['customer'] is Map<String, dynamic>
            ? responseData['customer'] as Map<String, dynamic>
            : null;

        if (customerData != null) {
          await AppStorage.setString('user', jsonEncode(customerData));

          // Save individual fields for easy access
          final customer = customerData;
          if (customer['name'] != null) {
            await AppStorage.setString('user_name', customer['name']);
          }
          if (customer['mobile'] != null) {
            await AppStorage.setString('mobile', customer['mobile']);
          }
          if (customer['email'] != null) {
            await AppStorage.setString('email', customer['email']);
          }
        }

        // Navigate to dashboard
        // Initialize activity tracker and track login
        activityTracker.initialize();
        activityTracker.trackLogin();
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const MainShell()),
            (route) => false,
          );
        }
      } else if (response.statusCode == 401) {
        setState(() {
          _errorMessage = data['message'] ?? 'Invalid OTP';
          _clearOTP();
        });
      } else if (response.statusCode == 404) {
        setState(() {
          _errorMessage = 'Customer not found';
        });
      } else {
        setState(() {
          _errorMessage = data['message'] ?? 'Verification failed';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Network error. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  /// Clear all OTP boxes
  void _clearOTP() {
    for (var controller in _otpControllers) {
      controller.clear();
    }
    _focusNodes[0].requestFocus();
  }

  /// Resend OTP
  Future<void> _resendOTP() async {
    if (!_canResend) return;

    setState(() => _isLoading = true);

    try {
      final response = await http.post(
        Uri.parse('${apiBaseUrl}customer/auth/send-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'mobile': widget.phoneNumber}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final responseData =
            (data is Map<String, dynamic> && data['data'] is Map)
            ? data['data'] as Map<String, dynamic>
            : (data is Map<String, dynamic> ? data : <String, dynamic>{});

        if (mounted) {
          setState(() {
            _testOtp = responseData['otp']?.toString();
          });
        }

        _startResendTimer();
        _clearOTP();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('OTP sent successfully'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        final data = jsonDecode(response.body);
        setState(() {
          _errorMessage = data['message'] ?? 'Failed to resend OTP';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Network error. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Format phone number for display
  String get _formattedPhone {
    // Use displayNumber if provided (international format)
    if (widget.displayNumber != null) {
      return widget.displayNumber!;
    }
    // Fallback: format with country code prefix
    final phone = widget.phoneNumber;
    if (phone.length >= 10) {
      return '+${phone.substring(0, phone.length - 6)}-${phone.substring(phone.length - 6, phone.length - 3)}-${phone.substring(phone.length - 3)}';
    }
    return '+$phone';
  }

  /// Go back to edit phone number
  void _editPhoneNumber() {
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      backgroundColor: const Color(0xFFF3F5FC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF7F9FF), Color(0xFFF1F4FF), Color(0xFFF8FAFF)],
              stops: [0.0, 0.45, 1.0],
            ),
          ),
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: SlideTransition(
              position: _slideAnimation,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.94),
                        const Color(0xFFF5F7FF).withValues(alpha: 0.96),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: const Color(0xFFD9E0F6)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2E2A72).withValues(alpha: 0.10),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 8),

                      // Title
                      Text(
                        'Enter Verification Code',
                        style: TextStyle(
                          fontSize: 31,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1D1E29),
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Subtitle
                      Text(
                        'We have sent you a 4 digit verification code on',
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey.shade700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),

                      // Phone number with edit
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F3FF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFD7DFF6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formattedPhone,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF222430),
                                decoration: TextDecoration.underline,
                                decorationColor: const Color(0xFF222430),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: _editPhoneNumber,
                              child: Icon(
                                Icons.edit,
                                size: 18,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Via SMS
                      Text(
                        'via SMS',
                        style: TextStyle(
                          fontSize: 20,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      if ((_testOtp ?? '').isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber.shade400),
                          ),
                          child: Text(
                            'Test OTP: $_testOtp',
                            style: TextStyle(
                              color: Colors.brown.shade700,
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 30),

                      // OTP Input boxes
                      _buildOTPInputBoxes(),

                      // Error message
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 20),
                        Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: Colors.red.shade600,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 26),

                      // Resend section
                      _buildResendSection(),

                      const Spacer(),

                      // Verify button (optional - auto verifies)
                      if (_isOTPComplete && !_isVerifying)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _verifyOTP,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2F216E),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: const Text(
                                'Verify',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Loading indicator
                      if (_isVerifying)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: CircularProgressIndicator(color: primaryBlue),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Build 4 OTP input boxes
  Widget _buildOTPInputBoxes() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: List.generate(_otpLength, (index) {
        final isFocused = _focusNodes[index].hasFocus;
        final hasValue = _otpControllers[index].text.isNotEmpty;
        return Container(
          width: 62,
          height: 70,
          decoration: BoxDecoration(
            color: const Color(0xFFF5F7FF),
            border: Border.all(
              color: isFocused
                  ? primaryBlue
                  : hasValue
                  ? const Color(0xFF3A347D)
                  : const Color(0xFFD2DAF0),
              width: isFocused ? 2.4 : 1.5,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: isFocused
                    ? primaryBlue.withValues(alpha: 0.18)
                    : Colors.black.withValues(alpha: 0.04),
                blurRadius: isFocused ? 14 : 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: KeyboardListener(
            focusNode: FocusNode(),
            onKeyEvent: (event) => _onKeyEvent(index, event),
            child: TextField(
              controller: _otpControllers[index],
              focusNode: _focusNodes[index],
              keyboardType: TextInputType.number,
              textAlignVertical: TextAlignVertical.center,
              textAlign: TextAlign.center,
              maxLength: 1,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                isDense: false,
                contentPadding: EdgeInsets.symmetric(vertical: 18),
                counterText: '',
              ),
              cursorColor: const Color(0xFF32287A),
              cursorWidth: 2,
              cursorHeight: 28,
              cursorRadius: const Radius.circular(1.2),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                height: 1.0,
                color: const Color(0xFF272432),
              ),
              onChanged: (value) => _onOTPChanged(index, value),
            ),
          ),
        );
      }),
    );
  }

  /// Build resend OTP section
  Widget _buildResendSection() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          "Didn't receive the code?",
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey.shade700,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 8),
        if (_canResend)
          GestureDetector(
            onTap: _isLoading ? null : _resendOTP,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2C215F), Color(0xFF4C3A9E)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF30266F).withValues(alpha: 0.24),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Resend',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                        color: Colors.white,
                      ),
                    ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF202123), Color(0xFF000000)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              'Wait | $_resendCountdown',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}
