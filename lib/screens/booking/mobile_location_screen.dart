import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' as latlng;
import 'package:permission_handler/permission_handler.dart';
import '../../utils/api_service.dart';
import '../../utils/booking_storage.dart';
import '../../utils/parking_defaults.dart';
import 'booking_review_screen.dart';

/// Step 1: Location picker with Google Maps & Places search
class MobileLocationScreen extends StatefulWidget {
  const MobileLocationScreen({super.key});

  @override
  State<MobileLocationScreen> createState() => _MobileLocationScreenState();
}

class _MobileLocationScreenState extends State<MobileLocationScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _parkingCtrl = TextEditingController();
  final MapController _mapController = MapController();
  latlng.LatLng _currentLocation = const latlng.LatLng(
    25.2048,
    55.2708,
  ); // Default: Dubai
  latlng.LatLng? _selectedLocation;
  List<Map<String, dynamic>> _predictions = [];
  bool _showPredictions = false;
  String _selectedAddress = '';
  bool _isLoadingAddress = false;
  bool _hasSelectedLocation = false;
  bool _isAutoAddressMode = false;
  bool _isPersistingAddress = false;
  bool _isSearching = false;
  Timer? _searchDebounce;
  bool _isSettingTextProgrammatically = false;
  Map<String, dynamic>? _selectedVehicle; // ignore: unused_field
  String _vehicleDisplay = '';
  List<Map<String, dynamic>> _savedAddresses = [];
  Map<String, dynamic>? _selectedSavedAddress;
  bool _isLoadingSavedAddresses = false;

  void _hidePredictions() {
    if (!mounted) return;
    setState(() {
      _showPredictions = false;
      _predictions = [];
      _isSearching = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    _parkingCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _getCurrentLocation();
    _loadSelectedVehicle();
    _loadSavedAddresses();
  }

  Future<void> _loadSavedAddresses() async {
    try {
      if (mounted) setState(() => _isLoadingSavedAddresses = true);
      final res = await ApiService.get('customer/addresses/', context);
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final items = (body['data'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

        if (!mounted) return;
        setState(() {
          _savedAddresses = items;
        });

        if (items.isNotEmpty) {
          Map<String, dynamic>? preferred;
          for (final a in items) {
            if (a['isDefault'] == true) {
              preferred = a;
              break;
            }
          }
          preferred ??= items.first;
          await _applySavedAddress(preferred);
        }
      }
    } catch (e) {
      debugPrint('Load mobile addresses error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingSavedAddresses = false);
    }
  }

  Future<void> _applySavedAddress(Map<String, dynamic> address) async {
    final baseAddress = (address['address'] ?? '').toString().trim();
    if (baseAddress.isEmpty) return;

    final fullAddressText = _formatFullSavedAddress(address);

    if (mounted) {
      setState(() {
        _selectedSavedAddress = address;
        _isLoadingAddress = true;
        _isAutoAddressMode = false;
      });
    }

    _isSettingTextProgrammatically = true;
    _searchCtrl.text = fullAddressText;
    _isSettingTextProgrammatically = false;

    if (mounted) {
      setState(() {
        _selectedAddress = fullAddressText;
      });
    }

    _hidePredictions();
    await _selectAddressByText(baseAddress, displayOverride: fullAddressText);
  }

  String _formatFullSavedAddress(Map<String, dynamic> a) {
    final parts = <String>[];

    final address = (a['address'] ?? '').toString().trim();
    final building = (a['building'] ?? '').toString().trim();
    final flatNo = (a['flat_no'] ?? '').toString().trim();
    final parkingNo = (a['parking_no'] ?? '').toString().trim();

    if (address.isNotEmpty) parts.add(address);
    if (building.isNotEmpty) parts.add('Building: $building');
    if (flatNo.isNotEmpty) parts.add('Flat: $flatNo');
    if (parkingNo.isNotEmpty) parts.add('Parking: $parkingNo');

    return parts.join(', ');
  }

  String _savedAddressCardText(Map<String, dynamic> a) {
    final lines = <String>[];

    final address = (a['address'] ?? '').toString().trim();
    final building = (a['building'] ?? '').toString().trim();
    final flatNo = (a['flat_no'] ?? '').toString().trim();
    final parkingNo = (a['parking_no'] ?? '').toString().trim();

    if (address.isNotEmpty) lines.add(address);
    if (building.isNotEmpty) lines.add('Building: $building');
    if (flatNo.isNotEmpty) lines.add('Flat: $flatNo');
    if (parkingNo.isNotEmpty) lines.add('Parking: $parkingNo');

    return lines.join('\n');
  }

  Future<void> _selectAddressByText(
    String queryAddress, {
    String? displayOverride,
  }) async {
    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/search')
          .replace(
            queryParameters: {
              'q': queryAddress,
              'format': 'jsonv2',
              'addressdetails': '1',
              'limit': '1',
            },
          );

      final response = await http
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'WashProCustomerApp/1.0',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final results = json.decode(response.body) as List<dynamic>;
        if (results.isNotEmpty) {
          final first = Map<String, dynamic>.from(results.first as Map);
          final lat = double.tryParse(first['lat']?.toString() ?? '');
          final lng = double.tryParse(first['lon']?.toString() ?? '');
          final display = (first['display_name'] ?? queryAddress).toString();
          if (lat != null && lng != null) {
            final selectedLoc = latlng.LatLng(lat, lng);
            _selectedLocation = selectedLoc;
            setState(() {
              _currentLocation = selectedLoc;
              _selectedAddress = (displayOverride ?? '').trim().isNotEmpty
                  ? displayOverride!.trim()
                  : display;
              _hasSelectedLocation = true;
              _isLoadingAddress = false;
            });
            _mapController.move(selectedLoc, 16);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('Error selecting address by text: $e');
    }

    if (mounted) {
      setState(() {
        _selectedAddress = (displayOverride ?? '').trim().isNotEmpty
            ? displayOverride!.trim()
            : queryAddress;
        _hasSelectedLocation = false;
        _isLoadingAddress = false;
      });
    }
  }

  String _addressTitle(Map<String, dynamic> a, int index) {
    final label = (a['label'] ?? '').toString().trim();
    if (label.isNotEmpty) return label;
    return 'Address ${index + 1}';
  }

  Future<void> _loadSelectedVehicle() async {
    final vehicle = await BookingStorage.getSelectedVehicle();
    if (vehicle != null && mounted) {
      final vehicleId = (vehicle['_id'] ?? vehicle['id'] ?? '').toString();
      final savedParking = await ParkingDefaults.latestParkingNoForVehicle(
        context,
        vehicleId: vehicleId,
        selectedVehicle: Map<String, dynamic>.from(vehicle),
        registrationNo:
            (vehicle['registration_no'] ?? vehicle['registrationNumber'] ?? '')
                .toString(),
        preferredServiceType: 'mobile',
      );
      if (!mounted) return;

      setState(() {
        _selectedVehicle = vehicle;
        final brandName = vehicle['brandName'] ?? '';
        final vehicleName = vehicle['vehicleName'] ?? '';
        _vehicleDisplay = '$brandName $vehicleName'.trim();
        if (_vehicleDisplay.isEmpty) {
          _vehicleDisplay = vehicle['registration_no'] ?? 'Vehicle';
        }
        if (_parkingCtrl.text.trim().isEmpty &&
            (savedParking ?? '').trim().isNotEmpty) {
          _parkingCtrl.text = savedParking!.trim();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    _parkingCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    try {
      final status = await Permission.location.request();
      if (!mounted) return;
      if (status.isGranted) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );
        if (!mounted) return;
        final loc = latlng.LatLng(pos.latitude, pos.longitude);
        setState(() {
          _currentLocation = loc;
          _hasSelectedLocation = false;
          _selectedLocation = null;
        });
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            _mapController.move(loc, 15);
          }
        });
      }
    } catch (e) {
      debugPrint('Error getting location: $e');
    }
  }

  /// Get current GPS location, set it as selected, and reverse-geocode the address
  Future<void> _useCurrentLocation() async {
    try {
      _hidePredictions();
      FocusScope.of(context).unfocus();
      final status = await Permission.location.request();
      if (!mounted) return;
      if (!status.isGranted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location permission is required'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      setState(() => _isLoadingAddress = true);
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      final loc = latlng.LatLng(pos.latitude, pos.longitude);
      _selectedLocation = loc;
      setState(() {
        _currentLocation = loc;
        _hasSelectedLocation = true;
        _isAutoAddressMode = true;
        _selectedSavedAddress = null;
      });
      _mapController.move(loc, 16);
      await _getAddressFromCoordinates(loc);
    } catch (e) {
      debugPrint('Error getting current location: $e');
      if (mounted) setState(() => _isLoadingAddress = false);
    }
  }

  void _onSearchChanged() {
    if (_isSettingTextProgrammatically) return;
    if (_isAutoAddressMode && mounted) {
      setState(() => _isAutoAddressMode = false);
    }
    _searchDebounce?.cancel();
    final query = _searchCtrl.text.trim();
    if (query.length > 2) {
      _searchDebounce = Timer(const Duration(milliseconds: 400), () {
        if (mounted && _searchCtrl.text.trim() == query) {
          _getPlacePredictions(query);
        }
      });
    } else if (mounted) {
      setState(() {
        _predictions = [];
        _showPredictions = false;
        _isSearching = false;
      });
    }
  }

  Future<void> _getPlacePredictions(String input) async {
    if (!mounted || input.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _predictions = [];
          _showPredictions = false;
          _isSearching = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _isSearching = true);

    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/search')
          .replace(
            queryParameters: {
              'q': input.trim(),
              'format': 'jsonv2',
              'addressdetails': '1',
              'limit': '6',
            },
          );
      final response = await http
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'WashProCustomerApp/1.0',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as List<dynamic>;
        final results = data
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        if (results.isNotEmpty) {
          setState(() {
            _predictions = results
                .map(
                  (p) => {
                    'place_id': p['place_id']?.toString() ?? '',
                    'description': p['display_name']?.toString() ?? '',
                    'lat': p['lat']?.toString() ?? '',
                    'lng': p['lon']?.toString() ?? '',
                  },
                )
                .where((p) => (p['description'] as String).isNotEmpty)
                .toList();
            _showPredictions = _predictions.isNotEmpty;
            _isSearching = false;
          });
        } else {
          setState(() {
            _predictions = [];
            _showPredictions = false;
            _isSearching = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _predictions = [];
          _showPredictions = false;
          _isSearching = false;
        });
      }
    }
  }

  Future<void> _selectPlace(Map<String, dynamic> place) async {
    setState(() {
      _isLoadingAddress = true;
      _showPredictions = false;
      _predictions = [];
      _isSearching = false;
    });

    try {
      final lat = double.tryParse(place['lat']?.toString() ?? '');
      final lng = double.tryParse(place['lng']?.toString() ?? '');
      final address = place['description']?.toString() ?? '';
      if (lat == null || lng == null || address.isEmpty) {
        if (mounted) setState(() => _isLoadingAddress = false);
        return;
      }

      final selectedLoc = latlng.LatLng(lat, lng);
      _selectedLocation = selectedLoc;
      _isSettingTextProgrammatically = true;
      _searchCtrl.text = address;
      _isSettingTextProgrammatically = false;

      if (!mounted) return;
      setState(() {
        _currentLocation = selectedLoc;
        _selectedAddress = address;
        _hasSelectedLocation = true;
        _isLoadingAddress = false;
        _isAutoAddressMode = false;
        _selectedSavedAddress = null;
      });

      _mapController.move(selectedLoc, 16);
    } catch (_) {
      if (mounted) setState(() => _isLoadingAddress = false);
    }
  }

  Future<void> _onMapTap(latlng.LatLng position) async {
    _hidePredictions();
    FocusScope.of(context).unfocus();
    _selectedLocation = position;
    if (!mounted) return;
    setState(() {
      _isLoadingAddress = true;
      _currentLocation = position;
      _hasSelectedLocation = true;
      _isAutoAddressMode = true;
      _selectedSavedAddress = null;
    });
    _mapController.move(position, 16);
    await _getAddressFromCoordinates(position);
  }

  Future<void> _getAddressFromCoordinates(latlng.LatLng position) async {
    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/reverse')
          .replace(
            queryParameters: {
              'lat': position.latitude.toString(),
              'lon': position.longitude.toString(),
              'format': 'jsonv2',
            },
          );
      final response = await http
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'WashProCustomerApp/1.0',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final address = (data['display_name'] ?? '').toString();
        if (address.isNotEmpty) {
          _isSettingTextProgrammatically = true;
          _searchCtrl.text = address;
          _isSettingTextProgrammatically = false;
          setState(() {
            _selectedAddress = address;
            _isLoadingAddress = false;
          });
        } else {
          if (mounted) setState(() => _isLoadingAddress = false);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingAddress = false);
    }
  }

  Future<void> _persistConfirmedAddressAsDefault({
    required String displayAddress,
    required double latitude,
    required double longitude,
    required String parkingNo,
  }) async {
    final baseAddress = _isAutoAddressMode
        ? _searchCtrl.text.trim()
        : (displayAddress.trim().isNotEmpty
              ? displayAddress.trim()
              : _searchCtrl.text.trim());

    final safeAddress = baseAddress.isNotEmpty ? baseAddress : displayAddress;
    if (safeAddress.trim().isEmpty) return;

    setState(() => _isPersistingAddress = true);
    try {
      // If a saved card is currently selected, keep that record and just refresh default/meta.
      final selectedId = (_selectedSavedAddress?['_id'] ?? '').toString();
      if (selectedId.isNotEmpty) {
        await ApiService.put('customer/addresses/$selectedId', {
          'address': safeAddress,
          'parking_no': parkingNo,
          'latitude': latitude,
          'longitude': longitude,
        }, context);
        await ApiService.put(
          'customer/addresses/$selectedId/default',
          {},
          context,
        );
      } else {
        Map<String, dynamic>? existing;
        final normalized = safeAddress.trim().toLowerCase();
        for (final a in _savedAddresses) {
          final aAddr = (a['address'] ?? '').toString().trim().toLowerCase();
          if (aAddr.isNotEmpty && aAddr == normalized) {
            existing = a;
            break;
          }
        }

        if (existing != null) {
          final id = (existing['_id'] ?? '').toString();
          if (id.isNotEmpty) {
            await ApiService.put('customer/addresses/$id', {
              'address': safeAddress,
              'parking_no': parkingNo,
              'latitude': latitude,
              'longitude': longitude,
            }, context);
            await ApiService.put('customer/addresses/$id/default', {}, context);
          }
        } else {
          await ApiService.post('customer/addresses/', {
            'label': 'Current Location',
            'address': safeAddress,
            'parking_no': parkingNo,
            'latitude': latitude,
            'longitude': longitude,
            'isDefault': true,
          }, context);
        }
      }

      await _loadSavedAddresses();
    } catch (e) {
      debugPrint('Persist mobile address error: $e');
    } finally {
      if (mounted) {
        setState(() => _isPersistingAddress = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      body: Stack(
        children: [
          Column(
            children: [
              // Header
              Container(
                width: double.infinity,
                padding: EdgeInsets.only(
                  top: MediaQuery.of(context).padding.top + 12,
                  left: 16,
                  right: 16,
                  bottom: 14,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFF312F67),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(20),
                  ),
                ),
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
                      'Mobile Booking',
                      style: TextStyle(
                        fontSize: 18,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Location & Parking Details',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    children: [
                      // Parking number
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: 2, bottom: 6),
                          child: Text(
                            'Parking Number *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF312F67),
                            ),
                          ),
                        ),
                      ),
                      TextField(
                        controller: _parkingCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: 'Enter parking number',
                          hintStyle: const TextStyle(
                            fontSize: 16,
                            color: Colors.black38,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 18,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2E2E2),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2E2E2),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Search field
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: 2, bottom: 6),
                          child: Text(
                            'Address (for Mobile Booking) *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF312F67),
                            ),
                          ),
                        ),
                      ),
                      if (!_isAutoAddressMode) ...[
                        _buildSavedAddressBox(),
                        const SizedBox(height: 10),
                      ],
                      TextField(
                        controller: _searchCtrl,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Enter a location',
                          hintStyle: const TextStyle(
                            fontSize: 16,
                            color: Colors.black38,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 18,
                          ),
                          suffixIcon: _isSearching
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : const Icon(
                                  Icons.search_rounded,
                                  size: 22,
                                  color: Colors.black54,
                                ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2E2E2),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2E2E2),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Get Current Location button
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: _isLoadingAddress
                              ? null
                              : _useCurrentLocation,
                          icon: const Icon(Icons.my_location, size: 18),
                          label: const Text('Get Current Location'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF312F67),
                            side: const BorderSide(color: Color(0xFF312F67)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Map
                      Expanded(
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: FlutterMap(
                                mapController: _mapController,
                                options: MapOptions(
                                  initialCenter: _currentLocation,
                                  initialZoom: 15,
                                  onTap: (_, point) => _onMapTap(point),
                                ),
                                children: [
                                  TileLayer(
                                    urlTemplate:
                                        'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                                    subdomains: const ['a', 'b', 'c'],
                                    userAgentPackageName: 'com.matrix.washpro',
                                    tileProvider:
                                        CancellableNetworkTileProvider(),
                                  ),
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point:
                                            _selectedLocation ??
                                            _currentLocation,
                                        width: 44,
                                        height: 44,
                                        child: const Icon(
                                          Icons.location_pin,
                                          color: Colors.red,
                                          size: 40,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (_isLoadingAddress)
                              Positioned(
                                top: 10,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.2,
                                          ),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Loading address...',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_hasSelectedLocation && _selectedAddress.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.green.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Location selected',
                                  style: TextStyle(
                                    color: Colors.green.shade700,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      SizedBox(
                        height: 48,
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed:
                              (_isLoadingAddress ||
                                  _isPersistingAddress ||
                                  !_hasSelectedLocation ||
                                  (_selectedAddress.isEmpty &&
                                      _searchCtrl.text.trim().isEmpty) ||
                                  _parkingCtrl.text.trim().isEmpty)
                              ? null
                              : () async {
                                  final address = _selectedAddress.isNotEmpty
                                      ? _selectedAddress
                                      : _searchCtrl.text.trim();
                                  if (address.isNotEmpty &&
                                      _hasSelectedLocation &&
                                      _selectedLocation != null) {
                                    await _persistConfirmedAddressAsDefault(
                                      displayAddress: address,
                                      latitude: _selectedLocation!.latitude,
                                      longitude: _selectedLocation!.longitude,
                                      parkingNo: _parkingCtrl.text.trim(),
                                    );
                                    if (!mounted) return;
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => _MobileDetailsScreen(
                                          selectedAddress: address,
                                          selectedLatitude:
                                              _selectedLocation!.latitude,
                                          selectedLongitude:
                                              _selectedLocation!.longitude,
                                          parkingNo: _parkingCtrl.text.trim(),
                                        ),
                                      ),
                                    );
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(32),
                            ),
                            backgroundColor: const Color(0xFF312F67),
                            foregroundColor: Colors.white,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _isPersistingAddress
                                    ? 'Saving Address...'
                                    : 'Confirm Location',
                              ),
                              if (_hasSelectedLocation &&
                                  _selectedAddress.isNotEmpty &&
                                  !_isPersistingAddress)
                                const Padding(
                                  padding: EdgeInsets.only(left: 8),
                                  child: Icon(Icons.arrow_forward, size: 18),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // Predictions overlay
          if (_showPredictions && _predictions.isNotEmpty)
            Positioned.fill(
              child: Stack(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      _hidePredictions();
                    },
                    child: const SizedBox.expand(),
                  ),
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 145,
                    left: 24,
                    right: 24,
                    child: Material(
                      elevation: 4,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        constraints: const BoxConstraints(maxHeight: 260),
                        child: ListView.builder(
                          shrinkWrap: true,
                          physics: const ClampingScrollPhysics(),
                          itemCount: _predictions.length,
                          itemBuilder: (_, i) {
                            final p = _predictions[i];
                            return InkWell(
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                _selectPlace(p);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.grey,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        p['description'],
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSavedAddressBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF5F7FF)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDCE4FA)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF312F67).withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: const Color(0xFF312F67).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.location_on_outlined,
                  size: 16,
                  color: Color(0xFF312F67),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Saved Address (for Mobile Booking)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1D2442),
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Navigator.pushNamed(context, '/addresses');
                  if (!mounted) return;
                  await _loadSavedAddresses();
                },
                icon: const Icon(
                  Icons.settings_outlined,
                  size: 15,
                  color: Color(0xFF312F67),
                ),
                label: const Text('Manage'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF312F67),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          if (_isLoadingSavedAddresses)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (_savedAddresses.isEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD8A8)),
              ),
              child: const Text(
                'No saved addresses yet. Add one in Addresses to use quick selection here.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF8A5A00),
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 214),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 8),
                physics: const BouncingScrollPhysics(),
                itemCount: _savedAddresses.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final a = _savedAddresses[index];
                  final isSelected =
                      (_selectedSavedAddress?['_id'] ?? '').toString() ==
                      (a['_id'] ?? '').toString();
                  final isDefault = a['isDefault'] == true;
                  final addressText = _savedAddressCardText(a);

                  return GestureDetector(
                    onTap: () => _applySavedAddress(a),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                      decoration: BoxDecoration(
                        gradient: isSelected
                            ? const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFE9F1FF), Color(0xFFF4F8FF)],
                              )
                            : const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFFFFF), Color(0xFFF7F8FC)],
                              ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF2A5FD6)
                              : const Color(0xFFDCE2F3),
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _addressTitle(a, index),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF1F2A44),
                                  ),
                                ),
                              ),
                              if (isDefault)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F5E9),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'Default',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Color(0xFF2E7D32),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              if (isSelected) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.check_circle,
                                  size: 16,
                                  color: Color(0xFF2A5FD6),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(
                            addressText,
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF3A4664),
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Step 2: Address + service date → booking review
class _MobileDetailsScreen extends StatefulWidget {
  final String selectedAddress;
  final double selectedLatitude;
  final double selectedLongitude;
  final String parkingNo;

