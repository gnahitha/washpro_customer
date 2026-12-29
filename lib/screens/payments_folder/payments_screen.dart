import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:http/http.dart' as http;
import '../../env.dart';
import '../../utils/api_service.dart';
import '../../utils/activity_tracker.dart';
import '../../utils/app_storage.dart';
import '../../utils/live_sse_client.dart';
import 'payment_month_detail_screen.dart';
import 'views/payments_all_view.dart';
import 'views/payments_open_dues_view.dart';
import 'views/payments_this_month_view.dart';
import 'widgets/payment_filter_dropdown_chip.dart';

class _PaymentsTabSnapshot {
  final List<dynamic> payments;
  final int page;
  final bool hasMore;
  final double totalPaid;
  final double totalBalance;
  final int settledCount;
  final int pendingCount;
  final int totalCount;

  const _PaymentsTabSnapshot({
    required this.payments,
    required this.page,
    required this.hasMore,
    required this.totalPaid,
    required this.totalBalance,
    required this.settledCount,
    required this.pendingCount,
    required this.totalCount,
  });
}

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  List<dynamic> _payments = [];
  bool _isFetching = false;
  bool _isLoadingMore = false;
  bool _pendingSilentRefresh = false;
  int _page = 1;
  bool _hasMore = true;
  final ScrollController _scrollController = ScrollController();
  http.Client? _sseClient;
  StreamSubscription<String>? _sseSubscription;
  LiveSseClient? _webSseClient;
  StreamSubscription<Map<String, dynamic>>? _webSseSubscription;
  String _sseEvent = 'message';
  final List<String> _sseDataLines = [];
  double _totalPaid = 0;
  double _totalBalance = 0;
  int _settledCount = 0;
  int _pendingCount = 0;
  String _statusFilter = 'all';
  String _sourceFilter = 'all';
  String _modeFilter = 'all';
  DateTimeRange? _customDateRange;
  int _allTabCount = 0;
  int _thisMonthTabCount = 0;
  int _openDuesTabCount = 0;
  bool _isFetchingTabCounts = false;
  bool _pendingTabCountsRefresh = false;
  bool _showFilters = false;
  Map<int, _PaymentsTabSnapshot>? _tabSnapshots;
  bool? _hasPrefetchedTabs;

  // Telegram colors
  static const Color _blue = Color(0xFF2AABEE);
  static const Color _textSecondary = Color(0xFF8E8E93);
  static const Color _green = Color(0xFF34C759);
  static const Color _orange = Color(0xFFFF9500);

  late TabController _tabController;

  Map<int, _PaymentsTabSnapshot> get _tabCache =>
      _tabSnapshots ??= <int, _PaymentsTabSnapshot>{};

  bool get _didPrefetchTabs => _hasPrefetchedTabs ?? false;
  set _didPrefetchTabs(bool value) => _hasPrefetchedTabs = value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 3, initialIndex: 1, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        _handleTabChanged();
      }
    });
    activityTracker.enterScreen('Payments', path: '/payments');
    _loadPayments(showLoading: false, refreshTabCounts: true);
    _connectRealtimeStream();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          _hasMore &&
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
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _triggerSilentRefresh();
      if (_sseSubscription == null) {
        _connectRealtimeStream();
      }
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
              url: '${apiBaseUrl}customer/payments/stream',
              token: token,
              eventNames: const ['payment-change'],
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

      final uri = Uri.parse('${apiBaseUrl}customer/payments/stream');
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
      debugPrint('Payments realtime stream error: $e');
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

    if (event == 'payment-change') {
      _triggerSilentRefresh();
    }
  }

  void _triggerSilentRefresh() {
    _loadPayments(showLoading: false);
  }

  void _setTabCount(int tabIndex, int totalCount) {
    if (tabIndex == 0) {
      _allTabCount = totalCount;
    } else if (tabIndex == 1) {
      _thisMonthTabCount = totalCount;
    } else if (tabIndex == 2) {
      _openDuesTabCount = totalCount;
    }
  }

  bool _applyTabSnapshotIfAvailable(int tabIndex) {
    final snapshot = _tabCache[tabIndex];
    if (snapshot == null || !mounted) return false;

    setState(() {
      _payments = List<dynamic>.from(snapshot.payments);
      _page = snapshot.page;
      _hasMore = snapshot.hasMore;
      _totalPaid = snapshot.totalPaid;
      _totalBalance = snapshot.totalBalance;
      _settledCount = snapshot.settledCount;
      _pendingCount = snapshot.pendingCount;
      _setTabCount(tabIndex, snapshot.totalCount);
    });

    return true;
  }

  void _handleTabChanged() {
    final tabIndex = _tabController.index;
    final hasSnapshot = _applyTabSnapshotIfAvailable(tabIndex);

    if (!hasSnapshot) {
      _reloadFromFirstPage(clearCurrentItems: true);
      return;
    }

    // Keep transitions snappy with cached data, then refresh silently.
    unawaited(_loadPayments(showLoading: false));
  }

  void _onFiltersChanged() {
    _tabCache.clear();
    _didPrefetchTabs = false;
    _reloadFromFirstPage(clearCurrentItems: true, refreshTabCounts: true);
  }

  void _reloadFromFirstPage({
    bool clearCurrentItems = true,
    bool refreshTabCounts = false,
  }) {
    if (!mounted) return;

    setState(() {
      if (clearCurrentItems) {
        _payments = [];
      }
      _page = 1;
      _hasMore = true;
    });

    _loadPayments(showLoading: false, refreshTabCounts: refreshTabCounts);
  }

  String _currentDateString(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _displayDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString();
    return '$d/$m/$y';
  }

  String _safeFilter(dynamic value, {String fallback = 'all'}) {
    final normalized = value?.toString().trim().toLowerCase();
    if (normalized == null || normalized.isEmpty || normalized == 'null') {
      return fallback;
    }
    return normalized;
  }

  int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  double _toDouble(dynamic value, {double fallback = 0}) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  _PaymentsTabSnapshot _buildTabSnapshotFromResponse({
    required List<dynamic> incoming,
    required int total,
    required dynamic summaryPayload,
  }) {
    final summary = summaryPayload is Map
        ? Map<String, dynamic>.from(summaryPayload)
        : null;

    if (summary != null) {
      return _PaymentsTabSnapshot(
        payments: List<dynamic>.from(incoming),
        page: 1,
        hasMore: incoming.length < total,
        totalPaid: _toDouble(summary['totalPaid']),
        totalBalance: _toDouble(summary['totalBalance']),
        settledCount: _toInt(summary['settledCount']),
        pendingCount: _toInt(summary['pendingCount']),
        totalCount: total,
      );
    }

    double totalPaid = 0;
    double totalBalance = 0;
    int settledCount = 0;
    int pendingCount = 0;

    for (final raw in incoming) {
      if (raw is! Map) continue;
      final payment = raw is Map<String, dynamic>
          ? raw
          : Map<String, dynamic>.from(raw);

      final paid = _toDouble(payment['amount_paid']);
      final due = _toDouble(payment['balance']);
      final status = (payment['status'] ?? 'pending').toString().toLowerCase();
      final isSettled =
          (status == 'completed' || status == 'success' || status == 'settled') &&
          due <= 0;

      totalPaid += paid;
      totalBalance += due;
      if (isSettled) {
        settledCount += 1;
      } else {
        pendingCount += 1;
      }
    }

    return _PaymentsTabSnapshot(
      payments: List<dynamic>.from(incoming),
      page: 1,
      hasMore: incoming.length < total,
      totalPaid: totalPaid,
      totalBalance: totalBalance,
      settledCount: settledCount,
      pendingCount: pendingCount,
      totalCount: total,
    );
  }

  String _buildPaymentsPath({
    required int page,
    int? tabIndex,
    int pageSize = 30,
  }) {
    final activeTab = tabIndex ?? _tabController.index;
    final statusFilter = _safeFilter(_statusFilter);
    final sourceFilter = _safeFilter(_sourceFilter);
    final modeFilter = _safeFilter(_modeFilter);

    final params = <String, String>{
      'pageNo': '${page - 1}',
      'pageSize': '$pageSize',
    };

    if (_customDateRange != null) {
      params['startDate'] = _currentDateString(_customDateRange!.start);
      params['endDate'] = _currentDateString(_customDateRange!.end);
    } else if (activeTab == 1) {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, 1);
      final end = DateTime(now.year, now.month + 1, 0);
      params['startDate'] = _currentDateString(start);
      params['endDate'] = _currentDateString(end);
    }

    if (activeTab == 2) {
      params['status'] = 'pending';
    } else if (statusFilter != 'all') {
      params['status'] = statusFilter;
    }

    if (sourceFilter != 'all') {
      params['source'] = sourceFilter;
    }
    if (modeFilter != 'all') {
      params['payment_mode'] = modeFilter;
    }

    final query = Uri(queryParameters: params).query;
    return 'customer/payments/?$query';
  }

  String _paymentsSignature(List<dynamic> items) {
    return items
        .map((item) {
          final payment = item is Map<String, dynamic>
              ? item
              : Map<String, dynamic>.from(item as Map);
          final key = payment['_id'] ?? payment['id'] ?? '';
          final status = payment['status'] ?? '';
          final settled = payment['settled'] ?? '';
          final paid = payment['amount_paid'] ?? 0;
          final balance = payment['balance'] ?? 0;
          final updatedAt = payment['updatedAt'] ?? payment['createdAt'] ?? '';
          final deleted = payment['isDeleted'] ?? false;
          return '$key|$status|$settled|$paid|$balance|$updatedAt|$deleted';
        })
        .join('||');
  }

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  Future<int> _fetchTabCountForIndex(int tabIndex) async {
    try {
      final res = await ApiService.get(
        _buildPaymentsPath(page: 1, tabIndex: tabIndex, pageSize: 1),
        context,
      );
      if (res.statusCode != 200) return 0;

      final data = jsonDecode(res.body);
      final items = List<dynamic>.from(data['data'] ?? const []);
      return _toInt(data['total'], fallback: items.length);
    } catch (_) {
      return 0;
    }
  }

  Future<void> _refreshTabCounts() async {
    if (_isFetchingTabCounts) {
      _pendingTabCountsRefresh = true;
      return;
    }

    _isFetchingTabCounts = true;
    try {
      final counts = await Future.wait<int>([
        _fetchTabCountForIndex(0),
        _fetchTabCountForIndex(1),
        _fetchTabCountForIndex(2),
      ]);

      if (!mounted) return;
      setState(() {
        _allTabCount = counts[0];
        _thisMonthTabCount = counts[1];
        _openDuesTabCount = counts[2];
      });
    } finally {
      _isFetchingTabCounts = false;
      if (_pendingTabCountsRefresh) {
        _pendingTabCountsRefresh = false;
        unawaited(_refreshTabCounts());
      }
    }
  }

  Future<void> _prefetchRemainingTabs({required int excludeTabIndex}) async {
    for (int tabIndex = 0; tabIndex < 3; tabIndex++) {
      if (tabIndex == excludeTabIndex || _tabCache.containsKey(tabIndex)) {
        continue;
      }

      try {
        final res = await ApiService.get(
          _buildPaymentsPath(page: 1, tabIndex: tabIndex),
          context,
        );
        if (res.statusCode != 200) continue;

        final data = jsonDecode(res.body);
        final incoming = List<dynamic>.from(data['data'] ?? const []);
        final total = _toInt(data['total'], fallback: incoming.length);
        final snapshot = _buildTabSnapshotFromResponse(
          incoming: incoming,
          total: total,
          summaryPayload: data['summary'],
        );

        _tabCache[tabIndex] = snapshot;
        if (mounted) {
          setState(() => _setTabCount(tabIndex, snapshot.totalCount));
        } else {
          _setTabCount(tabIndex, snapshot.totalCount);
        }
      } catch (_) {
        // Skip prefetch failures and keep UI responsive.
      }
    }
  }

  Future<void> _loadPayments({
    bool showLoading = false,
    bool refreshTabCounts = false,
  }) async {
    if (_isFetching) {
      if (!showLoading) {
        _pendingSilentRefresh = true;
      }
      return;
    }

    _isFetching = true;
    final requestTabIndex = _tabController.index;

    try {
      final res = await ApiService.get(
        _buildPaymentsPath(page: 1, tabIndex: requestTabIndex),
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final incoming = List<dynamic>.from(data['data'] ?? const []);
        final total = _toInt(data['total'], fallback: incoming.length);
        final summaryPayload = data['summary'];
        final snapshot = _buildTabSnapshotFromResponse(
          incoming: incoming,
          total: total,
          summaryPayload: summaryPayload,
        );

        _tabCache[requestTabIndex] = snapshot;

        if (mounted) {
          final activeTabIndex = _tabController.index;
          setState(() {
            _setTabCount(requestTabIndex, snapshot.totalCount);

            if (activeTabIndex == requestTabIndex) {
              _payments = List<dynamic>.from(snapshot.payments);
              _page = snapshot.page;
              _hasMore = snapshot.hasMore;
              _totalPaid = snapshot.totalPaid;
              _totalBalance = snapshot.totalBalance;
              _settledCount = snapshot.settledCount;
              _pendingCount = snapshot.pendingCount;
            }
          });
        }

        if (refreshTabCounts) {
          unawaited(_refreshTabCounts());
        }

        if (!_didPrefetchTabs) {
          _didPrefetchTabs = true;
          unawaited(_prefetchRemainingTabs(excludeTabIndex: requestTabIndex));
        }
      }
    } catch (e) {
      debugPrint('Payments load error: $e');
    } finally {
      _isFetching = false;
      if (_pendingSilentRefresh) {
        _pendingSilentRefresh = false;
        unawaited(_loadPayments(showLoading: false));
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || _isFetching) return;
    _isLoadingMore = true;
    final requestTabIndex = _tabController.index;
    final existingSnapshot = _tabCache[requestTabIndex];
    final currentItems = List<dynamic>.from(existingSnapshot?.payments ?? _payments);
    final currentPage = existingSnapshot?.page ?? _page;
    final nextPage = currentPage + 1;
    try {
      final res = await ApiService.get(
        _buildPaymentsPath(page: nextPage, tabIndex: requestTabIndex),
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final newItems = List<dynamic>.from(data['data'] ?? const []);
        final total = _toInt(
          data['total'],
          fallback: (currentItems.length + newItems.length),
        );
        final summaryPayload = data['summary'];
        final mergedItems = <dynamic>[...currentItems, ...newItems];
        final hasMore = mergedItems.length < total;

        double totalPaid;
        double totalBalance;
        int settledCount;
        int pendingCount;

        if (summaryPayload is Map) {
          final summary = Map<String, dynamic>.from(summaryPayload);
          totalPaid = _toDouble(summary['totalPaid']);
          totalBalance = _toDouble(summary['totalBalance']);
          settledCount = _toInt(summary['settledCount']);
          pendingCount = _toInt(summary['pendingCount']);
        } else {
          totalPaid = 0;
          totalBalance = 0;
          settledCount = 0;
          pendingCount = 0;

          for (final raw in mergedItems) {
            if (raw is! Map) continue;
            final payment = raw is Map<String, dynamic>
                ? raw
                : Map<String, dynamic>.from(raw);

            final paid = _toDouble(payment['amount_paid']);
            final due = _toDouble(payment['balance']);
            final status = (payment['status'] ?? 'pending').toString().toLowerCase();
            final isSettled =
                (status == 'completed' || status == 'success' || status == 'settled') &&
                due <= 0;

            totalPaid += paid;
            totalBalance += due;
            if (isSettled) {
              settledCount += 1;
            } else {
              pendingCount += 1;
            }
          }
        }

        final snapshot = _PaymentsTabSnapshot(
          payments: mergedItems,
          page: nextPage,
          hasMore: hasMore,
          totalPaid: totalPaid,
          totalBalance: totalBalance,
          settledCount: settledCount,
          pendingCount: pendingCount,
          totalCount: total,
        );

        _tabCache[requestTabIndex] = snapshot;

        if (!mounted) return;

        setState(() {
          _setTabCount(requestTabIndex, total);

          if (_tabController.index == requestTabIndex) {
            _payments = List<dynamic>.from(snapshot.payments);
            _page = snapshot.page;
            _hasMore = snapshot.hasMore;
            _totalPaid = snapshot.totalPaid;
            _totalBalance = snapshot.totalBalance;
            _settledCount = snapshot.settledCount;
            _pendingCount = snapshot.pendingCount;
          }
        });
      }
    } catch (_) {
    } finally {
      _isLoadingMore = false;
    }
  }

  List<dynamic> get _pendingPayments => _payments
      .where(
        (p) =>
            (p['status'] ?? 'pending').toString().toLowerCase() != 'completed',
      )
      .toList();

  bool _isSettledPayment(Map<String, dynamic> payment) {
    final status = (payment['status'] ?? 'pending').toString().toLowerCase();
    final balance = (payment['balance'] ?? 0).toDouble();
    return (status == 'completed' ||
            status == 'success' ||
            status == 'settled') &&
        balance <= 0;
  }

  DateTime? _extractPaymentDate(Map<String, dynamic> payment) {
    final raw = payment['collectedDate'] ?? payment['createdAt'];
    if (raw == null) return null;
    try {
      return DateTime.parse(raw.toString());
    } catch (_) {
      return null;
    }
  }

  bool _isCurrentMonthPayment(Map<String, dynamic> payment) {
    final dt = _extractPaymentDate(payment);
    if (dt == null) return false;
    final now = DateTime.now();
    return dt.year == now.year && dt.month == now.month;
  }

  bool _matchesAdvancedFilters(Map<String, dynamic> payment) {
    if (_statusFilter == 'pending' && _isSettledPayment(payment)) return false;
    if (_statusFilter == 'completed' && !_isSettledPayment(payment)) {
      return false;
    }

    final isOneWash = payment['onewash'] == true;
    if (_sourceFilter == 'booking' && isOneWash) return false;
    if (_sourceFilter == 'jobs' && !isOneWash) return false;

    final mode = (payment['payment_mode'] ?? '').toString().toLowerCase();
    if (_modeFilter != 'all' && mode != _modeFilter) return false;

    return true;
  }

  List<dynamic> _filterPayments(List<dynamic> source) {
    return source
        .where(
          (p) => _matchesAdvancedFilters(Map<String, dynamic>.from(p as Map)),
        )
        .toList();
  }

  Map<String, List<Map<String, dynamic>>> _groupPaymentsByMonth(
    List<dynamic> source,
  ) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final item in source) {
      final payment = Map<String, dynamic>.from(item as Map);
      final dt = _extractPaymentDate(payment);
      final monthKey = dt == null
          ? 'Unknown'
          : '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      grouped.putIfAbsent(monthKey, () => []).add(payment);
    }

    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == 'Unknown') return 1;
        if (b == 'Unknown') return -1;
        return b.compareTo(a);
      });

    return {for (final key in sortedKeys) key: grouped[key]!};
  }

  String _monthLabel(String key) {
    if (key == 'Unknown') return 'Unknown Month';
    final parts = key.split('-');
    if (parts.length != 2) return key;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) return key;
    const months = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final cycleStart = DateTime(year, month, 1);
    final cycleEnd = DateTime(year, month + 1, 0);
    final rangeLabel = _formatBillingRange(cycleStart, cycleEnd);
    return '${months[month]} $year ($rangeLabel)';
  }

  String _formatBillingRange(DateTime start, DateTime end) {
    const shortMonths = [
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

    final startDay = start.day.toString().padLeft(2, '0');
    final endDay = end.day.toString().padLeft(2, '0');
    final startMonth = shortMonths[start.month];
    final endMonth = shortMonths[end.month];

    if (start.year == end.year && start.month == end.month) {
      return '$startDay-$endDay $startMonth ${start.year}';
    }

    return '$startDay $startMonth ${start.year} - $endDay $endMonth ${end.year}';
  }

  String _formatDateForCard(String dateString) {
    if (dateString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateString);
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
      return '${months[date.month]} ${date.day}, ${date.year % 100}';
    } catch (_) {
      return dateString;
    }
  }

  String _getVehicleAsset(Map<String, dynamic>? vehicle) {
    if (vehicle == null) return 'assets/images/sedan.png';
    final cat = (vehicle['category']?.toString() ?? '').toLowerCase();
    if (cat.contains('suv') ||
        cat.contains('xuv') ||
        cat.contains('muv') ||
        cat.contains('4x4') ||
        cat.contains('jeep')) {
      return 'assets/images/XUV.png';
    }
    if (cat.contains('hatchback')) return 'assets/images/hatchpack.png';
    return 'assets/images/sedan.png';
  }

  int get _selectedTabTotal {
    switch (_tabController.index) {
      case 1:
        return _thisMonthTabCount;
      case 2:
        return _openDuesTabCount;
      default:
        return _allTabCount;
    }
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
              Expanded(
                child: Column(
                  children: [
                    _buildSummarySection(),
                    _buildTabBar(),
                    _buildFilterToggleBar(),
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 220),
                      crossFadeState: _showFilters
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: const SizedBox.shrink(),
                      secondChild: _buildFilterBar(),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: TabBarView(
                          controller: _tabController,
                          children: [
                            RefreshIndicator(
                              color: const Color(0xFF1A237E),
                              onRefresh: () async {
                                _tabCache.remove(0);
                                await _loadPayments(
                                  showLoading: false,
                                  refreshTabCounts: true,
                                );
                              },
                              child: PaymentsAllView(
                                payments: _payments,
                                isLoadingMore: _isLoadingMore,
                                scrollController: _scrollController,
                                monthLabelBuilder: _monthLabel,
                                onOpenMonth: _openMonthDetails,
                              ),
                            ),
                            RefreshIndicator(
                              color: const Color(0xFF1A237E),
                              onRefresh: () async {
                                _tabCache.remove(1);
                                await _loadPayments(
                                  showLoading: false,
                                  refreshTabCounts: true,
                                );
                              },
                              child: PaymentsThisMonthView(
                                payments: _payments,
                                isLoadingMore: _isLoadingMore,
                                scrollController: _scrollController,
                                monthLabelBuilder: _monthLabel,
                                onOpenMonth: _openMonthDetails,
                              ),
                            ),
                            RefreshIndicator(
                              color: const Color(0xFF1A237E),
                              onRefresh: () async {
                                _tabCache.remove(2);
                                await _loadPayments(
                                  showLoading: false,
                                  refreshTabCounts: true,
                                );
                              },
                              child: PaymentsOpenDuesView(
                                payments: _payments,
                                isLoadingMore: _isLoadingMore,
                                scrollController: _scrollController,
                                monthLabelBuilder: _monthLabel,
                                onOpenMonth: _openMonthDetails,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF182B76), Color(0xFF2F53C5)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
          child: Column(
            children: [
              Row(
                children: [
                  const Text(
                    'Payments',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const Spacer(),
                  if (_selectedTabTotal > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Text(
                        '$_selectedTabTotal',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Live wallet, dues, and collection tracking',
                  style: TextStyle(
                    color: Color(0xFFDDE6FF),
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummarySection() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E8FDF), Color(0xFF2977D6), Color(0xFF2A57C8)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
        boxShadow: [
          BoxShadow(
            color: _blue.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(
                Icons.account_balance_wallet_rounded,
                color: Colors.white,
                size: 18,
              ),
              SizedBox(width: 6),
              Text(
                'Overview',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildSummaryItem(
                  'Total Paid',
                  '₹${_totalPaid.toStringAsFixed(0)}',
                  Icons.arrow_downward_rounded,
                  Colors.white,
                ),
              ),
              Container(width: 1, height: 30, color: Colors.white24),
              Expanded(
                child: _buildSummaryItem(
                  'Balance',
                  '₹${_totalBalance.toStringAsFixed(0)}',
                  Icons.arrow_upward_rounded,
                  _totalBalance > 0 ? const Color(0xFFFFD60A) : Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMiniStat('Completed', '$_settledCount', _green),
                Container(width: 1, height: 20, color: Colors.white24),
                _buildMiniStat('Pending', '$_pendingCount', _orange),
                Container(width: 1, height: 20, color: Colors.white24),
                _buildMiniStat('Total', '${_payments.length}', Colors.white),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(
    String label,
    String value,
    IconData icon,
    Color valueColor,
  ) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white54, size: 13),
            const SizedBox(width: 3),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _buildMiniStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white60,
            fontSize: 9,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.92),
            const Color(0xFFF2F6FF).withValues(alpha: 0.98),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCE4F8)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF96A9D9).withValues(alpha: 0.14),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF2EA1E6), Color(0xFF2D8AD9)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.circular(11),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerHeight: 0,
        labelColor: Colors.white,
        unselectedLabelColor: _textSecondary,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        tabs: [
          Tab(
            child: _buildTabLabel(
              title: 'All',
              count: _allTabCount,
              tabIndex: 0,
            ),
          ),
          Tab(
            child: _buildTabLabel(
              title: 'This Month',
              count: _thisMonthTabCount,
              tabIndex: 1,
            ),
          ),
          Tab(
            child: _buildTabLabel(
              title: 'Open Dues',
              count: _openDuesTabCount,
              tabIndex: 2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabLabel({
    required String title,
    required int count,
    required int tabIndex,
  }) {
    final selected = _tabController.index == tabIndex;
    final color = selected ? Colors.white : _textSecondary;

    return Text(
      '$title ($count)',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    );
  }

  Widget _buildFilterToggleBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _showFilters = !_showFilters),
          icon: Icon(
            _showFilters ? Icons.tune_rounded : Icons.filter_alt_rounded,
            size: 16,
            color: const Color(0xFF516082),
          ),
          label: Text(
            _showFilters ? 'Hide Filters' : 'Show Filters',
            style: const TextStyle(
              color: Color(0xFF516082),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            backgroundColor: Colors.white.withValues(alpha: 0.72),
            side: BorderSide(
              color: const Color(0xFFD6DEEF).withValues(alpha: 0.9),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDDE4F6)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF9CB0DD).withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterChip(
              child: PaymentFilterDropdownChip(
                prefix: 'Status',
                value: _safeFilter(_statusFilter),
                width: 165,
                options: const [
                  PaymentFilterOption(value: 'all', label: 'All'),
                  PaymentFilterOption(value: 'pending', label: 'Pending'),
                  PaymentFilterOption(value: 'completed', label: 'Completed'),
                ],
                onChanged: (value) {
                  setState(() => _statusFilter = value);
                  _onFiltersChanged();
                },
              ),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              child: PaymentFilterDropdownChip(
                prefix: 'Source',
                value: _safeFilter(_sourceFilter),
                width: 165,
                options: const [
                  PaymentFilterOption(value: 'all', label: 'All'),
                  PaymentFilterOption(value: 'booking', label: 'Booking'),
                  PaymentFilterOption(value: 'jobs', label: 'Jobs'),
                ],
                onChanged: (value) {
                  setState(() => _sourceFilter = value);
                  _onFiltersChanged();
                },
              ),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              child: PaymentFilterDropdownChip(
                prefix: 'Mode',
                value: _safeFilter(_modeFilter),
                width: 165,
                options: const [
                  PaymentFilterOption(value: 'all', label: 'All'),
                  PaymentFilterOption(value: 'cash', label: 'Cash'),
                  PaymentFilterOption(value: 'card', label: 'Card'),
                  PaymentFilterOption(value: 'bank', label: 'Bank'),
                ],
                onChanged: (value) {
                  setState(() => _modeFilter = value);
                  _onFiltersChanged();
                },
              ),
            ),
            const SizedBox(width: 8),
            PaymentFilterToggleChip(
              label: _customDateRange == null
                  ? 'From Date - To Date'
                  : '${_displayDate(_customDateRange!.start)} to ${_displayDate(_customDateRange!.end)}',
              selected: _customDateRange != null,
              width: 240,
              onTap: () async {
                final now = DateTime.now();
                final firstDate = DateTime(now.year - 2, 1, 1);
                final lastDate = DateTime(now.year + 2, 12, 31);
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: firstDate,
                  lastDate: lastDate,
                  initialDateRange: _customDateRange,
                  helpText: 'Select Date Range',
                );
                if (picked == null) return;
                setState(() => _customDateRange = picked);
                _onFiltersChanged();
              },
            ),
            if (_customDateRange != null) ...[
              const SizedBox(width: 8),
              PaymentFilterToggleChip(
                label: 'Clear Range',
                selected: false,
                width: 140,
                onTap: () {
                  setState(() => _customDateRange = null);
                  _onFiltersChanged();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip({required Widget child}) {
    return child;
  }

  void _openMonthDetails(
    String monthKey,
    List<Map<String, dynamic>> monthPayments,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaymentMonthDetailScreen(
          monthLabel: _monthLabel(monthKey),
          payments: monthPayments,
        ),
      ),
    );
  }
}
