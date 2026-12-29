import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/app_storage.dart';
import '../../utils/booking_storage.dart';
import '../../utils/config_sse_client.dart';
import '../../utils/live_sse_client.dart';
import '../../utils/location_helper.dart';
import '../../utils/activity_tracker.dart';
import '../../providers/notification_provider.dart';
import '../../widgets/customer_payment_modal.dart';
import '../../env.dart';
import '../booking/featured_services_screen.dart';
import '../booking/residential_screen.dart';
import '../booking/mall_booking_screen.dart';
import '../booking/mobile_location_screen.dart';
import '../vehicle/edit_vehicle_screen.dart';

enum _DashboardDateFilter { today, thisMonth }

class _DashboardCounters {
  final int total;
  final int pending;
  final int completed;

  const _DashboardCounters({
    required this.total,
    required this.pending,
    required this.completed,
  });

  static const _DashboardCounters zero = _DashboardCounters(
    total: 0,
    pending: 0,
    completed: 0,
  );
}

class DashboardScreen extends StatefulWidget {
  final ValueChanged<String>? onOpenBookingsRequested;
  final ValueChanged<String>? onOpenJobsRequested;

  const DashboardScreen({
    super.key,
    this.onOpenBookingsRequested,
    this.onOpenJobsRequested,
  });

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  // User & vehicle data
  Map<String, dynamic>? _userData; // ignore: unused_field
  List<dynamic> _vehicles = [];
  Map<String, dynamic>? _selectedVehicle;
  List<dynamic>? _pendingPayments = [];
  List<dynamic> _allJobs = [];
  String _userName = '';
  String _location = 'Getting location...';
  String _dashboardMarqueeText = '';
  bool _isLoading = true;
  int _bookingCount = 0; // ignore: unused_field
  _DashboardDateFilter _bookingsDateFilter = _DashboardDateFilter.today;
  _DashboardDateFilter _residenceDateFilter = _DashboardDateFilter.today;
  _DashboardCounters _bookingsTodayMetrics = _DashboardCounters.zero;
  _DashboardCounters _bookingsMonthMetrics = _DashboardCounters.zero;
  _DashboardCounters _residenceTodayMetrics = _DashboardCounters.zero;
  _DashboardCounters _residenceMonthMetrics = _DashboardCounters.zero;
  Timer? _marqueeSyncTimer;
  Timer? _dashboardAutoRefreshTimer;
  ConfigSseClient? _configSseClient;
  LiveSseClient? _paymentsSseClient;
  StreamSubscription<Map<String, dynamic>>? _configStreamSubscription;
  StreamSubscription<dynamic>? _paymentsStreamSubscription;

  // GPS location data
  double? _currentLatitude;
  double? _currentLongitude;
  bool _usingGPSLocation = false; // ignore: unused_field

  // Colors
  static const Color _darkBlue = Color(0xFF1A237E);
  static const Color _midBlue = Color(0xFF283593); // ignore: unused_field
  static const Color _accentBlue = Color(0xFF3949AB);
  static const Color _lightBlue = Color(0xFF5C6BC0); // ignore: unused_field
  static const Color _panelBg = Color(0xFFF0F3FA);
  static const Color _deepNavy = Color(0xFF171A3A);
  static const Color _inkText = Color(0xFF21253B);
  static const Color _mutedText = Color(0xFF6A7296);

  void reloadDashboard() {
    if (mounted) {
      _loadDashboardData();
    }
  }

