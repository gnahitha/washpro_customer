import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../utils/api_service.dart';
import '../../utils/auth_helper.dart';
import '../../utils/activity_tracker.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../env.dart';
import '../../utils/app_storage.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _userData;
  bool _isLoading = true;
  String _userName = '';
  String _userEmail = '';
  String _userMobile = '';
  String _userAddress = '';
  String _userFlatNo = '';
  String? _userLocationId;
  String? _userBuildingId;
  String _supportContactNumber = '';
  int _bookingCount = 0;
  int _jobsCount = 0;
  String _profileImageUrl = '';
  bool _isUploadingPhoto = false;

  static const Color _primaryText = Color(0xFF202745);
  static const Color _secondaryText = Color(0xFF6F7896);
  static const Color _dividerColor = Color(0xFFE5EAF7);
  static const Color _headerBlueDark = Color(0xFF101E7A);
  static const Color _headerBlueMid = Color(0xFF2A3AA2);
  static const Color _headerBlueLight = Color(0xFF4354BE);

  @override
  void initState() {
    super.initState();
    activityTracker.enterScreen('Profile', path: '/profile');
    _loadProfile();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final meRes = await ApiService.get('customer/auth/me', context);
      if (meRes.statusCode == 200) {
        final meData = jsonDecode(meRes.body);
        final data = meData['data'];

        setState(() {
          _userData = data;
          _userName = '${data['firstName'] ?? ''} ${data['lastName'] ?? ''}'
              .trim();
          _userEmail = data['email'] ?? '';
          _userMobile = data['mobile'] ?? '';
          _profileImageUrl = (data['profileImage'] is Map
                  ? data['profileImage']['url']
                  : data['profileImage'])
              ?.toString() ??
              '';
          _bookingCount = 0;
          _userFlatNo = data['flat_no'] ?? '';
          _userLocationId = data['location'];
          _userBuildingId = data['building'];

          final buildingData = data['buildingData'];
          final locationData = data['locationData'];
          List<String> addressParts = [];
          if (locationData != null && locationData['address'] != null) {
            addressParts.add(locationData['address']);
          }
          if (buildingData != null && buildingData['name'] != null) {
            addressParts.add(buildingData['name']);
          }
          if (_userFlatNo.isNotEmpty) {
            addressParts.add('Flat $_userFlatNo');
          }
          _userAddress = addressParts.isNotEmpty
              ? addressParts.join(' • ')
              : 'Not set';
        });
      }

      final bookingsRes = await ApiService.get(
        'customer/bookings/?page=1&limit=1',
        context,
      );
      if (bookingsRes.statusCode == 200) {
        final bookingData = jsonDecode(bookingsRes.body);
        final dynamic rawBookings = bookingData['data'];
        int parsedBookingCount = 0;

        if (bookingData['total'] != null) {
          parsedBookingCount =
              int.tryParse(bookingData['total'].toString()) ?? 0;
        } else if (bookingData['totalCount'] != null) {
          parsedBookingCount =
              int.tryParse(bookingData['totalCount'].toString()) ?? 0;
        } else if (bookingData['count'] != null) {
          parsedBookingCount =
              int.tryParse(bookingData['count'].toString()) ?? 0;
        } else if (bookingData['meta'] is Map &&
            bookingData['meta']['total'] != null) {
          parsedBookingCount =
              int.tryParse(bookingData['meta']['total'].toString()) ?? 0;
        } else if (rawBookings is List) {
          parsedBookingCount = rawBookings.length;
        }

        if (mounted) {
          setState(() {
            _bookingCount = parsedBookingCount;
          });
        }
      }

      final jobsRes = await ApiService.get(
        'customer/jobs/?page=1&limit=1',
        context,
      );
      if (jobsRes.statusCode == 200) {
        final jobsData = jsonDecode(jobsRes.body);
        final dynamic rawData = jobsData['data'];
        int parsedCount = 0;

        if (jobsData['total'] != null) {
          parsedCount = int.tryParse(jobsData['total'].toString()) ?? 0;
        } else if (jobsData['totalCount'] != null) {
          parsedCount = int.tryParse(jobsData['totalCount'].toString()) ?? 0;
        } else if (jobsData['count'] != null) {
          parsedCount = int.tryParse(jobsData['count'].toString()) ?? 0;
        } else if (jobsData['meta'] is Map &&
            jobsData['meta']['total'] != null) {
          parsedCount = int.tryParse(jobsData['meta']['total'].toString()) ?? 0;
        } else if (rawData is List) {
          parsedCount = rawData.length;
        }

        if (mounted) {
          setState(() {
            _jobsCount = parsedCount;
          });
        }
      }

      final configRes = await ApiService.get(
        'customer/configurations',
        context,
      );
      if (configRes.statusCode == 200) {
        final configData = jsonDecode(configRes.body);
        final rawNumber = (configData['data']?['contactNumber'] ?? '')
            .toString()
            .trim();
        if (mounted) {
          setState(() {
            _supportContactNumber = rawNumber;
          });
        }
      }
    } catch (e) {
      debugPrint('Profile load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getInitials() {
    if (_userName.isEmpty) return '?';
    final parts = _userName.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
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
                Positioned(
                  right: -110,
                  top: 160,
                  child: IgnorePointer(
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFD3DAEE).withValues(alpha: 0.20),
                      ),
                    ),
                  ),
                ),
                RefreshIndicator(
                  color: const Color(0xFF1A237E),
                  onRefresh: () async {
                    await _loadProfile();
                  },
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(child: _buildUserHeader()),
                      SliverToBoxAdapter(child: _buildSectionHeader('Account')),
                      SliverToBoxAdapter(child: _buildAccountSection()),
                      SliverToBoxAdapter(child: _buildSectionHeader('General')),
                      SliverToBoxAdapter(child: _buildGeneralSection()),
                      SliverToBoxAdapter(child: _buildSectionHeader('Support')),
                      SliverToBoxAdapter(child: _buildSupportSection()),
                      SliverToBoxAdapter(child: _buildLogoutSection()),
                      const SliverToBoxAdapter(child: SizedBox(height: 124)),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Text(
                'Change Profile Photo',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: _primaryText,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFEDF2F7),
                  child: Icon(Icons.camera_alt, color: Color(0xFF2A3AA2)),
                ),
                title: const Text('Take Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFEDF2F7),
                  child: Icon(Icons.photo_library, color: Color(0xFF2A3AA2)),
                ),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      setState(() {
        _isUploadingPhoto = true;
      });

      final token = await AppStorage.getString('token');
      final uri = Uri.parse('${apiBaseUrl}customer/auth/profile-image');
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = token ?? '';

      final bytes = await pickedFile.readAsBytes();
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: pickedFile.name.isNotEmpty ? pickedFile.name : 'profile.jpg',
        ),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Profile photo updated successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        }
        await _loadProfile();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to upload photo (Code: ${response.statusCode})'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error uploading photo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
        });
      }
    }
  }

  /// ─────────────────────────────────────────────
  /// Avatar + Name + Phone (Telegram header style)
  /// ─────────────────────────────────────────────
  Widget _buildUserHeader() {
    final displayName = _userName.isNotEmpty ? _userName : 'User';
    final displayMobile = _userMobile.isNotEmpty ? _userMobile : 'No phone';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(0, 0, 0, 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_headerBlueDark, _headerBlueMid, _headerBlueLight],
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: _headerBlueDark.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -40,
            child: IgnorePointer(
              child: Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
          ),
          Positioned(
            left: -46,
            bottom: -52,
            child: IgnorePointer(
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 86,
                        height: 86,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF81D4FF), Color(0xFF4D63E6)],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.6),
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF3F56D0).withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 7),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: _profileImageUrl.isNotEmpty
                              ? Image.network(
                                  _profileImageUrl,
                                  width: 86,
                                  height: 86,
                                  fit: BoxFit.cover,
                                  errorBuilder: (ctx, err, stack) => Center(
                                    child: Text(
                                      _getInitials(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 30,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Text(
                                    _getInitials(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      if (_isUploadingPhoto)
                        Container(
                          width: 86,
                          height: 86,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.45),
                          ),
                          child: const Center(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 3,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _isUploadingPhoto ? null : _showPhotoOptions,
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.camera_alt,
                              size: 16,
                              color: Color(0xFF2A3AA2),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    displayName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    displayMobile,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_userEmail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      _userEmail,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.76),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _buildProfileStatChip(
                          icon: Icons.calendar_month_rounded,
                          label: 'Bookings',
                          value: '$_bookingCount',
                          onTap: () => Navigator.pushNamed(context, '/scheduleJobs'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildProfileStatChip(
                          icon: Icons.fact_check_rounded,
                          label: 'Jobs',
                          value: '$_jobsCount',
                          onTap: () => Navigator.pushNamed(context, '/jobs'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileStatChip({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
          ),
          child: Row(
            children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.84),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// ─────────────────────────────────────────────
  /// Section header label
  /// ─────────────────────────────────────────────
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: _secondaryText,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  /// ─────────────────────────────────────────────
  /// Account section: Name, Email, Mobile
  /// ─────────────────────────────────────────────
  Widget _buildAccountSection() {
    return _buildCard(
      children: [
        _buildTelegramItem(
          icon: Icons.person_rounded,
          iconColor: const Color(0xFF2AABEE),
          title: 'Name',
          subtitle: _userName.isNotEmpty ? _userName : 'Not set',
          onTap: _showEditNameDialog,
        ),
        _buildItemDivider(),
        _buildTelegramItem(
          icon: Icons.email_rounded,
          iconColor: const Color(0xFF34C759),
          title: 'Email',
          subtitle: _userEmail.isNotEmpty ? _userEmail : 'Not set',
          onTap: _showEditEmailDialog,
        ),
        _buildItemDivider(),
        _buildTelegramItem(
          icon: Icons.phone_rounded,
          iconColor: const Color(0xFFFF9500),
          title: 'Mobile',
          subtitle: _userMobile.isNotEmpty ? _userMobile : 'Not set',
          trailing: const SizedBox.shrink(), // No arrow — read only
          onTap: () {},
        ),
      ],
    );
  }

  /// ─────────────────────────────────────────────
  /// General section: Bookings, Address
  /// ─────────────────────────────────────────────
  Widget _buildGeneralSection() {
    return _buildCard(
      children: [
        _buildTelegramItem(
          icon: Icons.calendar_month_rounded,
          iconColor: const Color(0xFFAF52DE),
          title: 'Bookings',
          subtitle: '$_bookingCount bookings',
          onTap: () => Navigator.pushNamed(context, '/scheduleJobs'),
        ),
        _buildItemDivider(),
        _buildTelegramItem(
          icon: Icons.fact_check_rounded,
          iconColor: const Color(0xFF2AABEE),
          title: 'Jobs',
          subtitle: '$_jobsCount jobs',
          onTap: () => Navigator.pushNamed(context, '/jobs'),
        ),
        _buildItemDivider(),
        _buildTelegramItem(
          icon: Icons.location_on_rounded,
          iconColor: const Color(0xFF00C7BE),
          title: 'Location',
          subtitle: _userAddress,
          onTap: _showEditAddressDialog,
        ),
        _buildItemDivider(),
        _buildTelegramItem(
          icon: Icons.home_work_rounded,
          iconColor: const Color(0xFF5E60CE),
          title: 'Addresses (for Mobile Booking)',
          subtitle: 'Add, edit and select default address for mobile service',
          onTap: () => Navigator.pushNamed(context, '/addresses'),
        ),
      ],
    );
  }

  /// ─────────────────────────────────────────────
  /// Support section: WhatsApp
  /// ─────────────────────────────────────────────
  Widget _buildSupportSection() {
    return _buildCard(
      children: [
        _buildTelegramItem(
          icon: Icons.support_agent_rounded,
          iconColor: const Color(0xFF25D366),
          title: 'WhatsApp Support',
          subtitle: 'Chat with us',
          onTap: _openWhatsApp,
        ),
      ],
    );
  }

  /// ─────────────────────────────────────────────
  /// Logout section
  /// ─────────────────────────────────────────────
  Widget _buildLogoutSection() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFFFF1F1)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFDBDB)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF5B5B).withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: _logout,
          borderRadius: BorderRadius.circular(18),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                'Log Out',
                style: TextStyle(
                  color: Color(0xFFFF3B30),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// ─────────────────────────────────────────────
  /// Reusable card wrapper
  /// ─────────────────────────────────────────────
  Widget _buildCard({required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF4F7FF)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCE4F8)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2A3A8A).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  /// ─────────────────────────────────────────────
  /// Telegram-style list item
  /// ─────────────────────────────────────────────
  Widget _buildTelegramItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required dynamic subtitle,
    String? badge,
    Color? badgeColor,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    final subtitleText =
        (subtitle == null || subtitle.toString().trim().isEmpty)
        ? 'Not set'
        : subtitle.toString();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              // Colored icon circle
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      iconColor.withValues(alpha: 0.95),
                      iconColor.withValues(alpha: 0.72),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),

              const SizedBox(width: 14),

              // Title + subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _primaryText,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            subtitleText,
                            style: const TextStyle(
                              color: _secondaryText,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.fade,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor ?? const Color(0xFF9C27B0),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              badge,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              // Trailing (arrow or custom)
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFFB9C1D9),
                    size: 24,
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItemDivider() {
    return Container(
      margin: const EdgeInsets.only(left: 66),
      height: 0.5,
      color: _dividerColor,
    );
  }

  /// ─────────────────────────────────────────────
  /// Actions
  /// ─────────────────────────────────────────────
  String _normalizeWhatsAppNumber(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';

    // Convert 00-prefixed international numbers to E.164 style digits.
    if (digits.startsWith('00') && digits.length > 2) {
      return digits.substring(2);
    }

    // Fallback for India local format (e.g., 07780598271 -> 917780598271).
    if (digits.startsWith('0') && digits.length == 11) {
      return '91${digits.substring(1)}';
    }

    // 10-digit Indian mobile without country code.
    if (digits.length == 10 && RegExp(r'^[6-9]').hasMatch(digits)) {
      return '91$digits';
    }

    return digits;
  }

  Future<void> _openWhatsApp() async {
    final whatsappNumber = _normalizeWhatsAppNumber(_supportContactNumber);
    if (whatsappNumber.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Support number is not configured yet')),
        );
      }
      return;
    }

    final text = Uri.encodeComponent('Hi, I need support.');
    final candidates = <Uri>[
      Uri.parse('whatsapp://send?phone=$whatsappNumber&text=$text'),
      Uri.parse('https://wa.me/$whatsappNumber?text=$text'),
      Uri.parse('https://api.whatsapp.com/send?phone=$whatsappNumber&text=$text'),
    ];

    try {
      var launched = false;
      for (final uri in candidates) {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (launched) break;
      }

      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open WhatsApp. Please ensure it is installed.'),
          ),
        );
      }
    } catch (e) {
      debugPrint('WhatsApp error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp')),
        );
      }
    }
  }

  void _showEditNameDialog() {
    final firstNameCtrl = TextEditingController(
      text: _userData?['firstName'] ?? '',
    );
    final lastNameCtrl = TextEditingController(
      text: _userData?['lastName'] ?? '',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: firstNameCtrl,
              decoration: InputDecoration(
                labelText: 'First Name',
                filled: true,
                fillColor: const Color(0xFFF5F5F5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: lastNameCtrl,
              decoration: InputDecoration(
                labelText: 'Last Name',
                filled: true,
                fillColor: const Color(0xFFF5F5F5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final body = {
                  'firstName': firstNameCtrl.text.trim(),
                  'lastName': lastNameCtrl.text.trim(),
                };

                final res = await ApiService.put(
                  'customer/auth/update-profile',
                  body,
                  context,
                );

                if (res.statusCode == 200) {
                  Navigator.pop(ctx);
                  _loadProfile();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Name updated successfully'),
                        backgroundColor: Color(0xFF4CAF50),
                      ),
                    );
                  }
                }
              } catch (e) {
                debugPrint('Update name error: $e');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1A237E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showEditEmailDialog() {
    final emailCtrl = TextEditingController(text: _userEmail);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Email'),
        content: TextField(
          controller: emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Email Address',
            filled: true,
            fillColor: const Color(0xFFF5F5F5),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final res = await ApiService.put(
                  'customer/auth/update-profile',
                  {'email': emailCtrl.text.trim()},
                  context,
                );

                if (res.statusCode == 200) {
                  Navigator.pop(ctx);
                  _loadProfile();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Email updated successfully'),
                        backgroundColor: Color(0xFF4CAF50),
                      ),
                    );
                  }
                }
              } catch (e) {
                debugPrint('Update email error: $e');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1A237E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showEditAddressDialog() {
    String? selectedLocationId = _userLocationId;
    String? selectedBuildingId = _userBuildingId;
    final flatNoCtrl = TextEditingController(text: _userFlatNo);

    List<Map<String, dynamic>> locations = [];
    List<Map<String, dynamic>> buildings = [];
    bool loadingLocations = true;
    bool loadingBuildings = false;

    Future<List<Map<String, dynamic>>> _fetchLocations() async {
      try {
        final res = await ApiService.get(
          'customer/locations?limit=5000',
          context,
        );
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          return List<Map<String, dynamic>>.from(data['data'] ?? []);
        }
      } catch (e) {
        debugPrint('Fetch locations error: $e');
      }
      return [];
    }

    Future<List<Map<String, dynamic>>> _fetchBuildings(
      String locationId,
    ) async {
      try {
        final res = await ApiService.get(
          'customer/buildings?location_id=$locationId&limit=5000',
          context,
        );
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          return List<Map<String, dynamic>>.from(data['data'] ?? []);
        }
      } catch (e) {
        debugPrint('Fetch buildings error: $e');
      }
      return [];
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            // Load locations on first build
            if (loadingLocations) {
              _fetchLocations().then((locs) {
                setDialogState(() {
                  locations = locs;
                  loadingLocations = false;
                });
                // If user already has a location, load its buildings
                if (selectedLocationId != null &&
                    selectedLocationId!.isNotEmpty) {
                  setDialogState(() => loadingBuildings = true);
                  _fetchBuildings(selectedLocationId!).then((blds) {
                    setDialogState(() {
                      buildings = blds;
                      loadingBuildings = false;
                    });
                  });
                }
              });
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text('Edit Location'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Location dropdown
                      const Text(
                        'LOCATION',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF8E8E93),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: loadingLocations
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              )
                            : DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value:
                                      (selectedLocationId != null &&
                                          locations.any(
                                            (l) =>
                                                l['_id'] == selectedLocationId,
                                          ))
                                      ? selectedLocationId
                                      : null,
                                  hint: const Text('Select Location'),
                                  isExpanded: true,
                                  items: locations.map((loc) {
                                    return DropdownMenuItem<String>(
                                      value: loc['_id'],
                                      child: Text(
                                        loc['address'] ?? 'Unknown',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    setDialogState(() {
                                      selectedLocationId = val;
                                      selectedBuildingId = null;
                                      buildings = [];
                                      loadingBuildings = true;
                                    });
                                    if (val != null) {
                                      _fetchBuildings(val).then((blds) {
                                        setDialogState(() {
                                          buildings = blds;
                                          loadingBuildings = false;
                                        });
                                      });
                                    }
                                  },
                                ),
                              ),
                      ),

                      const SizedBox(height: 16),

                      // Building dropdown
                      const Text(
                        'BUILDING',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF8E8E93),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: loadingBuildings
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              )
                            : DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value:
                                      (selectedBuildingId != null &&
                                          buildings.any(
                                            (b) =>
                                                b['_id'] == selectedBuildingId,
                                          ))
                                      ? selectedBuildingId
                                      : null,
                                  hint: Text(
                                    selectedLocationId == null
                                        ? 'Select Location First'
                                        : 'Select Building',
                                  ),
                                  isExpanded: true,
                                  items: buildings.map((bld) {
                                    return DropdownMenuItem<String>(
                                      value: bld['_id'],
                                      child: Text(
                                        bld['name'] ?? 'Unknown',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: selectedLocationId == null
                                      ? null
                                      : (val) {
                                          setDialogState(() {
                                            selectedBuildingId = val;
                                          });
                                        },
                                ),
                              ),
                      ),

                      const SizedBox(height: 16),

                      // Flat No
                      const Text(
                        'FLAT NO',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF8E8E93),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: flatNoCtrl,
                        decoration: InputDecoration(
                          hintText: 'Enter flat number',
                          filled: true,
                          fillColor: const Color(0xFFF5F5F5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      final body = <String, dynamic>{};
                      if (selectedLocationId != null) {
                        body['location'] = selectedLocationId;
                      }
                      if (selectedBuildingId != null) {
                        body['building'] = selectedBuildingId;
                      }
                      body['flat_no'] = flatNoCtrl.text.trim();

                      final res = await ApiService.put(
                        'customer/auth/update-profile',
                        body,
                        context,
                      );

                      if (res.statusCode == 200) {
                        Navigator.pop(ctx);
                        _loadProfile();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Address updated successfully'),
                              backgroundColor: Color(0xFF4CAF50),
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      debugPrint('Update address error: $e');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A237E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Save',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Logout', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await AuthHelper.logout(context);
    }
  }
}
