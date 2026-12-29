import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:http/http.dart' as http;
import '../../utils/api_service.dart';
import '../../utils/activity_tracker.dart';
import '../../utils/app_storage.dart';
import '../../utils/live_sse_client.dart';
import '../../env.dart';
import '../../widgets/customer_payment_modal.dart';

class _BookingStatusCounters {
  final int pending;
  final int completed;
  final int cancelled;
  final int rejected;

  const _BookingStatusCounters({
    required this.pending,
    required this.completed,
    required this.cancelled,
    required this.rejected,
  });

  int get total => pending + completed + cancelled + rejected;
}

class ScheduleJobsScreen extends StatefulWidget {
  final String? initialDateFilter;

  const ScheduleJobsScreen({super.key, this.initialDateFilter});

  @override
  State<ScheduleJobsScreen> createState() => _ScheduleJobsScreenState();
}

class _ScheduleJobsScreenState extends State<ScheduleJobsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  List<dynamic> _bookings = [];
  List<dynamic> _jobs = [];
  String _activeFeed = 'bookings';
  bool _isFetching = false;
  bool _isLoadingMore = false;
  bool _pendingSilentRefresh = false;
  int _bookingsPage = 1;
  int _jobsPage = 1;
  bool _bookingsHasMore = true;
  bool _jobsHasMore = true;
  final ScrollController _scrollController = ScrollController();
  http.Client? _sseClient;
  StreamSubscription<String>? _sseSubscription;
  LiveSseClient? _webSseClient;
  StreamSubscription<Map<String, dynamic>>? _webSseSubscription;
  Timer? _autoRefreshTimer;
  String _sseEvent = 'message';
  final List<String> _sseDataLines = [];

  static const Color _darkBlue = Color(0xFF1A237E);
  static const Color _accentBlue = Color(0xFF29C3FC); // ignore: unused_field
  static const Color _pendingColor = Color(0xFFD97706);
  static const Color _completedColor = Color(0xFF0F9D58);
  static const Color _rejectedColor = Color(0xFFD32F2F);
  static const Color _cancelledColor = Color(0xFF7E57C2);
  String _dateFilter = 'today';
  DateTimeRange? _customDateRange;

  @override
  void initState() {
    super.initState();
    _dateFilter = widget.initialDateFilter == 'thisMonth'
        ? 'thisMonth'
        : (widget.initialDateFilter == 'allTime' ? 'allTime' : 'today');
    WidgetsBinding.instance.addObserver(this);
    activityTracker.enterScreen('Schedule', path: '/scheduleJobs');
    _tabController = TabController(length: 4, vsync: this);
    _loadActiveFeed();
    _connectRealtimeStream();
    _startAutoRefresh();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          _activeHasMore &&
          !_isLoadingMore &&
          !_isFetching) {
        _loadMore();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closeRealtimeStream();
    _autoRefreshTimer?.cancel();
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _triggerSilentRefresh();
    }
  }

  Future<void> _connectRealtimeStream() async {
    await _closeRealtimeStream();

    try {
      final token = await AppStorage.getString('token');
      if (token == null || token.isEmpty) return;

      if (kIsWeb) {
        _webSseClient = createLiveSseClient();
        _webSseSubscription = _webSseClient!
            .connect(
              url: '${apiBaseUrl}customer/bookings/stream',
              token: token,
              eventNames: const ['booking-change'],
            )
            .listen(
              (_) => _triggerSilentRefresh(),
              onError: (_) {
                _webSseSubscription = null;
                _scheduleRealtimeReconnect();
              },
              onDone: () {
                _webSseSubscription = null;
                _scheduleRealtimeReconnect();
              },
              cancelOnError: true,
            );
        return;
      }

      final uri = Uri.parse('${apiBaseUrl}customer/bookings/stream');
      final request = http.Request('GET', uri)
        ..headers['Authorization'] = token
        ..headers['Accept'] = 'text/event-stream'
        ..headers['Cache-Control'] = 'no-cache';

      _sseClient = http.Client();
      final response = await _sseClient!.send(request);

      if (response.statusCode != 200) {
        throw Exception('SSE connection failed (${response.statusCode})');
      }

      _sseSubscription = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _handleSseLine,
            onError: (_) {
              _sseSubscription = null;
              _scheduleRealtimeReconnect();
            },
            onDone: () {
              _sseSubscription = null;
              _scheduleRealtimeReconnect();
            },
            cancelOnError: true,
          );
    } catch (e) {
      debugPrint('Realtime stream error: $e');
      _scheduleRealtimeReconnect();
    }
  }

  Future<void> _closeRealtimeStream() async {
    try {
      await _webSseSubscription?.cancel();
    } catch (_) {}
    _webSseSubscription = null;
    _webSseClient?.dispose();
    _webSseClient = null;

    try {
      await _sseSubscription?.cancel();
    } catch (_) {}
    _sseSubscription = null;
    _sseClient?.close();
    _sseClient = null;
    _sseEvent = 'message';
    _sseDataLines.clear();
  }

  void _scheduleRealtimeReconnect() {
    if (!mounted) return;
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted || _sseSubscription != null) return;
      _connectRealtimeStream();
    });
  }

  void _startAutoRefresh() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted) return;
      _triggerSilentRefresh();
    });
  }

  void _handleSseLine(String line) {
    if (line.startsWith('event:')) {
      _sseEvent = line.substring(6).trim();
      return;
    }

    if (line.startsWith('data:')) {
      _sseDataLines.add(line.substring(5).trim());
      return;
    }

    if (line.isEmpty) {
      _dispatchSseEvent();
    }
  }

  void _dispatchSseEvent() {
    final event = _sseEvent;
    _sseEvent = 'message';
    _sseDataLines.clear();

    if (event == 'booking-change') {
      _triggerSilentRefresh();
    }
  }

  void _triggerSilentRefresh() {
    _loadBookings(showLoading: false);
  }

  bool get _isBookingsMode => _activeFeed == 'bookings';

  bool get _activeHasMore => _isBookingsMode ? _bookingsHasMore : _jobsHasMore;

  String _bookingsSignature(List<dynamic> items) {
    return items
        .map((item) {
          final booking = item is Map<String, dynamic>
              ? item
              : Map<String, dynamic>.from(item as Map);
          final key = booking['_id'] ?? booking['id'] ?? '';
          final status = booking['status'] ?? '';
          final updatedAt = booking['updatedAt'] ?? booking['createdAt'] ?? '';
          final deleted = booking['isDeleted'] ?? false;
          return '$key|$status|$updatedAt|$deleted';
        })
        .join('||');
  }

  String _jobsSignature(List<dynamic> items) {
    return items
        .map((item) {
          final job = item is Map<String, dynamic>
              ? item
              : Map<String, dynamic>.from(item as Map);
          final key = job['_id'] ?? job['id'] ?? '';
          final status = job['status'] ?? '';
          final assignedDate = job['assignedDate'] ?? '';
          final updatedAt = job['updatedAt'] ?? job['createdAt'] ?? '';
          final deleted = job['isDeleted'] ?? false;
          return '$key|$status|$assignedDate|$updatedAt|$deleted';
        })
        .join('||');
  }

  String _normalizeStatus(dynamic value) {
    final status = (value ?? '').toString().trim().toLowerCase();

    if (status.isEmpty) return 'pending';

    if (status == 'completed' || status == 'success' || status == 'done') {
      return 'completed';
    }

    if (status == 'rejected') {
      return 'rejected';
    }

    if (status == 'cancelled' || status == 'canceled') {
      return 'cancelled';
    }

    if (status == 'accepted' ||
        status == 'active' ||
        status == 'assigned' ||
        status == 'in_progress' ||
        status == 'ongoing' ||
        status == 'processing' ||
        status == 'pending') {
      return 'pending';
    }

    return 'pending';
  }

  DateTime? _parseBookingDate(Map<String, dynamic> booking) {
    final candidates = [
      booking['date'],
      booking['start_date'],
      booking['bookingDate'],
      booking['scheduledAt'],
      booking['createdAt'],
      booking['updatedAt'],
    ];

    for (final raw in candidates) {
      if (raw is DateTime) {
        return raw.toLocal();
      }

      if (raw is num) {
        final value = raw.toInt();
        final millis = value > 1000000000000 ? value : value * 1000;
        try {
          return DateTime.fromMillisecondsSinceEpoch(
            millis,
            isUtc: true,
          ).toLocal();
        } catch (_) {}
      }

      final text = (raw ?? '').toString().trim();
      if (text.isEmpty || text == 'null' || text == 'undefined') {
        continue;
      }

      try {
        return DateTime.parse(text).toLocal();
      } catch (_) {}
    }

    return null;
  }

  bool _matchesDateFilter(DateTime? date) {
    return _matchesDateFilterValue(date, _dateFilter);
  }

  bool _matchesDateFilterValue(DateTime? date, String filter) {
    if (date == null) {
      return false;
    }

    final now = DateTime.now();
    final current = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);

    if (filter == 'today') {
      return current == today;
    }

    if (filter == 'thisMonth') {
      return date.year == now.year && date.month == now.month;
    }

    if (filter == 'allTime') {
      return true;
    }

    if (filter == 'customRange') {
      if (_customDateRange == null) return false;
      final start = DateTime(
        _customDateRange!.start.year,
        _customDateRange!.start.month,
        _customDateRange!.start.day,
      );
      final end = DateTime(
        _customDateRange!.end.year,
        _customDateRange!.end.month,
        _customDateRange!.end.day,
      );
      return !current.isBefore(start) && !current.isAfter(end);
    }

    return date.year == now.year && date.month == now.month;
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final normalizedNow = DateTime(now.year, now.month, now.day);

    final initialRange =
        _customDateRange ??
        DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: normalizedNow,
        );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      currentDate: normalizedNow,
      initialDateRange: initialRange,
      helpText: 'Select Date Range',
      saveText: 'Apply',
    );

    if (picked == null || !mounted) return;

    setState(() {
      _customDateRange = DateTimeRange(
        start: DateTime(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        ),
        end: DateTime(picked.end.year, picked.end.month, picked.end.day),
      );
      _dateFilter = 'customRange';
    });
  }

  void _clearCustomDateRange() {
    setState(() {
      _customDateRange = null;
      if (_dateFilter == 'customRange') {
        _dateFilter = 'today';
      }
    });
  }

  String _formatRangeDate(DateTime dateTime) {
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${dateTime.day.toString().padLeft(2, '0')} ${months[dateTime.month]} ${dateTime.year}';
  }

  String _formatCustomRangeLabel(DateTimeRange range) {
    return '${_formatRangeDate(range.start)} - ${_formatRangeDate(range.end)}';
  }

  _BookingStatusCounters _bookingCountersForFilter(String filter) {
    int pending = 0;
    int completed = 0;
    int cancelled = 0;
    int rejected = 0;

    for (final item in _bookings) {
      if (item is! Map) continue;

      final booking = item is Map<String, dynamic>
          ? item
          : Map<String, dynamic>.from(item);

      if (!_matchesDateFilterValue(_parseBookingDate(booking), filter)) {
        continue;
      }

      final status = _normalizeStatus(booking['status']);
      if (status == 'completed') {
        completed += 1;
      } else if (status == 'cancelled') {
        cancelled += 1;
      } else if (status == 'rejected') {
        rejected += 1;
      } else {
        pending += 1;
      }
    }

    return _BookingStatusCounters(
      pending: pending,
      completed: completed,
      cancelled: cancelled,
      rejected: rejected,
    );
  }

  Future<void> _loadBookings({bool showLoading = false}) async {
    if (_isFetching) {
      if (!showLoading) {
        _pendingSilentRefresh = true;
      }
      return;
    }

    _isFetching = true;
    _bookingsPage = 1;

    try {
      final res = await ApiService.get(
        'customer/bookings/?page=$_bookingsPage&limit=20',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final incoming = List<dynamic>.from(data['data'] ?? const []);
        final currentSig = _bookingsSignature(_bookings);
        final incomingSig = _bookingsSignature(incoming);
        final changed = currentSig != incomingSig;

        if (mounted && changed) {
          setState(() {
            _bookings = incoming;
            _bookingsHasMore = incoming.length >= 20;
          });
        } else {
          _bookingsHasMore = incoming.length >= 20;
        }
      }
    } catch (e) {
      debugPrint('Bookings load error: $e');
    } finally {
      _isFetching = false;
      if (_pendingSilentRefresh) {
        _pendingSilentRefresh = false;
        unawaited(_loadActiveFeed(showLoading: false));
      }
    }
  }

  Future<void> _loadJobs({bool showLoading = false}) async {
    if (_isFetching) {
      if (!showLoading) {
        _pendingSilentRefresh = true;
      }
      return;
    }

    _isFetching = true;
    _jobsPage = 1;

    try {
      final res = await ApiService.get(
        'customer/jobs/?page=$_jobsPage&limit=20',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final incoming = List<dynamic>.from(data['data'] ?? const []);
        final currentSig = _jobsSignature(_jobs);
        final incomingSig = _jobsSignature(incoming);
        final changed = currentSig != incomingSig;

        if (mounted && changed) {
          setState(() {
            _jobs = incoming;
            _jobsHasMore = incoming.length >= 20;
          });
        } else {
          _jobsHasMore = incoming.length >= 20;
        }
      }
    } catch (e) {
      debugPrint('Jobs load error: $e');
    } finally {
      _isFetching = false;
      if (_pendingSilentRefresh) {
        _pendingSilentRefresh = false;
        unawaited(_loadActiveFeed(showLoading: false));
      }
    }
  }

  Future<void> _loadActiveFeed({bool showLoading = true}) async {
    return _loadBookings(showLoading: showLoading);
  }

  Future<void> _handleRefresh() async {
    _isFetching = false;
    await Future.wait([
      _loadBookings(showLoading: false),
      _loadJobs(showLoading: false),
    ]);
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || _isFetching) return;
    _isLoadingMore = true;

    try {
      if (_isBookingsMode) {
        _bookingsPage++;
        final res = await ApiService.get(
          'customer/bookings/?page=$_bookingsPage&limit=20',
          context,
        );
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final newItems = List<dynamic>.from(data['data'] ?? const []);
          setState(() {
            _bookings.addAll(newItems);
            _bookingsHasMore = newItems.length >= 20;
          });
        }
      } else {
        _jobsPage++;
        final res = await ApiService.get(
          'customer/jobs/?page=$_jobsPage&limit=20',
          context,
        );
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final newItems = List<dynamic>.from(data['data'] ?? const []);
          setState(() {
            _jobs.addAll(newItems);
            _jobsHasMore = newItems.length >= 20;
          });
        }
      }
    } catch (_) {
    } finally {
      _isLoadingMore = false;
    }
  }

  List<dynamic> _getFilteredItems() {
    return _bookings.where((item) {
      if (item is! Map) return false;

      final booking = item is Map<String, dynamic>
          ? item
          : Map<String, dynamic>.from(item);

      if (!_matchesDateFilter(_parseBookingDate(booking))) {
        return false;
      }

      final status = _normalizeStatus(booking['status']);
     switch (_tabController.index) {
        case 0:
          return status == 'pending';
        case 1:
          return status == 'completed';
        case 2:
          return status == 'cancelled';
        case 3:
          return status == 'rejected';
        default:
          return status == 'pending';
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.45, 1.0],
                  colors: [
                    Color(0xFFF2F5FF),
                    Color(0xFFECEFFA),
                    Color(0xFFF6F8FF),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -130,
            bottom: -150,
            child: IgnorePointer(
              child: Container(
                width: 360,
                height: 360,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFBEC6DD).withValues(alpha: 0.26),
                ),
              ),
            ),
          ),
          Column(
            children: [
              _buildHeader(),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildTabs(),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: _darkBlue,
                  onRefresh: _handleRefresh,
                  child: _buildBookingsList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final todayMetrics = _bookingCountersForFilter('today');
    final monthMetrics = _bookingCountersForFilter('thisMonth');
    final allMetrics = _bookingCountersForFilter('allTime');
    final customRangeCount = _customDateRange == null
        ? 0
        : _bookingCountersForFilter('customRange').total;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF101E7A), Color(0xFF2A3AA2), Color(0xFF4354BE)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -42,
            top: -36,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            left: -30,
            bottom: -55,
            child: Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bookings',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildDateScopeToggle(
                    todayCount: todayMetrics.total,
                    monthCount: monthMetrics.total,
                    allCount: allMetrics.total,
                  ),
                  const SizedBox(height: 8),
                  _buildCustomRangeSelector(customCount: customRangeCount),
                  if (_customDateRange != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _dateFilter == 'customRange'
                          ? 'Showing ${_formatCustomRangeLabel(_customDateRange!)}'
                          : 'Selected ${_formatCustomRangeLabel(_customDateRange!)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateScopeToggle({
    required int todayCount,
    required int monthCount,
    required int allCount,
  }) {
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildDateScopeToggleOption(
              label: 'Today',
              count: todayCount,
              value: 'today',
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildDateScopeToggleOption(
              label: 'This Month',
              count: monthCount,
              value: 'thisMonth',
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildDateScopeToggleOption(
              label: 'All Time',
              count: allCount,
              value: 'allTime',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateScopeToggleOption({
    required String label,
    required int count,
    required String value,
  }) {
    final isSelected = _dateFilter == value;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          if (_dateFilter == value) return;
          setState(() => _dateFilter = value);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: isSelected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFFFFF), Color(0xFFE7EDFF)],
                  )
                : null,
            color: isSelected ? null : Colors.transparent,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: isSelected
                          ? _darkBlue
                          : Colors.white.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w700,
                      fontSize: 11.3,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? _darkBlue.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: isSelected ? _darkBlue : Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomRangeSelector({required int customCount}) {
    final hasRange = _customDateRange != null;
    final isCustomActive = _dateFilter == 'customRange' && hasRange;

    return Row(
      children: [
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickCustomDateRange,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(
                    alpha: isCustomActive ? 0.24 : 0.13,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(
                      alpha: isCustomActive ? 0.54 : 0.28,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.date_range_rounded,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.95),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hasRange
                            ? _formatCustomRangeLabel(_customDateRange!)
                            : 'Date to Date',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.96),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (hasRange)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$customCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hasRange) ...[
          const SizedBox(width: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _clearCustomDateRange,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: Text(
                  'Clear',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.95),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFeedToggle() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F5FF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: _buildFeedToggleButton(
                title: 'Bookings',
                active: _isBookingsMode,
                icon: Icons.calendar_month,
                onTap: () async {
                  if (_isBookingsMode) return;
                  setState(() => _activeFeed = 'bookings');
                  await _loadActiveFeed(showLoading: false);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildFeedToggleButton(
                title: 'Service Jobs',
                active: !_isBookingsMode,
                icon: Icons.fact_check,
                onTap: () async {
                  if (!_isBookingsMode) return;
                  setState(() => _activeFeed = 'jobs');
                  await _loadActiveFeed(showLoading: false);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedToggleButton({
    required String title,
    required bool active,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: active ? _darkBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: _darkBlue.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: active ? Colors.white : _darkBlue),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: active ? Colors.white : _darkBlue,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs() {
    final tabCounters = _bookingCountersForFilter(_dateFilter);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFF6F8FF)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD9E2FF)),
        boxShadow: [
          BoxShadow(
            color: _darkBlue.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: TabBar(
        controller: _tabController,
        onTap: (_) {
          if (mounted) setState(() {});
        },
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2537A4), Color(0xFF3E51B6)],
          ),
          boxShadow: [
            BoxShadow(
              color: _darkBlue.withValues(alpha: 0.28),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        labelColor: Colors.white,
        unselectedLabelColor: const Color(0xFF7A8098),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        tabs: [
          Tab(
            child: _buildStatusTabLabel(
              'Pending',
              tabCounters.pending,
              0,
              _pendingColor,
            ),
          ),
          Tab(
            child: _buildStatusTabLabel(
              'Completed',
              tabCounters.completed,
              1,
              _completedColor,
            ),
          ),
          Tab(
            child: _buildStatusTabLabel(
              'Cancelled',
              tabCounters.cancelled,
              2,
              _cancelledColor,
            ),
          ),
          Tab(
            child: _buildStatusTabLabel(
              'Rejected',
              tabCounters.rejected,
              3,
              _rejectedColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTabLabel(
    String title,
    int count,
    int index,
    Color accent,
  ) {
    final isSelected = _tabController.index == index;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.white : accent,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
            height: 1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '($count)',
          style: TextStyle(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.95)
                : accent.withValues(alpha: 0.95),
            fontWeight: FontWeight.w700,
            fontSize: 11,
            height: 1,
          ),
        ),
      ],
    );
  }

  Widget _buildBookingsList() {
    final filtered = _getFilteredItems();
    if (filtered.isEmpty) {
      final scopeLabel = _dateFilter == 'today'
          ? 'today'
          : (_dateFilter == 'thisMonth'
                ? 'this month'
                : (_dateFilter == 'allTime'
                      ? 'all time'
                      : (_customDateRange != null
                            ? _formatCustomRangeLabel(_customDateRange!)
                            : 'selected range')));

      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFFFFF), Color(0xFFF1F5FF)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFD9E3FF)),
              boxShadow: [
                BoxShadow(
                  color: _darkBlue.withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        _darkBlue.withValues(alpha: 0.16),
                        _darkBlue.withValues(alpha: 0.08),
                      ],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.calendar_today_outlined,
                    size: 30,
                    color: _darkBlue.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'No bookings for $scopeLabel',
                  style: const TextStyle(
                    fontSize: 17,
                    color: Color(0xFF414B66),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Switch the toggle or check another status tab to view bookings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: const Color(0xFF5E6782).withValues(alpha: 0.85),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      itemCount: filtered.length + (_isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= filtered.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: CircularProgressIndicator(color: Color(0xFF1A237E)),
            ),
          );
        }
        final item = Map<String, dynamic>.from(filtered[index] as Map);
        return _buildBookingCard(item);
      },
    );
  }

  Widget _buildJobCard(Map<String, dynamic> job) {
    final rawStatus = (job['status'] ?? 'pending')
        .toString()
        .trim()
        .toLowerCase();
    final status = _normalizeStatus(rawStatus);
    final vehicle = job['vehicleData'] is Map
        ? Map<String, dynamic>.from(job['vehicleData'] as Map)
        : <String, dynamic>{};

    final regNo = (job['registration_no'] ?? vehicle['registration_no'] ?? '')
        .toString()
        .trim();
    final vehicleLabel = (vehicle['vehicleName'] ?? '').toString();
    final vehicleName = vehicleLabel.isNotEmpty
        ? vehicleLabel
        : (regNo.isNotEmpty ? regNo : 'Vehicle');
    final parkingNo = (job['parking_no'] ?? vehicle['parking_no'] ?? '')
        .toString();
    final serviceType = _formatServiceLabel(job['service_type']);
    final jobId = (job['id'] ?? '').toString();

    final createdAt = (job['assignedDate'] ?? job['createdAt'] ?? '')
        .toString();
    String formattedDate = '';
    String formattedTime = '';
    if (createdAt.isNotEmpty) {
      try {
        final dt = DateTime.parse(createdAt);
        formattedDate = _formatDate(dt);
        formattedTime = _formatTime(dt);
      } catch (_) {}
    }

    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'completed':
        statusColor = _completedColor;
        statusIcon = Icons.done_all;
        break;

      case 'cancelled':
        statusColor = _cancelledColor;
        statusIcon = Icons.event_busy;
        break;

      case 'rejected':
        statusColor = _rejectedColor;
        statusIcon = Icons.cancel;
        break;

      default:
        statusColor = _pendingColor;
        statusIcon = Icons.build_circle;
    }

    final locationName = job['building'] is Map
        ? (job['building']['name'] ?? '').toString()
        : '';
    final detailTitle = regNo.isNotEmpty
        ? regNo.toUpperCase()
        : (locationName.isNotEmpty
              ? locationName
              : (parkingNo.isNotEmpty ? 'Parking $parkingNo' : 'Service'));
    final statusLabel = _formatStatusLabel(status);
    final dateTimeLabel = [
      if (formattedDate.isNotEmpty) formattedDate,
      if (formattedTime.isNotEmpty) formattedTime,
    ].join(' • ');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF2F6FF)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: _darkBlue.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -20,
            top: -24,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: statusColor.withValues(alpha: 0.09),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF3547AF), Color(0xFF1A237E)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: _darkBlue.withValues(alpha: 0.24),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.assignment_turned_in_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            detailTitle,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1A1A2E),
                              letterSpacing: 0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (vehicleName.isNotEmpty &&
                              vehicleName.toUpperCase() !=
                                  detailTitle.toUpperCase()) ...[
                            const SizedBox(height: 3),
                            Text(
                              vehicleName,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF5A6280),
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildScheduleStatusPill(
                      label: statusLabel,
                      color: statusColor,
                      icon: statusIcon,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildScheduleMetaChip(
                      icon: Icons.layers_rounded,
                      text: serviceType,
                      backgroundColor: const Color(0xFFEAF0FF),
                      textColor: _darkBlue,
                    ),
                    if (parkingNo.isNotEmpty)
                      _buildScheduleMetaChip(
                        icon: Icons.local_parking_rounded,
                        text: 'Parking $parkingNo',
                        backgroundColor: const Color(0xFFFFF4E8),
                        textColor: const Color(0xFFA26100),
                      ),
                    if (jobId.isNotEmpty)
                      _buildScheduleMetaChip(
                        icon: Icons.tag_rounded,
                        text: 'Job #$jobId',
                        backgroundColor: const Color(0xFFF0F3FA),
                        textColor: const Color(0xFF56607F),
                      ),
                  ],
                ),
                if (locationName.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: Color(0xFF657197),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          locationName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF5A6280),
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (dateTimeLabel.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: Color(0xFF657197),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        dateTimeLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF7B849F),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
                _buildCardPaymentAction(
                  item: job,
                  regNo: regNo,
                  jobId: (job['_id'] ?? job['id'])?.toString(),
                ),
                _buildProofPhotosSection(
                  context,
                  job['beforePhotoUrl'],
                  job['afterPhotoUrl'],
                  detailTitle,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> booking) {
    final rawStatus = (booking['status'] ?? 'pending')
        .toString()
        .trim()
        .toLowerCase();
    final status = _normalizeStatus(rawStatus);
    final serviceTypeLabel = _formatServiceLabel(booking['service_type']);
    final bookingIdNum = booking['id'];

    String vehicleName = '';
    String regNo = '';
    if (booking['vehicle'] != null && booking['vehicle'] is Map) {
      vehicleName = (booking['vehicle']['vehicleName'] ?? '').toString().trim();
      regNo = (booking['vehicle']['registration_no'] ?? '').toString().trim();
    }
    if (vehicleName.isEmpty && regNo.isNotEmpty) vehicleName = regNo;
    if (vehicleName.isEmpty) vehicleName = 'Vehicle';

    String locationName = '';
    if (booking['building'] != null && booking['building'] is Map) {
      locationName = (booking['building']['name'] ?? '').toString().trim();
    } else if (booking['mall'] != null && booking['mall'] is Map) {
      locationName = (booking['mall']['name'] ?? '').toString().trim();
    }

    Color statusColor;
    IconData statusIcon;
    String statusLabel;
    final isAcceptedLike = rawStatus == 'accepted' || rawStatus == 'active';
    switch (status) {
      case 'pending':
        statusColor = isAcceptedLike ? _completedColor : _pendingColor;
        statusIcon = isAcceptedLike ? Icons.check_circle : Icons.schedule;
        statusLabel = isAcceptedLike ? 'Accepted' : 'Pending';
        break;
      case 'completed':
        statusColor = _completedColor;
        statusIcon = Icons.done_all;
        statusLabel = 'Completed';
        break;

      case 'cancelled':
        statusColor = _cancelledColor;
        statusIcon = Icons.event_busy;
        statusLabel = 'Cancelled';
        break;

      case 'rejected':
        statusColor = _rejectedColor;
        statusIcon = Icons.cancel;
        statusLabel = 'Rejected';
        break;
      default:
        statusColor = _pendingColor;
        statusIcon = Icons.schedule;
        statusLabel = 'Pending';
    }

    final bookingDate = _parseBookingDate(booking);
    final formattedDate = bookingDate != null ? _formatDate(bookingDate) : '';
    final formattedTime = bookingDate != null ? _formatTime(bookingDate) : '';
    final dateTimeLabel = [
      if (formattedDate.isNotEmpty) formattedDate,
      if (formattedTime.isNotEmpty) formattedTime,
    ].join(' • ');

    String bookingLabel = 'Booking';
    if (bookingIdNum != null) {
      bookingLabel = 'Booking #$bookingIdNum';
    }

    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(context, '/bookingDetail', arguments: booking);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFFFFF), Color(0xFFF2F7FF)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: statusColor.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: _darkBlue.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -18,
              top: -24,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor.withValues(alpha: 0.08),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF3547AF), Color(0xFF1A237E)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: _darkBlue.withValues(alpha: 0.24),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Icon(
                          (booking['service_type'] ?? '')
                                      .toString()
                                      .toLowerCase() ==
                                  'onewash'
                              ? Icons.water_drop_rounded
                              : Icons.calendar_month_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bookingLabel,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1A1A2E),
                                letterSpacing: 0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              vehicleName,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF5A6280),
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildScheduleStatusPill(
                        label: statusLabel,
                        color: statusColor,
                        icon: statusIcon,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildScheduleMetaChip(
                        icon: Icons.miscellaneous_services_rounded,
                        text: serviceTypeLabel,
                        backgroundColor: const Color(0xFFEAF0FF),
                        textColor: _darkBlue,
                      ),
                      if (regNo.isNotEmpty)
                        _buildScheduleMetaChip(
                          icon: Icons.confirmation_num_outlined,
                          text: regNo.toUpperCase(),
                          backgroundColor: const Color(0xFFF0F3FA),
                          textColor: const Color(0xFF56607F),
                        ),
                      if (locationName.isNotEmpty)
                        _buildScheduleMetaChip(
                          icon: Icons.location_on_outlined,
                          text: locationName,
                          backgroundColor: const Color(0xFFFFF4E8),
                          textColor: const Color(0xFFA26100),
                        ),
                    ],
                  ),
                  if (dateTimeLabel.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: Color(0xFF657197),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          dateTimeLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF7B849F),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                  _buildCardPaymentAction(
                    item: booking,
                    regNo: regNo,
                    bookingId: (booking['_id'] ?? booking['id'])?.toString(),
                  ),
                  _buildProofPhotosSection(
                    context,
                    booking['beforePhotoUrl'],
                    booking['afterPhotoUrl'],
                    vehicleName,
                  ),
                  const SizedBox(height: 4),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFF98A1BD),
                      size: 22,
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

  Widget _buildCardPaymentAction({
    required Map<String, dynamic> item,
    required String regNo,
    String? bookingId,
    String? jobId,
  }) {
    final payment = item['payment'] is Map
        ? Map<String, dynamic>.from(item['payment'])
        : null;
    final paymentStatus = (payment?['status'] ?? item['payment_status'] ?? 'pending')
        .toString()
        .toLowerCase();
    final isPaid = paymentStatus == 'completed' ||
        (payment?['settled'] ?? '').toString().toLowerCase() == 'completed';
    final preference = (payment?['payment_preference'] ?? '').toString().toLowerCase();

    final rawAmount = payment?['total_amount'] ?? item['amount'] ?? item['price'] ?? 0;
    final double amount = (rawAmount is num)
        ? rawAmount.toDouble()
        : (double.tryParse(rawAmount.toString()) ?? 0.0);

    // Do not show paid tag on booking card; show only booking details
    if (isPaid) return const SizedBox.shrink();
    if (amount <= 0) return const SizedBox.shrink();

    final effectiveAmount = amount > 0 ? amount : 300.0;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isPaid
            ? const Color(0xFFF0FDF4)
            : (preference == 'cash'
                ? const Color(0xFFFFFBEB)
                : const Color(0xFFEFF6FF)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPaid
              ? const Color(0xFFBBF7D0)
              : (preference == 'cash'
                  ? const Color(0xFFFDE68A)
                  : const Color(0xFFBFDBFE)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(
                  isPaid
                      ? Icons.check_circle_rounded
                      : (preference == 'cash'
                          ? Icons.handshake_outlined
                          : Icons.account_balance_wallet_rounded),
                  size: 18,
                  color: isPaid
                      ? const Color(0xFF16A34A)
                      : (preference == 'cash'
                          ? const Color(0xFFD97706)
                          : const Color(0xFF2563EB)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isPaid
                            ? 'Paid • ₹${effectiveAmount.toStringAsFixed(0)}'
                            : (preference == 'cash'
                                ? 'Cash on Delivery • ₹${effectiveAmount.toStringAsFixed(0)}'
                                : 'Payment Due • ₹${effectiveAmount.toStringAsFixed(0)}'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isPaid
                              ? const Color(0xFF15803D)
                              : (preference == 'cash'
                                  ? const Color(0xFFB45309)
                                  : const Color(0xFF1E40AF)),
                        ),
                      ),
                      Text(
                        isPaid
                            ? 'Settled (${payment?['payment_mode'] ?? 'Completed'})'
                            : (preference == 'cash'
                                ? 'Pay cleaner in hand after wash'
                                : 'Razorpay • UPI / Cards / Netbanking'),
                        style: TextStyle(
                          fontSize: 10,
                          color: isPaid
                              ? const Color(0xFF166534)
                              : (preference == 'cash'
                                  ? const Color(0xFF92400E)
                                  : const Color(0xFF1D4ED8)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!isPaid)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: preference == 'cash'
                    ? const Color(0xFFD97706)
                    : const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                elevation: 0,
              ),
              onPressed: () {
                CustomerPaymentModal.show(
                  context: context,
                  paymentId: payment?['_id']?.toString(),
                  bookingId: bookingId,
                  jobId: jobId,
                  registrationNo: regNo.isNotEmpty ? regNo : 'Vehicle',
                  amount: effectiveAmount,
                  currentPreference: preference,
                  onPaymentSettled: _triggerSilentRefresh,
                  onPreferenceUpdated: _triggerSilentRefresh,
                );
              },
              child: Text(
                preference == 'cash' ? 'Change / Pay Online' : 'Pay Now',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProofPhotosSection(
    BuildContext context,
    dynamic beforeUrl,
    dynamic afterUrl,
    String vehicleTitle,
  ) {
    final beforeStr = (beforeUrl ?? '').toString().trim();
    final afterStr = (afterUrl ?? '').toString().trim();
    if (beforeStr.isEmpty && afterStr.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFD),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(
                  Icons.photo_library_outlined,
                  size: 15,
                  color: Color(0xFF1A237E),
                ),
                SizedBox(width: 6),
                Text(
                  'Wash Proof Photos',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A237E),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (beforeStr.isNotEmpty)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showPhotoDialog(
                        context,
                        beforeStr,
                        'Before Wash - $vehicleTitle',
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          children: [
                            Image.network(
                              beforeStr,
                              height: 80,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                height: 80,
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 4,
                              left: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.65),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'BEFORE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (beforeStr.isNotEmpty && afterStr.isNotEmpty)
                  const SizedBox(width: 8),
                if (afterStr.isNotEmpty)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showPhotoDialog(
                        context,
                        afterStr,
                        'After Wash - $vehicleTitle',
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          children: [
                            Image.network(
                              afterStr,
                              height: 80,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                height: 80,
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 4,
                              left: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.withOpacity(0.8),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'AFTER',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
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
          ],
        ),
      ),
    );
  }

  void _showPhotoDialog(
    BuildContext context,
    String imageUrl,
    String title,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: InteractiveViewer(
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                    height: 300,
                    width: double.infinity,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const SizedBox(
                        height: 200,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Colors.white,
                          ),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => Container(
                      height: 180,
                      color: Colors.grey.shade900,
                      child: const Center(
                        child: Text(
                          'Failed to load photo',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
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

  String _formatStatusLabel(String status) {
    if (status.isEmpty) return 'Pending';
    return status[0].toUpperCase() + status.substring(1);
  }

  String _formatServiceLabel(dynamic value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return 'Residence';

    final words = raw
        .replaceAll('_', ' ')
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase());

    return words.join(' ');
  }

  String _formatDate(DateTime dateTime) {
    return '${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')}/${dateTime.year}';
  }

  String _formatTime(DateTime dateTime) {
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '${dateTime.hour.toString().padLeft(2, '0')}:$minute';
  }

  Widget _buildScheduleStatusPill({
    required String label,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleMetaChip({
    required IconData icon,
    required String text,
    required Color backgroundColor,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: textColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
