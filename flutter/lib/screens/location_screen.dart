import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../services/location_service.dart';
import '../utils/theme.dart';

class LocationScreen extends StatefulWidget {
  const LocationScreen({super.key});

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  final MapController _mapController = MapController();
  List<Map<String, dynamic>> _locationTags = [];
  bool _loading = true;
  LatLng? _currentLocation;
  bool _addingTag = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    
    final tags = await LocationService.getLocationTags();
    final position = await LocationService.getCurrentLocation();
    
    if (mounted) {
      setState(() {
        _locationTags = tags;
        if (position != null) {
          _currentLocation = LatLng(position.latitude, position.longitude);
        }
        _loading = false;
      });
    }
  }

  Future<void> _addCurrentLocation() async {
    if (_currentLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to get current location')),
      );
      return;
    }
    
    final name = await _showAddTagDialog();
    if (name == null || name.isEmpty) return;
    
    setState(() => _addingTag = true);
    
    await LocationService.saveLocationTag(
      name,
      _currentLocation!.latitude,
      _currentLocation!.longitude,
      'custom',
    );
    
    await _loadData();
    setState(() => _addingTag = false);
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location tag saved!'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<String?> _showAddTagDialog() async {
    final controller = TextEditingController();
    String? selectedType = 'custom';
    
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Location Tag'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Location Name',
                hintText: 'e.g., Home, Office',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: selectedType,
              decoration: const InputDecoration(labelText: 'Type'),
              items: const [
                DropdownMenuItem(value: 'custom', child: Text('Custom')),
                DropdownMenuItem(value: 'home', child: Text('Home')),
                DropdownMenuItem(value: 'office', child: Text('Office')),
                DropdownMenuItem(value: 'waterboard', child: Text('Waterboard Office')),
                DropdownMenuItem(value: 'escom', child: Text('ESCOM Office')),
              ],
              onChanged: (val) => selectedType = val,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteTag(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Location'),
        content: const Text('Are you sure you want to delete this location tag?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    
    if (confirm == true) {
      await LocationService.deleteLocationTag(id);
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        // Map
        Expanded(
          flex: 2,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentLocation ?? const LatLng(-13.9626, 33.7741), // Default to Malawi
                  initialZoom: 13,
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.myutilities.app',
                  ),
                  MarkerLayer(
                    markers: [
                      // Current location marker
                      if (_currentLocation != null)
                        Marker(
                          point: _currentLocation!,
                          width: 40,
                          height: 40,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primaryLight.withAlpha(128),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.my_location, color: Colors.white, size: 20),
                          ),
                        ),
                      // Saved location markers
                      ..._locationTags.map((tag) {
                        Color markerColor;
                        IconData markerIcon;
                        
                        switch (tag['type']) {
                          case 'home':
                            markerColor = AppColors.success;
                            markerIcon = Icons.home;
                            break;
                          case 'office':
                            markerColor = AppColors.water;
                            markerIcon = Icons.business;
                            break;
                          case 'waterboard':
                            markerColor = AppColors.water;
                            markerIcon = Icons.water_drop;
                            break;
                          case 'escom':
                            markerColor = AppColors.electricity;
                            markerIcon = Icons.bolt;
                            break;
                          default:
                            markerColor = AppColors.warning;
                            markerIcon = Icons.location_on;
                        }
                        
                        return Marker(
                          point: LatLng(tag['lat'], tag['lng']),
                          width: 40,
                          height: 40,
                          child: GestureDetector(
                            onTap: () => _showTagInfo(tag),
                            child: Container(
                              decoration: BoxDecoration(
                                color: markerColor,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: Icon(markerIcon, color: Colors.white, size: 20),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ],
              ),
              // Add location button
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton(
                  onPressed: _addingTag ? null : _addCurrentLocation,
                  backgroundColor: AppColors.primaryLight,
                  child: _addingTag
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.add_location_alt, color: Colors.white),
                ),
              ),
              // Center on current location
              Positioned(
                right: 16,
                bottom: 80,
                child: FloatingActionButton.small(
                  onPressed: () {
                    if (_currentLocation != null) {
                      _mapController.move(_currentLocation!, 15);
                    }
                  },
                  backgroundColor: isDark ? AppColors.cardDark : AppColors.cardLight,
                  child: const Icon(
                    Icons.my_location,
                    color: AppColors.primaryLight,
                  ),
                ),
              ),
            ],
          ),
        ),
        
        // Location list
        Expanded(
          flex: 1,
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : AppColors.cardLight,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(26),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              children: [
                // Handle
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Saved Locations',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${_locationTags.length} locations',
                        style: TextStyle(
                          color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _locationTags.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.location_off,
                                size: 48,
                                color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'No saved locations',
                                style: TextStyle(
                                  color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tap + to add your current location',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _locationTags.length,
                          itemBuilder: (context, index) {
                            final tag = _locationTags[index];
                            return _buildLocationItem(tag);
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationItem(Map<String, dynamic> tag) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    Color tagColor;
    IconData tagIcon;
    
    switch (tag['type']) {
      case 'home':
        tagColor = AppColors.success;
        tagIcon = Icons.home;
        break;
      case 'office':
        tagColor = AppColors.water;
        tagIcon = Icons.business;
        break;
      case 'waterboard':
        tagColor = AppColors.water;
        tagIcon = Icons.water_drop;
        break;
      case 'escom':
        tagColor = AppColors.electricity;
        tagIcon = Icons.bolt;
        break;
      default:
        tagColor = AppColors.warning;
        tagIcon = Icons.location_on;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () {
          _mapController.move(LatLng(tag['lat'], tag['lng']), 16);
        },
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: tagColor.withAlpha(26),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(tagIcon, color: tagColor, size: 20),
        ),
        title: Text(tag['name'], style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(
          '${tag['lat'].toStringAsFixed(4)}, ${tag['lng'].toStringAsFixed(4)}',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: AppColors.error),
          onPressed: () => _deleteTag(tag['id']),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
          ),
        ),
      ),
    );
  }

  void _showTagInfo(Map<String, dynamic> tag) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tag['name'],
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text('Type: ${tag['type']}'),
            Text('Coordinates: ${tag['lat'].toStringAsFixed(6)}, ${tag['lng'].toStringAsFixed(6)}'),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _deleteTag(tag['id']);
                    },
                    icon: const Icon(Icons.delete_outline, color: AppColors.error),
                    label: const Text('Delete', style: TextStyle(color: AppColors.error)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _mapController.move(LatLng(tag['lat'], tag['lng']), 17);
                    },
                    icon: const Icon(Icons.navigation),
                    label: const Text('Navigate'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
