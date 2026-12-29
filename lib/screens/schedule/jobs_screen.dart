import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../widgets/customer_payment_modal.dart';
import '../../utils/activity_tracker.dart';
import '../../utils/api_service.dart';

class _JobsDropdownOption {
  final String value;
  final String label;

  const _JobsDropdownOption({required this.value, required this.label});
}

class JobsScreen extends StatefulWidget {
  final String? initialDateFilter;

  const JobsScreen({super.key, this.initialDateFilter});

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;

  final ScrollController _scrollController = ScrollController();
  List<dynamic> _jobs = [];
  bool _isFetching = false;
  bool _isLoadingMore = false;
  int _jobsPage = 1;
  bool _jobsHasMore = true;

  String _serviceFilter = 'all';
  String _dateFilter = 'today'; // today | thisMonth | all | range
  String _monthFilter = 'all'; // yyyy-mm
  DateTimeRange? _customRange;

  static const Color _darkBlue = Color(0xFF1A237E);
  static const Color _pendingColor = Color(0xFFD97706);
  static const Color _completedColor = Color(0xFF0F9D58);
  static const Duration _dubaiOffset = Duration(hours: 4);
  static const int _shiftStartHour = 18;
  static const int _shiftStartMinute = 30;

  @override
  void initState() {
    super.initState();
    _dateFilter = _normalizeDateFilter(widget.initialDateFilter);
    WidgetsBinding.instance.addObserver(this);
    activityTracker.enterScreen('Jobs', path: '/jobs');

    _tabController = TabController(length: 3, vsync: this);

    _loadJobs();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          _jobsHasMore &&
          !_isLoadingMore &&
          !_isFetching) {
        _loadMore();
      }
    });
  }

  @override
  void didUpdateWidget(covariant JobsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.initialDateFilter != widget.initialDateFilter) {
      final nextFilter = _normalizeDateFilter(widget.initialDateFilter);
      if (_dateFilter == nextFilter) return;

      if (!mounted) return;
      setState(() {
        _dateFilter = nextFilter;
        _monthFilter = 'all';
        _customRange = null;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadJobs());
    }
  }

  Future<void> _loadJobs() async {
    if (_isFetching) return;
    _isFetching = true;
    _jobsPage = 1;

    try {
      final res = await ApiService.get(
        'customer/jobs/?pageNo=${_jobsPage - 1}&pageSize=20',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final incoming = List<dynamic>.from(data['data'] ?? const []);
        final total = _toInt(data['total'], fallback: incoming.length);
        if (!mounted) return;
        setState(() {
          _jobs = incoming;
          _jobsHasMore = _jobs.length < total;
        });
      }
    } catch (e) {
      debugPrint('Jobs load error: $e');
    } finally {
      _isFetching = false;
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || _isFetching) return;
    _isLoadingMore = true;

    try {
      _jobsPage++;
      final res = await ApiService.get(
        'customer/jobs/?pageNo=${_jobsPage - 1}&pageSize=20',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final newItems = List<dynamic>.from(data['data'] ?? const []);
        final total = _toInt(
          data['total'],
          fallback: _jobs.length + newItems.length,
        );
        if (!mounted) return;
        setState(() {
          _jobs.addAll(newItems);
          _jobsHasMore = _jobs.length < total;
        });
      }
    } catch (_) {
    } finally {
      _isLoadingMore = false;
    }
  }

  String _normalizeStatus(dynamic value) {
    final status = (value ?? '').toString().trim().toLowerCase();

    if (status.isEmpty) return 'pending';
    if (status == 'completed' || status == 'success' || status == 'done') {
      return 'completed';
    }
    if (status == 'rejected' || status == 'cancelled' || status == 'canceled') {
      return 'rejected';
    }
    return 'pending';
  }

  String _normalizeDateFilter(String? value) {
    return value == 'thisMonth' ? 'thisMonth' : 'today';
  }

  int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  DateTime _toDubaiDateTime(DateTime value) {
    final utc = value.isUtc ? value : value.toUtc();
    return utc.add(_dubaiOffset);
  }

  bool _isAfterShiftStart(DateTime dubaiDateTime) {
    return dubaiDateTime.hour > _shiftStartHour ||
        (dubaiDateTime.hour == _shiftStartHour &&
            dubaiDateTime.minute >= _shiftStartMinute);
  }

  DateTime _shiftDateFor(DateTime value) {
    final dubaiDateTime = _toDubaiDateTime(value);
    final shiftDate = _isAfterShiftStart(dubaiDateTime)
        ? dubaiDateTime.add(const Duration(days: 1))
        : dubaiDateTime;

    return DateTime(shiftDate.year, shiftDate.month, shiftDate.day);
  }

  DateTime _currentShiftDate() => _shiftDateFor(DateTime.now().toUtc());

  bool _isSameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  DateTime? _parseJobDate(Map<String, dynamic> job) {
    final raw = [
      job['assignedDate'],
      job['scheduledAt'],
      job['startTime'],
      job['createdAt'],
      job['updatedAt'],
    ];

    for (final item in raw) {
      final text = (item ?? '').toString().trim();
      if (text.isEmpty) continue;
      try {
        return DateTime.parse(text).toLocal();
      } catch (_) {}
    }
    return null;
  }

  String _serviceTypeOf(Map<String, dynamic> job) {
    final value = (job['service_type'] ?? '').toString().trim().toLowerCase();
    if (value.contains('mall')) return 'mall';
    if (value.contains('mobile') || value.contains('onewash')) return 'mobile';
    if (value.contains('residence') || value.contains('residential')) {
      return 'residence';
    }
    return 'residence';
  }

  bool _matchesDateFilter(DateTime dt) {
    final shiftDate = _shiftDateFor(dt);
    final currentShiftDate = _currentShiftDate();

    if (_dateFilter == 'today') {
      return _isSameDate(shiftDate, currentShiftDate);
    }

    if (_dateFilter == 'thisMonth') {
      return shiftDate.year == currentShiftDate.year &&
          shiftDate.month == currentShiftDate.month;
    }

    if (_dateFilter == 'range' && _customRange != null) {
      final start = DateTime(
        _customRange!.start.year,
        _customRange!.start.month,
        _customRange!.start.day,
      );
      final end = DateTime(
        _customRange!.end.year,
        _customRange!.end.month,
        _customRange!.end.day,
      );
      return !shiftDate.isBefore(start) && !shiftDate.isAfter(end);
    }

    return true;
  }

  List<dynamic> _getFilteredJobs() {
    final byStatus = _jobs.where((item) {
      final job = Map<String, dynamic>.from(item as Map);
      switch (_tabController.index) {
        case 0:
          return _normalizeStatus(job['status']) == 'pending';
        case 1:
          return _normalizeStatus(job['status']) == 'completed';
        case 2:
          return _normalizeStatus(job['status']) == 'rejected';
        default:
          return true;
      }
    });

    return byStatus.where((item) {
      final job = Map<String, dynamic>.from(item as Map);
      final service = _serviceTypeOf(job);
      if (_serviceFilter != 'all' && service != _serviceFilter) return false;

      final dt = _parseJobDate(job);
      if (dt == null) {
        return _dateFilter == 'all' && _monthFilter == 'all';
      }

      if (!_matchesDateFilter(dt)) return false;

      if (_monthFilter != 'all') {
        final shiftDate = _shiftDateFor(dt);
        final key =
            '${shiftDate.year}-${shiftDate.month.toString().padLeft(2, '0')}';
        if (key != _monthFilter) return false;
      }

      return true;
    }).toList();
  }

  List<String> _monthOptions() {
    final months = <String>{'all'};
    for (final item in _jobs) {
      final job = Map<String, dynamic>.from(item as Map);
      final dt = _parseJobDate(job);
      if (dt == null) continue;
      final shiftDate = _shiftDateFor(dt);
      months.add(
        '${shiftDate.year}-${shiftDate.month.toString().padLeft(2, '0')}',
      );
    }
    final list = months.toList();
    list.sort();
    if (list.remove('all')) {
      list.insert(0, 'all');
    }
    return list;
  }

  String _monthLabel(String key) {
    if (key == 'all') return 'All Months';
    final parts = key.split('-');
    if (parts.length != 2) return key;
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    const names = [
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
    return '${names[(month - 1).clamp(0, 11)]} $year';
  }

  String _formatRange(DateTimeRange range) {
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return '${fmt(range.start)} - ${fmt(range.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _getFilteredJobs();

    return RichScaffold(
      body: Column(
        children: [
          _buildHeader(filtered.length),
          _buildStatusTabs(),
          _buildFilterBar(),
          Expanded(
            child: RefreshIndicator(
              color: const Color(0xFF1A237E),
              onRefresh: () async {
                await _loadJobs();
              },
              child: _buildList(filtered),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(int totalJobs) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A237E), Color(0xFF283593), Color(0xFF3949AB)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Row(
            children: [
              GestureDetector(
                onTap: () =>
                    Navigator.pushReplacementNamed(context, '/dashboard'),
                child: const Icon(
                  Icons.arrow_back_ios,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Jobs',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$totalJobs',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusTabs() {
    return Container(
      color: Colors.white,
      child: TabBar(
        controller: _tabController,
        onTap: (_) {
          if (mounted) setState(() {});
        },
        indicatorColor: _darkBlue,
        indicatorWeight: 3,
        tabs: [
          Tab(
            child: Text(
              'Pending',
              style: TextStyle(
                color: _tabController.index == 0
                    ? _pendingColor
                    : const Color(0xFF999999),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Tab(
            child: Text(
              'Completed',
              style: TextStyle(
                color: _tabController.index == 1
                    ? _completedColor
                    : const Color(0xFF999999),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Tab(
            child: Text(
              'Rejected',
              style: TextStyle(
                color: _tabController.index == 2
                    ? Colors.red.shade600
                    : const Color(0xFF999999),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    final months = _monthOptions();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildRichDropdown(
              title: 'Service',
              value: _serviceFilter,
              width: 186,
              options: const [
                _JobsDropdownOption(value: 'all', label: 'All'),
                _JobsDropdownOption(value: 'residence', label: 'Residence'),
                _JobsDropdownOption(value: 'mall', label: 'Mall'),
                _JobsDropdownOption(value: 'mobile', label: 'Mobile'),
              ],
              onChanged: (value) => setState(() => _serviceFilter = value),
            ),
            const SizedBox(width: 10),
            _buildRichDropdown(
              title: 'Date',
              value: _dateFilter,
              width: 210,
              options: const [
                _JobsDropdownOption(value: 'today', label: 'Today (Shift Day)'),
                _JobsDropdownOption(value: 'thisMonth', label: 'This Month'),
                _JobsDropdownOption(value: 'all', label: 'All Dates'),
                _JobsDropdownOption(value: 'range', label: 'From - To'),
              ],
              onChanged: (value) async {
                if (value == 'range') {
                  final now = DateTime.now();
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(now.year - 2, 1, 1),
                    lastDate: DateTime(now.year + 2, 12, 31),
                    initialDateRange: _customRange,
                    helpText: 'Select Date Range',
                  );
                  if (picked == null) return;
                  if (!mounted) return;
                  setState(() {
                    _customRange = picked;
                    _dateFilter = 'range';
                  });
                  return;
                }

                setState(() {
                  _dateFilter = value;
                  if (value != 'range') {
                    _customRange = null;
                  }
                });
              },
            ),
            const SizedBox(width: 10),
            _buildRichDropdown(
              title: 'Month',
              value: months.contains(_monthFilter) ? _monthFilter : 'all',
              width: 206,
              options: months
                  .map(
                    (m) => _JobsDropdownOption(value: m, label: _monthLabel(m)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _monthFilter = value),
            ),
            if (_customRange != null) ...[
              const SizedBox(width: 10),
              Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: const Color(0xFFEAF2FF),
                  border: Border.all(color: const Color(0xFFCFDCF8)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.date_range_rounded,
                      size: 16,
                      color: Color(0xFF4F5D95),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _formatRange(_customRange!),
                      style: const TextStyle(
                        color: Color(0xFF1F2A44),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _customRange = null;
                          _dateFilter = 'today';
                        });
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Color(0xFF4F5D95),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRichDropdown({
    required String title,
    required String value,
    required List<_JobsDropdownOption> options,
    required ValueChanged<String> onChanged,
    required double width,
  }) {
    final selected = options.firstWhere(
      (option) => option.value == value,
      orElse: () => options.first,
    );

    return Container(
      width: width,
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDFEFF), Color(0xFFF2F6FF)],
        ),
        border: Border.all(color: const Color(0xFFD8E1F5), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _darkBlue.withValues(alpha: 0.07),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.tune_rounded, size: 16, color: Color(0xFF4F5D95)),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selected.value,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: Color(0xFF4F5D95),
                ),
                style: const TextStyle(
                  color: Color(0xFF1F2A44),
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
                selectedItemBuilder: (_) => options
                    .map(
                      (option) => Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$title: ${option.label}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF1F2A44),
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                items: options
                    .map(
                      (option) => DropdownMenuItem<String>(
                        value: option.value,
                        child: Text(
                          option.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (next) {
                  if (next != null) {
                    onChanged(next);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<dynamic> filtered) {
    if (filtered.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.fact_check_outlined, size: 64, color: Colors.grey[300]),
                const SizedBox(height: 16),
                const Text(
                  'No jobs found',
                  style: TextStyle(
                    fontSize: 16,
                    color: Color(0xFF999999),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Try changing status/service/date/month filters',
                  style: TextStyle(fontSize: 13, color: Color(0xFFBBBBBB)),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 128),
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
        return _buildJobCard(item);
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
    final jobId = (job['id'] ?? '').toString().trim();

    final dt = _parseJobDate(job);
    String formattedDate = '';
    String formattedTime = '';
    if (dt != null) {
      formattedDate =
          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
      final minute = dt.minute.toString().padLeft(2, '0');
      formattedTime = '${dt.hour.toString().padLeft(2, '0')}:$minute';
    }

    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'completed':
        statusColor = _completedColor;
        statusIcon = Icons.done_all;
        break;
      case 'rejected':
        statusColor = const Color(0xFFD32F2F);
        statusIcon = Icons.cancel;
        break;
      default:
        statusColor = _pendingColor;
        statusIcon = Icons.build_circle;
    }

    final locationName = job['building'] is Map
        ? (job['building']['name'] ?? '').toString()
        : '';

    final primaryTitle = regNo.isNotEmpty
        ? regNo.toUpperCase()
        : (vehicleName.isNotEmpty
              ? vehicleName
              : (parkingNo.isNotEmpty
                    ? 'PARKING $parkingNo'
                    : (locationName.isNotEmpty ? locationName : 'Vehicle')));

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
                            primaryTitle,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1A1A2E),
                              letterSpacing: 0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (vehicleName.isNotEmpty &&
                              vehicleName.toUpperCase() !=
                                  primaryTitle.toUpperCase()) ...[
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
                    _buildJobStatusPill(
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
                    _buildJobMetaChip(
                      icon: Icons.layers_rounded,
                      text: serviceType,
                      backgroundColor: const Color(0xFFEAF0FF),
                      textColor: _darkBlue,
                    ),
                    if (parkingNo.isNotEmpty)
                      _buildJobMetaChip(
                        icon: Icons.local_parking_rounded,
                        text: 'Parking $parkingNo',
                        backgroundColor: const Color(0xFFFFF4E8),
                        textColor: const Color(0xFFA26100),
                      ),
                    if (jobId.isNotEmpty)
                      _buildJobMetaChip(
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
                Builder(
                  builder: (context) {
                    final beforePhoto = (job['beforePhotoUrl'] ??
                            job['beforePhoto']?['url'] ??
                            job['beforePhoto']?['secure_url'] ??
                            '')
                        .toString()
                        .trim();
                    final afterPhoto = (job['afterPhotoUrl'] ??
                            job['afterPhoto']?['url'] ??
                            job['afterPhoto']?['secure_url'] ??
                            '')
                        .toString()
                        .trim();

                    if (beforePhoto.isEmpty && afterPhoto.isEmpty) {
                      return const SizedBox.shrink();
                    }

                    return Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.photo_library_outlined,
                            size: 15,
                            color: Color(0xFF475569),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Wash Photos:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (beforePhoto.isNotEmpty) ...[
                            InkWell(
                              onTap: () => _showPhotoDialog(
                                context,
                                beforePhoto,
                                'Before Wash • $regNo',
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.blue.shade200),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(
                                      Icons.photo_camera_outlined,
                                      size: 13,
                                      color: Colors.blue,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Before',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (afterPhoto.isNotEmpty) ...[
                            InkWell(
                              onTap: () => _showPhotoDialog(
                                context,
                                afterPhoto,
                                'After Wash • $regNo',
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.green.shade200),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(
                                      Icons.auto_awesome,
                                      size: 13,
                                      color: Colors.green,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'After',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
                if (job['payment'] is Map) ...[
                  Builder(
                    builder: (context) {
                      final payment =
                          Map<String, dynamic>.from(job['payment'] as Map);
                      final isPending = payment['status'] == 'pending' ||
                          (payment['balance'] is num &&
                              (payment['balance'] as num) > 0);
                      final totalAmount =
                          (payment['total_amount'] ?? payment['amount'] ?? 0);
                      final numAmount = totalAmount is num
                          ? totalAmount.toDouble()
                          : (double.tryParse(totalAmount.toString()) ?? 0.0);
                      final preference =
                          payment['payment_preference']?.toString();

                      if (!isPending) {
                        return Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.green.shade200),
                          ),
                          child: Row(
                            children: const [
                              Icon(
                                Icons.check_circle_rounded,
                                color: Colors.green,
                                size: 16,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Payment Settled',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade100,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.payments_outlined,
                                color: Color(0xFFB45309),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '₹${numAmount.toStringAsFixed(0)}',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF92400E),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      if (preference != null &&
                                          preference.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: preference == 'cash'
                                                ? Colors.green.shade100
                                                : Colors.blue.shade100,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            preference == 'cash'
                                                ? 'HAND CASH'
                                                : 'ONLINE',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: preference == 'cash'
                                                  ? Colors.green.shade800
                                                  : Colors.blue.shade800,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    (job['status'] ?? '').toString().toLowerCase() == 'completed'
                                        ? 'Wash completed • Tap to pay'
                                        : (preference == 'cash'
                                            ? 'Wash pending • Pay cleaner in hand'
                                            : 'Wash pending • Tap to pay online'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1E3A8A),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                elevation: 0,
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                final pId = payment['_id']?.toString() ??
                                    payment['id']?.toString() ??
                                    '';
                                CustomerPaymentModal.show(
                                  context: context,
                                  paymentId: pId,
                                  registrationNo: regNo,
                                  amount: numAmount,
                                  currentPreference: preference,
                                  onPreferenceUpdated: () => _loadJobs(),
                                );
                              },
                              icon: const Icon(Icons.qr_code_2, size: 14),
                              label: const Text(
                                'Pay Now',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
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

  Widget _buildJobStatusPill({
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

  Widget _buildJobMetaChip({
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

  void _showPhotoDialog(BuildContext context, String imageUrl, String title) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
                    height: 340,
                    width: double.infinity,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const SizedBox(
                        height: 220,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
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
}
