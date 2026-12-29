import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../env.dart';

class EditVehicleScreen extends StatefulWidget {
  final Map<String, dynamic> vehicle;

  const EditVehicleScreen({super.key, required this.vehicle});

  @override
  State<EditVehicleScreen> createState() => _EditVehicleScreenState();
}

class _EditVehicleScreenState extends State<EditVehicleScreen> {
  final TextEditingController _regController = TextEditingController();
  final TextEditingController _parkingController = TextEditingController();
  bool _isSubmitting = false;
  String? _selectedCategory; // 'sedan' or 'suv'

  @override
  void initState() {
    super.initState();
    _regController.text = widget.vehicle['registration_no']?.toString() ?? '';
    _parkingController.text = widget.vehicle['parking_no']?.toString() ?? '';

    // Determine current category
    final cat = (widget.vehicle['category']?.toString() ?? '').toLowerCase();
    if (cat.contains('suv') ||
        cat.contains('xuv') ||
        cat.contains('muv') ||
        cat.contains('4x4') ||
        cat.contains('jeep')) {
      _selectedCategory = 'suv';
    } else if (cat.isNotEmpty) {
      _selectedCategory = 'sedan';
    } else {
      // Fallback: check vehicle_type
      final vt = (widget.vehicle['vehicle_type']?.toString() ?? '')
          .toLowerCase();
      if (vt.contains('suv') || vt.contains('xuv') || vt.contains('4x4')) {
        _selectedCategory = 'suv';
      } else {
        _selectedCategory = 'sedan';
      }
    }
  }

  @override
  void dispose() {
    _regController.dispose();
    _parkingController.dispose();
    super.dispose();
  }

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  Future<void> _updateVehicle() async {
    if (_isSubmitting) return;

    final regNo = _regController.text.trim().toUpperCase();
    final parkingNo = _parkingController.text.trim();

    if (regNo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vehicle number is required.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (parkingNo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Parking number is required.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final vehicleId = widget.vehicle['_id'];
      final body = <String, dynamic>{
        'category': _selectedCategory ?? 'sedan',
        'registration_no': regNo,
        'parking_no': parkingNo,
      };

      final response = await ApiService.put(
        'customer/vehicles/$vehicleId',
        body,
        context,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (mounted) {
          Navigator.pop(context, true); // Return true to signal refresh
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Vehicle updated successfully!'),
              backgroundColor: Color(0xFF4CAF50),
            ),
          );
        }
      } else {
        final data = jsonDecode(response.body);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Failed to update vehicle'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Update vehicle error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Something went wrong. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final modelImage = _getImageUrl(widget.vehicle['modelImage']?.toString());
    final vehicleName =
        widget.vehicle['vehicleName']?.toString() ??
        widget.vehicle['registration_no']?.toString() ??
        'My Vehicle';

    return RichScaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1A1A2E)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Vehicle',
          style: TextStyle(
            color: Color(0xFF1A1A2E),
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 10),

              // Vehicle image
              Container(
                width: double.infinity,
                height: 160,
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: modelImage.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          modelImage,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.directions_car_rounded,
                            size: 80,
                            color: Color(0xFFBBBBBB),
                          ),
                        ),
                      )
                    : const Icon(
                        Icons.directions_car_rounded,
                        size: 80,
                        color: Color(0xFFBBBBBB),
                      ),
              ),

              const SizedBox(height: 16),

              // Vehicle name
              Text(
                vehicleName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1A2E),
                ),
              ),

              const SizedBox(height: 28),

              // Choose your car model (Sedan / SUV)
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Choose your car model',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildCategoryCard(
                    label: 'Sedan',
                    icon: Icons.directions_car,
                    assetImage: 'assets/images/sedan.png',
                    value: 'sedan',
                  ),
                  const SizedBox(width: 20),
                  _buildCategoryCard(
                    label: 'SUV',
                    icon: Icons.directions_car_filled,
                    assetImage: 'assets/images/XUV.png',
                    value: 'suv',
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // Vehicle Number
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Vehicle Number',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE0E0E0)),
                ),
                child: TextField(
                  controller: _regController,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A2E),
                    letterSpacing: 1.5,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Enter vehicle number',
                    hintStyle: TextStyle(
                      color: Color(0xFFBBBBBB),
                      fontSize: 14,
                      fontWeight: FontWeight.normal,
                      letterSpacing: 0,
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 18),

              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Parking Number',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE0E0E0)),
                ),
                child: TextField(
                  controller: _parkingController,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A2E),
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Enter parking number',
                    hintStyle: TextStyle(
                      color: Color(0xFFBBBBBB),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 40),

              // Update Button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _updateVehicle,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A237E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                    disabledBackgroundColor: const Color(
                      0xFF1A237E,
                    ).withOpacity(0.5),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text(
                          'Update Vehicle',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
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

  Widget _buildCategoryCard({
    required String label,
    required IconData icon,
    required String assetImage,
    required String value,
  }) {
    final isSelected = _selectedCategory == value;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = value),
      child: Container(
        width: 120,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE8EAF6) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF1A237E)
                : const Color(0xFFE0E0E0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            if (isSelected)
              BoxShadow(
                color: const Color(0xFF1A237E).withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Column(
          children: [
            Image.asset(
              assetImage,
              width: 60,
              height: 40,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                icon,
                size: 40,
                color: isSelected ? const Color(0xFF1A237E) : Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? const Color(0xFF1A237E)
                    : const Color(0xFF666666),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
