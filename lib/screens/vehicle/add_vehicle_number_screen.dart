import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../env.dart';

class AddVehicleNumberScreen extends StatefulWidget {
  final Map<String, dynamic> vehicleData;

  const AddVehicleNumberScreen({super.key, required this.vehicleData});

  @override
  State<AddVehicleNumberScreen> createState() => _AddVehicleNumberScreenState();
}

class _AddVehicleNumberScreenState extends State<AddVehicleNumberScreen> {
  final TextEditingController _regController = TextEditingController();
  bool _isSubmitting = false;

  static const Color _pageBg = Color(0xFFEFF3FF);
  static const Color _surface = Colors.white;
  static const Color _primary = Color(0xFF1A237E);
  static const Color _ink = Color(0xFF1E2647);
  static const Color _muted = Color(0xFF7280A8);

  String get _vehicleName => widget.vehicleData['vehicleName'] ?? 'My Vehicle';
  String get _vehicleType => widget.vehicleData['vehicleType'] ?? '4wheeler';

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  Future<void> _submitVehicle() async {
    if (_isSubmitting) return;

    final regNo = _regController.text.trim().toUpperCase();

    if (regNo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration number is required.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final body = <String, dynamic>{
        'vehicle_type': _vehicleType,
        'vehicleName': _vehicleName,
        'registration_no': regNo,
      };

      if (widget.vehicleData['isCustom'] != true) {
        if (widget.vehicleData['brandId'] != null) {
          body['brandId'] = widget.vehicleData['brandId'];
        }
        if (widget.vehicleData['brandName'] != null) {
          body['brandName'] = widget.vehicleData['brandName'];
        }
        if (widget.vehicleData['modelId'] != null) {
          body['modelId'] = widget.vehicleData['modelId'];
        }
        if (widget.vehicleData['modelName'] != null) {
          body['modelName'] = widget.vehicleData['modelName'];
        }
        if (widget.vehicleData['modelImage'] != null) {
          body['modelImage'] = widget.vehicleData['modelImage'];
        }
      }

      if (widget.vehicleData['category'] != null) {
        body['category'] = widget.vehicleData['category'];
      }

      final response = await ApiService.post(
        'customer/vehicles/',
        body,
        context,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            '/dashboard',
            (route) => false,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Vehicle added successfully!'),
              backgroundColor: Color(0xFF4CAF50),
            ),
          );
        }
      } else {
        final data = jsonDecode(response.body);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Failed to add vehicle'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Add vehicle error: $e');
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
  void dispose() {
    _regController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final modelImage = _getImageUrl(widget.vehicleData['modelImage']);

    return RichScaffold(
      backgroundColor: _pageBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 26),
                  child: Column(
                    children: [
                      _buildVehiclePreview(modelImage),
                      const SizedBox(height: 18),
                      _buildRegistrationCard(),
                      const SizedBox(height: 26),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: _isSubmitting ? null : _submitVehicle,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                            disabledBackgroundColor: _primary.withValues(
                              alpha: 0.5,
                            ),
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
                                  'Save Vehicle',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF15248B), Color(0xFF2D49BE), Color(0xFF355BD8)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
        child: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
              ),
              child: IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Vehicle Registration',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Final step • Step 4 of 4',
                    style: TextStyle(
                      color: Color(0xFFDDE5FF),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVehiclePreview(String modelImage) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF5F8FF), Color(0xFFEAF0FF)],
        ),
        border: Border.all(color: _primary.withValues(alpha: 0.15)),
      ),
      child: Column(
        children: [
          if (modelImage.isNotEmpty)
            SizedBox(
              width: 170,
              height: 110,
              child: Image.network(
                modelImage,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Icon(
                  _vehicleType == '4wheeler'
                      ? Icons.directions_car_rounded
                      : Icons.two_wheeler_rounded,
                  size: 76,
                  color: _primary.withValues(alpha: 0.35),
                ),
              ),
            )
          else
            Icon(
              _vehicleType == '4wheeler'
                  ? Icons.directions_car_rounded
                  : Icons.two_wheeler_rounded,
              size: 76,
              color: _primary.withValues(alpha: 0.35),
            ),
          const SizedBox(height: 10),
          Text(
            _vehicleName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: _ink,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegistrationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _primary.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: _primary.withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Vehicle Details',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF6F8FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _primary.withValues(alpha: 0.16)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(
                        color: _primary.withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/images/logo.png',
                        width: 20,
                        height: 14,
                        errorBuilder: (_, _, _) => const Text(
                          'UAE',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: _muted.withValues(alpha: 0.9),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _regController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                      letterSpacing: 1.3,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter registration number',
                      hintStyle: TextStyle(
                        color: _muted.withValues(alpha: 0.7),
                        fontSize: 13.5,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w500,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Registration number is required to create your vehicle profile.',
            style: TextStyle(
              fontSize: 12.3,
              color: _muted.withValues(alpha: 0.95),
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
