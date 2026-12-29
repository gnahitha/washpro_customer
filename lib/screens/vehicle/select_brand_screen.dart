import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../env.dart';

class SelectBrandScreen extends StatefulWidget {
  final String vehicleType;

  const SelectBrandScreen({super.key, required this.vehicleType});

  @override
  State<SelectBrandScreen> createState() => _SelectBrandScreenState();
}

class _SelectBrandScreenState extends State<SelectBrandScreen> {
  List<dynamic> _popularBrands = [];
  List<dynamic> _allBrands = [];
  List<dynamic> _filteredBrands = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

  static const Color _pageBg = Color(0xFFEFF3FF);
  static const Color _surface = Colors.white;
  static const Color _primary = Color(0xFF1A237E);
  static const Color _ink = Color(0xFF1E2647);
  static const Color _muted = Color(0xFF7280A8);

  @override
  void initState() {
    super.initState();
    _loadBrands();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBrands() async {
    try {
      // Fetch popular brands
      final popularRes = await ApiService.get(
        'customer/vehicle-catalog/brands/popular?vehicleType=${widget.vehicleType}',
        context,
      );
      if (popularRes.statusCode == 200) {
        final data = jsonDecode(popularRes.body);
        setState(() {
          _popularBrands = data['data'] ?? [];
        });
      }

      // Fetch all brands
      final allRes = await ApiService.get(
        'customer/vehicle-catalog/brands?vehicleType=${widget.vehicleType}',
        context,
      );
      if (allRes.statusCode == 200) {
        final data = jsonDecode(allRes.body);
        setState(() {
          _allBrands = data['data'] ?? [];
          _filteredBrands = List.from(_allBrands);
        });
      }
    } catch (e) {
      debugPrint('Load brands error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterBrands(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredBrands = List.from(_allBrands);
      } else {
        _filteredBrands = _allBrands
            .where(
              (b) => (b['name'] ?? '').toString().toLowerCase().contains(
                query.toLowerCase(),
              ),
            )
            .toList();
      }
    });
  }

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    // Remove /api/ from base URL and append path
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  @override
  Widget build(BuildContext context) {
    final popular =
        _popularBrands.length > 6 ? _popularBrands.take(6).toList() : _popularBrands;

    return RichScaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        toolbarHeight: 92,
        elevation: 0,
        backgroundColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF15248B), Color(0xFF2D49BE), Color(0xFF355BD8)],
            ),
          ),
        ),
        leadingWidth: 56,
        leading: Container(
          margin: const EdgeInsets.only(left: 10, top: 12, bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        titleSpacing: 6,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Select Brand',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Step 2 of 4',
              style: TextStyle(
                color: Color(0xFFDDE5FF),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12, top: 14, bottom: 14),
            child: TextButton.icon(
              onPressed: _showCantFindDialog,
              icon: const Icon(
                Icons.help_outline_rounded,
                size: 15,
                color: Color(0xFFFFF2BA),
              ),
              style: TextButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              label: const Text(
                "Can't find?",
                style: TextStyle(
                  color: Color(0xFFF8F4D6),
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _primary),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _primary.withValues(alpha: 0.12)),
                      boxShadow: [
                        BoxShadow(
                          color: _primary.withValues(alpha: 0.08),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: _filterBrands,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search vehicle brand',
                        hintStyle: TextStyle(
                          color: _muted.withValues(alpha: 0.75),
                          fontSize: 13.5,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: _primary.withValues(alpha: 0.75),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                    ),
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (popular.isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: _primary.withValues(alpha: 0.1),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: _primary.withValues(alpha: 0.06),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Popular Brands',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Most selected by Wash Pro customers',
                                  style: TextStyle(
                                    color: _muted.withValues(alpha: 0.95),
                                    fontSize: 12.3,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        childAspectRatio: 0.96,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 10,
                                      ),
                                  itemCount: popular.length,
                                  itemBuilder: (context, index) {
                                    return _buildBrandCard(popular[index]);
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: _primary.withValues(alpha: 0.1)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'All Brands',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${_filteredBrands.length} options available',
                                style: TextStyle(
                                  color: _muted.withValues(alpha: 0.95),
                                  fontSize: 12.3,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _filteredBrands.isEmpty
                                  ? Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(28),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF7F9FF),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Column(
                                        children: [
                                          Icon(
                                            Icons.search_off_rounded,
                                            color: Color(0xFF8E98BA),
                                            size: 28,
                                          ),
                                          SizedBox(height: 8),
                                          Text(
                                            'No brands found',
                                            style: TextStyle(
                                              color: _muted,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : GridView.builder(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      gridDelegate:
                                          const SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: 3,
                                            childAspectRatio: 0.96,
                                            crossAxisSpacing: 10,
                                            mainAxisSpacing: 10,
                                          ),
                                      itemCount: _filteredBrands.length,
                                      itemBuilder: (context, index) {
                                        return _buildBrandCard(
                                          _filteredBrands[index],
                                        );
                                      },
                                    ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _showCantFindDialog,
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: _primary.withValues(alpha: 0.35),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              backgroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.add_circle_outline_rounded,
                              color: _primary,
                              size: 19,
                            ),
                            label: const Text(
                              "Can't find your vehicle? Add custom",
                              style: TextStyle(
                                color: _primary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildBrandCard(Map<String, dynamic> brand) {
    final logoUrl = _getImageUrl(brand['logo']);

    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          '/select-model',
          arguments: {
            'brandId': brand['_id'],
            'brandName': brand['name'],
            'vehicleType': widget.vehicleType,
          },
        );
      },
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color(0xFFF8FAFF)],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD9E1FF)),
          boxShadow: [
            BoxShadow(
              color: _primary.withValues(alpha: 0.07),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 50,
              height: 50,
              child: logoUrl.isNotEmpty
                  ? Image.network(
                      logoUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          widget.vehicleType == '2wheeler'
                          ? Icons.two_wheeler
                          : Icons.directions_car,
                          color: const Color(0xFF7D88AA),
                          size: 28,
                        ),
                      ),
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        widget.vehicleType == '2wheeler'
                        ? Icons.two_wheeler
                        : Icons.directions_car,
                        color: const Color(0xFF7D88AA),
                        size: 28,
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                brand['name'] ?? '',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCantFindDialog() {
    String? selectedCategory;
    final vehicleNameController = TextEditingController();

    final categories = widget.vehicleType == '4wheeler'
        ? ['Hatchback', 'Sedan', 'SUV or MUV']
        : ['Bike', 'Scooter'];

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            "Can't find your\nVehicle?",
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1A1A2E),
                              height: 1.2,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(dialogContext),
                          child: const Icon(
                            Icons.close,
                            color: Color(0xFF999999),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Select Car Type
                    const Text(
                      'Select Car Type',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((cat) {
                        final isSelected = selectedCategory == cat;
                        return GestureDetector(
                          onTap: () {
                            setDialogState(() => selectedCategory = cat);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF1A237E)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF1A237E)
                                    : const Color(0xFFE0E0E0),
                              ),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF333333),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 20),

                    // Enter Vehicle Name
                    const Text(
                      'Enter Vehicle Name',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: vehicleNameController,
                      decoration: InputDecoration(
                        hintText: 'E.g. Hyundai i20',
                        hintStyle: const TextStyle(
                          color: Color(0xFFBBBBBB),
                          fontSize: 14,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF5F5F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Proceed Button
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: () {
                          if (selectedCategory == null ||
                              vehicleNameController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please fill all fields'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }

                          // Map category
                          String category;
                          switch (selectedCategory) {
                            case 'Hatchback':
                              category = 'hatchback';
                              break;
                            case 'Sedan':
                              category = 'sedan';
                              break;
                            case 'SUV or MUV':
                              category = 'suv';
                              break;
                            case 'Bike':
                              category = 'bike';
                              break;
                            case 'Scooter':
                              category = 'scooter';
                              break;
                            default:
                              category = 'other';
                          }

                          Navigator.pop(dialogContext);
                          Navigator.pushNamed(
                            context,
                            '/add-vehicle-number',
                            arguments: {
                              'vehicleType': widget.vehicleType,
                              'vehicleName': vehicleNameController.text.trim(),
                              'category': category,
                              'isCustom': true,
                            },
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1A1A2E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Proceed',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Call support
                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.phone,
                            color: const Color(0xFF1A237E),
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Call us for help',
                            style: TextStyle(
                              color: Color(0xFF1A237E),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
