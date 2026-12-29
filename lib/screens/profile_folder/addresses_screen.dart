import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';

import '../../utils/api_service.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _addresses = [];

  @override
  void initState() {
    super.initState();
    _loadAddresses();
  }

  Future<void> _loadAddresses() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get('customer/addresses/', context);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final data = (body['data'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        if (!mounted) return;
        setState(() {
          _addresses = data;
        });
      }
    } catch (e) {
      debugPrint('Load addresses error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _setDefault(String id) async {
    try {
      final res = await ApiService.put(
        'customer/addresses/$id/default',
        {},
        context,
      );
      if (res.statusCode == 200) {
        await _loadAddresses();
      }
    } catch (e) {
      debugPrint('Set default error: $e');
    }
  }

  Future<void> _deleteAddress(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Address'),
        content: const Text('Are you sure you want to delete this address?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final res = await ApiService.delete('customer/addresses/$id', context);
      if (res.statusCode == 200) {
        await _loadAddresses();
      }
    } catch (e) {
      debugPrint('Delete address error: $e');
    }
  }

  Future<void> _openAddressForm({Map<String, dynamic>? existing}) async {
    final labelCtrl = TextEditingController(
      text: existing?['label']?.toString() ?? '',
    );
    final addressCtrl = TextEditingController(
      text: existing?['address']?.toString() ?? '',
    );
    final buildingCtrl = TextEditingController(
      text: existing?['building']?.toString() ?? '',
    );
    final flatCtrl = TextEditingController(
      text: existing?['flat_no']?.toString() ?? '',
    );
    final parkingCtrl = TextEditingController(
      text: existing?['parking_no']?.toString() ?? '',
    );

    bool isDefault = existing?['isDefault'] == true;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      existing == null ? 'Add Address' : 'Edit Address',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _input('Label (Home/Office)', labelCtrl),
                    const SizedBox(height: 10),
                    _input('Address *', addressCtrl),
                    const SizedBox(height: 10),
                    _input('Building', buildingCtrl),
                    const SizedBox(height: 10),
                    _input('Flat No', flatCtrl),
                    const SizedBox(height: 10),
                    _input('Parking No', parkingCtrl),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Checkbox(
                          value: isDefault,
                          onChanged: (v) =>
                              setModalState(() => isDefault = v ?? false),
                        ),
                        const Text('Set as default'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: () async {
                          final address = addressCtrl.text.trim();
                          if (address.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Address is required'),
                              ),
                            );
                            return;
                          }

                          final payload = {
                            'label': labelCtrl.text.trim(),
                            'address': address,
                            'building': buildingCtrl.text.trim(),
                            'flat_no': flatCtrl.text.trim(),
                            'parking_no': parkingCtrl.text.trim(),
                            if (existing == null) 'isDefault': isDefault,
                          };

                          try {
                            if (existing == null) {
                              final res = await ApiService.post(
                                'customer/addresses/',
                                payload,
                                context,
                              );
                              if (res.statusCode == 200) {
                                final body = jsonDecode(res.body);
                                final id = body['data']?['_id']?.toString();
                                if (id != null && isDefault) {
                                  await ApiService.put(
                                    'customer/addresses/$id/default',
                                    {},
                                    context,
                                  );
                                }
                              }
                            } else {
                              final id = existing['_id']?.toString();
                              if (id != null) {
                                await ApiService.put(
                                  'customer/addresses/$id',
                                  payload,
                                  context,
                                );
                                if (isDefault) {
                                  await ApiService.put(
                                    'customer/addresses/$id/default',
                                    {},
                                    context,
                                  );
                                }
                              }
                            }

                            if (context.mounted) Navigator.pop(ctx);
                            await _loadAddresses();
                          } catch (e) {
                            debugPrint('Save address error: $e');
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF312F67),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Save'),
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

    labelCtrl.dispose();
    addressCtrl.dispose();
    buildingCtrl.dispose();
    flatCtrl.dispose();
    parkingCtrl.dispose();
  }

  Widget _input(String hint, TextEditingController controller) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      appBar: AppBar(
        title: const Text('Addresses'),
        backgroundColor: const Color(0xFF312F67),
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddressForm(),
        backgroundColor: const Color(0xFF312F67),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _addresses.isEmpty
          ? const Center(child: Text('No addresses added yet'))
          : RefreshIndicator(
              onRefresh: _loadAddresses,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                itemCount: _addresses.length,
                itemBuilder: (context, index) {
                  final a = _addresses[index];
                  final isDefault = a['isDefault'] == true;
                  final title =
                      (a['label']?.toString().trim().isNotEmpty ?? false)
                      ? a['label'].toString().trim()
                      : 'Address ${index + 1}';
                  final address = a['address']?.toString() ?? '';
                  final building = a['building']?.toString() ?? '';
                  final flatNo = a['flat_no']?.toString() ?? '';
                  final parkingNo = a['parking_no']?.toString() ?? '';

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (isDefault)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F5E9),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Text(
                                    'Default',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF2E7D32),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (address.isNotEmpty) Text(address),
                          if (building.isNotEmpty) Text('Building: $building'),
                          if (flatNo.isNotEmpty) Text('Flat: $flatNo'),
                          if (parkingNo.isNotEmpty) Text('Parking: $parkingNo'),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              TextButton(
                                onPressed: () => _openAddressForm(existing: a),
                                child: const Text('Edit'),
                              ),
                              if (!isDefault)
                                TextButton(
                                  onPressed: () =>
                                      _setDefault(a['_id'].toString()),
                                  child: const Text('Set Default'),
                                ),
                              TextButton(
                                onPressed: () =>
                                    _deleteAddress(a['_id'].toString()),
                                child: const Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
