import 'package:flutter/material.dart';
import 'activity_tracker.dart';

/// Mixin to add automatic activity tracking to any StatefulWidget screen.
///
/// Usage:
/// ```dart
/// class _MyScreenState extends State<MyScreen> with ScreenTrackingMixin {
///   @override
///   String get screenName => 'MyScreen';
///
///   @override
///   Widget build(BuildContext context) {
///     return wrapWithScrollTracking(
///       child: Column(children: [
///         trackButton('Book Now', onPressed: () { ... }),
///       ]),
///     );
///   }
/// }
/// ```
mixin ScreenTrackingMixin<T extends StatefulWidget> on State<T> {
  /// Override this to set the screen name
  String get screenName;

  /// Optional: override for custom path
  String get screenPath => '/$screenName';

  final ScrollController _trackingScrollController = ScrollController();
  final double _maxScrollExtent = 0; // ignore: unused_field

  @override
  void initState() {
    super.initState();
    // Track screen entry
    activityTracker.enterScreen(screenName, path: screenPath);
    // Listen to scroll
    _trackingScrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _trackingScrollController.removeListener(_onScroll);
    _trackingScrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_trackingScrollController.hasClients) return;
    final maxExtent = _trackingScrollController.position.maxScrollExtent;
    if (maxExtent <= 0) return;

    final currentScroll = _trackingScrollController.offset;
    final percent = currentScroll / maxExtent;
    activityTracker.trackScroll(screenName, percent);
  }

  /// The scroll controller to use in your ScrollView/ListView
  ScrollController get trackingScrollController => _trackingScrollController;

  /// Wrap your scrollable content with this for auto scroll tracking
  Widget wrapWithScrollTracking({required Widget child}) {
    if (child is ListView || child is CustomScrollView || child is GridView) {
      // These already handle their own scrolling
      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification) {
            final maxExtent = notification.metrics.maxScrollExtent;
            if (maxExtent > 0) {
              final percent = notification.metrics.pixels / maxExtent;
              activityTracker.trackScroll(screenName, percent);
            }
          }
          return false;
        },
        child: child,
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollUpdateNotification) {
          final maxExtent = notification.metrics.maxScrollExtent;
          if (maxExtent > 0) {
            final percent = notification.metrics.pixels / maxExtent;
            activityTracker.trackScroll(screenName, percent);
          }
        }
        return false;
      },
      child: child,
    );
  }

  /// Track a button click and execute the callback
  void trackTap(String buttonName, VoidCallback onTap, {String? value}) {
    activityTracker.trackButtonClick(
      buttonName,
      value: value,
      screen: screenName,
    );
    onTap();
  }

  /// Create a tracked GestureDetector
  Widget trackedTap({
    required String name,
    required Widget child,
    required VoidCallback onTap,
    String? value,
  }) {
    return GestureDetector(
      onTap: () {
        activityTracker.trackButtonClick(
          name,
          value: value,
          screen: screenName,
        );
        onTap();
      },
      child: child,
    );
  }

  /// Track a navigation event
  void trackNav(String destination) {
    activityTracker.trackNavigation(destination, from: screenName);
  }
}
