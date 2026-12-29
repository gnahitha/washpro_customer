import 'dart:convert';

import 'package:flutter/material.dart';

import 'api_service.dart';

class ParkingDefaults {
  static Future<String?> latestParkingNoForVehicle(
    BuildContext context, {
    required String vehicleId,
    Map<String, dynamic>? selectedVehicle,
    String? registrationNo,
    String? preferredServiceType,
  }) async {
    final normalizedVehicleId = vehicleId.trim();
    final normalizedRegNo = (registrationNo ?? '').trim().toUpperCase();
    final vehicleParking = _extractParkingNo(selectedVehicle);

    if (normalizedVehicleId.isEmpty &&
        normalizedRegNo.isEmpty &&
        vehicleParking.isEmpty) {
      return null;
    }

    try {
      final res = await ApiService.get(
        'customer/bookings/?page=1&limit=50',
        context,
      );
      if (res.statusCode != 200) {
        return vehicleParking.isEmpty ? null : vehicleParking;
      }

      final body = jsonDecode(res.body);
      final rows = List<dynamic>.from(body['data'] ?? const []);
      if (rows.isEmpty) {
        return vehicleParking.isEmpty ? null : vehicleParking;
      }

      String? fallback = vehicleParking.isEmpty ? null : vehicleParking;
      final preferred = (preferredServiceType ?? '').trim().toLowerCase();

      for (final row in rows) {
        if (row is! Map) continue;
        final booking = Map<String, dynamic>.from(row);

        if (!_isVehicleMatch(
          booking,
          vehicleId: normalizedVehicleId,
          registrationNo: normalizedRegNo,
        )) {
          continue;
        }

        final parkingNo = _extractParkingNo(booking);
        if (parkingNo.isEmpty) continue;

        fallback ??= parkingNo;

        final serviceType = (booking['service_type'] ?? '')
            .toString()
            .toLowerCase();
        if (preferred.isNotEmpty && serviceType == preferred) {
          return parkingNo;
        }
      }

      return fallback;
    } catch (_) {
      return vehicleParking.isEmpty ? null : vehicleParking;
    }
  }

  static bool _isVehicleMatch(
    Map<String, dynamic> booking, {
    required String vehicleId,
    required String registrationNo,
  }) {
    if (vehicleId.isEmpty && registrationNo.isEmpty) return false;

    final bookingVehicle = booking['vehicle'];
    final bookingVehicleId = _extractVehicleId(bookingVehicle);
    if (vehicleId.isNotEmpty && bookingVehicleId == vehicleId) {
      return true;
    }

    final bookingRegNo = _extractRegistrationNo(booking, bookingVehicle);
    if (registrationNo.isNotEmpty && bookingRegNo == registrationNo) {
      return true;
    }

    return false;
  }

  static String _extractVehicleId(dynamic value) {
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      return (map['_id'] ?? map['id'] ?? '').toString();
    }
    return (value ?? '').toString();
  }

  static String _extractParkingNo(dynamic source) {
    if (source is Map) {
      final map = Map<String, dynamic>.from(source);
      return (map['parking_no'] ?? map['parkingNo'] ?? map['parking'] ?? '')
          .toString()
          .trim();
    }
    return '';
  }

  static String _extractRegistrationNo(
    Map<String, dynamic> booking,
    dynamic bookingVehicle,
  ) {
    final fromBooking =
        (booking['registration_no'] ??
                booking['registrationNumber'] ??
                booking['vehicle_no'] ??
                '')
            .toString()
            .trim()
            .toUpperCase();
    if (fromBooking.isNotEmpty) return fromBooking;

    if (bookingVehicle is Map) {
      final map = Map<String, dynamic>.from(bookingVehicle);
      return (map['registration_no'] ??
              map['registrationNumber'] ??
              map['vehicle_no'] ??
              '')
          .toString()
          .trim()
          .toUpperCase();
    }

    return '';
  }
}
