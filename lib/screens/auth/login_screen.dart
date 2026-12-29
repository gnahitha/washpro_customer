import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../env.dart';
import '../../utils/app_storage.dart';
import 'otp_login_screen.dart';

/// Country model for phone number input.
class Country {
  final String flag;
  final String dialCode;
  final String name;
  final String displayName;
  final int minLength;
  final int maxLength;
  final String? regex;

  const Country({
    required this.flag,
    required this.dialCode,
    required this.name,
    required this.displayName,
    required this.minLength,
    required this.maxLength,
    this.regex,
  });
}

const List<Country> supportedCountries = [
  Country(
    flag: '🇮🇳',
    dialCode: '+91',
    name: 'India',
    displayName: 'India',
    minLength: 10,
    maxLength: 10,
    regex: r'^[6-9]\d{9}$',
  ),
  Country(
    flag: '🇦🇪',
    dialCode: '+971',
    name: 'United Arab Emirates',
    displayName: 'UAE',
    minLength: 9,
    maxLength: 10,
    regex: r'^(5\d{8}|2\d{8,9})$',
  ),
  Country(
    flag: '🇸🇦',
    dialCode: '+966',
    name: 'Saudi Arabia',
    displayName: 'Saudi Arabia',
    minLength: 9,
    maxLength: 9,
    regex: r'^[5]\d{8}$',
  ),
  Country(
    flag: '🇶🇦',
    dialCode: '+974',
    name: 'Qatar',
    displayName: 'Qatar',
    minLength: 8,
    maxLength: 8,
  ),
  Country(
    flag: '🇰🇼',
    dialCode: '+965',
    name: 'Kuwait',
    displayName: 'Kuwait',
    minLength: 8,
    maxLength: 8,
  ),
  Country(
    flag: '🇧🇭',
    dialCode: '+973',
    name: 'Bahrain',
    displayName: 'Bahrain',
    minLength: 8,
    maxLength: 8,
  ),
  Country(
    flag: '🇴🇲',
    dialCode: '+968',
    name: 'Oman',
    displayName: 'Oman',
    minLength: 8,
    maxLength: 8,
  ),
  Country(
    flag: '🇵🇰',
    dialCode: '+92',
    name: 'Pakistan',
    displayName: 'Pakistan',
    minLength: 10,
    maxLength: 10,
    regex: r'^[3]\d{9}$',
  ),
  Country(
    flag: '🇧🇩',
    dialCode: '+880',
    name: 'Bangladesh',
    displayName: 'Bangladesh',
    minLength: 10,
    maxLength: 10,
  ),
  Country(
    flag: '🇵🇭',
    dialCode: '+63',
    name: 'Philippines',
    displayName: 'Philippines',
    minLength: 10,
    maxLength: 10,
    regex: r'^[9]\d{9}$',
  ),
];

