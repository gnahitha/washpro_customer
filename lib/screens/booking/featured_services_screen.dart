import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/booking_storage.dart';
import '../../utils/activity_tracker.dart';
import 'residential_screen.dart';
import 'mall_booking_screen.dart';
import 'mobile_location_screen.dart';

class FeaturedServicesScreen extends StatefulWidget {
  const FeaturedServicesScreen({super.key});

  @override
  State<FeaturedServicesScreen> createState() => _FeaturedServicesScreenState();
}

class _FeaturedServicesScreenState extends State<FeaturedServicesScreen> {
  int selectedIndex = -1;
  bool _isLoading = false;
  List<dynamic> _malls = [];
  List<dynamic> _pricing = []; // ignore: unused_field
  Map<String, dynamic>? _selectedVehicle; // ignore: unused_field
  String _vehicleDisplay = '';

  bool get _canProceed => selectedIndex != -1 && !_isLoading;

  final List<Map<String, String>> services = [
    {"name": "Residential", "image": "assets/images/home.png"},
    {"name": "Malls", "image": "assets/images/mall.png"},
    {"name": "Mobile", "image": "assets/images/mobile.png"},
  ];

  @override
  void initState() {
    super.initState();
    activityTracker.enterScreen('BookingServices', path: '/bookingServices');
    _loadSelectedVehicle();
    _loadMallsAndPricing();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadSelectedVehicle() async {
    final vehicle = await BookingStorage.getSelectedVehicle();
    if (vehicle != null && mounted) {
      setState(() {
        _selectedVehicle = vehicle;
        final brandName = vehicle['brandName'] ?? '';
        final vehicleName = vehicle['vehicleName'] ?? '';
        _vehicleDisplay = '$brandName $vehicleName'.trim();
        if (_vehicleDisplay.isEmpty) {
          _vehicleDisplay = vehicle['registration_no'] ?? 'Vehicle';
        }
      });
    }
  }

  Future<void> _loadMallsAndPricing() async {
    setState(() => _isLoading = true);

    try {
      final mallsRes = await ApiService.get('customer/malls/', context);
      final pricingRes = await ApiService.get('customer/pricing/', context);

      if (mallsRes.statusCode == 200) {
        final body = json.decode(mallsRes.body);
        setState(() => _malls = body['data'] ?? []);
      }

      if (pricingRes.statusCode == 200) {
        final body = json.decode(pricingRes.body);
        setState(() => _pricing = body['data'] ?? []);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Failed to load service information. Please try again.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.chevron_left,
                                color: Colors.white,
                                size: 20,
                              ),
                              Text(
                                'Back',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Featured Services',
                          style: TextStyle(fontSize: 18, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  // Vehicle indicator
                  if (_vehicleDisplay.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.directions_car,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _vehicleDisplay,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 25, left: 20, right: 20),
                child: ListView(
                  children: [
                    for (int i = 0; i < services.length; i++)
                      GestureDetector(
                        onTap: () => setState(() => selectedIndex = i),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 20,
                          ),
                          decoration: BoxDecoration(
                            color: selectedIndex == i
                                ? const Color(0xFFD8E1FF)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selectedIndex == i
                                  ? const Color(0xFF3D5AFE)
                                  : Colors.grey.shade300,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 3,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Image.asset(
                                    services[i]['image']!,
                                    height: 50,
                                    width: 50,
                                    fit: BoxFit.contain,
                                  ),
                                  const SizedBox(width: 16),
                                  Text(
                                    services[i]['name']!,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      color: Colors.black,
                                    ),
                                  ),
                                ],
                              ),
                              Icon(
                                selectedIndex == i
                                    ? Icons.check_circle
                                    : Icons.circle_outlined,
                                color: selectedIndex == i
                                    ? const Color(0xFF3D5AFE)
                                    : Colors.grey,
                                size: 28,
                              ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 8),

                    // Offer banner
                    Container(
                      width: double.infinity,
                      height: 48,
                      decoration: BoxDecoration(
                        image: const DecorationImage(
                          image: AssetImage('assets/images/vehiclecard.png'),
                          fit: BoxFit.cover,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),

                    const SizedBox(height: 170),

                    // Next Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _canProceed
                            ? () {
                                if (selectedIndex == 0) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const ResidentialScreen(),
                                    ),
                                  );
                                } else if (selectedIndex == 1) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          MallBookingScreen(malls: _malls),
                                    ),
                                  );
                                } else if (selectedIndex == 2) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const MobileLocationScreen(),
                                    ),
                                  );
                                }
                              }
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF312F67),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey.shade300,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Next',
                                style: TextStyle(fontSize: 16),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
