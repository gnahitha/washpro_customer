import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../utils/activity_tracker.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<dynamic> _history = [];
  List<dynamic> _vehicles = [];
  Map<String, dynamic>? _selectedVehicle;
  bool _isLoading = true;
  bool _vehiclesLoaded = false;

  static const Color _darkBlue = Color(0xFF1A237E);

  @override
  void initState() {
    super.initState();
    activityTracker.enterScreen('History', path: '/history');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Check if vehicle was passed as argument
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _selectedVehicle = args;
        _loadHistory(args['_id']);
        _vehiclesLoaded = true;
        setState(() {});
      } else {
        _loadVehicles();
      }
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadVehicles() async {
    try {
      final res = await ApiService.get('customer/vehicles/', context);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _vehicles = data['data'] ?? [];
        if (_vehicles.isNotEmpty) {
          _selectedVehicle = _vehicles[0];
          _loadHistory(_vehicles[0]['_id']);
        } else {
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      debugPrint('Vehicles load error: $e');
      setState(() => _isLoading = false);
    }
    _vehiclesLoaded = true;
  }

  Future<void> _loadHistory(String? vehicleId) async {
    if (vehicleId == null) return;
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(
        'customer/history/vehicle/$vehicleId',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        setState(() {
          _history = data['data'] ?? [];
        });
      }
    } catch (e) {
      debugPrint('History load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      body: Column(
        children: [
          _buildHeader(),
          if (_vehiclesLoaded && _vehicles.isNotEmpty) _buildVehicleSelector(),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF1A237E)),
                  )
                : _buildHistoryList(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final vehicleName =
        _selectedVehicle?['vehicleName'] ??
        _selectedVehicle?['registration_no'] ??
        'Vehicle';

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A237E), Color(0xFF283593), Color(0xFF3949AB)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(
                      Icons.arrow_back_ios,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Wash History',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_history.length} washes',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                vehicleName,
                style: const TextStyle(color: Colors.white60, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVehicleSelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: SizedBox(
        height: 42,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: _vehicles.length,
          itemBuilder: (context, index) {
            final v = _vehicles[index];
            final isSelected = _selectedVehicle?['_id'] == v['_id'];
            final name = v['vehicleName'] ?? v['registration_no'] ?? 'Vehicle';

            return GestureDetector(
              onTap: () {
                setState(() => _selectedVehicle = v);
                _loadHistory(v['_id']);
              },
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? _darkBlue : Colors.grey[100],
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? _darkBlue : Colors.grey[300]!,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      v['vehicle_type'] == '2wheeler'
                          ? Icons.two_wheeler
                          : Icons.directions_car,
                      size: 16,
                      color: isSelected ? Colors.white : Colors.grey[600],
                    ),
                    const SizedBox(width: 6),
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSelected ? Colors.white : Colors.grey[700],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHistoryList() {
    if (_history.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history_outlined, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            const Text(
              'No wash history',
              style: TextStyle(
                fontSize: 16,
                color: Color(0xFF999999),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Wash records will appear here',
              style: TextStyle(fontSize: 13, color: Color(0xFFBBBBBB)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadHistory(_selectedVehicle?['_id']),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _history.length,
        itemBuilder: (context, index) => _buildHistoryCard(_history[index]),
      ),
    );
  }

  Widget _buildHistoryCard(Map<String, dynamic> job) {
    final status = (job['status'] ?? 'pending').toString().toLowerCase();
    final regNo = job['registration_no'] ?? '';
    final parkingNo = job['parking_no'] ?? '';
    final price = (job['price'] ?? 0).toDouble();
    final tips = (job['tips'] ?? 0).toDouble();
    final assignedDate = job['assignedDate'] ?? '';
    final completedDate = job['completedDate'] ?? '';

    // Building info
    String buildingName = '';
    if (job['building'] != null && job['building'] is Map) {
      buildingName = job['building']['name'] ?? '';
    }

    Color statusColor;
    IconData statusIcon;
    if (status == 'completed') {
      statusColor = const Color(0xFF4CAF50);
      statusIcon = Icons.check_circle;
    } else {
      statusColor = const Color(0xFFFF9800);
      statusIcon = Icons.schedule;
    }

    String formattedDate = '';
    final dateStr = completedDate.isNotEmpty ? completedDate : assignedDate;
    if (dateStr.isNotEmpty) {
      try {
        final dt = DateTime.parse(dateStr);
        formattedDate =
            '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
      } catch (_) {}
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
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
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(statusIcon, color: statusColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status == 'completed' ? 'Wash Completed' : 'Wash Pending',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    if (buildingName.isNotEmpty)
                      Text(
                        buildingName,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF999999),
                        ),
                      ),
                  ],
                ),
              ),
              if (price > 0)
                Text(
                  '₹${price.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A237E),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              if (regNo.isNotEmpty) ...[
                const Icon(
                  Icons.confirmation_number_outlined,
                  size: 14,
                  color: Color(0xFFBBBBBB),
                ),
                const SizedBox(width: 4),
                Text(
                  regNo,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF666666),
                  ),
                ),
                const SizedBox(width: 16),
              ],
              if (parkingNo.isNotEmpty) ...[
                const Icon(
                  Icons.local_parking,
                  size: 14,
                  color: Color(0xFFBBBBBB),
                ),
                const SizedBox(width: 4),
                Text(
                  'P-$parkingNo',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF666666),
                  ),
                ),
              ],
              const Spacer(),
              if (formattedDate.isNotEmpty) ...[
                const Icon(
                  Icons.access_time,
                  size: 14,
                  color: Color(0xFFBBBBBB),
                ),
                const SizedBox(width: 4),
                Text(
                  formattedDate,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF666666),
                  ),
                ),
              ],
            ],
          ),
          if (tips > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.star, size: 14, color: Color(0xFFFFB300)),
                const SizedBox(width: 4),
                Text(
                  'Tip: ₹${tips.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFFFB300),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