/// Customer login screen styled to match staff opening flow,
/// but keeps customer OTP-based mobile authentication.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _phoneFocusNode = FocusNode();

  bool _isLoading = false;
  String? _errorMessage;
  Country _selectedCountry = supportedCountries[0];
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  static const Color primaryPurple = Color(0xFF3F2B7B);

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
    _loadCountry();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _phoneController.dispose();
    _phoneFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadCountry() async {
    final cached = await AppStorage.getString('detected_country_dial');
    if (cached != null && mounted) {
      final match = supportedCountries.firstWhere(
        (c) => c.dialCode == cached,
        orElse: () => supportedCountries[0],
      );
      setState(() {
        _selectedCountry = match;
      });
      return;
    }

    // Fire country detection in background without blocking UI
    _detectCountryFromLocation();
  }

  Future<void> _detectCountryFromLocation() async {
    try {
      final response = await http
          .get(Uri.parse('https://ipapi.co/json/'))
          .timeout(const Duration(milliseconds: 1800));

      if (!mounted || response.statusCode != 200) return;

      final data = json.decode(response.body);
      final String? countryCode = data['country_code'];
      if (countryCode == null) return;

      const Map<String, String> codeToDialCode = {
        'IN': '+91',
        'AE': '+971',
        'SA': '+966',
        'QA': '+974',
        'KW': '+965',
        'BH': '+973',
        'OM': '+968',
        'PK': '+92',
        'BD': '+880',
        'PH': '+63',
      };

      final dialCode = codeToDialCode[countryCode.toUpperCase()];
      if (dialCode == null) return;

      await AppStorage.setString('detected_country_dial', dialCode);

      final match = supportedCountries.firstWhere(
        (c) => c.dialCode == dialCode,
        orElse: () => supportedCountries[0],
      );

      if (mounted) {
        setState(() {
          _selectedCountry = match;
        });
      }
    } catch (e) {
      debugPrint('[LoginScreen] Country detection failed: $e');
    }
  }

  bool _validatePhone() {
    final phone = _phoneController.text.trim();

    if (phone.isEmpty) {
      setState(() => _errorMessage = 'Please enter phone number');
      return false;
    }

    if (phone.length < _selectedCountry.minLength) {
      setState(
        () => _errorMessage =
            'Please enter valid ${_selectedCountry.minLength}-digit number',
      );
      return false;
    }

    if (phone.length > _selectedCountry.maxLength) {
      setState(() => _errorMessage = 'Phone number too long');
      return false;
    }

    if (_selectedCountry.regex != null &&
        !RegExp(_selectedCountry.regex!).hasMatch(phone)) {
      setState(
        () => _errorMessage =
            'Please enter valid ${_selectedCountry.name} mobile number',
      );
      return false;
    }

    setState(() => _errorMessage = null);
    return true;
  }

  Future<void> _sendOTP() async {
    if (!_validatePhone()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final phone = _phoneController.text.trim();
      final localPhone = phone.replaceFirst(RegExp(r'^0+'), '');
      final fullPhone =
          '${_selectedCountry.dialCode.replaceAll('+', '')}$localPhone';

      final response = await http
          .post(
            Uri.parse('${apiBaseUrl}customer/auth/send-otp'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'mobile': fullPhone}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => OTPLoginScreen(
              phoneNumber: fullPhone,
              displayNumber: '${_selectedCountry.dialCode} $localPhone',
              testOtp: data['data']?['otp']?.toString(),
            ),
          ),
        );
      } else if (response.statusCode == 404) {
        setState(() {
          _errorMessage = 'Account not found. Please contact support.';
        });
      } else if (response.statusCode == 403) {
        setState(() {
          _errorMessage = 'Account is deactivated. Please contact support.';
        });
      } else {
        setState(() {
          _errorMessage = data['message'] ?? 'Failed to send OTP';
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

  void _showCountryPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Select Country',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: supportedCountries.length,
                  itemBuilder: (context, index) {
                    final country = supportedCountries[index];
                    final isSelected =
                        country.dialCode == _selectedCountry.dialCode;

                    return ListTile(
                      leading: Text(
                        country.flag,
                        style: const TextStyle(fontSize: 24),
                      ),
                      title: Text(
                        country.name,
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: Colors.black87,
                        ),
                      ),
                      trailing: Text(
                        country.dialCode,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: isSelected
                              ? primaryPurple
                              : Colors.grey.shade600,
                        ),
                      ),
                      selected: isSelected,
                      selectedTileColor: primaryPurple.withValues(alpha: 0.1),
                      onTap: () {
                        setState(() {
                          _selectedCountry = country;
                          _phoneController.clear();
                          _errorMessage = null;
                        });
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneInput() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _showCountryPicker,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  Text(
                    _selectedCountry.flag,
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _selectedCountry.dialCode,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down,
                    size: 20,
                    color: Colors.grey.shade600,
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 24, color: Colors.grey.shade300),
          Expanded(
            child: TextField(
              controller: _phoneController,
              focusNode: _phoneFocusNode,
              keyboardType: TextInputType.phone,
              maxLength: _selectedCountry.maxLength,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: 'Enter mobile number',
                hintStyle: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: Colors.grey.shade400,
                ),
                filled: false,
                fillColor: Colors.transparent,
                hoverColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                counterText: '',
              ),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
              onChanged: (_) {
                if (_errorMessage != null) {
                  setState(() => _errorMessage = null);
                }
              },
              onSubmitted: (_) {
                if (!_isLoading) {
                  _sendOTP();
                }
              },
              textInputAction: TextInputAction.go,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F6),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: SingleChildScrollView(
                padding: EdgeInsets.zero,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      height: screenHeight * 0.45,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFFB2B6FF),
                            Color(0xFFEEF1FF),
                            Color(0xFFB2B6FF),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.only(
                          bottomLeft: Radius.circular(40),
                          bottomRight: Radius.circular(40),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.only(
                                bottomLeft: Radius.circular(40),
                                bottomRight: Radius.circular(40),
                              ),
                              child: Image.asset(
                                'assets/images/addvehicle.png',
                                width: double.infinity,
                                height: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.only(
                                bottomLeft: Radius.circular(40),
                                bottomRight: Radius.circular(40),
                              ),
                              child: Container(
                                width: double.infinity,
                                height: double.infinity,
                                color: const Color(
                                  0xFF312682,
                                ).withValues(alpha: 0.82),
                              ),
                            ),
                          ),
                          Center(
                            child: SizedBox(
                              width: 140,
                              height: 140,
                              child: Image.asset(
                                'assets/images/logo.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 36),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 28,
                          horizontal: 18,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.07),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.5),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Customer Login',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF3F2B7B),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Enter your mobile number to continue',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 20),
                            _buildPhoneInput(),
                            if (_errorMessage != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _sendOTP,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryPurple,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  elevation: 3,
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2.5,
                                        ),
                                      )
                                    : const Text(
                                        'CONTINUE',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
