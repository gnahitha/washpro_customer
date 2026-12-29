import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/booking_storage.dart';
import '../../utils/parking_defaults.dart';
import 'booking_review_screen.dart';

class MallBookingScreen extends StatefulWidget {
  final List<dynamic> malls;
  const MallBookingScreen({super.key, required this.malls});

  @override
  State<MallBookingScreen> createState() => _MallBookingScreenState();
}

class _MallBookingScreenState extends State<MallBookingScreen> {
  final TextEditingController _selectedMallController = TextEditingController();
  final TextEditingController _parkingNumberController =
      TextEditingController();
  final TextEditingController _parkingFloorController =
      TextEditingController();
  final TextEditingController _selectedDateController = TextEditingController();
  final TextEditingController _serviceController = TextEditingController();

  List<dynamic> _services = const [];

  String? _selectedMallId;
  List<dynamic> _pricingData = [];
  Map<String, dynamic>? _vehicleData;
  Map<String, dynamic>? _selectedVehicle; // ignore: unused_field
  String _vehicleDisplay = '';

  bool get _canProceed =>
      _selectedMallId != null &&
      _selectedMallId!.isNotEmpty &&
      _parkingNumberController.text.trim().isNotEmpty &&
      _selectedDateController.text.trim().isNotEmpty &&
      _serviceController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadPricingData();
    _loadSelectedVehicle();
    for (final c in [
      _selectedMallController,
      _parkingNumberController,
      _parkingFloorController,
      _selectedDateController,
      _serviceController,
    ]) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }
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
        preferredServiceType: 'mall',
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
        if (_parkingNumberController.text.trim().isEmpty &&
            (savedParking ?? '').trim().isNotEmpty) {
          _parkingNumberController.text = savedParking!.trim();
        }
      });
    }
  }

  @override
  void dispose() {
    _selectedMallController.dispose();
    _parkingNumberController.dispose();
    _parkingFloorController.dispose();
    _selectedDateController.dispose();
    _serviceController.dispose();
    super.dispose();
  }

  Future<void> _loadPricingData() async {
    try {
      final vehicle = await BookingStorage.getSelectedVehicle();
      if (vehicle == null) return;

      final res = await ApiService.get('customer/pricing/', context);
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final data = body['data'] as List<dynamic>? ?? [];
        if (!mounted) return;
        setState(() {
          _pricingData = data;
          _vehicleData = vehicle;
          _updateServicesForSelectedMall();
        });
      }
    } catch (e) {
      debugPrint('Error loading pricing: $e');
    }
  }

  Future<String?> _getMallPricing(String mallId) async {
    if (_pricingData.isEmpty) return null;
    final mallPricing = _findMallPricing(mallId);
    if (mallPricing == null) return null;

    // Unified pricing - read flat 'onetime' first, fallback to legacy sedan/4x4
    if (mallPricing['onetime'] != null) {
      return mallPricing['onetime'].toString();
    }
    // Legacy fallback: try sedan/4x4 based on vehicle type
    final vehicleKey = BookingStorage.getVehicleType(_vehicleData) == '4x4'
        ? '4x4'
        : 'sedan';
    final vpRaw = mallPricing[vehicleKey];
    final vp = vpRaw is Map<String, dynamic>
        ? vpRaw
        : (vpRaw is Map ? Map<String, dynamic>.from(vpRaw) : null);
    return vp?['onetime']?.toString();
  }

  Map<String, dynamic>? _findMallPricing(String mallId) {
    for (final p in _pricingData) {
      if (p is! Map) continue;
      final m = p is Map<String, dynamic> ? p : Map<String, dynamic>.from(p);

      final serviceType = (m['service_type'] ?? '').toString().toLowerCase();
      if (serviceType != 'mall') continue;

      final mallField = m['mall'];
      final pricingMallId = mallField is Map
          ? (mallField['_id'] ?? '').toString()
          : (mallField ?? '').toString();

      if (pricingMallId == mallId) return m;
    }
    return null;
  }

  Map<String, dynamic>? _findMallByName(String name) {
    for (final mall in widget.malls) {
      if (mall is! Map) continue;
      final candidateName = (mall['name'] ?? '').toString();
      if (candidateName == name) {
        return mall is Map<String, dynamic>
            ? mall
            : Map<String, dynamic>.from(mall);
      }
    }
    return null;
  }

  List<_MallServiceOption> _buildServicesForMall(String mallId) {
    final pricing = _findMallPricing(mallId);
    if (pricing == null) {
      return const [
        _MallServiceOption(label: 'Onetime Wash', type: 'onetime', amount: ''),
      ];
    }

    final sedanData = pricing['sedan'] is Map ? pricing['sedan'] : null;
    final suvData = pricing['4x4'] is Map ? pricing['4x4'] : null;
    final washTypesRaw = pricing['wash_types'] ??
        (sedanData != null ? sedanData['wash_types'] : null) ??
        (suvData != null ? suvData['wash_types'] : null);

    final washTypes = washTypesRaw is Map<String, dynamic>
        ? washTypesRaw
        : (washTypesRaw is Map
              ? Map<String, dynamic>.from(washTypesRaw)
              : <String, dynamic>{});

    String asAmount(dynamic value) {
      if (value == null) return '';
      final txt = value.toString().trim();
      return txt;
    }

    final inside = asAmount(washTypes['inside']);
    var total = asAmount(washTypes['total']);
    final outside = asAmount(washTypes['outside'] ?? pricing['onetime']);
    final onetime = asAmount(pricing['onetime']);

    // If total is not set but inside and outside are, calculate total
    if (total.isEmpty && inside.isNotEmpty && outside.isNotEmpty) {
      final insideNum = num.tryParse(inside) ?? 0;
      final outsideNum = num.tryParse(outside) ?? 0;
      if (insideNum > 0 && outsideNum > 0) {
        total = (insideNum + outsideNum).toString();
      }
    }

    final options = <_MallServiceOption>[];

    if (outside.isNotEmpty) {
      options.add(
        _MallServiceOption(label: 'External', type: 'outside', amount: outside),
      );
    }

    if (inside.isNotEmpty) {
      options.add(
        _MallServiceOption(label: 'Internal', type: 'inside', amount: inside),
      );
    }

    if (total.isNotEmpty) {
      options.add(
        _MallServiceOption(
          label: 'Total (Internal+External)',
          type: 'total',
          amount: total,
        ),
      );
    }

    if (options.isEmpty && onetime.isNotEmpty) {
      options.add(
        _MallServiceOption(
          label: 'Onetime Wash',
          type: 'onetime',
          amount: onetime,
        ),
      );
    }

    if (options.isEmpty) {
      options.add(
        const _MallServiceOption(
          label: 'Onetime Wash',
          type: 'onetime',
          amount: '',
        ),
      );
    }

    return options;
  }

  void _updateServicesForSelectedMall() {
    if (_selectedMallId == null || _selectedMallId!.isEmpty) {
      _services = const [];
      _serviceController.clear();
      return;
    }

    final nextServices = _buildServicesForMall(_selectedMallId!);
    _services = nextServices;

    final selectedLabel = _serviceController.text.trim();
    final stillValid = nextServices.any((s) => s.label == selectedLabel);
    if (!stillValid) {
      _serviceController.clear();
    }
  }

  _MallServiceOption? _selectedServiceOption() {
    final label = _serviceController.text.trim();
    for (final option in _serviceOptions()) {
      if (option.label == label) return option;
    }
    return null;
  }

  List<_MallServiceOption> _serviceOptions() {
    return _services.map(_toServiceOption).toList();
  }

  _MallServiceOption _toServiceOption(dynamic raw) {
    if (raw is _MallServiceOption) return raw;

    if (raw is String) {
      final label = raw.trim();
      final normalized = label.toLowerCase();
      if (normalized == 'interior clean' ||
          normalized == 'internal' ||
          normalized == 'inside') {
        return const _MallServiceOption(
          label: 'Internal',
          type: 'inside',
          amount: '',
        );
      }
      if (normalized == 'exterior wash' ||
          normalized == 'external' ||
          normalized == 'outside') {
        return const _MallServiceOption(
          label: 'External',
          type: 'outside',
          amount: '',
        );
      }
      if (normalized == 'full service' ||
          normalized == 'total' ||
          normalized.contains('total') ||
          normalized.contains('internal+external')) {
        return const _MallServiceOption(
          label: 'Total (Internal+External)',
          type: 'total',
          amount: '',
        );
      }

      return _MallServiceOption(
        label: label.isEmpty ? 'Onetime Wash' : label,
        type: 'onetime',
        amount: '',
      );
    }

    if (raw is Map) {
      final map = raw is Map<String, dynamic>
          ? raw
          : Map<String, dynamic>.from(raw);
      return _MallServiceOption(
        label: (map['label'] ?? 'Onetime Wash').toString(),
        type: (map['type'] ?? 'onetime').toString(),
        amount: (map['amount'] ?? '').toString(),
      );
    }

    return _MallServiceOption(
      label: raw?.toString() ?? 'Onetime Wash',
      type: 'onetime',
      amount: '',
    );
  }

  List<String> _mallNameItems() {
    final names = <String>[];
    for (final mall in widget.malls) {
      if (mall is! Map) continue;
      final name = (mall['name'] ?? '').toString().trim();
      if (name.isNotEmpty) {
        names.add(name);
      }
    }
    return names;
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
    if (picked == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time != null) {
      final hh = time.hour.toString().padLeft(2, '0');
      final mm = time.minute.toString().padLeft(2, '0');
      _selectedDateController.text =
          '${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year} $hh:$mm';
    } else {
      _selectedDateController.text =
          '${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year}';
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hasMallSelected =
        _selectedMallId != null && _selectedMallId!.isNotEmpty;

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
                top: 12,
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
                            color: Colors.white.withOpacity(0.2),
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
                  const SizedBox(height: 4),
                  const Text(
                    'Spot Wash',
                    style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 10),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 25),
            child: _buildSectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.local_car_wash_rounded,
                        color: Color(0xFF312F67),
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Spot Wash Details',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1C2340),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _dropdownField(
                    label: "Selected Spot Wash Location / Mall",
                    controller: _selectedMallController,
                    hint: "Select Location / Mall",
                    items: _mallNameItems(),
                    onSelected: (val) {
                      final mall = _findMallByName(val);
                      if (mall != null) {
                        setState(() {
                          _selectedMallId = mall['_id']?.toString();
                          _updateServicesForSelectedMall();
                          _selectedDateController.clear();
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: _textField(
                          "Bay / Pillar No",
                          _parkingNumberController,
                          "e.g. P-14, A-22",
                          keyboard: TextInputType.text,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: _textField(
                          "Floor Level",
                          _parkingFloorController,
                          "e.g. B1, B2",
                          keyboard: TextInputType.text,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _dropdownField(
                    label: "Choose Service",
                    controller: _serviceController,
                    hint: hasMallSelected
                        ? "Select a service"
                        : "Select mall first",
                    items: hasMallSelected
                        ? _serviceOptions().map((s) => s.label).toList()
                        : const [],
                    enabled: hasMallSelected,
                    onSelected: (_) {},
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: hasMallSelected ? _pickDate : null,
                    child: AbsorbPointer(
                      child: _textField(
                        "Selected Date of service",
                        _selectedDateController,
                        hasMallSelected ? "Select Date" : "Select mall first",
                        suffix: Icons.calendar_month,
                        enabled: hasMallSelected,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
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
                      child: const Text('Next', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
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

  Future<void> _onNext() async {
    final parkingNo = _parkingNumberController.text.trim();
    final date = _selectedDateController.text.trim();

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

    // Refresh pricing if empty
    if (_pricingData.isEmpty) await _loadPricingData();
    final selectedService = _selectedServiceOption();
    final serviceAmount = selectedService?.amount ?? '';
    final fallbackPrice = await _getMallPricing(_selectedMallId!);
    final amount = serviceAmount.isNotEmpty
        ? serviceAmount
        : (fallbackPrice ?? '20');

    await BookingStorage.setBookingData({
      'service_type': 'mall',
      'mall': _selectedMallId,
      'parking_no': parkingNo,
      'parking_floor': _parkingFloorController.text.trim(),
      'date': parsedDate?.toIso8601String() ?? '',
      'amount': amount,
      'frequency': 'onetime',
      'type': selectedService?.type ?? 'onetime',
      'schedule_type': 'weekly',
      'package_name': selectedService?.label ?? 'Mall Service',
      'selected_package': selectedService?.label ?? 'Mall Service',
    });

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BookingReviewScreen()),
      );
    }
  }

  // ── Reusable widgets ──

  Widget _textField(
    String label,
    TextEditingController controller,
    String hint, {
    TextInputType? keyboard,
    IconData? suffix,
    bool enabled = true,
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
          enabled: enabled,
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
              borderSide: const BorderSide(color: Color(0xFF3D5AFE)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dropdownField({
    required String label,
    required TextEditingController controller,
    required String hint,
    required List<String> items,
    required ValueChanged<String> onSelected,
    bool enabled = true,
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
        GestureDetector(
          onTap: enabled
              ? () async {
                  final result = await showModalBottomSheet<String>(
                    context: context,
                    shape: const RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(20)),
                    ),
                    builder: (ctx) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 10),
                          Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  label,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF312F67),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Flexible(
                            child: ListView(
                              shrinkWrap: true,
                              children: items.map((item) {
                                final isSelected = controller.text == item;
                                return ListTile(
                                  title: Text(
                                    item,
                                    style: TextStyle(
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? const Color(0xFF312F67)
                                          : Colors.black87,
                                    ),
                                  ),
                                  trailing: isSelected
                                      ? const Icon(
                                          Icons.check_circle,
                                          color: Color(0xFF312F67),
                                        )
                                      : null,
                                  onTap: () => Navigator.pop(ctx, item),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                  if (result != null) {
                    controller.text = result;
                    onSelected(result);
                  }
                }
              : null,
          child: AbsorbPointer(
            child: TextField(
              controller: controller,
              enabled: enabled,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
                filled: true,
                fillColor: const Color(0xFFFFFFFF),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                suffixIcon: const Icon(
                  Icons.arrow_drop_down,
                  color: Colors.grey,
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
                  borderSide: const BorderSide(color: Color(0xFF3D5AFE)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MallServiceOption {
  final String label;
  final String type;
  final String amount;

  const _MallServiceOption({
    required this.label,
    required this.type,
    required this.amount,
  });
}
