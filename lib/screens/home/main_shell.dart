import 'package:flutter/material.dart';
import 'dart:async';
import '../../widgets/rich_scaffold.dart';
import 'package:provider/provider.dart';
import '../../providers/notification_provider.dart';
import '../../utils/activity_tracker.dart';
import 'dashboard_screen.dart';
import '../schedule/schedule_jobs_screen.dart';
import '../schedule/jobs_screen.dart';
import '../payments_folder/payments_screen.dart';
import '../profile_folder/profile_screen.dart';
import '../../utils/app_colors.dart';

class MainShell extends StatefulWidget {
  final int initialTab;
  final String? initialScheduleDateFilter;
  final String? initialJobsDateFilter;

  const MainShell({
    super.key,
    this.initialTab = 0,
    this.initialScheduleDateFilter,
    this.initialJobsDateFilter,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final GlobalKey<DashboardScreenState> _dashboardKey = GlobalKey<DashboardScreenState>();
  late int _currentIndex;
  List<Widget?>? _builtScreens;
  late String _scheduleDateFilter;
  late String _jobsDateFilter;
  Timer? _notificationPollTimer;

  static const List<String> _tabRoutes = [
    '/dashboard',
    '/scheduleJobs',
    '/jobs',
    '/payments',
    '/profile',
  ];

  static const Color _selectedColor = AppColors.primary;
  static const Color _unselectedColor = AppColors.textMuted;
  static const Color _activeTabBg = AppColors.surfaceSoft;

  static const List<_TabItem> _tabs = [
    _TabItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    _TabItem(
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month_rounded,
      label: 'Bookings',
    ),
    _TabItem(
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check_rounded,
      label: 'Jobs',
    ),
    _TabItem(
      icon: Icons.payments_outlined,
      activeIcon: Icons.payments_rounded,
      label: 'Payments',
    ),
    _TabItem(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Profile',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab.clamp(0, 4);
    _scheduleDateFilter = _normalizeDateFilter(
      widget.initialScheduleDateFilter,
    );
    _jobsDateFilter = _normalizeDateFilter(widget.initialJobsDateFilter);
    final screens = _screensCache();
    screens[_currentIndex] = _buildScreen(_currentIndex);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<NotificationProvider>(context, listen: false).fetchCount();
    });

    _notificationPollTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted) return;
      Provider.of<NotificationProvider>(context, listen: false).fetchCount();
    });
  }

  @override
  void dispose() {
    _notificationPollTimer?.cancel();
    super.dispose();
  }

  String _normalizeDateFilter(String? value) {
    if (value == 'thisMonth') return 'thisMonth';
    if (value == 'allTime') return 'allTime';
    return 'today';
  }

  List<Widget?> _screensCache() {
    _builtScreens ??= List<Widget?>.filled(_tabs.length, null);
    if (_builtScreens!.length != _tabs.length) {
      _builtScreens = List<Widget?>.filled(_tabs.length, null);
    }
    return _builtScreens!;
  }

  Widget _buildScreen(int index) {
    switch (index) {
      case 0:
        return DashboardScreen(
          key: _dashboardKey,
          onOpenBookingsRequested: _openBookingsFromDashboard,
          onOpenJobsRequested: _openJobsFromDashboard,
        );
      case 1:
        return ScheduleJobsScreen(initialDateFilter: _scheduleDateFilter);
      case 2:
        return JobsScreen(initialDateFilter: _jobsDateFilter);
      case 3:
        return const PaymentsScreen();
      case 4:
      default:
        return const ProfileScreen();
    }
  }

  void _openBookingsFromDashboard(String dateFilter) {
    _switchTab(1, scheduleDateFilter: dateFilter, sourceLabel: 'Home');
  }

  void _openJobsFromDashboard(String dateFilter) {
    _switchTab(2, jobsDateFilter: dateFilter, sourceLabel: 'Home');
  }

  void _switchTab(
    int index, {
    String? scheduleDateFilter,
    String? jobsDateFilter,
    String? sourceLabel,
  }) {
    final screens = _screensCache();
    var didApplyFilterUpdate = false;

    if (scheduleDateFilter != null) {
      _scheduleDateFilter = _normalizeDateFilter(scheduleDateFilter);
      screens[1] = _buildScreen(1);
      didApplyFilterUpdate = true;
    }

    if (jobsDateFilter != null) {
      _jobsDateFilter = _normalizeDateFilter(jobsDateFilter);
      screens[2] = _buildScreen(2);
      didApplyFilterUpdate = true;
    }

    if (index == 0) {
      _dashboardKey.currentState?.reloadDashboard();
    }

    if (index == _currentIndex) {
      if (index == 0) {
        _dashboardKey.currentState?.reloadDashboard();
      }
      if (didApplyFilterUpdate && mounted) {
        setState(() {});
      }
      return;
    }

    try {
      Provider.of<NotificationProvider>(context, listen: false).fetchCount();
    } catch (_) {}

    activityTracker.trackNavigation(
      _tabs[index].label,
      from: sourceLabel ?? _tabs[_currentIndex].label,
      path: _tabRoutes[index],
    );

    setState(() {
      _currentIndex = index;
      screens[index] ??= _buildScreen(index);
    });
  }

  void _onTabTapped(int index) {
    _switchTab(index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = _screensCache();
    final bottomSafe = MediaQuery.of(context).padding.bottom;
    const navHeight = 66.0;
    const navBottomOffset = 8.0;

    return RichScaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Main content
          Positioned.fill(
            child: IndexedStack(
              index: _currentIndex,
              children: List<Widget>.generate(
                _tabs.length,
                (i) => screens[i] ?? const SizedBox.shrink(),
              ),
            ),
          ),
          // Floating footer
          Positioned(
            left: 32,
            right: 32,
            bottom: bottomSafe + navBottomOffset,
            child: Container(
              height: navHeight,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.white, Color(0xFFF5F8FF)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: AppColors.borderSoft),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    blurRadius: 24,
                    spreadRadius: 0,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 10,
                    spreadRadius: -2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const horizontalInset = 8.0;
                    final trackWidth =
                        constraints.maxWidth - (horizontalInset * 2);
                    final tabWidth = trackWidth / _tabs.length;
                    const pillWidth = 74.0;
                    const pillHeight = 50.0;
                    final pillLeft =
                        horizontalInset +
                        (_currentIndex * tabWidth) +
                        ((tabWidth - pillWidth) / 2);

                    return Stack(
                      children: [
                        // Sliding pill highlight
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          left: pillLeft,
                          top: (navHeight - pillHeight) / 2,
                          child: Container(
                            width: pillWidth,
                            height: pillHeight,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  _activeTabBg,
                                  AppColors.accent.withValues(alpha: 0.14),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppColors.borderSoft),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.10,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Tab items row
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: horizontalInset,
                          ),
                          child: Row(
                            children: List.generate(
                              _tabs.length,
                              (i) => Expanded(child: _buildTab(i)),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(int index) {
    final tab = _tabs[index];
    final isSelected = _currentIndex == index;

    return GestureDetector(
      onTap: () => _onTabTapped(index),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: 66,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                isSelected ? tab.activeIcon : tab.icon,
                key: ValueKey('${tab.label}_$isSelected'),
                color: isSelected ? _selectedColor : _unselectedColor,
                size: 23.5,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 250),
              style: TextStyle(
                color: isSelected ? _selectedColor : _unselectedColor,
                fontSize: isSelected ? 11.8 : 10.6,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
              ),
              child: Text(tab.label),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _TabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}