  @override
  void initState() {
    super.initState();
    _pendingPayments = [];
    activityTracker.enterScreen('Dashboard', path: '/dashboard');
    _loadDashboardData();
    unawaited(_startRealtimeMarqueeSync());
    unawaited(_startRealtimePaymentSync());
    _dashboardAutoRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        _loadDashboardData();
      }
    });
  }

  @override
  void dispose() {
    _dashboardAutoRefreshTimer?.cancel();
    _paymentsStreamSubscription?.cancel();
    _paymentsSseClient?.dispose();
    _marqueeSyncTimer?.cancel();
    _configStreamSubscription?.cancel();
    _configSseClient?.dispose();
    super.dispose();
  }

  Future<void> _startRealtimePaymentSync() async {
    if (!kIsWeb) return;
    try {
      final token = await AppStorage.getString('token');
      if (token == null || token.isEmpty) return;

      _paymentsSseClient?.dispose();
      _paymentsSseClient = createLiveSseClient();
      await _paymentsStreamSubscription?.cancel();
      _paymentsStreamSubscription = _paymentsSseClient!
          .connect(
            url: '${apiBaseUrl}customer/payments/stream',
            token: token,
            eventNames: const ['payment-change', 'job-change', 'booking-change'],
          )
          .listen(
            (_) {
              if (mounted) {
                _loadDashboardData();
              }
            },
            onError: (_) {},
          );
    } catch (e) {
      debugPrint('Realtime payment sync error: $e');
    }
  }

  Future<void> _startRealtimeMarqueeSync() async {
    if (!kIsWeb) {
      _startMarqueeSync();
      return;
    }

    final token = await AppStorage.getString('token');
    if (token == null || token.isEmpty) {
      _startMarqueeSync();
      return;
    }

    _configSseClient?.dispose();
    _configSseClient = createConfigSseClient();

    await _configStreamSubscription?.cancel();
    _configStreamSubscription = _configSseClient!
        .connect(
          url: '${apiBaseUrl}customer/configurations/stream',
          token: token,
        )
        .listen(
          (payload) {
            final data = payload['data'] is Map
                ? Map<String, dynamic>.from(payload['data'])
                : payload;
            final marqueeText = _safeText(data['dashboardMarqueeText']);

            if (!mounted || _dashboardMarqueeText == marqueeText) return;

            setState(() {
              _dashboardMarqueeText = marqueeText;
            });
          },
          onError: (_) {
            if (_marqueeSyncTimer == null) {
              _startMarqueeSync();
            }
          },
        );
  }

  void _startMarqueeSync() {
    _marqueeSyncTimer?.cancel();
    _marqueeSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      unawaited(_syncDashboardMarquee());
    });
  }

  Future<void> _syncDashboardMarquee() async {
    try {
      // Pass null context to avoid ancestor lookup issues from timer callbacks.
      final response = await ApiService.get('customer/configurations', null);
      if (response.statusCode != 200) return;

      final configData = jsonDecode(response.body);
      final marqueeText = (configData['data']?['dashboardMarqueeText'] ?? '')
          .toString()
          .trim();

      if (!mounted) return;
      if (_dashboardMarqueeText == marqueeText) return;

      setState(() {
        _dashboardMarqueeText = marqueeText;
      });
    } catch (_) {
      // Silent polling failures are acceptable; next poll will retry.
    }
  }

  /// Get current location (permission already requested at splash)
  Future<void> _requestLocationAndLoadData() async {
    // Kick location load in background so UI doesn't wait.
    unawaited(_loadLocationInBackground());

    // Load dashboard data immediately.
    await _loadDashboardData();
  }

  Future<void> _loadLocationInBackground() async {
    // Check if we have cached location first
    final cachedAddress = await AppStorage.getString('cached_location_address');
    final cachedLat = await AppStorage.getString('cached_location_lat');
    final cachedLng = await AppStorage.getString('cached_location_lng');

    if (cachedAddress != null && cachedLat != null && cachedLng != null) {
      if (!mounted) return;
      setState(() {
        _currentLatitude = double.tryParse(cachedLat);
        _currentLongitude = double.tryParse(cachedLng);
        _location = cachedAddress;
        _usingGPSLocation = true;
      });
      debugPrint('Using cached location: $_location');
      return;
    }

    try {
      final locationData = await LocationHelper.getCurrentLocationAddress();
      if (locationData != null && mounted) {
        setState(() {
          _currentLatitude = locationData['latitude'];
          _currentLongitude = locationData['longitude'];
          _location = locationData['address'] ?? 'Current Location';
          _usingGPSLocation = true;
        });

        // Cache writes in background, don't block UI.
        unawaited(AppStorage.setString('cached_location_address', _location));
        unawaited(
          AppStorage.setString(
            'cached_location_lat',
            _currentLatitude.toString(),
          ),
        );
        unawaited(
          AppStorage.setString(
            'cached_location_lng',
            _currentLongitude.toString(),
          ),
        );

        debugPrint('Using GPS location: $_location');
      }
    } catch (e) {
      debugPrint('Location fetch failed: $e');
    }
  }

  Future<void> _loadDashboardData() async {
    try {
      // Fetch key dashboard APIs in parallel for faster startup.
      final responses = await Future.wait([
        _safeApiGet('customer/auth/me'),
        _safeApiGet('customer/vehicles/'),
        _safeApiGet('customer/configurations'),
        _safeApiGet('customer/bookings/?pageNo=0&pageSize=200'),
        _safeApiGet('customer/jobs/?pageNo=0&pageSize=200'),
        _safeApiGet('customer/payments/?status=pending&pageNo=0&pageSize=5'),
      ]);
      final meResponse = responses[0];
      final vehicleResponse = responses[1];
      final configurationResponse = responses[2];
      final bookingsResponse = responses[3];
      final jobsResponse = responses[4];
      final paymentsResponse = responses[5];

      if (!mounted) return;

      if (meResponse != null && meResponse.statusCode == 200) {
        final meData = jsonDecode(meResponse.body);
        final data = meData['data'];

        if (mounted) {
          setState(() {
            _userData = data;
            _userName = '${data['firstName'] ?? ''} ${data['lastName'] ?? ''}'
                .trim();
            // GPS location only - ignore backend building/location data
            _bookingCount = data['bookingCount'] ?? data['bookings'] ?? 0;
          });
        }

        // Save user data locally in background
        unawaited(AppStorage.setString('user', jsonEncode(data)));
        unawaited(AppStorage.setString('user_name', _userName));
      }

      if (vehicleResponse != null && vehicleResponse.statusCode == 200) {
        final vehicleData = jsonDecode(vehicleResponse.body);
        final vehicleList = vehicleData['data'] ?? [];
        // Filter out inactive or empty/incomplete vehicles.
        final validVehicles = (vehicleList as List).where((v) {
          final status = num.tryParse((v['status'] ?? '1').toString()) ?? 1;
          if (status != 1) return false;

          final hasName = _hasText(v['vehicleName']);
          final hasBrand = _hasText(v['brandName']);
          final hasRegNo = _hasText(v['registration_no']);
          final hasModel = _hasText(v['modelName']);
          return hasName || hasBrand || hasRegNo || hasModel;
        }).toList();
        if (mounted) {
          setState(() {
            _vehicles = validVehicles;
            final selectedId = _selectedVehicle?['_id'];
            if (selectedId != null) {
              final stillExists = _vehicles.any((v) => v['_id'] == selectedId);
              if (!stillExists) {
                _selectedVehicle = null;
              }
            }

            if (_vehicles.isNotEmpty && _selectedVehicle == null) {
              _selectedVehicle = _vehicles[0];
              BookingStorage.setSelectedVehicle(_vehicles[0]);
            }
          });
        }
      }

      if (configurationResponse != null &&
          configurationResponse.statusCode == 200) {
        final configData = jsonDecode(configurationResponse.body);
        final marqueeText = (configData['data']?['dashboardMarqueeText'] ?? '')
            .toString()
            .trim();
        if (mounted && _dashboardMarqueeText != marqueeText) {
          setState(() {
            _dashboardMarqueeText = marqueeText;
          });
        }
      }

      if (bookingsResponse != null && bookingsResponse.statusCode == 200) {
        final bookingData = jsonDecode(bookingsResponse.body);
        final bookings = _extractItemsFromPayload(bookingData);

        final todayMetrics = _buildBookingMetrics(
          bookings,
          filter: _DashboardDateFilter.today,
        );
        final monthMetrics = _buildBookingMetrics(
          bookings,
          filter: _DashboardDateFilter.thisMonth,
        );

        if (mounted) {
          setState(() {
            _bookingsTodayMetrics = todayMetrics;
            _bookingsMonthMetrics = monthMetrics;
          });
        }
      }

      if (jobsResponse != null && jobsResponse.statusCode == 200) {
        final jobsData = jsonDecode(jobsResponse.body);
        final jobs = _extractItemsFromPayload(jobsData);
        final totalFromApi = _extractTotalCount(jobsData, jobs.length);

        var todayMetrics = _buildResidenceJobMetrics(
          jobs,
          filter: _DashboardDateFilter.today,
        );
        var monthMetrics = _buildResidenceJobMetrics(
          jobs,
          filter: _DashboardDateFilter.thisMonth,
        );

        // Fallback to all jobs if service-type inference hides residence rows.
        if (todayMetrics.total == 0 &&
            monthMetrics.total == 0 &&
            jobs.isNotEmpty) {
          todayMetrics = _buildResidenceJobMetrics(
            jobs,
            filter: _DashboardDateFilter.today,
            residenceOnly: false,
          );
          monthMetrics = _buildResidenceJobMetrics(
            jobs,
            filter: _DashboardDateFilter.thisMonth,
            residenceOnly: false,
          );
        }

        // Last fallback: aggregate totals when date fields are missing.
        if (todayMetrics.total == 0 &&
            monthMetrics.total == 0 &&
            totalFromApi > 0) {
          final aggregate = _buildAggregateMetrics(jobs, residenceOnly: false);
          todayMetrics = aggregate;
          monthMetrics = aggregate;
        }

        if (mounted) {
          setState(() {
            _allJobs = jobs;
            _residenceTodayMetrics = todayMetrics;
            _residenceMonthMetrics = monthMetrics;
          });
        }
      }

      if (paymentsResponse != null && paymentsResponse.statusCode == 200) {
        final paymentPayload = jsonDecode(paymentsResponse.body);
        final list = _extractItemsFromPayload(paymentPayload);

        final completedJobIds = _allJobs
            .where((j) => (j is Map) && (j['status'] ?? '').toString().toLowerCase() == 'completed')
            .map((j) => (j['_id'] ?? j['id'])?.toString())
            .whereType<String>()
            .toSet();

        final completedRegNos = _allJobs
            .where((j) => (j is Map) && (j['status'] ?? '').toString().toLowerCase() == 'completed')
            .map((j) => _safeExtractRegistrationNo(j).toUpperCase())
            .where((r) => r.isNotEmpty)
            .toSet();

        final activePending = list.where((p) {
          if (p is! Map) return false;

          final balance = p['balance'];
          final numBalance = balance is num
              ? balance.toDouble()
              : (double.tryParse(balance?.toString() ?? '') ?? 0.0);
          if (balance != null && numBalance <= 0) return false;

          final status = (p['status'] ?? '').toString().toLowerCase();
          final settled = (p['settled'] ?? '').toString().toLowerCase();
          if (status == 'completed' || status == 'settled' || status == 'success') return false;
          if (settled == 'completed' || settled == 'settled' || settled == 'success') return false;

          final total = (p['total_amount'] ?? p['amount_charged'] ?? 0);
          final paid = (p['amount_paid'] ?? 0);
          final numTotal = total is num ? total.toDouble() : (double.tryParse(total.toString()) ?? 0.0);
          final numPaid = paid is num ? paid.toDouble() : (double.tryParse(paid.toString()) ?? 0.0);
          if (numTotal > 0 && numPaid >= numTotal) return false;

          // Check if associated job is completed
          final pJobId = (p['job'] is Map ? p['job']['_id'] : p['job'])?.toString();
          if (pJobId != null && completedJobIds.contains(pJobId)) return false;

          final pRegNo = _safeExtractRegistrationNo(p).toUpperCase();
          if (pRegNo.isNotEmpty && completedRegNos.contains(pRegNo)) return false;

          return true;
        }).toList();

        if (mounted) {
          setState(() {
            _pendingPayments = activePending;
          });
        }
      }
    } catch (e) {
      debugPrint('Dashboard load error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<dynamic> _safeApiGet(String endpoint) async {
    try {
      return await ApiService.get(endpoint, context);
    } catch (e) {
      debugPrint('Dashboard API error for $endpoint: $e');
      return null;
    }
  }

  String _safeExtractRegistrationNo(dynamic entity) {
    if (entity == null || entity is! Map) return '';
    final vehicle = entity['vehicle'];
    if (vehicle is Map) {
      final reg = vehicle['registration_no'] ??
          vehicle['registrationNumber'] ??
          vehicle['vehicle_no'];
      if (reg != null && reg.toString().trim().isNotEmpty) {
        return reg.toString().trim();
      }
    } else if (vehicle is List && vehicle.isNotEmpty && vehicle.first is Map) {
      final reg = vehicle.first['registration_no'] ??
          vehicle.first['registrationNumber'] ??
          vehicle.first['vehicle_no'];
      if (reg != null && reg.toString().trim().isNotEmpty) {
        return reg.toString().trim();
      }
    }
    final direct = entity['registration_no'] ??
        entity['registrationNumber'] ??
        entity['vehicle_no'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString().trim();
    }
    return '';
  }

  List<dynamic> _extractItemsFromPayload(dynamic payload) {
    if (payload is! Map) return const [];

    final directData = payload['data'];
    if (directData is List) {
      return List<dynamic>.from(directData);
    }

    if (directData is Map) {
      for (final key in const ['docs', 'items', 'results', 'rows', 'data']) {
        final nested = directData[key];
        if (nested is List) {
          return List<dynamic>.from(nested);
        }
      }
    }

    for (final key in const ['docs', 'items', 'results', 'rows']) {
      final topLevel = payload[key];
      if (topLevel is List) {
        return List<dynamic>.from(topLevel);
      }
    }

    return const [];
  }

  int _extractTotalCount(dynamic payload, int fallbackLength) {
    if (payload is! Map) return fallbackLength;

    final candidates = <dynamic>[
      payload['total'],
      payload['totalCount'],
      payload['count'],
      payload['meta'] is Map ? payload['meta']['total'] : null,
      payload['data'] is Map ? payload['data']['total'] : null,
    ];

    for (final candidate in candidates) {
      final parsed = int.tryParse((candidate ?? '').toString());
      if (parsed != null && parsed >= 0) {
        return parsed;
      }
    }

    return fallbackLength;
  }

  Future<void> _openServiceType(String serviceType) async {
    activityTracker.trackButtonClick(
      'Select Service Type - $serviceType',
      screen: 'Dashboard',
    );

    if (_selectedVehicle == null || _vehicles.isEmpty) {
      _showVehicleRequiredDialog();
      return;
    }

    await BookingStorage.setSelectedVehicle(_selectedVehicle!);
    if (!mounted) return;

    if (serviceType == 'residential') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ResidentialScreen()),
      );
      return;
    }

    if (serviceType == 'mall') {
      try {
        final mallsRes = await ApiService.get('customer/malls/', context);
        if (!mounted) return;

        if (mallsRes.statusCode == 200) {
          final body = jsonDecode(mallsRes.body);
          final malls = body['data'] ?? [];
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => MallBookingScreen(malls: malls)),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unable to load malls right now.')),
          );
        }
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to load malls right now.')),
        );
      }
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const MobileLocationScreen()),
    );
  }

  Widget _buildLocationTypeCard({
    required String title,
    required String imageAsset,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFD9D9D9)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Image.asset(
              imageAsset,
              width: 56,
              height: 56,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                Icons.local_car_wash_outlined,
                size: 34,
                color: _accentBlue.withOpacity(0.35),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: Colors.black,
                ),
              ),
            ),
            const Icon(
              Icons.circle_outlined,
              color: Color(0xFF9E9E9E),
              size: 30,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _pendingPayments ??= [];
    return RichScaffold(
      backgroundColor: _panelBg,
      body: Column(
        children: [
          if (_isLoading)
            const LinearProgressIndicator(
              minHeight: 2,
              color: _darkBlue,
              backgroundColor: Color(0xFFE9ECF5),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadDashboardData,
              color: _darkBlue,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollUpdateNotification) {
                    final max = notification.metrics.maxScrollExtent;
                    if (max > 0) {
                      activityTracker.trackScroll(
                        'Dashboard',
                        notification.metrics.pixels / max,
                      );
                    }
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    children: [
                      _buildHeader(),
                      _buildPendingPaymentsAlert(),
                      _buildServiceGrid(),
                      _buildBookingsInsightsSection(),
                      _buildResidenceJobsInsightsSection(),
                      Container(height: 122, color: _panelBg),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _headerGradient() {
    return const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF1A237E),
          Color(0xFF283593),
          Color(0xFF3949AB),
          Color(0xFF5C6BC0),
        ],
      ),
    );
  }

  /// ─────────────────────────────────────────────
  /// HEADER: Location, Vehicle selector, Greeting
  /// ─────────────────────────────────────────────
  Future<void> _openNotifications() async {
    if (!mounted) return;
    await Navigator.pushNamed(context, '/notifications');
    if (!mounted) return;
    Provider.of<NotificationProvider>(context, listen: false).fetchCount();
  }

  Widget _buildHeader() {
    final vehicleTitle = _selectedVehicle != null
        ? (_selectedVehicle!['vehicleName'] ??
              _selectedVehicle!['registration_no'] ??
              'My Car')
        : 'Add Vehicle';

    return Container(
      width: double.infinity,
      decoration: _headerGradient(),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned(
              top: -80,
              right: -30,
              child: IgnorePointer(
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -110,
              left: -70,
              child: IgnorePointer(
                child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.workspace_premium_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Wash Pro Care',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap: _showVehiclePicker,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.50),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    vehicleTitle.toString(),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.directions_car_filled_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Consumer<NotificationProvider>(
                        builder: (context, notificationProvider, child) {
                          final count = notificationProvider.count;
                          return GestureDetector(
                            onTap: _openNotifications,
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: _darkBlue.withValues(alpha: 0.22),
                                    blurRadius: 14,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  const Center(
                                    child: Icon(
                                      Icons.notifications_none_rounded,
                                      color: _darkBlue,
                                      size: 23,
                                    ),
                                  ),
                                  if (count > 0)
                                    Positioned(
                                      right: -4,
                                      top: -4,
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minWidth: 18,
                                          minHeight: 18,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE94B5E),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Text(
                                          count > 99 ? '99+' : '$count',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            height: 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _hasText(_userName) ? 'Hello, $_userName!' : 'Welcome!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      height: 1.02,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Pick your wash style, confirm in seconds, and let Wash Pro do the rest.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFDEE5FF),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildDashboardMarquee(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardMarquee() {
    final text = _hasText(_dashboardMarqueeText)
        ? _safeText(_dashboardMarqueeText)
        : 'Express slots open now • Book residential, malls, or mobile in seconds • Premium wash care delivered to your location';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.09),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: Colors.white,
              size: 15,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _DashboardMarqueeText(
              text: text,
              style: const TextStyle(
                color: Color(0xFFF2F5FF),
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.15,
              ),
              duration: const Duration(seconds: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingPaymentsAlert() {
    final list = _pendingPayments;
    if (list == null || list.isEmpty) return const SizedBox.shrink();

    final completedJobIds = _allJobs
        .where((j) => (j is Map) && (j['status'] ?? '').toString().toLowerCase() == 'completed')
        .map((j) => (j['_id'] ?? j['id'])?.toString())
        .whereType<String>()
        .toSet();

    final completedRegNos = _allJobs
        .where((j) => (j is Map) && (j['status'] ?? '').toString().toLowerCase() == 'completed')
        .map((j) => _safeExtractRegistrationNo(j).toUpperCase())
        .where((r) => r.isNotEmpty)
        .toSet();

    final validPayments = list
        .whereType<Map>()
        .map((p) => Map<String, dynamic>.from(p))
        .where((pMap) {
          final balance = pMap['balance'];
          final numBalance = balance is num
              ? balance.toDouble()
              : (double.tryParse(balance?.toString() ?? '') ?? 0.0);
          if (balance != null && numBalance <= 0) return false;

          final status = (pMap['status'] ?? '').toString().toLowerCase();
          final settled = (pMap['settled'] ?? '').toString().toLowerCase();
          if (status == 'completed' || status == 'settled' || status == 'success') return false;
          if (settled == 'completed' || settled == 'settled' || settled == 'success') return false;

          final total = (pMap['total_amount'] ?? pMap['amount_charged'] ?? 0);
          final paid = (pMap['amount_paid'] ?? 0);
          final numTotal = total is num ? total.toDouble() : (double.tryParse(total.toString()) ?? 0.0);
          final numPaid = paid is num ? paid.toDouble() : (double.tryParse(paid.toString()) ?? 0.0);
          if (numTotal > 0 && numPaid >= numTotal) return false;

          final pJobId = (pMap['job'] is Map ? pMap['job']['_id'] : pMap['job'])?.toString();
          if (pJobId != null && completedJobIds.contains(pJobId)) return false;

          final pRegNo = _safeExtractRegistrationNo(pMap).toUpperCase();
          if (pRegNo.isNotEmpty && completedRegNos.contains(pRegNo)) return false;

          return true;
        })
        .toList();

    if (validPayments.isEmpty) return const SizedBox.shrink();

    return Container(
      color: _panelBg,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: validPayments.map((pMap) {
          final extractedReg = _safeExtractRegistrationNo(pMap).toUpperCase();
          final regNo = extractedReg.isNotEmpty ? extractedReg : 'Vehicle';
          final amount = (pMap['balance'] ?? pMap['total_amount'] ?? 0);
          final numAmount = amount is num
              ? amount.toDouble()
              : (double.tryParse(amount.toString()) ?? 0.0);
          final preference = pMap['payment_preference']?.toString();
          final pId = (pMap['_id'] ?? pMap['id'] ?? '').toString();

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withOpacity(0.18),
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
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF59E0B),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.payments_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                regNo,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  color: Color(0xFF78350F),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD97706),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'PAYMENT PENDING',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            preference == 'cash'
                                ? 'Hand Cash selected • Keep ₹${numAmount.toStringAsFixed(0)} ready'
                                : (preference == 'razorpay' || preference == 'upi'
                                    ? 'Online payment pending verification'
                                    : 'Please choose your payment method'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF92400E),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '₹${numAmount.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF78350F),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          side: const BorderSide(
                            color: Color(0xFF059669),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                        ),
                        onPressed: () {
                          CustomerPaymentModal.show(
                            context: context,
                            paymentId: pId,
                            registrationNo: regNo,
                            amount: numAmount,
                            currentPreference: 'cash',
                            onPreferenceUpdated: () => _loadDashboardData(),
                          );
                        },
                        icon: const Icon(
                          Icons.handshake_outlined,
                          size: 16,
                          color: Color(0xFF059669),
                        ),
                        label: const Text(
                          'Hand Cash',
                          style: TextStyle(
                            color: Color(0xFF059669),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E3A8A),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                        ),
                        onPressed: () {
                          CustomerPaymentModal.show(
                            context: context,
                            paymentId: pId,
                            registrationNo: regNo,
                            amount: numAmount,
                            currentPreference: 'razorpay',
                            onPreferenceUpdated: () => _loadDashboardData(),
                          );
                        },
                        icon: const Icon(Icons.payment_rounded, size: 16),
                        label: const Text(
                          'Pay Online',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  /// ────────────────────────────────
  /// Service Cards Grid (2-column)
  /// ────────────────────────────────
  Widget _buildServiceGrid() {
    return Container(
      color: _panelBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose Your Wash Mode',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _inkText,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Designed for towers, malls, and on-the-go bookings.',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: _mutedText,
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final bool stackOneByOne = constraints.maxWidth < 700;

                final residentialCard = _buildServiceCard(
                  title: 'Residential',
                  subtitle: 'Apartment towers, compounds and villas',
                  etaLabel: 'Avg. 45 min arrival',
                  icon: Icons.home_work_outlined,
                  imageAsset: 'assets/images/home.png',
                  buttonText: 'Book Now',
                  accentColor: const Color(0xFF4E5FD9),
                  gradientColors: const [Color(0xFFFFFFFF), Color(0xFFEFF3FF)],
                  isWide: stackOneByOne,
                  onTap: () => _openServiceType('residential'),
                );

                final mallsCard = _buildServiceCard(
                  title: 'Spot Wash',
                  subtitle: 'Spot wash at mall & dedicated bays',
                  etaLabel: 'Peak slot: Evening',
                  icon: Icons.local_car_wash_outlined,
                  imageAsset: 'assets/images/mall.png',
                  buttonText: 'Book Now',
                  accentColor: const Color(0xFF5D65EA),
                  gradientColors: const [Color(0xFFFFFFFF), Color(0xFFF2F3FF)],
                  isWide: stackOneByOne,
                  onTap: () => _openServiceType('mall'),
                );

                final mobileCard = _buildServiceCard(
                  title: 'Mobile',
                  subtitle: 'Doorstep cleaning team at your exact pin',
                  etaLabel: 'Most flexible schedule',
                  icon: Icons.local_shipping_outlined,
                  imageAsset: 'assets/images/mobile.png',
                  buttonText: 'Book Now',
                  accentColor: const Color(0xFF1F2C8B),
                  gradientColors: const [Color(0xFFFFFFFF), Color(0xFFEFF4FF)],
                  isWide: true,
                  onTap: () => _openServiceType('mobile'),
                );

                if (stackOneByOne) {
                  return Column(
                    children: [
                      SizedBox(width: double.infinity, child: residentialCard),
                      const SizedBox(height: 12),
                      SizedBox(width: double.infinity, child: mallsCard),
                      const SizedBox(height: 12),
                      SizedBox(width: double.infinity, child: mobileCard),
                    ],
                  );
                }

                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: residentialCard),
                        const SizedBox(width: 12),
                        Expanded(child: mallsCard),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: mobileCard),
                  ],
                );
              },
            ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingsInsightsSection() {
    final activeMetrics = _bookingsDateFilter == _DashboardDateFilter.today
        ? _bookingsTodayMetrics
        : _bookingsMonthMetrics;
    final activeScopeText = _bookingsDateFilter == _DashboardDateFilter.today
        ? 'Showing today'
        : 'Showing this month';

    return Container(
      color: _panelBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFFFFF), Color(0xFFF2F6FF), Color(0xFFE9EEFF)],
            ),
            border: Border.all(color: const Color(0xFFD6E0FF)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2A3FA8).withValues(alpha: 0.11),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'My Bookings',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: _inkText,
                  letterSpacing: -0.25,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'View and manage your wash bookings.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _mutedText,
                ),
              ),
              const SizedBox(height: 12),
              _buildDateScopeBoxes(
                selected: _bookingsDateFilter,
                todayCount: _bookingsTodayMetrics.total,
                monthCount: _bookingsMonthMetrics.total,
                unitLabel: 'bookings',
                darkSurface: false,
                onChanged: (value) {
                  if (_bookingsDateFilter == value) return;
                  setState(() => _bookingsDateFilter = value);
                },
              ),
              const SizedBox(height: 10),
              Text(
                activeScopeText,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _mutedText,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildInfoMetricCard(
                      label: 'Total',
                      value: '${activeMetrics.total}',
                      icon: Icons.calendar_month_rounded,
                      accent: const Color(0xFF4D63E6),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildInfoMetricCard(
                      label: 'Pending',
                      value: '${activeMetrics.pending}',
                      icon: Icons.pending_actions_rounded,
                      accent: const Color(0xFFFF9800),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildInfoMetricCard(
                      label: 'Completed',
                      value: '${activeMetrics.completed}',
                      icon: Icons.task_alt_rounded,
                      accent: const Color(0xFF2BB673),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      final selected = _dashboardDateFilterValue(
                        _bookingsDateFilter,
                      );

                      final inShellHandler = widget.onOpenBookingsRequested;
                      if (inShellHandler != null) {
                        inShellHandler(selected);
                        return;
                      }

                      Navigator.pushNamed(
                        context,
                        '/scheduleJobs',
                        arguments: {'dateFilter': selected},
                      );
                    },
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF314BD8), Color(0xFF5A6EF0)],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: const Color(
                            0xFF2D45CB,
                          ).withValues(alpha: 0.30),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFF314BD8,
                            ).withValues(alpha: 0.30),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View All Bookings',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 17,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResidenceJobsInsightsSection() {
    final activeMetrics = _residenceDateFilter == _DashboardDateFilter.today
        ? _residenceTodayMetrics
        : _residenceMonthMetrics;
    final activeScopeText = _residenceDateFilter == _DashboardDateFilter.today
        ? 'Recurring washes linked to your residence • Today'
        : 'Recurring washes linked to your residence • This Month';

    return Container(
      color: _panelBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1A237E), Color(0xFF2C3E9B), Color(0xFF3F55BC)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'My Residence Services',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                activeScopeText,
                style: const TextStyle(
                  color: Color(0xFFD6DFFF),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 11),
              _buildDateScopeBoxes(
                selected: _residenceDateFilter,
                todayCount: _residenceTodayMetrics.total,
                monthCount: _residenceMonthMetrics.total,
                unitLabel: 'jobs',
                darkSurface: true,
                onChanged: (value) {
                  if (_residenceDateFilter == value) return;
                  setState(() => _residenceDateFilter = value);
                },
              ),
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: _buildStatusPill(
                      label: 'Pending',
                      value: '${activeMetrics.pending}',
                      color: const Color(0xFFFFB74D),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatusPill(
                      label: 'Completed',
                      value: '${activeMetrics.completed}',
                      color: const Color(0xFF5CE68B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatusPill(
                      label: 'Total',
                      value: '${activeMetrics.total}',
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    final selected = _dashboardDateFilterValue(
                      _residenceDateFilter,
                    );

                    final inShellHandler = widget.onOpenJobsRequested;
                    if (inShellHandler != null) {
                      inShellHandler(selected);
                      return;
                    }

                    Navigator.pushNamed(
                      context,
                      '/jobs',
                      arguments: {'dateFilter': selected},
                    );
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Ink(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View Residence Services',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ],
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

  Widget _buildDateScopeBoxes({
    required _DashboardDateFilter selected,
    required int todayCount,
    required int monthCount,
    required String unitLabel,
    required bool darkSurface,
    required ValueChanged<_DashboardDateFilter> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: _buildDateScopeBox(
            title: 'Today',
            subtitle: '$todayCount $unitLabel',
            icon: Icons.today_rounded,
            isSelected: selected == _DashboardDateFilter.today,
            darkSurface: darkSurface,
            onTap: () => onChanged(_DashboardDateFilter.today),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildDateScopeBox(
            title: 'This Month',
            subtitle: '$monthCount $unitLabel',
            icon: Icons.calendar_view_month_rounded,
            isSelected: selected == _DashboardDateFilter.thisMonth,
            darkSurface: darkSurface,
            onTap: () => onChanged(_DashboardDateFilter.thisMonth),
          ),
        ),
      ],
    );
  }

  Widget _buildDateScopeBox({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required bool darkSurface,
    required VoidCallback onTap,
  }) {
    final backgroundGradient = isSelected
        ? (darkSurface
              ? const [Color(0x5CFFFFFF), Color(0x42FFFFFF)]
              : const [Color(0xFF3550D7), Color(0xFF5973F0)])
        : (darkSurface
              ? const [Color(0x1EFFFFFF), Color(0x12FFFFFF)]
              : const [Color(0xFFFFFFFF), Color(0xFFF4F7FF)]);

    final borderColor = isSelected
        ? (darkSurface
              ? Colors.white.withValues(alpha: 0.44)
              : const Color(0xFF4C65E7))
        : (darkSurface
              ? Colors.white.withValues(alpha: 0.24)
              : const Color(0xFFD8E2FF));

    final titleColor = darkSurface
        ? Colors.white
        : (isSelected ? Colors.white : const Color(0xFF2F3F8F));
    final subtitleColor = darkSurface
        ? Colors.white.withValues(alpha: isSelected ? 0.95 : 0.78)
        : (isSelected ? const Color(0xFFE7ECFF) : const Color(0xFF7081B9));
    final iconColor = darkSurface
        ? Colors.white.withValues(alpha: isSelected ? 0.95 : 0.80)
        : (isSelected ? Colors.white : const Color(0xFF4A61DA));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: backgroundGradient,
            ),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: (darkSurface ? Colors.black : const Color(0xFF3550D7))
                    .withValues(alpha: isSelected ? 0.16 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 10.5,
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
    );
  }

  Widget _buildInfoMetricCard({
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 11, 10, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF0F4FF)],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.20)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 16),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: _mutedText,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withValues(alpha: 0.23)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFD6DEFF),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrustStrip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDDE5F5)),
        boxShadow: [
          BoxShadow(
            color: _deepNavy.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _TrustMetric(
              icon: Icons.verified_user_rounded,
              title: 'Verified Team',
              subtitle: 'Background checked',
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: _TrustMetric(
              icon: Icons.bolt_rounded,
              title: 'Fast Confirm',
              subtitle: 'Quick slot booking',
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: _TrustMetric(
              icon: Icons.support_agent_rounded,
              title: 'Live Support',
              subtitle: 'Always available',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C245B), Color(0xFF2A3A8A), Color(0xFF3352B0)],
        ),
        boxShadow: [
          BoxShadow(
            color: _deepNavy.withValues(alpha: 0.20),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Today\'s Quick Snapshot',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pick a service and lock your slot in under a minute.',
            style: TextStyle(
              color: Color(0xFFD5DCFF),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildInsightChip(
                  icon: Icons.calendar_month_rounded,
                  label: 'Ready Slots',
                  value: '18',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildInsightChip(
                  icon: Icons.timer_rounded,
                  label: 'Fastest ETA',
                  value: '30m',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildInsightChip(
                  icon: Icons.thumb_up_alt_rounded,
                  label: 'Top Rated',
                  value: '4.9',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInsightChip({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFD3DAFF),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  /// ────────────────────────────────
  /// Individual Service Card
  /// ────────────────────────────────
  Widget _buildServiceCard({
    required String title,
    required IconData icon,
    required String subtitle,
    required String etaLabel,
    required String buttonText,
    String? imageAsset,
    required Color accentColor,
    required List<Color> gradientColors,
    bool isWide = false,
    required VoidCallback onTap,
  }) {
    final double cardHeight = isWide ? 244 : 236;
    final double imageSize = isWide ? 82 : 74;
    final detailPoints = _serviceDetailPoints(title);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          height: cardHeight,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accentColor.withValues(alpha: 0.18)),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: 0.16),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              clipBehavior: Clip.antiAlias,
              children: [
                Positioned(
                  top: -28,
                  right: -18,
                  child: IgnorePointer(
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor.withValues(alpha: 0.09),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -35,
                  left: -14,
                  child: IgnorePointer(
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(icon, color: accentColor, size: 18),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: _inkText,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Icon(
                                Icons.arrow_outward_rounded,
                                color: accentColor.withValues(alpha: 0.85),
                                size: 18,
                              ),
                              const SizedBox(height: 4),
                              Container(
                                constraints: BoxConstraints(
                                  maxWidth: isWide ? 134 : 118,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: accentColor.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.bolt_rounded,
                                      size: 11,
                                      color: accentColor.withValues(
                                        alpha: 0.95,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    SizedBox(
                                      width: isWide ? 98 : 82,
                                      child: Text(
                                        etaLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.4,
                                          color: accentColor.withValues(
                                            alpha: 0.95,
                                          ),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _mutedText,
                            fontWeight: FontWeight.w600,
                            height: 1.30,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: detailPoints
                            .map<Widget>(
                              (point) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.09),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: accentColor.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Text(
                                  point,
                                  style: TextStyle(
                                    fontSize: 10.2,
                                    color: accentColor.withValues(alpha: 0.90),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 4),
                      const Spacer(),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  accentColor.withValues(alpha: 0.92),
                                  accentColor.withValues(alpha: 0.78),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: [
                                BoxShadow(
                                  color: accentColor.withValues(alpha: 0.25),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Text(
                                  buttonText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (imageAsset != null)
                            Image.asset(
                              imageAsset,
                              width: imageSize,
                              height: imageSize,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                icon,
                                size: imageSize * 0.66,
                                color: accentColor.withValues(alpha: 0.28),
                              ),
                            )
                          else
                            Icon(
                              icon,
                              size: imageSize * 0.66,
                              color: accentColor.withValues(alpha: 0.28),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<String> _serviceDetailPoints(String title) {
    final key = title.toLowerCase();

    if (key.contains('residential')) {
      return const ['Tower-ready', 'Villa compounds'];
    }

    if (key.contains('mall')) {
      return const ['Covered bays', 'Station friendly'];
    }

    return const ['Doorstep team', 'Live pin dispatch'];
  }

  /// ────────────────────────────────
  /// Full-width Service Card
  /// ────────────────────────────────
  Widget _buildWideServiceCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 120,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 14,
                      color: _accentBlue,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 16,
              top: 0,
              bottom: 0,
              child: Center(
                child: Icon(
                  icon,
                  size: 70,
                  color: _accentBlue.withOpacity(0.15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ─────────────────────────────────────────────
  /// Helper methods
  /// ─────────────────────────────────────────────
  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  String _safeText(dynamic value) {
    final text = (value ?? '').toString().trim();
    final normalized = text.toLowerCase();
    if (normalized == 'undefined' || normalized == 'null') return '';
    return text;
  }

  bool _hasText(dynamic value) {
    return _safeText(value).isNotEmpty;
  }

  String _dashboardDateFilterValue(_DashboardDateFilter filter) {
    return filter == _DashboardDateFilter.thisMonth ? 'thisMonth' : 'today';
  }

  _DashboardCounters _buildBookingMetrics(
    List<dynamic> bookings, {
    required _DashboardDateFilter filter,
  }) {
    int total = 0;
    int pending = 0;
    int completed = 0;

    for (final raw in bookings) {
      if (raw is! Map) continue;
      final booking = raw is Map<String, dynamic>
          ? raw
          : Map<String, dynamic>.from(raw);
      final date = _parseBookingDate(booking);

      if (!_matchesDashboardDateFilter(date, filter)) {
        continue;
      }

      total += 1;

      final status = _normalizeWorkflowStatus(booking['status']);
      if (status == 'completed') {
        completed += 1;
      } else if (status == 'pending') {
        pending += 1;
      }
    }

    return _DashboardCounters(
      total: total,
      pending: pending,
      completed: completed,
    );
  }

  _DashboardCounters _buildResidenceJobMetrics(
    List<dynamic> jobs, {
    required _DashboardDateFilter filter,
    bool residenceOnly = true,
  }) {
    int total = 0;
    int pending = 0;
    int completed = 0;

    for (final raw in jobs) {
      if (raw is! Map) continue;
      final job = raw is Map<String, dynamic>
          ? raw
          : Map<String, dynamic>.from(raw);

      if (residenceOnly && !_isResidenceJob(job)) continue;

      final date = _parseJobDate(job);
      if (!_matchesDashboardDateFilter(date, filter)) {
        continue;
      }

      total += 1;

      final status = _normalizeWorkflowStatus(job['status']);
      if (status == 'completed') {
        completed += 1;
      } else if (status == 'pending') {
        pending += 1;
      }
    }

    return _DashboardCounters(
      total: total,
      pending: pending,
      completed: completed,
    );
  }

  _DashboardCounters _buildAggregateMetrics(
    List<dynamic> records, {
    bool residenceOnly = false,
  }) {
    int total = 0;
    int pending = 0;
    int completed = 0;

    for (final raw in records) {
      if (raw is! Map) continue;
      final item = raw is Map<String, dynamic>
          ? raw
          : Map<String, dynamic>.from(raw);

      if (residenceOnly && !_isResidenceJob(item)) continue;

      total += 1;
      final status = _normalizeWorkflowStatus(item['status']);
      if (status == 'completed') {
        completed += 1;
      } else if (status == 'pending') {
        pending += 1;
      }
    }

    return _DashboardCounters(
      total: total,
      pending: pending,
      completed: completed,
    );
  }

  bool _matchesDashboardDateFilter(
    DateTime? date,
    _DashboardDateFilter filter,
  ) {
    if (date == null) return false;

    final now = DateTime.now();
    final targetDay = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);

    if (filter == _DashboardDateFilter.today) {
      return targetDay == today;
    }

    return date.year == now.year && date.month == now.month;
  }

  DateTime? _parseBookingDate(Map<String, dynamic> booking) {
    return _parseFirstDate([
      booking['date'],
      booking['start_date'],
      booking['bookingDate'],
      booking['scheduledAt'],
      booking['createdAt'],
      booking['updatedAt'],
    ]);
  }

  DateTime? _parseJobDate(Map<String, dynamic> job) {
    return _parseFirstDate([
      job['assignedDate'],
      job['scheduledAt'],
      job['startTime'],
      job['date'],
      job['createdAt'],
      job['updatedAt'],
    ]);
  }

  DateTime? _parseFirstDate(List<dynamic> candidates) {
    for (final raw in candidates) {
      if (raw is DateTime) {
        return raw.toLocal();
      }

      if (raw is num) {
        final value = raw.toInt();
        final millis = value > 1000000000000 ? value : value * 1000;
        try {
          return DateTime.fromMillisecondsSinceEpoch(
            millis,
            isUtc: true,
          ).toLocal();
        } catch (_) {
          // Ignore invalid timestamps.
        }
      }

      if (raw is Map) {
        final nested = raw['\$date'] ?? raw['date'] ?? raw['value'];
        if (nested != null) {
          final parsedNested = _parseFirstDate([nested]);
          if (parsedNested != null) {
            return parsedNested;
          }
        }
      }

      final text = _safeText(raw);
      if (text.isEmpty) continue;
      try {
        return DateTime.parse(text).toLocal();
      } catch (_) {
        final match = RegExp(
          r'^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})$',
        ).firstMatch(text);
        if (match != null) {
          final day = int.tryParse(match.group(1)!);
          final month = int.tryParse(match.group(2)!);
          var year = int.tryParse(match.group(3)!);

          if (day != null && month != null && year != null) {
            if (year < 100) {
              year += 2000;
            }
            try {
              return DateTime(year, month, day);
            } catch (_) {
              // Ignore impossible dates and continue.
            }
          }
        }
      }
    }
    return null;
  }

  String _normalizeWorkflowStatus(dynamic value) {
    final status = _safeText(value).toLowerCase();
    if (status.isEmpty) return 'pending';

    if (status == 'completed' || status == 'success' || status == 'done') {
      return 'completed';
    }

    if (status == 'rejected' || status == 'cancelled' || status == 'canceled') {
      return 'rejected';
    }

    return 'pending';
  }

  bool _isResidenceJob(Map<String, dynamic> job) {
    final serviceType = _safeText(job['service_type']).toLowerCase();
    if (serviceType.contains('residence')) {
      return true;
    }

    if (serviceType.contains('mall') ||
        serviceType.contains('mobile') ||
        serviceType.contains('onewash')) {
      return false;
    }

    final hasBuilding = _hasMeaningfulReference(job['building']);
    final hasMall = _hasMeaningfulReference(job['mall']);
    return hasBuilding && !hasMall;
  }

  bool _hasMeaningfulReference(dynamic value) {
    if (value == null) return false;

    if (value is Map) {
      if (value.isEmpty) return false;
      final id = _safeText(
        value['_id'] ??
            value['id'] ??
            value['name'] ??
            value['label'] ??
            value['value'],
      );
      return id.isNotEmpty;
    }

    if (value is Iterable) {
      return value.isNotEmpty;
    }

    return _safeText(value).isNotEmpty;
  }

  String _getCategoryLabel(Map<String, dynamic> vehicle) {
    final cat = (vehicle['category']?.toString() ?? '').toLowerCase();
    if (cat.contains('suv') ||
        cat.contains('xuv') ||
        cat.contains('muv') ||
        cat.contains('4x4') ||
        cat.contains('jeep')) {
      return 'SUV';
    }
    if (cat.contains('hatchback')) return 'HATCHBACK';
    return 'SEDAN';
  }

  Color _getCategoryColor(String label) {
    switch (label) {
      case 'SUV':
        return const Color(0xFFFF6B35);
      case 'HATCHBACK':
        return const Color(0xFF4CAF50);
      default:
        return const Color(0xFF1A237E);
    }
  }

  /// ─────────────────────────────────────────────
  /// VEHICLES SECTION: Vehicle cards with Edit/Book
  /// ─────────────────────────────────────────────
  Widget _buildVehiclesSection() {
    return Container(
      color: const Color(0xFFF0F2F5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'My Vehicles',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    await Navigator.pushNamed(context, '/choose-vehicle-type');
                    _loadDashboardData();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _darkBlue,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, color: Colors.white, size: 18),
                        SizedBox(width: 4),
                        Text(
                          'Add Vehicle',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            if (_vehicles.isEmpty) _buildEmptyState(),

            // Vehicle cards
            ..._vehicles.map((vehicle) => _buildVehicleCard(vehicle)),

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 50),
      child: Column(
        children: [
          Image.asset(
            'assets/images/addvehicle.png',
            width: 120,
            height: 120,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.directions_car_outlined,
              size: 80,
              color: Colors.grey.withOpacity(0.3),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No vehicles added yet',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF999999),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Add your first vehicle to get started',
            style: TextStyle(fontSize: 13, color: Color(0xFFBBBBBB)),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () async {
              await Navigator.pushNamed(context, '/choose-vehicle-type');
              _loadDashboardData();
            },
            icon: const Icon(Icons.add, size: 20),
            label: const Text('Add Vehicle'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _darkBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  /// ─────────────────────────────────────────────
  /// VEHICLE CARD: Image, Details, Edit/Book/Delete
  /// ─────────────────────────────────────────────
  Widget _buildVehicleCard(Map<String, dynamic> vehicle) {
    final modelImage = _getImageUrl(_safeText(vehicle['modelImage']));
    final vehicleName = _hasText(vehicle['vehicleName'])
        ? _safeText(vehicle['vehicleName'])
        : (_hasText(vehicle['registration_no'])
              ? _safeText(vehicle['registration_no'])
              : 'My Vehicle');
    final brandName = _safeText(vehicle['brandName']);
    final regNo = _safeText(vehicle['registration_no']);
    final categoryLabel = _getCategoryLabel(vehicle);
    final categoryColor = _getCategoryColor(categoryLabel);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Vehicle image
                Container(
                  width: 80,
                  height: 65,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F7FA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _hasText(modelImage)
                        ? Image.network(
                            modelImage,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.directions_car_rounded,
                              size: 40,
                              color: Color(0xFFBBBBBB),
                            ),
                          )
                        : const Icon(
                            Icons.directions_car_rounded,
                            size: 40,
                            color: Color(0xFFBBBBBB),
                          ),
                  ),
                ),
                const SizedBox(width: 14),

                // Vehicle details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              vehicleName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1A1A2E),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // Category badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: categoryColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: categoryColor.withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              categoryLabel,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: categoryColor,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_hasText(brandName)) ...[
                        const SizedBox(height: 3),
                        Text(
                          brandName,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF888888),
                          ),
                        ),
                      ],
                      if (_hasText(regNo)) ...[
                        const SizedBox(height: 3),
                        Text(
                          regNo,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF555555),
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Divider
          const Divider(height: 1, color: Color(0xFFEEEEEE)),

          // Action buttons: Edit | Book | Delete
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                // Edit button
                Expanded(
                  child: TextButton.icon(
                    onPressed: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => EditVehicleScreen(vehicle: vehicle),
                        ),
                      );
                      if (result == true) {
                        _loadDashboardData();
                      }
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text(
                      'Edit',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF666666),
                    ),
                  ),
                ),

                // Vertical separator
                Container(width: 1, height: 28, color: const Color(0xFFEEEEEE)),

                // Book button
                Expanded(
                  flex: 2,
                  child: TextButton.icon(
                    onPressed: () {
                      BookingStorage.setSelectedVehicle(vehicle);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const FeaturedServicesScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.local_car_wash, size: 18),
                    label: const Text(
                      'Book',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: TextButton.styleFrom(foregroundColor: _darkBlue),
                  ),
                ),

                // Vertical separator
                Container(width: 1, height: 28, color: const Color(0xFFEEEEEE)),

                // Delete button
                IconButton(
                  onPressed: () => _deleteVehicle(vehicle['_id']),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: Color(0xFFE53935),
                  ),
                  tooltip: 'Delete',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// ────────────────────────────────
  /// Location Picker (GPS ONLY - No Building Selection)
  /// ────────────────────────────────
  // ignore: unused_element
  void _showLocationPicker() async {
    // Refresh GPS location
    final locationData = await LocationHelper.getCurrentLocationAddress();

    if (locationData != null && mounted) {
      setState(() {
        _currentLatitude = locationData['latitude'];
        _currentLongitude = locationData['longitude'];
        _location = locationData['address'] ?? 'Current Location';
        _usingGPSLocation = true;
      });
    }
  }

  /// ────────────────────────────────
  /// Vehicle Required Dialog
  /// ────────────────────────────────
  void _showVehicleRequiredDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.directions_car, color: Color(0xFF1A237E), size: 28),
            SizedBox(width: 12),
            Text('Vehicle Required'),
          ],
        ),
        content: const Text(
          'Please add or select a vehicle before booking a service.',
          style: TextStyle(fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/choose-vehicle-type');
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add Vehicle'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1A237E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ────────────────────────────────
  /// Vehicle Picker Bottom Sheet
  /// ────────────────────────────────
  void _showVehiclePicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.55,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Select Vehicle',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A1A2E),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(sheetContext),
                        child: const Icon(
                          Icons.close,
                          color: Color(0xFF999999),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        Navigator.pushNamed(context, '/choose-vehicle-type');
                      },
                      icon: const Icon(Icons.add, size: 20),
                      label: const Text(
                        'Add New Vehicle',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _darkBlue,
                        side: const BorderSide(
                          color: Color(0xFF1A237E),
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                if (_vehicles.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'Saved Vehicles',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF999999),
                      ),
                    ),
                  ),

                const SizedBox(height: 8),

                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _vehicles.length,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemBuilder: (context, index) {
                      final vehicle = _vehicles[index];
                      final isSelected =
                          _selectedVehicle?['_id'] == vehicle['_id'];
                      final customVehicleName = _safeText(
                        vehicle['vehicleName'],
                      );
                      final regNo = _safeText(vehicle['registration_no']);
                      final vName = _hasText(regNo)
                          ? regNo.toUpperCase()
                          : (_hasText(customVehicleName)
                                ? customVehicleName
                                : 'My Vehicle');
                      final hasDistinctCustomName =
                          _hasText(customVehicleName) &&
                          customVehicleName.toLowerCase() !=
                              regNo.toLowerCase();
                      final brandName = _safeText(vehicle['brandName']);
                      final parkingNoPrimary = _safeText(vehicle['parking_no']);
                      final parkingNoFallback = _safeText(vehicle['parkingNo']);
                      final parkingNo = _hasText(parkingNoPrimary)
                          ? parkingNoPrimary
                          : parkingNoFallback;
                      final modelImage = _safeText(vehicle['modelImage']);

                      String imageUrl = _getImageUrl(modelImage);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFE8EAF6)
                              : const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(12),
                          border: isSelected
                              ? Border.all(
                                  color: const Color(0xFF1A237E),
                                  width: 1.5,
                                )
                              : null,
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          leading: SizedBox(
                            width: 50,
                            height: 40,
                            child: Icon(
                              vehicle['vehicle_type'] == '2wheeler'
                                  ? Icons.two_wheeler
                                  : Icons.directions_car,
                              color: isSelected
                                  ? const Color(0xFF1A237E)
                                  : Colors.grey,
                              size: 28,
                            ),
                          ),
                          title: Text(
                            vName,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: isSelected
                                  ? const Color(0xFF1A237E)
                                  : const Color(0xFF1A1A2E),
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasDistinctCustomName)
                                Text(
                                  customVehicleName,
                                  style: const TextStyle(
                                    color: Color(0xFF666666),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              if (_hasText(brandName))
                                Text(
                                  brandName,
                                  style: const TextStyle(
                                    color: Color(0xFF999999),
                                    fontSize: 12,
                                  ),
                                ),
                              Text(
                                _hasText(parkingNo)
                                    ? 'Parking: $parkingNo'
                                    : 'Parking: Not set',
                                style: const TextStyle(
                                  color: Color(0xFF4A4A4A),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isSelected)
                                const Icon(
                                  Icons.check_circle,
                                  color: Color(0xFF29C3FC),
                                  size: 22,
                                ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () async {
                                  Navigator.pop(sheetContext);
                                  final result = await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          EditVehicleScreen(vehicle: vehicle),
                                    ),
                                  );
                                  if (result == true) {
                                    _loadDashboardData();
                                  }
                                },
                                child: const Icon(
                                  Icons.edit_outlined,
                                  color: Color(0xFF1A237E),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _deleteVehicle(vehicle['_id']);
                                },
                                child: const Icon(
                                  Icons.delete_outline,
                                  color: Color(0xFFE53935),
                                  size: 22,
                                ),
                              ),
                            ],
                          ),
                          onTap: () {
                            setState(() => _selectedVehicle = vehicle);
                            BookingStorage.setSelectedVehicle(vehicle);
                            Navigator.pop(sheetContext);
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// ────────────────────────────────
  /// Delete Vehicle
  /// ────────────────────────────────
  Future<void> _deleteVehicle(String? vehicleId) async {
    if (vehicleId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Vehicle'),
        content: const Text('Are you sure you want to delete this vehicle?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final res = await ApiService.delete(
        'customer/vehicles/$vehicleId',
        context,
      );
      if (res.statusCode == 200) {
        setState(() {
          _vehicles.removeWhere((v) => v['_id'] == vehicleId);
          if (_selectedVehicle?['_id'] == vehicleId) {
            _selectedVehicle = _vehicles.isNotEmpty ? _vehicles[0] : null;
            if (_selectedVehicle != null) {
              BookingStorage.setSelectedVehicle(_selectedVehicle!);
            }
          }
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Vehicle deleted'),
              backgroundColor: Color(0xFF4CAF50),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Delete vehicle error: $e');
    }
  }
}

class _TrustMetric extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _TrustMetric({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Color(0xFF2A3A8A)),
          const SizedBox(height: 5),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF242A4A),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF7681A8),
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardMarqueeText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Duration duration;

  const _DashboardMarqueeText({
    required this.text,
    required this.style,
    required this.duration,
  });

  @override
  State<_DashboardMarqueeText> createState() => _DashboardMarqueeTextState();
}

class _DashboardMarqueeTextState extends State<_DashboardMarqueeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat();

  @override
  void didUpdateWidget(covariant _DashboardMarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      _controller
        ..reset()
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (content.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: content, style: widget.style),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();

        final textWidth = painter.width;
        final viewportWidth = constraints.maxWidth;

        final gap = textWidth < 180 ? 42.0 : 72.0;
        final travelDistance = textWidth + gap + viewportWidth;

        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final dx = viewportWidth - (_controller.value * travelDistance);
              return SizedBox(
                height: (widget.style.fontSize ?? 13) * 1.55,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned(
                      left: dx,
                      top: 0,
                      bottom: 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            content,
                            style: widget.style,
                            maxLines: 1,
                            softWrap: false,
                          ),
                          SizedBox(width: gap),
                          Text(
                            content,
                            style: widget.style,
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
