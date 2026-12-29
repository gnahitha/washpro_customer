import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import '../../utils/api_service.dart';
import '../../env.dart';

class SelectModelScreen extends StatefulWidget {
  final String brandId;
  final String brandName;
  final String vehicleType;

  const SelectModelScreen({
    super.key,
    required this.brandId,
    required this.brandName,
    required this.vehicleType,
  });

  @override
  State<SelectModelScreen> createState() => _SelectModelScreenState();
}

class _SelectModelScreenState extends State<SelectModelScreen> {
  List<dynamic> _models = [];
  List<dynamic> _filteredModels = [];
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
    _loadModels();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadModels() async {
    try {
      final res = await ApiService.get(
        'customer/vehicle-catalog/models?brandId=${widget.brandId}&vehicleType=${widget.vehicleType}',
        context,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        setState(() {
          _models = data['data'] ?? [];
          _filteredModels = List.from(_models);
        });
      }
    } catch (e) {
      debugPrint('Load models error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterModels(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredModels = List.from(_models);
      } else {
        _filteredModels = _models
            .where(
              (m) => (m['name'] ?? '').toString().toLowerCase().contains(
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
    String base = apiBaseUrl.replaceAll('/api/', '');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base$path';
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        toolbarHeight: 94,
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.brandName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Select model • Step 3 of 4',
              style: TextStyle(
                color: Color(0xFFDDE5FF),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _primary))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _primary.withValues(alpha: 0.12),
                      ),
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
                      onChanged: _filterModels,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search model',
                        hintStyle: TextStyle(
                          color: _muted.withValues(alpha: 0.75),
                          fontSize: 13.5,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: _primary.withValues(alpha: 0.75),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 15,
                        ),
                      ),
                    ),
                  ),
                ),

                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _primary.withValues(alpha: 0.1),
                        ),
                      ),
                      child: _filteredModels.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.directions_car_outlined,
                                    size: 52,
                                    color: Color(0xFF9AA6CC),
                                  ),
                                  SizedBox(height: 10),
                                  Text(
                                    'No models found',
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : GridView.builder(
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    childAspectRatio: 0.84,
                                    crossAxisSpacing: 10,
                                    mainAxisSpacing: 10,
                                  ),
                              itemCount: _filteredModels.length,
                              itemBuilder: (context, index) {
                                return _buildModelCard(_filteredModels[index]);
                              },
                            ),
                    ),
                  ),
                ),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: BoxDecoration(
                    color: _pageBg,
                    boxShadow: [
                      BoxShadow(
                        color: _primary.withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () => _showCantFindDialog(),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: _primary.withValues(alpha: 0.35),
                        ),
                        backgroundColor: _surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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
                ),
              ],
            ),
    );
  }

  Widget _buildModelCard(Map<String, dynamic> model) {
    final imageUrl = _getImageUrl(model['image']);

    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          '/add-vehicle-number',
          arguments: {
            'vehicleType': widget.vehicleType,
            'brandId': widget.brandId,
            'brandName': widget.brandName,
            'modelId': model['_id'],
            'modelName': model['name'],
            'modelImage': model['image'] ?? '',
            'category': model['category'] ?? 'other',
            'vehicleName': '${widget.brandName} ${model['name']}',
            'isCustom': false,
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
              width: 70,
              height: 50,
              child: imageUrl.isNotEmpty
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Icon(
                        widget.vehicleType == '4wheeler'
                            ? Icons.directions_car
                            : Icons.two_wheeler,
                        color: const Color(0xFF7D88AA),
                        size: 32,
                      ),
                    )
                  : Icon(
                      widget.vehicleType == '4wheeler'
                          ? Icons.directions_car
                          : Icons.two_wheeler,
                      color: const Color(0xFF7D88AA),
                      size: 32,
                    ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                model['name'] ?? '',
                textAlign: TextAlign.center,
                maxLines: 2,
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
                    Text(
                      widget.vehicleType == '4wheeler'
                          ? 'Select Car Type'
                          : 'Select Vehicle Type',
                      style: const TextStyle(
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
