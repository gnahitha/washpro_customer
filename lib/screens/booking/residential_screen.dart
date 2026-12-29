import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/booking_storage.dart';
import '../../utils/parking_defaults.dart';
import 'booking_review_screen.dart';

class ResidentialScreen extends StatefulWidget {
  const ResidentialScreen({super.key});

  @override
  State<ResidentialScreen> createState() => _ResidentialScreenState();
}

class _ResidentialScreenState extends State<ResidentialScreen> {
  String? selectedPackage;

  // Form controllers
  final TextEditingController _parkingController = TextEditingController();
  final TextEditingController _selectDaysController = TextEditingController();
  final TextEditingController _startDateController = TextEditingController();
  final TextEditingController _flatNoInlineController = TextEditingController();

  List<String> selectedDays = [];

  // Pricing
  List<dynamic> _pricingData = [];
  String _selectedVehicleType = 'sedan';
  String _vehicleDisplay = '';
  final Map<String, String> _packagePricing = {
    'One Time': '0',
    'Once': '0',
    'Twice': '0',
    'Thrice': '0',
    'Daily': '0',
  };
  final List<String> _packageOrder = const [
    'One Time',
    'Once',
    'Twice',
    'Thrice',
    'Daily',
  ];
  List<String> _availablePackages = [];
  String _profileLocationId = '';
  String _profileBuildingId = '';
  String _profileLocationName = '';
  String _profileBuildingName = '';
  String _profileFlatNo = '';
  List<Map<String, dynamic>> _residenceLocations = [];
  List<Map<String, dynamic>> _residenceBuildings = [];
  bool _loadingResidenceLocations = false;
  bool _loadingResidenceBuildings = false;
  List<Map<String, dynamic>> _profileAddresses = [];
  String _selectedLocationOption = '';
  String _selectedBuildingOption = '';
  String _selectedFlatOption = '';

