import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/court_model.dart';
import '../theme.dart';

class ManageCourtsView extends StatefulWidget {
  final String firebaseApiKey;
  final VoidCallback onSessionExpired;
  final String clubId;
  final String clubSport;
  final Function(List<CourtModel>)? onCourtsUpdated;

  const ManageCourtsView({
    super.key,
    required this.firebaseApiKey,
    required this.onSessionExpired,
    required this.clubId,
    this.clubSport = 'Badminton',
    this.onCourtsUpdated,
  });

  @override
  State<ManageCourtsView> createState() => _ManageCourtsViewState();
}

class _ManageCourtsViewState extends State<ManageCourtsView> {
  List<CourtModel> _courts = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedSportFilter = 'All';

  final List<String> _sportsList = [
    'All',
    'Badminton',
    'Pickleball',
    'Tennis',
    'Squash',
    'Table Tennis',
    'Basketball',
    'Volleyball',
    'Padel',
  ];

  @override
  void initState() {
    super.initState();
    _loadCourts();
  }

  Future<void> _loadCourts() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/courts?key=${widget.firebaseApiKey}'
      )).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docs = data['documents'] as List<dynamic>?;
        if (docs != null) {
          final loaded = docs.map((d) => CourtModel.fromFirestoreDoc(d as Map<String, dynamic>)).toList();
          loaded.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          if (mounted) {
            setState(() {
              _courts = loaded;
              _isLoading = false;
            });
            widget.onCourtsUpdated?.call(_courts);
          }
          return;
        }
      }
    } catch (e) {
      print('Error fetching courts: $e');
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<bool> _saveCourtToFirestore(CourtModel court, {bool isNew = false}) async {
    try {
      final docId = court.id.trim().isNotEmpty 
          ? court.id.trim() 
          : court.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
      
      final updatedCourt = court.copyWith(id: docId);
      final body = jsonEncode({
        'fields': updatedCourt.toFirestoreFields(),
      });

      http.Response response;
      if (isNew) {
        response = await http.post(
          Uri.parse(
            'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/courts?documentId=$docId&key=${widget.firebaseApiKey}'
          ),
          headers: {'Content-Type': 'application/json'},
          body: body,
        ).timeout(const Duration(seconds: 5));
      } else {
        const updateMask = 'updateMask.fieldPaths=name&updateMask.fieldPaths=location&updateMask.fieldPaths=sport&updateMask.fieldPaths=is_available&updateMask.fieldPaths=available_slots&updateMask.fieldPaths=image_url';
        response = await http.patch(
          Uri.parse(
            'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/courts/$docId?$updateMask&key=${widget.firebaseApiKey}'
          ),
          headers: {'Content-Type': 'application/json'},
          body: body,
        ).timeout(const Duration(seconds: 5));
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        await _loadCourts();
        return true;
      }
    } catch (e) {
      print('Error saving court: $e');
    }
    return false;
  }

  Future<void> _toggleCourtAvailability(CourtModel court) async {
    final updated = court.copyWith(isAvailable: !court.isAvailable);
    final idx = _courts.indexWhere((c) => c.id == court.id);
    if (idx != -1) {
      setState(() {
        _courts[idx] = updated;
      });
    }

    try {
      final body = jsonEncode({
        'fields': {
          'is_available': {'booleanValue': updated.isAvailable},
        }
      });
      await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/courts/${court.id}?updateMask.fieldPaths=is_available&key=${widget.firebaseApiKey}'
        ),
        headers: {'Content-Type': 'application/json'},
        body: body,
      ).timeout(const Duration(seconds: 4));

      widget.onCourtsUpdated?.call(_courts);
    } catch (e) {
      print('Error toggling court availability: $e');
      _loadCourts();
    }
  }

  Future<bool> _deleteCourtFromFirestore(String courtId) async {
    try {
      final response = await http.delete(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/courts/$courtId?key=${widget.firebaseApiKey}'
        ),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        setState(() {
          _courts.removeWhere((c) => c.id == courtId);
        });
        widget.onCourtsUpdated?.call(_courts);
        return true;
      }
    } catch (e) {
      print('Error deleting court: $e');
    }
    return false;
  }

  void _showAddOrEditCourtDialog({CourtModel? courtToEdit}) {
    final isEditing = courtToEdit != null;
    final idController = TextEditingController(text: courtToEdit?.id ?? '');
    final nameController = TextEditingController(text: courtToEdit?.name ?? '');
    final locationController = TextEditingController(text: courtToEdit?.location ?? '');
    final imageUrlController = TextEditingController(text: courtToEdit?.imageUrl ?? '');
    final newSlotController = TextEditingController();

    String selectedSport = courtToEdit?.sport ?? (widget.clubSport.isNotEmpty ? widget.clubSport : 'Badminton');
    if (!_sportsList.contains(selectedSport) && selectedSport != 'All') {
      selectedSport = 'Badminton';
    }
    bool isAvailable = courtToEdit?.isAvailable ?? true;
    List<String> slots = List<String>.from(courtToEdit?.availableSlots ?? [
      '18:00', '19:00', '20:00', '21:00'
    ]);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(color: ShuttleTheme.neonTeal, width: 1.5),
              ),
              title: Row(
                children: [
                  Icon(
                    isEditing ? Icons.edit_location_alt : Icons.add_location_alt,
                    color: ShuttleTheme.neonTeal,
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isEditing ? 'EDIT COURT VENUE' : 'ADD NEW COURT VENUE',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: ShuttleTheme.neonTeal,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isEditing) ...[
                        TextField(
                          controller: idController,
                          style: TextStyle(color: ShuttleTheme.onBackground),
                          decoration: InputDecoration(
                            labelText: 'Court Slug / ID (e.g. heartbeat-bedok)',
                            labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                            helperText: 'Leave empty to generate automatically from name',
                            helperStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.4), fontSize: 11),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: nameController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Court / Venue Name *',
                          hintText: 'e.g. Heartbeat@Bedok, OCBC Arena',
                          labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: locationController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Location / Address *',
                          hintText: 'e.g. 11 Bedok North Street 1, Singapore 469662',
                          labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: selectedSport,
                              dropdownColor: ShuttleTheme.surfaceContainerLowest,
                              style: TextStyle(color: ShuttleTheme.onBackground),
                              decoration: InputDecoration(
                                labelText: 'Sport Category',
                                labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                                ),
                              ),
                              items: _sportsList.where((s) => s != 'All').map((s) {
                                return DropdownMenuItem(value: s, child: Text(s));
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setDialogState(() {
                                    selectedSport = val;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 16),
                          Row(
                            children: [
                              Text(
                                isAvailable ? 'Available' : 'Unavailable',
                                style: TextStyle(
                                  color: isAvailable ? ShuttleTheme.neonTeal : Colors.grey,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Switch(
                                value: isAvailable,
                                activeColor: ShuttleTheme.neonTeal,
                                onChanged: (val) {
                                  setDialogState(() {
                                    isAvailable = val;
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: imageUrlController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Image URL (optional)',
                          hintText: 'https://images.unsplash.com/...',
                          labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          suffixIcon: imageUrlController.text.trim().isNotEmpty
                              ? Icon(Icons.check_circle, color: ShuttleTheme.neonTeal)
                              : null,
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                          ),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      if (imageUrlController.text.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            height: 100,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Image.network(
                              imageUrlController.text.trim(),
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Center(
                                child: Text('Invalid Image URL', style: TextStyle(color: ShuttleTheme.neonPink, fontSize: 12)),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'AVAILABLE TIME SLOTS',
                        style: ShuttleTheme.labelCaps.copyWith(
                          color: ShuttleTheme.neonPink,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: slots.map((slot) {
                          return Chip(
                            backgroundColor: ShuttleTheme.neonTeal.withValues(alpha: 0.15),
                            side: BorderSide(color: ShuttleTheme.neonTeal.withValues(alpha: 0.5)),
                            label: Text(slot, style: TextStyle(color: ShuttleTheme.neonTeal, fontWeight: FontWeight.w600, fontSize: 12)),
                            deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white70),
                            onDeleted: () {
                              setDialogState(() {
                                slots.remove(slot);
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: newSlotController,
                              style: TextStyle(color: ShuttleTheme.onBackground, fontSize: 13),
                              decoration: InputDecoration(
                                hintText: 'Add slot e.g. 19:00 or 7pm-9pm',
                                hintStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.4), fontSize: 12),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.neonPink),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ShuttleTheme.neonPink,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                              ),
                            ),
                            onPressed: () {
                              final text = newSlotController.text.trim();
                              if (text.isNotEmpty && !slots.contains(text)) {
                                setDialogState(() {
                                  slots.add(text);
                                  slots.sort();
                                  newSlotController.clear();
                                });
                              }
                            },
                            child: const Text('Add Slot', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('CANCEL', style: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.6))),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ShuttleTheme.neonTeal,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                    ),
                  ),
                  onPressed: () async {
                    final name = nameController.text.trim();
                    final location = locationController.text.trim();
                    if (name.isEmpty || location.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Please enter both court name and location/address.'),
                          backgroundColor: ShuttleTheme.neonPink,
                        ),
                      );
                      return;
                    }

                    final court = CourtModel(
                      id: isEditing
                          ? courtToEdit.id
                          : (idController.text.trim().isNotEmpty
                              ? idController.text.trim()
                              : name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')),
                      name: name,
                      location: location,
                      sport: selectedSport,
                      isAvailable: isAvailable,
                      availableSlots: slots,
                      imageUrl: imageUrlController.text.trim(),
                    );

                    Navigator.pop(context);
                    final success = await _saveCourtToFirestore(court, isNew: !isEditing);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(success ? 'Court venue saved successfully!' : 'Failed to save court venue.'),
                          backgroundColor: success ? ShuttleTheme.neonTeal : ShuttleTheme.neonPink,
                        ),
                      );
                    }
                  },
                  child: Text(isEditing ? 'UPDATE' : 'SAVE', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDeleteCourtConfirmation(CourtModel court) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
            side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: ShuttleTheme.neonPink, size: 28),
              const SizedBox(width: 8),
              Text(
                'DELETE COURT VENUE',
                style: ShuttleTheme.headlineSm.copyWith(
                  color: ShuttleTheme.neonPink,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to delete "${court.name}"? This action cannot be undone and will remove it from Court Management.',
            style: TextStyle(color: ShuttleTheme.onBackground),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('CANCEL', style: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.6))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ShuttleTheme.neonPink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                ),
              ),
              onPressed: () async {
                Navigator.pop(context);
                final success = await _deleteCourtFromFirestore(court.id);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(success ? 'Court venue deleted.' : 'Failed to delete court venue.'),
                      backgroundColor: success ? ShuttleTheme.neonTeal : ShuttleTheme.neonPink,
                    ),
                  );
                }
              },
              child: const Text('DELETE', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredCourts = _courts.where((c) {
      final matchesSearch = _searchQuery.isEmpty ||
          c.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          c.location.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          c.id.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesSport = _selectedSportFilter == 'All' ||
          c.sport.toLowerCase() == _selectedSportFilter.toLowerCase();
      return matchesSearch && matchesSport;
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadCourts,
      color: ShuttleTheme.neonTeal,
      backgroundColor: ShuttleTheme.surfaceContainerLowest,
      child: ListView(
        padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
        children: [
          // Header Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'COURT MANAGEMENT',
                    style: ShuttleTheme.headlineMd.copyWith(
                      color: ShuttleTheme.neonTeal,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manage court venues, slots, and availability',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: ShuttleTheme.neonTeal,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                  ),
                ),
                onPressed: () => _showAddOrEditCourtDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('ADD COURT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Search & Sport Filter Bar
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.2)),
            ),
            child: Column(
              children: [
                TextField(
                  style: TextStyle(color: ShuttleTheme.onBackground, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search court name, address, or ID...',
                    hintStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.4), fontSize: 13),
                    prefixIcon: Icon(Icons.search, color: ShuttleTheme.neonTeal, size: 20),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.black12,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.1)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim();
                    });
                  },
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _sportsList.map((sport) {
                      final isSelected = _selectedSportFilter == sport;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(sport),
                          selected: isSelected,
                          selectedColor: ShuttleTheme.neonTeal.withValues(alpha: 0.25),
                          backgroundColor: Colors.transparent,
                          side: BorderSide(
                            color: isSelected ? ShuttleTheme.neonTeal : ShuttleTheme.onBackground.withValues(alpha: 0.2),
                          ),
                          labelStyle: TextStyle(
                            color: isSelected ? ShuttleTheme.neonTeal : ShuttleTheme.onBackground.withValues(alpha: 0.7),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            fontSize: 12,
                          ),
                          onSelected: (selected) {
                            setState(() {
                              _selectedSportFilter = sport;
                            });
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Stats Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.onBackground.withValues(alpha: 0.08)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('TOTAL VENUES', '${_courts.length}', ShuttleTheme.neonTeal),
                Container(height: 24, width: 1, color: ShuttleTheme.onBackground.withValues(alpha: 0.1)),
                _buildStatItem('ACTIVE', '${_courts.where((c) => c.isAvailable).length}', ShuttleTheme.neonTeal),
                Container(height: 24, width: 1, color: ShuttleTheme.onBackground.withValues(alpha: 0.1)),
                _buildStatItem('FILTERED', '${filteredCourts.length}', ShuttleTheme.neonYellow),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Court Cards List / Grid
          if (_isLoading) ...[
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: CircularProgressIndicator(color: ShuttleTheme.neonTeal),
              ),
            ),
          ] else if (filteredCourts.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.location_off_outlined, color: ShuttleTheme.onBackground.withValues(alpha: 0.3), size: 48),
                  const SizedBox(height: 12),
                  Text(
                    _searchQuery.isNotEmpty || _selectedSportFilter != 'All'
                        ? 'No court venues match your search filters.'
                        : 'No court venues registered yet in Firestore collection "courts".',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.6), fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ShuttleTheme.neonTeal,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                      ),
                    ),
                    onPressed: () => _showAddOrEditCourtDialog(),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add First Court Venue', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ] else ...[
            ...filteredCourts.map((court) => _buildCourtCard(court)),
          ],
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 18),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: ShuttleTheme.labelCaps.copyWith(
            color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
            fontSize: 9,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildCourtCard(CourtModel court) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: ShuttleTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
        border: Border.all(
          color: court.isAvailable
              ? ShuttleTheme.neonTeal.withValues(alpha: 0.35)
              : ShuttleTheme.onBackground.withValues(alpha: 0.15),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image / Top banner
          if (court.imageUrl.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(ShuttleTheme.radiusDefault - 1)),
              child: Container(
                height: 130,
                width: double.infinity,
                decoration: const BoxDecoration(color: Colors.black26),
                child: Image.network(
                  court.imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    height: 60,
                    color: Colors.black38,
                    alignment: Alignment.center,
                    child: Icon(Icons.sports_tennis, color: ShuttleTheme.neonTeal.withValues(alpha: 0.4), size: 36),
                  ),
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title and Availability Switch
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: ShuttleTheme.neonPink.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: ShuttleTheme.neonPink.withValues(alpha: 0.4)),
                                ),
                                child: Text(
                                  court.sport.toUpperCase(),
                                  style: ShuttleTheme.labelCaps.copyWith(
                                    color: ShuttleTheme.neonPink,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                court.id,
                                style: TextStyle(
                                  color: ShuttleTheme.onBackground.withValues(alpha: 0.4),
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            court.name,
                            style: ShuttleTheme.headlineSm.copyWith(
                              color: ShuttleTheme.onBackground,
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          court.isAvailable ? 'ACTIVE' : 'OFFLINE',
                          style: ShuttleTheme.labelCaps.copyWith(
                            color: court.isAvailable ? ShuttleTheme.neonTeal : Colors.grey,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Transform.scale(
                          scale: 0.8,
                          child: Switch(
                            value: court.isAvailable,
                            activeColor: ShuttleTheme.neonTeal,
                            onChanged: (_) => _toggleCourtAvailability(court),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Location / Address
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.place_outlined, color: ShuttleTheme.neonTeal, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        court.location,
                        style: TextStyle(
                          color: ShuttleTheme.onBackground.withValues(alpha: 0.8),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Available Slots Chips
                if (court.availableSlots.isNotEmpty) ...[
                  Text(
                    'AVAILABLE SLOTS',
                    style: ShuttleTheme.labelCaps.copyWith(
                      color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: court.availableSlots.map((slot) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: ShuttleTheme.neonTeal.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          slot,
                          style: TextStyle(
                            color: ShuttleTheme.neonTeal,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],

                // Action Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ShuttleTheme.neonPink,
                        side: BorderSide(color: ShuttleTheme.neonPink.withValues(alpha: 0.5)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: const Size(0, 30),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        ),
                      ),
                      onPressed: () => _showDeleteCourtConfirmation(court),
                      icon: const Icon(Icons.delete_outline, size: 14),
                      label: const Text('Delete', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ShuttleTheme.neonTeal,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: const Size(0, 30),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        ),
                      ),
                      onPressed: () => _showAddOrEditCourtDialog(courtToEdit: court),
                      icon: const Icon(Icons.edit, size: 14),
                      label: const Text('Edit Venue', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
