import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/activity_tracker.dart';

class OneWashScreen extends StatefulWidget {
  const OneWashScreen({super.key});

  @override
  State<OneWashScreen> createState() => _OneWashScreenState();
}

class _OneWashScreenState extends State<OneWashScreen> {
  // Data
  List<dynamic> _vehicles = [];
  List<dynamic> _malls = [];
  List<dynamic> _buildings = [];
  List<dynamic> _pricing = [];

  // Selected
  Map<String, dynamic>? _selectedVehicle;
  Map<String, dynamic>? _selectedLocation;
  String _locationType = 'mall'; // mall or building
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));

  // Residence-only fields
  String _flatNo = '';
  String _parkingNo = '';
  String _scheduleType = 'daily';
  final List<String> _scheduleDays = [];

  bool _isLoading = true;
  bool _isSubmitting = false;

  // Dark theme colors
  static const Color _bgDark = Color(0xFF1A1A2E);
  static const Color _cardDark = Color(0xFF16213E);
  static const Color _accentBlue = Color(0xFF29C3FC);

  @override
  void initState() {
    super.initState();
    activityTracker.enterScreen('OneWash', path: '/onewash');
    _loadData();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final futures = await Future.wait([
        ApiService.get('customer/vehicles/', context),
        ApiService.get('customer/malls/', context),
        ApiService.get('customer/buildings/', context),
        ApiService.get('customer/pricing/', context),
      ]);

      if (futures[0].statusCode == 200) {
        _vehicles = jsonDecode(futures[0].body)['data'] ?? [];
      }
      if (futures[1].statusCode == 200) {
        _malls = jsonDecode(futures[1].body)['data'] ?? [];
      }
      if (futures[2].statusCode == 200) {
        _buildings = jsonDecode(futures[2].body)['data'] ?? [];
      }
      if (futures[3].statusCode == 200) {
        _pricing = jsonDecode(futures[3].body)['data'] ?? [];
      }
    } catch (e) {
      debugPrint('OneWash load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  double _getPrice() {
    if (_selectedLocation == null) return 0;
    for (var p in _pricing) {
      if (_locationType == 'mall' && p['mall'] != null) {
        final mallId = p['mall'] is Map ? p['mall']['_id'] : p['mall'];
        if (mallId == _selectedLocation!['_id']) {
          return (p['amount'] ?? 0).toDouble();
        }
      }
      if (_locationType == 'building' && p['building'] != null) {
        final bId = p['building'] is Map ? p['building']['_id'] : p['building'];
        if (bId == _selectedLocation!['_id']) {
          return (p['amount'] ?? 0).toDouble();
        }
      }
    }
    return (_selectedLocation!['amount'] ?? 0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      backgroundColor: _bgDark,
      body: _isLoading
          ? Container(
              color: _bgDark,
              child: const Center(
                child: CircularProgressIndicator(color: _accentBlue),
              ),
            )
          : Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildVehicleSelector(),
                        const SizedBox(height: 20),
                        _buildLocationTypeToggle(),
                        const SizedBox(height: 16),
                        _buildLocationSelector(),
                        if (_locationType == 'building') ...[
                          const SizedBox(height: 16),
                          _buildResidenceFields(),
                        ],
                        const SizedBox(height: 20),
                        _buildDateSelector(),
                        const SizedBox(height: 24),
                        _buildPriceSummary(),
                        const SizedBox(height: 24),
                        _buildBookButton(),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A237E), Color(0xFF312F67), Color(0xFF1A1A2E)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () =>
                        Navigator.pushReplacementNamed(context, '/dashboard'),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Text(
                      'Book a Wash',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _accentBlue.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.local_car_wash,
                          color: _accentBlue,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_vehicles.length}',
                          style: const TextStyle(
                            color: _accentBlue,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Book a one-time car wash at your preferred location',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: _accentBlue, size: 20),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Select Vehicle', Icons.directions_car),
        if (_vehicles.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _cardDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.05)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.directions_car_outlined,
                  size: 40,
                  color: Colors.white24,
                ),
                const SizedBox(height: 8),
                const Text(
                  'No vehicles found',
                  style: TextStyle(color: Colors.white38),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, '/choose-vehicle-type'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accentBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Add Vehicle',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          )
        else
          ...(_vehicles.map((v) {
            final isSelected = _selectedVehicle?['_id'] == v['_id'];
            final name = v['vehicleName'] ?? v['registration_no'] ?? 'Vehicle';
            final regNo = v['registration_no'] ?? '';

            return GestureDetector(
              onTap: () => setState(() => _selectedVehicle = v),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isSelected ? _accentBlue.withOpacity(0.12) : _cardDark,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? _accentBlue
                        : Colors.white.withOpacity(0.08),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _accentBlue.withOpacity(0.15)
                            : Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        v['vehicle_type'] == '2wheeler'
                            ? Icons.two_wheeler
                            : Icons.directions_car,
                        color: isSelected ? _accentBlue : Colors.white38,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isSelected ? _accentBlue : Colors.white,
                            ),
                          ),
                          if (regNo.isNotEmpty)
                            Text(
                              regNo,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withOpacity(0.5),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (isSelected)
                      const Icon(
                        Icons.check_circle,
                        color: _accentBlue,
                        size: 22,
                      ),
                  ],
                ),
              ),
            );
          }).toList()),
      ],
    );
  }

  Widget _buildLocationTypeToggle() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() {
              _locationType = 'mall';
              _selectedLocation = null;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: _locationType == 'mall'
                    ? const LinearGradient(
                        colors: [Color(0xFF29C3FC), Color(0xFF1A8FD6)],
                      )
                    : null,
                color: _locationType == 'mall' ? null : _cardDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _locationType == 'mall'
                      ? _accentBlue
                      : Colors.white.withOpacity(0.08),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shopping_bag,
                    color: _locationType == 'mall'
                        ? Colors.white
                        : Colors.white38,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Mall',
                    style: TextStyle(
                      color: _locationType == 'mall'
                          ? Colors.white
                          : Colors.white38,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() {
              _locationType = 'building';
              _selectedLocation = null;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: _locationType == 'building'
                    ? const LinearGradient(
                        colors: [Color(0xFF29C3FC), Color(0xFF1A8FD6)],
                      )
                    : null,
                color: _locationType == 'building' ? null : _cardDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _locationType == 'building'
                      ? _accentBlue
                      : Colors.white.withOpacity(0.08),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.apartment,
                    color: _locationType == 'building'
                        ? Colors.white
                        : Colors.white38,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Building',
                    style: TextStyle(
                      color: _locationType == 'building'
                          ? Colors.white
                          : Colors.white38,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationSelector() {
    final locations = _locationType == 'mall' ? _malls : _buildings;
    final locationLabel = _locationType == 'mall' ? 'Mall' : 'Building';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Select $locationLabel', Icons.location_on),
        if (locations.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _cardDark,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'No ${locationLabel.toLowerCase()}s available',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: _cardDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                dropdownColor: _cardDark,
                hint: Text(
                  'Choose $locationLabel',
                  style: const TextStyle(color: Colors.white38),
                ),
                value: _selectedLocation?['_id'],
                style: const TextStyle(color: Colors.white, fontSize: 14),
                icon: const Icon(
                  Icons.keyboard_arrow_down,
                  color: Colors.white38,
                ),
                items: locations.map<DropdownMenuItem<String>>((loc) {
                  return DropdownMenuItem(
                    value: loc['_id'] as String?,
                    child: Text(loc['name'] ?? 'Unknown'),
                  );
                }).toList(),
                onChanged: (id) {
                  final loc = locations.firstWhere((l) => l['_id'] == id);
                  setState(() => _selectedLocation = loc);
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildResidenceFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Residence Details', Icons.home),
        Container(
          decoration: BoxDecoration(
            color: _cardDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: TextField(
            onChanged: (v) => _flatNo = v,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Flat / Villa No',
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
              prefixIcon: Icon(
                Icons.home_outlined,
                color: Colors.white.withOpacity(0.3),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: _cardDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: TextField(
            onChanged: (v) => _parkingNo = v,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Parking No',
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
              prefixIcon: Icon(
                Icons.local_parking,
                color: Colors.white.withOpacity(0.3),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _buildSectionTitle('Schedule', Icons.schedule),
        Row(
          children: ['daily', 'alternate', 'weekly'].map((type) {
            final isSelected = _scheduleType == type;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _scheduleType = type),
                child: Container(
                  margin: EdgeInsets.only(right: type != 'weekly' ? 8 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _accentBlue.withOpacity(0.15)
                        : _cardDark,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? _accentBlue
                          : Colors.white.withOpacity(0.08),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      type[0].toUpperCase() + type.substring(1),
                      style: TextStyle(
                        color: isSelected ? _accentBlue : Colors.white54,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (_scheduleType == 'weekly') ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((
              day,
            ) {
              final isSelected = _scheduleDays.contains(day);
              return GestureDetector(
                onTap: () => setState(() {
                  if (isSelected) {
                    _scheduleDays.remove(day);
                  } else {
                    _scheduleDays.add(day);
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _accentBlue.withOpacity(0.15)
                        : _cardDark,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? _accentBlue
                          : Colors.white.withOpacity(0.08),
                    ),
                  ),
                  child: Text(
                    day,
                    style: TextStyle(
                      color: isSelected ? _accentBlue : Colors.white54,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildDateSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Select Date', Icons.calendar_today),
        GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _selectedDate,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 60)),
              builder: (ctx, child) => Theme(
                data: ThemeData.dark().copyWith(
                  colorScheme: const ColorScheme.dark(
                    primary: _accentBlue,
                    surface: Color(0xFF16213E),
                  ),
                ),
                child: child!,
              ),
            );
            if (picked != null) setState(() => _selectedDate = picked);
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _cardDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_month, color: _accentBlue, size: 22),
                const SizedBox(width: 12),
                Text(
                  '${_selectedDate.day.toString().padLeft(2, '0')}/${_selectedDate.month.toString().padLeft(2, '0')}/${_selectedDate.year}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.edit_outlined,
                  color: Colors.white.withOpacity(0.3),
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPriceSummary() {
    final price = _getPrice();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF312F67), Color(0xFF1A237E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accentBlue.withOpacity(0.2)),
        boxShadow: [
          BoxShadow(
            color: _accentBlue.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Estimated Price',
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            price > 0 ? '₹${price.toStringAsFixed(0)}' : 'Select location',
            style: TextStyle(
              fontSize: price > 0 ? 32 : 18,
              fontWeight: FontWeight.bold,
              color: price > 0 ? _accentBlue : Colors.white54,
            ),
          ),
          if (price > 0) ...[
            const SizedBox(height: 4),
            Text(
              'per wash',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withOpacity(0.4),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBookButton() {
    final canBook = _selectedVehicle != null && _selectedLocation != null;
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: canBook && !_isSubmitting ? _submitBooking : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: _accentBlue,
          disabledBackgroundColor: Colors.white.withOpacity(0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: canBook ? 6 : 0,
          shadowColor: _accentBlue.withOpacity(0.4),
        ),
        child: _isSubmitting
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Text(
                'Book Now',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
      ),
    );
  }

  Future<void> _submitBooking() async {
    setState(() => _isSubmitting = true);
    try {
      final body = <String, dynamic>{
        'vehicle': _selectedVehicle!['_id'],
        'service_type': _locationType == 'building' ? 'residence' : 'onewash',
        'start_date': _selectedDate.toIso8601String(),
        'amount': _getPrice(),
      };

      if (_locationType == 'mall') {
        body['mall'] = _selectedLocation!['_id'];
      } else {
        body['building'] = _selectedLocation!['_id'];
        body['flat_no'] = _flatNo;
        body['parking_no'] = _parkingNo;
        body['schedule_type'] = _scheduleType;
        if (_scheduleType == 'weekly') {
          body['schedule_days'] = _scheduleDays;
        }
      }

      final res = await ApiService.post('customer/bookings/', body, context);
      if (res.statusCode == 200 || res.statusCode == 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text('Booking created successfully!'),
                ],
              ),
              backgroundColor: const Color(0xFF4CAF50),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
          Navigator.pushReplacementNamed(context, '/scheduleJobs');
        }
      } else {
        final err = jsonDecode(res.body);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(err['message'] ?? 'Booking failed'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