  const _MobileDetailsScreen({
    required this.selectedAddress,
    required this.selectedLatitude,
    required this.selectedLongitude,
    required this.parkingNo,
  });

  @override
  State<_MobileDetailsScreen> createState() => _MobileDetailsScreenState();
}

class _MobileDetailsScreenState extends State<_MobileDetailsScreen> {
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _serviceDateController = TextEditingController();
  bool _isLoadingPricing = false;
  Map<String, dynamic>? _selectedVehicle; // ignore: unused_field
  String _vehicleDisplay = '';
  String? _mobilePrice;

  bool get _canProceed =>
      !_isLoadingPricing &&
      _addressController.text.trim().isNotEmpty &&
      _serviceDateController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.selectedAddress.isNotEmpty) {
      _addressController.text = widget.selectedAddress;
    }
    _addressController.addListener(() {
      if (mounted) setState(() {});
    });
    _serviceDateController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadSelectedVehicleAndPricing();
  }

  Future<void> _loadSelectedVehicleAndPricing() async {
    final vehicle = await BookingStorage.getSelectedVehicle();
    String vehicleType = 'sedan';
    if (vehicle != null && mounted) {
      final brandName = vehicle['brandName'] ?? '';
      final vehicleName = vehicle['vehicleName'] ?? '';
      var display = '$brandName $vehicleName'.trim();
      if (display.isEmpty) {
        display = vehicle['registration_no'] ?? 'Vehicle';
      }
      vehicleType = vehicle['vehicle_type']?.toString() ??
          vehicle['vehicleType']?.toString() ??
          'sedan';
      setState(() {
        _selectedVehicle = vehicle;
        _vehicleDisplay = display;
      });
    }

    final price = await _getPricing(vehicleType);
    if (mounted && price != null) {
      setState(() {
        _mobilePrice = price;
      });
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    _serviceDateController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: DateTime(now.year + 1),
    );
    if (!mounted || picked == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time != null) {
      final hh = time.hour.toString().padLeft(2, '0');
      final mm = time.minute.toString().padLeft(2, '0');
      setState(() {
        _serviceDateController.text =
            '${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year} $hh:$mm';
      });
    } else {
      setState(() {
        _serviceDateController.text =
            '${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year}';
      });
    }
  }

  Future<String?> _getPricing(String vehicleType) async {
    try {
      if (mounted) setState(() => _isLoadingPricing = true);
      final res = await ApiService.get('customer/pricing/', context);
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final data = body['data'] as List<dynamic>? ?? [];
        for (var p in data) {
          final m = p as Map<String, dynamic>;
          final serviceType =
              (m['service_type'] ?? '').toString().toLowerCase();
          if (serviceType == 'mobile' && m['mall'] == null) {
            final vehicleKey = BookingStorage.getVehicleType({
              'vehicle_type': vehicleType,
            });
            final vp =
                m[vehicleKey == '4x4' ? '4x4' : 'sedan']
                    as Map<String, dynamic>?;

            final directOnetime = m['onetime']?.toString();
            final vehicleOnetime = vp?['onetime']?.toString();
            final amountVal = (m['amount'] != null && m['amount'] != 0)
                ? m['amount'].toString()
                : null;

            final price = directOnetime ?? vehicleOnetime ?? amountVal;
            if (price != null && price.trim().isNotEmpty && price != '0') {
              return price.trim();
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading pricing: $e');
    } finally {
      if (mounted) setState(() => _isLoadingPricing = false);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RichScaffold(
        backgroundColor: Colors.white,
        resizeToAvoidBottomInset: true,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight + 40),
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
                top: 10,
                bottom: 10,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      if (_vehicleDisplay.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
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
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Mobile Location',
                    style: TextStyle(fontSize: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: _buildDetailSectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.pin_drop_outlined,
                      color: Color(0xFF312F67),
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Mobile Service Details',
                      style: TextStyle(
                        fontSize: 16,
                        color: Color(0xFF1C2340),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  "Address",
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF3B4462),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFF)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD9DEEF)),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 18,
                  ),
                  child: TextField(
                    controller: _addressController,
                    keyboardType: TextInputType.streetAddress,
                    maxLines: 4,
                    minLines: 3,
                    style: const TextStyle(fontSize: 14, color: Colors.black),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: "Enter your address here...",
                      hintStyle: TextStyle(
                        color: Color(0xFFA8B3C4),
                        fontSize: 13,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.only(top: 4, bottom: 4),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  "Service Date",
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF3B4462),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _pickDate,
                  child: AbsorbPointer(
                    child: TextField(
                      controller: _serviceDateController,
                      readOnly: true,
                      decoration: InputDecoration(
                        hintText: "Select date for service",
                        hintStyle: TextStyle(
                          color: Colors.grey[500],
                          fontSize: 14,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFFFFFFF),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        suffixIcon: const Icon(
                          Icons.calendar_today,
                          color: Colors.grey,
                          size: 20,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFD9DEEF),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFD9DEEF),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFF312F67),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F6FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFD6E2FF)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF312F67),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.local_car_wash,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Mobile Service (Onetime)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: Color(0xFF1C2340),
                                ),
                              ),
                              Text(
                                _vehicleDisplay.isNotEmpty
                                    ? _vehicleDisplay
                                    : 'Doorstep Car Wash',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Text(
                        _isLoadingPricing
                            ? '...'
                            : '₹${_mobilePrice ?? '349'}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0D9488),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _canProceed ? _onNext : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF312F67),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: Text(
                      _isLoadingPricing ? "Loading..." : "Next",
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailSectionCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF2F5FF)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDDE3F7)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF312F67).withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Future<void> _onNext() async {
    final address = _addressController.text.trim();
    final date = _serviceDateController.text.trim();
    if (address.isEmpty || date.isEmpty) return;

    // Parse date
    DateTime? parsedDate;
    try {
      final parts = date.split(' ');
      final dmy = parts[0].split('-');
      int hour = 0, minute = 0;
      if (parts.length > 1) {
        final hm = parts[1].split(':');
        if (hm.length == 2) {
          hour = int.parse(hm[0]);
          minute = int.parse(hm[1]);
        }
      }
      if (dmy.length == 3) {
        parsedDate = DateTime(
          int.parse(dmy[2]),
          int.parse(dmy[1]),
          int.parse(dmy[0]),
          hour,
          minute,
        );
      }
    } catch (_) {
      parsedDate = DateTime.now();
    }

    final vehicle = await BookingStorage.getSelectedVehicle();
    if (!mounted) return;
    if (vehicle == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vehicle information not found.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final vehicleType =
        vehicle['vehicle_type']?.toString() ??
        vehicle['vehicleType']?.toString() ??
        'sedan';
    final price = _mobilePrice ?? await _getPricing(vehicleType);
    final amount = (price != null && price.trim().isNotEmpty && price != '0')
        ? price.trim()
        : '349';

    final bookingData = <String, dynamic>{
      'service_type': 'mobile',
      'address': address,
      'location': address,
      'parking_no': widget.parkingNo,
      'date': parsedDate?.toIso8601String() ?? '',
      'amount': amount,
      'package_name': 'Mobile Service',
      'selected_package': 'Mobile Service',
      'schedule_type': 'one_time',
      'type': 'onetime',
      'frequency': 'one_time',
      'latitude': widget.selectedLatitude.toString(),
      'longitude': widget.selectedLongitude.toString(),
    };

    await BookingStorage.setBookingData(bookingData);

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BookingReviewScreen()),
      );
    }
  }
}
