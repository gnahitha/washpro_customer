import 'package:flutter/material.dart';
import 'activity_tracker.dart';

/// Route observer that automatically tracks screen views
class ActivityRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route is PageRoute && route.settings.name != null) {
      final screenName = _getScreenName(route.settings.name!);
      activityTracker.trackScreenView(screenName, path: route.settings.name);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute is PageRoute && previousRoute.settings.name != null) {
      final screenName = _getScreenName(previousRoute.settings.name!);
      activityTracker.trackScreenView(
        screenName,
        path: previousRoute.settings.name,
      );
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute is PageRoute && newRoute.settings.name != null) {
      final screenName = _getScreenName(newRoute.settings.name!);
      activityTracker.trackScreenView(screenName, path: newRoute.settings.name);
    }
  }

  String _getScreenName(String routeName) {
    // Convert route name to human-readable screen name
    switch (routeName) {
      case '/splash':
        return 'Splash Screen';
      case '/login':
        return 'Login';
      case '/otp-login':
        return 'OTP Login';
      case '/dashboard':
        return 'Dashboard';
      case '/scheduleJobs':
        return 'Schedule Jobs';
      case '/jobs':
        return 'Jobs';
      case '/payments':
        return 'Payments';
      case '/onewash':
        return 'One Wash';
      case '/bookingServices':
        return 'Booking Services';
      case '/history':
        return 'History';
      case '/profile':
        return 'Profile';
      case '/notifications':
        return 'Notifications';
      case '/enquiry':
        return 'Enquiry';
      case '/bookingDetail':
        return 'Booking Detail';
      case '/choose-vehicle-type':
        return 'Choose Vehicle Type';
      case '/select-brand':
        return 'Select Brand';
      case '/select-model':
        return 'Select Model';
      case '/add-vehicle-number':
        return 'Add Vehicle Number';
      default:
        return routeName.replaceAll('/', ' ').trim();
    }
  }
}