  final List<String> _daysOptions = const [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  bool get _isDailySelected => selectedPackage == 'Daily';

  // -- Validation --

  bool _isFormValid() {
    if (selectedPackage == null) return false;
    if (_startDateController.text.trim().isEmpty) return false;
    if (!_isDailySelected && !_isDaysSelectionValid()) return false;
    if (!_isStartDateValidForSelectedDays()) return false;

    if (!_hasRequiredProfileAddress()) return false;
    if (_parkingController.text.trim().isEmpty) return false;
    return true;
  }

  bool _hasRequiredProfileAddress() {
    return _profileLocationId.isNotEmpty &&
        _profileBuildingId.isNotEmpty &&
        _profileFlatNo.trim().isNotEmpty;
  }

  bool _isDaysSelectionValid() {
    if (_isDailySelected) return true;
    if (selectedPackage == null) return false;
    final count = selectedDays.length;
    switch (selectedPackage) {
      case 'One Time':
      case 'Once':
        return count == 1;
      case 'Twice':
        return count == 2;
      case 'Thrice':
        return count == 3;
      default:
        return selectedDays.isNotEmpty;
    }
  }

  int? _weekdayForDayLabel(String day) {
    switch (day) {
      case 'Mon':
        return DateTime.monday;
      case 'Tue':
        return DateTime.tuesday;
      case 'Wed':
        return DateTime.wednesday;
      case 'Thu':
        return DateTime.thursday;
      case 'Fri':
        return DateTime.friday;
      case 'Sat':
        return DateTime.saturday;
      case 'Sun':
        return DateTime.sunday;
      default:
        return null;
    }
  }

  DateTime? _parseStartDateValue() {
    final startDate = _startDateController.text.trim();
    if (startDate.isEmpty) return null;

    try {
      final parts = startDate.split(' ');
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
        return DateTime(
          int.parse(dmy[2]),
          int.parse(dmy[1]),
          int.parse(dmy[0]),
          hour,
          minute,
        );
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  bool _isStartDateValidForSelectedDays() {
    if (_isDailySelected) return true;
    if (selectedDays.isEmpty) return false;

    final parsed = _parseStartDateValue();
    if (parsed == null) return false;

    final allowed = selectedDays
        .map(_weekdayForDayLabel)
        .whereType<int>()
        .toSet();
    return allowed.contains(parsed.weekday);
  }

  // -- Pricing logic --

  Future<void> _loadPricingData() async {
    try {
      final vehicle = await BookingStorage.getSelectedVehicle();
      if (vehicle != null) {
        _selectedVehicleType = BookingStorage.getVehicleType(vehicle);
      }

      final res = await ApiService.get('customer/pricing/', context);
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final data = body['data'] as List<dynamic>? ?? [];
        if (data.isNotEmpty) {
          setState(() {
            _pricingData = data;
          });
          _updatePackagePricing();
        }
      }
    } catch (e) {
      debugPrint('Error loading pricing: $e');
    }
  }

  String? _getPricingForPackage(String packageName) {
    if (_pricingData.isEmpty) return null;

    Map<String, dynamic>? selected;
    for (final p in _pricingData) {
      final m = Map<String, dynamic>.from(p as Map);
      final serviceType = (m['service_type'] ?? '').toString().toLowerCase();
      final isResidenceType =
          serviceType == 'residence' || serviceType == 'residential';
      if (!isResidenceType) continue;

      // Prefer global residence pricing rows (no premise-bound mall/building).
      final hasMall = (m['mall']?.toString().trim().isNotEmpty ?? false);
      final hasBuilding =
          (m['building']?.toString().trim().isNotEmpty ?? false);
      if (!hasMall && !hasBuilding) {
        selected = m;
        break;
      }
      selected ??= m;
    }
    if (selected == null) return null;

    final packageFieldMap = <String, String>{
      'One Time': 'onetime',
      'Once': 'once',
      'Twice': 'twice',
      'Thrice': 'thrice',
      'Daily': 'daily',
    };
    final field = packageFieldMap[packageName];
    if (field == null) return null;

    final sedan = selected['sedan'] is Map
        ? Map<String, dynamic>.from(selected['sedan'] as Map)
        : <String, dynamic>{};
    final fourByFour = selected['4x4'] is Map
        ? Map<String, dynamic>.from(selected['4x4'] as Map)
        : <String, dynamic>{};
    final vehicleBucket = _selectedVehicleType == '4x4' ? fourByFour : sedan;

    final value =
        selected[field] ??
        vehicleBucket[field] ??
        sedan[field] ??
        fourByFour[field];
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty || text.toLowerCase() == 'null') return null;
    return text;
  }

  bool _isConfigured(String? value) {
    if (value == null) return false;
    final text = value.trim().toLowerCase();
    return text.isNotEmpty && text != 'null';
  }

  void _updatePackagePricing() {
    final available = <String>[];
    for (final name in _packageOrder) {
      final price = _getPricingForPackage(name);
      _packagePricing[name] = price ?? '0';
      if (_isConfigured(price)) {
        available.add(name);
      }
    }
    _availablePackages = available;
    if (selectedPackage != null &&
        !_availablePackages.contains(selectedPackage)) {
      selectedPackage = null;
    }
    if (_isDailySelected) {
      selectedDays = List<String>.from(_daysOptions);
      _updateDaysDisplay();
    }
    if (mounted) setState(() {});
  }

  String _addressLocation(Map<String, dynamic> address) {
    return (address['address'] ?? address['location_name'] ?? '')
        .toString()
        .trim();
  }

  String _addressBuilding(Map<String, dynamic> address) {
    return (address['building_name'] ?? address['building'] ?? '')
        .toString()
        .trim();
  }

  String _addressFlat(Map<String, dynamic> address) {
    return (address['flat_no'] ?? '').toString().trim();
  }

  String _extractId(dynamic value) {
    if (value is Map) {
      final mapValue = Map<String, dynamic>.from(value);
      return (mapValue['_id'] ?? mapValue['id'] ?? '').toString();
    }
    return (value ?? '').toString();
  }

  List<String> _uniqueNonEmpty(List<String> values) {
    final seen = <String>{};
    final result = <String>[];
    for (final v in values) {
      final value = v.trim();
      if (value.isEmpty) continue;
      final key = value.toLowerCase();
      if (seen.add(key)) result.add(value);
    }
    return result;
  }

  List<String> _locationOptions() {
    return _uniqueNonEmpty(_profileAddresses.map(_addressLocation).toList());
  }

  List<String> _buildingOptionsFor(String location) {
    return _uniqueNonEmpty(
      _profileAddresses
          .where(
            (a) => _addressLocation(a).toLowerCase() == location.toLowerCase(),
          )
          .map(_addressBuilding)
          .toList(),
    );
  }

  List<String> _flatOptionsFor(String location, String building) {
    return _uniqueNonEmpty(
      _profileAddresses
          .where(
            (a) =>
                _addressLocation(a).toLowerCase() == location.toLowerCase() &&
                _addressBuilding(a).toLowerCase() == building.toLowerCase(),
          )
          .map(_addressFlat)
          .toList(),
    );
  }

  Map<String, dynamic>? _findAddressBySelection({
    required String location,
    required String building,
    required String flat,
  }) {
    for (final a in _profileAddresses) {
      if (_addressLocation(a).toLowerCase() == location.toLowerCase() &&
          _addressBuilding(a).toLowerCase() == building.toLowerCase() &&
          _addressFlat(a).toLowerCase() == flat.toLowerCase()) {
        return a;
      }
    }
    return null;
  }

  void _applyAddressFromSelection() {
    final selected = _findAddressBySelection(
      location: _selectedLocationOption,
      building: _selectedBuildingOption,
      flat: _selectedFlatOption,
    );

    _profileLocationName = _selectedLocationOption;
    _profileBuildingName = _selectedBuildingOption;
    _profileFlatNo = _selectedFlatOption;

    if (selected != null) {
      final locationId = _extractId(selected['location']);
      final buildingId = _extractId(selected['building']);
      _profileLocationId = locationId.isNotEmpty
          ? locationId
          : _selectedLocationOption;
      _profileBuildingId = buildingId.isNotEmpty
          ? buildingId
          : _selectedBuildingOption;

      final parking = (selected['parking_no'] ?? '').toString().trim();
      if (parking.isNotEmpty && _parkingController.text.trim().isEmpty) {
        _parkingController.text = parking;
      }
    } else {
      _profileLocationId = _selectedLocationOption;
      _profileBuildingId = _selectedBuildingOption;
    }
  }

  void _setInitialAddressSelection() {
    if (_profileAddresses.isEmpty) return;

    Map<String, dynamic>? selected;

    // Residential booking should prioritize residence profile location data.
    if (_profileLocationId.trim().isNotEmpty &&
        _profileBuildingId.trim().isNotEmpty) {
      for (final a in _profileAddresses) {
        final addressLocationId = _extractId(a['location']);
        final addressBuildingId = _extractId(a['building']);
        final flatMatches =
            _profileFlatNo.trim().isEmpty ||
            _addressFlat(a).toLowerCase() == _profileFlatNo.toLowerCase();

        if (addressLocationId == _profileLocationId &&
            addressBuildingId == _profileBuildingId &&
            flatMatches) {
          selected = a;
          break;
        }
      }
    }

    selected ??= _findAddressBySelection(
      location: _profileLocationName,
      building: _profileBuildingName,
      flat: _profileFlatNo,
    );

    // Fallback to default mobile address only when no profile match exists.
    if (selected == null) {
      for (final a in _profileAddresses) {
        if (a['isDefault'] == true) {
          selected = a;
          break;
        }
      }
    }

    selected ??= _profileAddresses.first;

    _selectedLocationOption = _addressLocation(selected);
    _selectedBuildingOption = _addressBuilding(selected);
    _selectedFlatOption = _addressFlat(selected);
    _applyAddressFromSelection();
  }

  Future<List<Map<String, dynamic>>> _fetchResidenceLocations() async {
    try {
      final res = await ApiService.get('customer/locations?limit=5000', context);
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        return (body['data'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<List<Map<String, dynamic>>> _fetchResidenceBuildings(
    String locationId,
  ) async {
    if (locationId.trim().isEmpty) return [];
    try {
      final res = await ApiService.get(
        'customer/buildings?location_id=$locationId&limit=5000',
        context,
      );
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        return (body['data'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveResidenceLocationInline() async {
    final flatNo = _flatNoInlineController.text.trim();
    if (_profileLocationId.trim().isEmpty ||
        _profileBuildingId.trim().isEmpty ||
        flatNo.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location, Building and Flat No are required.'),
          ),
        );
      }
      return;
    }

    try {
      final body = {
        'location': _profileLocationId,
        'building': _profileBuildingId,
        'flat_no': flatNo,
      };

      final res = await ApiService.put(
        'customer/auth/update-profile',
        body,
        context,
      );
      if (res.statusCode == 200) {
        await _loadProfileLocationBuilding();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location details saved successfully.'),
              backgroundColor: Color(0xFF4CAF50),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Save location details error: $e');
    }
  }

  String _getPackageAmount(String? packageName) =>
      packageName == null ? '0' : (_getPricingForPackage(packageName) ?? '0');

  void _updateDaysDisplay() {
    _selectDaysController.text = selectedDays.isEmpty
        ? ''
        : selectedDays.join(', ');
  }

  // -- Lifecycle --

  @override
  void initState() {
    super.initState();
    for (final c in [
      _parkingController,
      _selectDaysController,
      _startDateController,
    ]) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }

    _loadPricingData();
    _loadSelectedVehicle();
    _loadProfileLocationBuilding();
  }

  Future<void> _loadProfileLocationBuilding() async {
    try {
      final meRes = await ApiService.get('customer/auth/me', context);

      String locationId = '';
      String buildingId = '';
      String locationName = '';
      String buildingName = '';
      String flatNo = '';
      if (meRes.statusCode == 200) {
        final meBody = json.decode(meRes.body);
        final data = meBody['data'] as Map<String, dynamic>? ?? {};
        locationId = data['location']?.toString() ?? '';
        buildingId = data['building']?.toString() ?? '';
        final locationData =
            data['locationData'] as Map<String, dynamic>? ?? {};
        final buildingData =
            data['buildingData'] as Map<String, dynamic>? ?? {};
        locationName = locationData['address']?.toString() ?? '';
        buildingName = buildingData['name']?.toString() ?? '';
        flatNo = data['flat_no']?.toString() ?? '';
      }

      // Residential booking should use residence profile details only,
      // not mobile booking addresses.
      final addresses =
          (locationName.trim().isNotEmpty && buildingName.trim().isNotEmpty)
          ? [
              {
                'location': locationId,
                'location_name': locationName,
                'address': locationName,
                'building': buildingId,
                'building_name': buildingName,
                'flat_no': flatNo,
                'isDefault': true,
              },
            ]
          : <Map<String, dynamic>>[];

      final locations = await _fetchResidenceLocations();
      final buildings = await _fetchResidenceBuildings(locationId);

      if (locationName.trim().isEmpty && locationId.trim().isNotEmpty) {
        final matchedLocation = locations.firstWhere(
          (l) => (l['_id'] ?? '').toString() == locationId,
          orElse: () => <String, dynamic>{},
        );
        locationName = (matchedLocation['address'] ?? '').toString();
      }

      if (buildingName.trim().isEmpty && buildingId.trim().isNotEmpty) {
        final matchedBuilding = buildings.firstWhere(
          (b) => (b['_id'] ?? '').toString() == buildingId,
          orElse: () => <String, dynamic>{},
        );
        buildingName = (matchedBuilding['name'] ?? '').toString();
      }

      if (!mounted) return;
      setState(() {
        _profileLocationId = locationId;
        _profileBuildingId = buildingId;
        _profileLocationName = locationName;
        _profileBuildingName = buildingName;
        _profileFlatNo = flatNo;
        _flatNoInlineController.text = flatNo;
        _residenceLocations = locations;
        _residenceBuildings = buildings;
        _profileAddresses = addresses;

        if (_profileAddresses.isNotEmpty) {
          _setInitialAddressSelection();
        }
      });
    } catch (e) {
      debugPrint('Error loading profile location/building: $e');
    }
  }

  Future<void> _openProfileAddressEditor() async {
    List<Map<String, dynamic>> locations = [];
    List<Map<String, dynamic>> buildings = [];
    bool loadingLocations = true;
    bool loadingBuildings = false;

    String? selectedLocationId = _profileLocationId.trim().isNotEmpty
        ? _profileLocationId
        : null;
    String? selectedBuildingId = _profileBuildingId.trim().isNotEmpty
        ? _profileBuildingId
        : null;
    final flatNoCtrl = TextEditingController(text: _profileFlatNo);

    Future<List<Map<String, dynamic>>> fetchLocations() async {
      try {
        final res = await ApiService.get(
          'customer/locations?limit=5000',
          context,
        );
        if (res.statusCode == 200) {
          final body = json.decode(res.body);
          return (body['data'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } catch (_) {}
      return [];
    }

    Future<List<Map<String, dynamic>>> fetchBuildings(String locationId) async {
      try {
        final res = await ApiService.get(
          'customer/buildings?location_id=$locationId&limit=5000',
          context,
        );
        if (res.statusCode == 200) {
          final body = json.decode(res.body);
          return (body['data'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } catch (_) {}
      return [];
    }

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            if (loadingLocations) {
              loadingLocations = false;
              fetchLocations().then((locs) async {
                if (!ctx.mounted) return;
                setDialogState(() {
                  locations = locs;
                });

                if (selectedLocationId != null) {
                  setDialogState(() => loadingBuildings = true);
                  final blds = await fetchBuildings(selectedLocationId!);
                  if (!ctx.mounted) return;
                  setDialogState(() {
                    buildings = blds;
                    loadingBuildings = false;
                    if (selectedBuildingId != null &&
                        !buildings.any((b) => b['_id'] == selectedBuildingId)) {
                      selectedBuildingId = null;
                    }
                  });
                }
              });
            }

            return AlertDialog(
              title: const Text('Edit Location Details'),
              content: SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LOCATION',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF8E8E93),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value:
                                selectedLocationId != null &&
                                    locations.any(
                                      (l) => l['_id'] == selectedLocationId,
                                    )
                                ? selectedLocationId
                                : null,
                            hint: const Text('Select Location'),
                            isExpanded: true,
                            items: locations
                                .map(
                                  (loc) => DropdownMenuItem<String>(
                                    value: loc['_id']?.toString(),
                                    child: Text(
                                      (loc['address'] ?? 'Unknown').toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) async {
                              setDialogState(() {
                                selectedLocationId = val;
                                selectedBuildingId = null;
                                buildings = [];
                                loadingBuildings = true;
                              });
                              final blds = await fetchBuildings(val ?? '');
                              if (!ctx.mounted) return;
                              setDialogState(() {
                                buildings = blds;
                                loadingBuildings = false;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'BUILDING',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF8E8E93),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: loadingBuildings
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value:
                                      selectedBuildingId != null &&
                                          buildings.any(
                                            (b) =>
                                                b['_id'] == selectedBuildingId,
                                          )
                                      ? selectedBuildingId
                                      : null,
                                  hint: Text(
                                    selectedLocationId == null
                                        ? 'Select Location First'
                                        : 'Select Building',
                                  ),
                                  isExpanded: true,
                                  items: buildings
                                      .map(
                                        (bld) => DropdownMenuItem<String>(
                                          value: bld['_id']?.toString(),
                                          child: Text(
                                            (bld['name'] ?? 'Unknown')
                                                .toString(),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: selectedLocationId == null
                                      ? null
                                      : (val) {
                                          setDialogState(() {
                                            selectedBuildingId = val;
                                          });
                                        },
                                ),
                              ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'FLAT NO',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF8E8E93),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: flatNoCtrl,
                        decoration: InputDecoration(
                          hintText: 'Enter flat number',
                          filled: true,
                          fillColor: const Color(0xFFF5F5F5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final flatNo = flatNoCtrl.text.trim();
                    if ((selectedLocationId ?? '').isEmpty ||
                        (selectedBuildingId ?? '').isEmpty ||
                        flatNo.isEmpty) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Location, Building and Flat No are required.',
                            ),
                          ),
                        );
                      }
                      return;
                    }

                    try {
                      final body = <String, dynamic>{
                        'location': selectedLocationId,
                        'building': selectedBuildingId,
                        'flat_no': flatNo,
                      };
                      final res = await ApiService.put(
                        'customer/auth/update-profile',
                        body,
                        context,
                      );

                      if (res.statusCode == 200) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadProfileLocationBuilding();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Location details saved successfully.',
                              ),
                              backgroundColor: Color(0xFF4CAF50),
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      debugPrint('Save location details error: $e');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF312F67),
                  ),
                  child: const Text(
                    'Save',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    flatNoCtrl.dispose();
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
        preferredServiceType: 'residence',
      );
      if (!mounted) return;

      setState(() {
        _selectedVehicleType = BookingStorage.getVehicleType(vehicle);
        final brandName = vehicle['brandName'] ?? '';
        final vehicleName = vehicle['vehicleName'] ?? '';
        _vehicleDisplay = '$brandName $vehicleName'.trim();
        if (_vehicleDisplay.isEmpty) {
          _vehicleDisplay = vehicle['registration_no'] ?? 'Vehicle';
        }
        if (_parkingController.text.trim().isEmpty &&
            (savedParking ?? '').trim().isNotEmpty) {
          _parkingController.text = savedParking!.trim();
        }
        _updatePackagePricing();
      });
    }
  }

  @override
  void dispose() {
    _flatNoInlineController.dispose();
    _parkingController.dispose();
    _selectDaysController.dispose();
    _startDateController.dispose();
    super.dispose();
  }

  // -- Days multi-select dialog --

  Future<void> _openDaysMultiSelection() async {
    if (selectedPackage == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a package first.')),
        );
      }
      return;
    }
    if (_isDailySelected) return;
    List<String> temp = List<String>.from(selectedDays);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            contentPadding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.6,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(height: 1, color: Colors.grey.shade300),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: _daysOptions.map((day) {
                            final isSelected = temp.contains(day);
                            return InkWell(
                              onTap: () {
                                setModalState(() {
                                  final isOne =
                                      selectedPackage == 'One Time' ||
                                      selectedPackage == 'Once';
                                  final maxAllowed = isOne
                                      ? 1
                                      : selectedPackage == 'Twice'
                                      ? 2
                                      : selectedPackage == 'Thrice'
                                      ? 3
                                      : 7;
                                  if (isSelected) {
                                    temp.remove(day);
                                  } else if (isOne) {
                                    temp.clear();
                                    temp.add(day);
                                  } else if (temp.length < maxAllowed) {
                                    temp.add(day);
                                  } else {
                                    if (temp.isNotEmpty) temp.removeAt(0);
                                    temp.add(day);
                                  }
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: isSelected
                                              ? const Color(0xFF312F67)
                                              : Colors.grey.shade400,
                                          width: 2,
                                        ),
                                        color: isSelected
                                            ? const Color(0xFF312F67)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: isSelected
                                          ? const Icon(
                                              Icons.check,
                                              color: Colors.white,
                                              size: 16,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      day,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                  Container(height: 1, color: Colors.grey.shade300),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text(
                            'CANCEL',
                            style: TextStyle(
                              color: Color(0xFF312F67),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              selectedDays = List<String>.from(temp);
                              _updateDaysDisplay();

                              if (_startDateController.text.trim().isNotEmpty &&
                                  !_isStartDateValidForSelectedDays()) {
                                _startDateController.clear();
                              }
                            });
                            Navigator.of(ctx).pop();
                          },
                          child: const Text(
                            'SUBMIT',
                            style: TextStyle(
                              color: Color(0xFF312F67),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // -- Date picker --

  Future<void> _pickDate(BuildContext ctx) async {
    if (selectedPackage == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a package first.')),
        );
      }
      return;
    }

    if (!_isDailySelected && selectedDays.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select days first.')),
        );
      }
      return;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lastDate = DateTime(now.year + 2);

    final allowedWeekdays = _isDailySelected
        ? <int>{}
        : selectedDays.map(_weekdayForDayLabel).whereType<int>().toSet();

    DateTime initialDate = today;
    if (allowedWeekdays.isNotEmpty) {
      while (!allowedWeekdays.contains(initialDate.weekday) &&
          !initialDate.isAfter(lastDate)) {
        initialDate = initialDate.add(const Duration(days: 1));
      }
      if (initialDate.isAfter(lastDate)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No valid start date available.')),
          );
        }
        return;
      }
    }

    final picked = await showDatePicker(
      context: ctx,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
      selectableDayPredicate: (day) {
        if (day.isBefore(today)) return false;
        if (allowedWeekdays.isEmpty) return true;
        return allowedWeekdays.contains(day.weekday);
      },
    );
    if (picked == null) return;
    final time = await showTimePicker(
      context: ctx,
      initialTime: TimeOfDay.now(),
    );
    if (time != null) {
      final hh = time.hour.toString().padLeft(2, '0');
      final mm = time.minute.toString().padLeft(2, '0');
      setState(() {
        _startDateController.text =
            '${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year} $hh:$mm';
      });
    } else {
      setState(() {
        _startDateController.text =
            '${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year}';
      });
    }
  }

  // -- Build --

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RichScaffold(
        backgroundColor: Colors.white,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight + 36),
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
                    'Residential Service',
                    style: TextStyle(fontSize: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildSectionCard(
                  child: Column(
                    children: [
                      _buildProfileAddressSection(),
                      const SizedBox(height: 16),
                      _field(
                        'Parking Number',
                        _parkingController,
                        'Enter parking number',
                        keyboard: TextInputType.number,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            color: Color(0xFF312F67),
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Package',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1C2340),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_availablePackages.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF4E5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFFD8A8)),
                          ),
                          child: const Text(
                            'No residence packages configured in admin pricing.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF8A5A00),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _availablePackages.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: 2.8,
                              ),
                          itemBuilder: (context, index) {
                            final package = _availablePackages[index];
                            return _packageCard(
                              package,
                              _packagePricing[package] ?? '0',
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // -- Days & Date --
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildSectionCard(
                  child: Column(
                    children: [
                      if (!_isDailySelected) ...[
                        GestureDetector(
                          onTap: _openDaysMultiSelection,
                          child: AbsorbPointer(
                            child: _field(
                              'Select Days',
                              _selectDaysController,
                              selectedDays.isEmpty
                                  ? 'Select Days'
                                  : selectedDays.join(', '),
                              suffix: Icons.arrow_drop_down,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      GestureDetector(
                        onTap: () => _pickDate(context),
                        child: AbsorbPointer(
                          child: _field(
                            'Start Date',
                            _startDateController,
                            'Select Date & Time',
                            suffix: Icons.access_time,
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),

                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _isFormValid() ? _onNext : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF312F67),
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: Colors.grey.shade300,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          child: const Text(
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
      ),
    );
  }

  // -- Next handler --

  Future<void> _onNext() async {
    final parking = _parkingController.text.trim();
    final startDate = _startDateController.text.trim();

    if (!_hasRequiredProfileAddress()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please set Location, Building and Flat in Profile to continue.',
            ),
          ),
        );
      }
      return;
    }

    if (_isDailySelected) {
      selectedDays = List<String>.from(_daysOptions);
      _updateDaysDisplay();
    }

    final parsedDate = _parseStartDateValue();
    if (parsedDate == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a valid start date.')),
        );
      }
      return;
    }

    if (!_isDailySelected && !_isStartDateValidForSelectedDays()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Start date must match selected day(s).'),
          ),
        );
      }
      return;
    }

    final amount = _getPackageAmount(selectedPackage);
    final frequency = BookingStorage.packageToFrequency(selectedPackage);
    final scheduleType = BookingStorage.packageToScheduleType(selectedPackage);

    final locationId = _profileLocationId;
    final buildingId = _profileBuildingId;
    final locationText = _profileLocationName;
    final buildingText = _profileBuildingName;
    final flatText = _profileFlatNo;

    const dayToNumber = {
      'Sun': 0,
      'Mon': 1,
      'Tue': 2,
      'Wed': 3,
      'Thu': 4,
      'Fri': 5,
      'Sat': 6,
    };

    List<Map<String, dynamic>> scheduleDays = [];
    for (final day in selectedDays) {
      scheduleDays.add({'day': day, 'value': dayToNumber[day]});
    }

    await BookingStorage.setBookingData({
      'service_type': 'residence',
      'residence_type': 'residential',
      'location': locationId,
      'location_name': locationText,
      'address': locationText,
      'building': buildingId,
      'building_name': buildingText,
      'flat_no': flatText,
      'parking_no': parking,
      'schedule_type': scheduleType,
      'frequency': frequency,
      'type': frequency,
      'start_date': parsedDate?.toIso8601String() ?? '',
      'date': parsedDate?.toIso8601String() ?? '',
      'schedule_days': scheduleDays,
      'selected_package': selectedPackage,
      'amount': amount,
      'package_name': selectedPackage,
    });

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BookingReviewScreen()),
      );
    }
  }

  Widget _buildSectionCard({required Widget child}) {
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

  Widget _buildProfileAddressSection() {
    final hasAddress =
        _profileLocationId.trim().isNotEmpty &&
        _profileBuildingId.trim().isNotEmpty &&
        _flatNoInlineController.text.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: hasAddress
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF4F7FF), Color(0xFFEEF3FF)],
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFF8EC), Color(0xFFFFF2DD)],
              ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasAddress ? const Color(0xFFD8DFF7) : const Color(0xFFFFD8A8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Location Details',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: hasAddress
                  ? const Color(0xFF312F67)
                  : const Color(0xFF8A5A00),
            ),
          ),
          const SizedBox(height: 10),
          _dropdownField(
            label: 'Location',
            value: _profileLocationId.trim().isEmpty
                ? null
                : _profileLocationId,
            hint: 'Select Location',
            options: _residenceLocations
                .map((e) => (e['_id'] ?? '').toString())
                .where((id) => id.isNotEmpty)
                .toList(),
            onChanged: (value) async {
              if (value == null) return;
              final selectedLocation = _residenceLocations.firstWhere(
                (l) => (l['_id'] ?? '').toString() == value,
                orElse: () => <String, dynamic>{},
              );

              setState(() {
                _loadingResidenceBuildings = true;
                _profileLocationId = value;
                _profileLocationName = (selectedLocation['address'] ?? '')
                    .toString();
                _profileBuildingId = '';
                _profileBuildingName = '';
                _profileFlatNo = '';
                _flatNoInlineController.clear();
                _residenceBuildings = [];
              });

              final buildings = await _fetchResidenceBuildings(value);
              if (!mounted) return;
              setState(() {
                _loadingResidenceBuildings = false;
                _residenceBuildings = buildings;
              });
            },
          ),
          const SizedBox(height: 10),
          _dropdownField(
            label: 'Building',
            value: _profileBuildingId.trim().isEmpty
                ? null
                : _profileBuildingId,
            hint: 'Select Building',
            options: _residenceBuildings
                .map((e) => (e['_id'] ?? '').toString())
                .where((id) => id.isNotEmpty)
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              final selectedBuilding = _residenceBuildings.firstWhere(
                (b) => (b['_id'] ?? '').toString() == value,
                orElse: () => <String, dynamic>{},
              );
              setState(() {
                _profileBuildingId = value;
                _profileBuildingName = (selectedBuilding['name'] ?? '')
                    .toString();
                _profileFlatNo = '';
                _flatNoInlineController.clear();
              });
            },
          ),
          const SizedBox(height: 10),
          _field(
            'Flat No',
            _flatNoInlineController,
            'Enter flat number',
            keyboard: TextInputType.text,
          ),
          if (_profileAddresses.isEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'No location details found in Profile. Update Location, Building and Flat No in Profile.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF8A5A00),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _saveResidenceLocationInline,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF312F67)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Add Here and Save to Profile'),
              ),
            ),
          ] else if (!hasAddress) ...[
            const SizedBox(height: 10),
            const Text(
              'Select Location, Building and Flat to continue.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF8A5A00),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _saveResidenceLocationInline,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF312F67)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Edit Here and Save to Profile'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dropdownField({
    required String label,
    required String? value,
    required String hint,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    final safeValue = value != null && options.contains(value) ? value : null;

    String _labelForOption(String optionValue) {
      final location = _residenceLocations.firstWhere(
        (l) => (l['_id'] ?? '').toString() == optionValue,
        orElse: () => <String, dynamic>{},
      );
      if (location.isNotEmpty) {
        return (location['address'] ?? optionValue).toString();
      }

      final building = _residenceBuildings.firstWhere(
        (b) => (b['_id'] ?? '').toString() == optionValue,
        orElse: () => <String, dynamic>{},
      );
      if (building.isNotEmpty) {
        return (building['name'] ?? optionValue).toString();
      }

      return optionValue;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF3B4462),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: safeValue,
          isExpanded: true,
          icon: const Icon(Icons.arrow_drop_down),
          hint: Text(hint),
          items: options
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(
                    _labelForOption(item),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: options.isEmpty ? null : onChanged,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFFFFFFF),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD9DEEF)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD9DEEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF312F67)),
            ),
          ),
        ),
      ],
    );
  }

  // -- Reusable widgets --

  Widget _field(
    String label,
    TextEditingController controller,
    String hint, {
    TextInputType? keyboard,
    IconData? suffix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF3B4462),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboard,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
            filled: true,
            fillColor: const Color(0xFFFFFFFF),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            suffixIcon: suffix != null
                ? Icon(suffix, color: Colors.grey)
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD9DEEF)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD9DEEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF312F67)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _packageCard(String title, String price) {
    final isActive = selectedPackage == title;
    final displayTitle = title == 'Once' ? 'Once/Week' : title;
    return GestureDetector(
      onTap: () => setState(() {
        selectedPackage = title;
        selectedDays.clear();
        _updateDaysDisplay();
        _startDateController.clear();
      }),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: isActive
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2A2B7A), Color(0xFF3B48A8)],
                )
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFF)],
                ),
          border: Border.all(
            color: isActive ? const Color(0xFF2E3F9D) : const Color(0xFFD8DEF2),
            width: isActive ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF312F67).withValues(alpha: 0.11),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Text(
                displayTitle,
                style: TextStyle(
                  fontSize: 14,
                  color: isActive ? Colors.white : Colors.black87,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Text(
                '₹$price',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isActive ? Colors.white : const Color(0xFF312F67),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
