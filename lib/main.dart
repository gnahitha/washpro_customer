import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/notification_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/otp_login_screen.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/home/main_shell.dart';
import 'screens/services/onewash_screen.dart';
import 'screens/payments_folder/history_screen.dart';
import 'screens/booking/featured_services_screen.dart';

import 'screens/notifications/notification_screen.dart';
import 'screens/services/enquiry_screen.dart';
import 'screens/booking/booking_detail_screen.dart';
import 'screens/profile_folder/addresses_screen.dart';
import 'screens/vehicle/choose_vehicle_type_screen.dart';
import 'screens/vehicle/select_brand_screen.dart';
import 'screens/vehicle/select_model_screen.dart';
import 'screens/vehicle/add_vehicle_number_screen.dart';
import 'dart:async';
import 'utils/auth_guard.dart';
import 'utils/activity_tracker.dart';
import 'utils/activity_route_observer.dart';
import 'utils/push_notification_service.dart';
import 'utils/app_colors.dart';
import 'widgets/rich_app_frame.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Mount UI immediately to avoid any cold-start white screen or startup lag
  runApp(
    ChangeNotifierProvider(
      create: (_) => NotificationProvider(),
      child: const MyApp(),
    ),
  );
  // Initialize push notification services asynchronously in background
  unawaited(PushNotificationService.initialize());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final ActivityRouteObserver _routeObserver = ActivityRouteObserver();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushNotificationService.attachNavigatorKey(_navigatorKey);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    activityTracker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        activityTracker.trackAppBackground();
        break;
      case AppLifecycleState.resumed:
        activityTracker.trackAppForeground();
        break;
      case AppLifecycleState.detached:
        activityTracker.trackAppClose();
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.primary,
          secondary: AppColors.accent,
          surface: AppColors.white,
          outline: AppColors.borderSoft,
          error: AppColors.danger,
        );

    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Wash Pro',
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: AppColors.white,
        dividerColor: AppColors.borderSoft,
        appBarTheme: const AppBarTheme(
          elevation: 0,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
        ),
        cardTheme: CardThemeData(
          color: AppColors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.borderSoft),
          ),
          margin: const EdgeInsets.symmetric(vertical: 6),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.white,
          hintStyle: const TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w500,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.borderSoft),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.borderSoft),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: AppColors.surfaceSoft,
          selectedColor: AppColors.primary.withValues(alpha: 0.16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.borderSoft),
          ),
          labelStyle: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        textTheme: const TextTheme(
          headlineLarge: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
          headlineMedium: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
          titleLarge: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
          bodyMedium: TextStyle(color: AppColors.textPrimary),
          bodySmall: TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return RichAppFrame(child: child);
      },
      navigatorObservers: [_routeObserver],
      initialRoute: '/splash',
      onGenerateRoute: (settings) {
        WidgetBuilder builder;
        switch (settings.name) {
          case '/splash':
            builder = (context) => SplashScreen();
            break;
          case '/login':
            builder = (context) => LoginScreen();
            break;
          case '/otp-login':
            final phoneNumber = settings.arguments as String? ?? '';
            builder = (context) => OTPLoginScreen(phoneNumber: phoneNumber);
            break;
          case '/dashboard':
            builder = (context) =>
                AuthGuard(child: const MainShell(initialTab: 0));
            break;
          case '/scheduleJobs':
            final args = settings.arguments;
            final dateFilter =
                args is Map ? args['dateFilter']?.toString() : null;
            builder = (context) => AuthGuard(
              child: MainShell(
                initialTab: 1,
                initialScheduleDateFilter: dateFilter,
              ),
            );
            break;
          case '/jobs':
            final args = settings.arguments;
            final dateFilter =
                args is Map ? args['dateFilter']?.toString() : null;
            builder = (context) => AuthGuard(
              child: MainShell(
                initialTab: 2,
                initialJobsDateFilter: dateFilter,
              ),
            );
            break;
          case '/payments':
            builder = (context) =>
                AuthGuard(child: const MainShell(initialTab: 3));
            break;
          case '/onewash':
            builder = (context) => AuthGuard(child: OneWashScreen());
            break;
          case '/bookingServices':
            builder = (context) =>
                AuthGuard(child: const FeaturedServicesScreen());
            break;
          case '/history':
            builder = (context) => AuthGuard(child: HistoryScreen());
            break;
          case '/profile':
            builder = (context) =>
                AuthGuard(child: const MainShell(initialTab: 4));
            break;
          case '/notifications':
            builder = (context) => AuthGuard(child: NotificationScreen());
            break;
          case '/enquiry':
            builder = (context) => AuthGuard(child: EnquiryScreen());
            break;
          case '/bookingDetail':
            final args = settings.arguments as Map<String, dynamic>? ?? {};
            builder = (context) =>
                AuthGuard(child: BookingDetailScreen(booking: args));
            break;
          case '/addresses':
            builder = (context) => AuthGuard(child: const AddressesScreen());
            break;
          case '/choose-vehicle-type':
            builder = (context) =>
                AuthGuard(child: const ChooseVehicleTypeScreen());
            break;
          case '/select-brand':
            final vehicleType = settings.arguments as String? ?? '4wheeler';
            builder = (context) =>
                AuthGuard(child: SelectBrandScreen(vehicleType: vehicleType));
            break;
          case '/select-model':
            final args = settings.arguments as Map<String, dynamic>? ?? {};
            builder = (context) => AuthGuard(
              child: SelectModelScreen(
                brandId: args['brandId'] ?? '',
                brandName: args['brandName'] ?? '',
                vehicleType: args['vehicleType'] ?? '4wheeler',
              ),
            );
            break;
          case '/add-vehicle-number':
            final args = settings.arguments as Map<String, dynamic>? ?? {};
            builder = (context) =>
                AuthGuard(child: AddVehicleNumberScreen(vehicleData: args));
            break;
          default:
            builder = (context) => LoginScreen();
        }
        return MaterialPageRoute(builder: builder, settings: settings);
      },
    );
  }
}
