import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

class LocationHelper {
  /// Request location permission and check if granted
  static Future<bool> requestLocationPermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Check if location services are enabled
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('Location services are disabled.');
      return false;
    }

    // Check current permission status
    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      // Request permission
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('Location permissions are denied');
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      debugPrint('Location permissions are permanently denied');
      return false;
    }

    return true;
  }

  /// Get current GPS position
  static Future<Position?> getCurrentPosition() async {
    try {
      final hasPermission = await requestLocationPermission();
      if (!hasPermission) return null;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      debugPrint(
        'Current position: ${position.latitude}, ${position.longitude}',
      );
      return position;
    } catch (e) {
      debugPrint('Error getting current position: $e');
      return null;
    }
  }

  /// HTTP-based reverse geocoding using Nominatim (OpenStreetMap)
  static Future<String?> _getAddressViaHttp(
    double latitude,
    double longitude,
  ) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=$latitude&lon=$longitude&zoom=18&addressdetails=1',
      );

      final response = await http
          .get(url, headers: {'User-Agent': 'WashProCustomerApp/1.0'})
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['display_name'] != null) {
          debugPrint('HTTP Geocoding result: ${data['display_name']}');
          return data['display_name'] as String;
        }

        // Try to build from address components
        if (data['address'] != null) {
          final addr = data['address'];
          final parts = <String>[];

          if (addr['road'] != null) parts.add(addr['road']);
          if (addr['suburb'] != null) parts.add(addr['suburb']);
          if (addr['city'] != null) parts.add(addr['city']);
          if (addr['state'] != null) parts.add(addr['state']);
          if (addr['country'] != null) parts.add(addr['country']);

          if (parts.isNotEmpty) {
            return parts.join(', ');
          }
        }
      }

      return null;
    } catch (e) {
      debugPrint('HTTP geocoding error: $e');
      return null;
    }
  }

  /// Convert GPS coordinates to human-readable address
  static Future<String?> getAddressFromCoordinates(
    double latitude,
    double longitude,
  ) async {
    // Try HTTP-based geocoding first (works better on web)
    try {
      final httpAddress = await _getAddressViaHttp(latitude, longitude);
      if (httpAddress != null && httpAddress.isNotEmpty) {
        return httpAddress;
      }
    } catch (e) {
      debugPrint('HTTP geocoding failed, trying native: $e');
    }

    // Fallback to native geocoding plugin
    try {
      if (kIsWeb) {
        debugPrint('Running on web, trying native geocoding');
      }

      final placemarks = await placemarkFromCoordinates(latitude, longitude)
          .timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              debugPrint('Geocoding timeout');
              return [];
            },
          );

      if (placemarks.isEmpty) {
        debugPrint('No placemarks found, using coordinates');
        return 'Lat: ${latitude.toStringAsFixed(4)}, Long: ${longitude.toStringAsFixed(4)}';
      }

      final place = placemarks.first;

      // Safely log placemark data
      try {
        debugPrint(
          'Placemark: street=${place.street}, subLocality=${place.subLocality}, locality=${place.locality}',
        );
      } catch (e) {
        debugPrint('Could not log placemark details: $e');
      }

      // Build address from available components with null safety
      final addressParts = <String>[];

      try {
        // Try different combinations to get the best address
        if (place.street != null &&
            place.street!.isNotEmpty &&
            place.street != 'Unnamed Road') {
          addressParts.add(place.street!);
        }

        if (place.subLocality != null && place.subLocality!.isNotEmpty) {
          addressParts.add(place.subLocality!);
        } else if (place.name != null &&
            place.name!.isNotEmpty &&
            place.name != 'Unnamed Road') {
          addressParts.add(place.name!);
        }

        if (place.locality != null && place.locality!.isNotEmpty) {
          addressParts.add(place.locality!);
        } else if (place.subAdministrativeArea != null &&
            place.subAdministrativeArea!.isNotEmpty) {
          addressParts.add(place.subAdministrativeArea!);
        }

        if (place.administrativeArea != null &&
            place.administrativeArea!.isNotEmpty) {
          addressParts.add(place.administrativeArea!);
        }

        if (place.country != null && place.country!.isNotEmpty) {
          addressParts.add(place.country!);
        }
      } catch (e) {
        debugPrint('Error building address parts: $e');
      }

      final address = addressParts.join(', ');
      debugPrint('Resolved address: $address');

      // If no address parts found, return formatted coordinates
      if (address.isEmpty) {
        return 'Lat: ${latitude.toStringAsFixed(4)}, Long: ${longitude.toStringAsFixed(4)}';
      }

      return address;
    } catch (e, stackTrace) {
      debugPrint('Error getting address from coordinates: $e');
      debugPrint('Stack trace: $stackTrace');
      // Return formatted coordinates as fallback
      return 'Lat: ${latitude.toStringAsFixed(4)}, Long: ${longitude.toStringAsFixed(4)}';
    }
  }

  /// Get current location address (combines position + geocoding)
  static Future<Map<String, dynamic>?> getCurrentLocationAddress() async {
    try {
      final position = await getCurrentPosition();
      if (position == null) return null;

      final address = await getAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );

      return {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'address':
            address ??
            '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}',
      };
    } catch (e) {
      debugPrint('Error getting current location address: $e');
      return null;
    }
  }
}
