import 'dart:convert';
import 'app_storage.dart';

/// Helper class to store/retrieve booking and vehicle selection data
/// via SharedPreferences (through AppStorage).
class BookingStorage {
  static const _selectedVehicleKey = 'selected_vehicle';
  static const _bookingDataKey = 'booking_data';

  // ── Vehicle ──────────────────────────────────────────────

  static Future<void> setSelectedVehicle(Map<String, dynamic> vehicle) async {
    await AppStorage.setString(_selectedVehicleKey, jsonEncode(vehicle));
  }

  static Future<Map<String, dynamic>?> getSelectedVehicle() async {
    final raw = await AppStorage.getString(_selectedVehicleKey);
    if (raw != null && raw.isNotEmpty) {
      return jsonDecode(raw) as Map<String, dynamic>;
    }
    return null;
  }

  static Future<void> clearSelectedVehicle() async {
    await AppStorage.remove(_selectedVehicleKey);
  }

  // ── Booking Data ─────────────────────────────────────────

  static Future<void> setBookingData(Map<String, dynamic> data) async {
    await AppStorage.setString(_bookingDataKey, jsonEncode(data));
  }

  static Future<Map<String, dynamic>?> getBookingData() async {
    final raw = await AppStorage.getString(_bookingDataKey);
    if (raw != null && raw.isNotEmpty) {
      return jsonDecode(raw) as Map<String, dynamic>;
    }
    return null;
  }

  static Future<void> clearBookingData() async {
    await AppStorage.remove(_bookingDataKey);
  }

  // ── Helpers ──────────────────────────────────────────────

  /// Get vehicle type normalized to 'sedan' or '4x4'
  static String getVehicleType(Map<String, dynamic>? vehicle) {
    if (vehicle == null) return 'sedan';

    // First check the 'category' field (from brand/model selection: hatchback, sedan, suv)
    final category = (vehicle['category']?.toString() ?? '')
        .toLowerCase()
        .trim();
    if (category.isNotEmpty) {
      if (category.contains('suv') ||
          category.contains('xuv') ||
          category.contains('muv') ||
          category.contains('4x4') ||
          category.contains('jeep') ||
          category.contains('pickup')) {
        return '4x4';
      }
      // hatchback, sedan, etc → sedan pricing
      return 'sedan';
    }

    // Fallback: check vehicle_type field
    final vt =
        (vehicle['vehicle_type']?.toString() ??
                vehicle['vehicleType']?.toString() ??
                'sedan')
            .toLowerCase()
            .trim()
            .replaceAll(' ', '');
    if (vt.contains('4x4') ||
        vt.contains('suv') ||
        vt.contains('xuv') ||
        vt.contains('cuv') ||
        vt.contains('jeep') ||
        vt.contains('pickup')) {
      return '4x4';
    }
    return 'sedan';
  }

  /// Map display package name to API frequency key
  static String packageToFrequency(String? packageName) {
    switch (packageName) {
      case 'One Time':
        return 'onetime';
      case 'Once':
        return 'once';
      case 'Twice':
        return 'twice';
      case 'Thrice':
        return 'thrice';
      case 'Daily':
        return 'daily';
      default:
        return 'onetime';
    }
  }

  /// Get schedule type based on package
  static String packageToScheduleType(String? packageName) {
    if (packageName == 'One Time') return 'one_time';
    if (packageName == 'Daily') return 'daily';
    return 'weekly';
  }
}
