import 'dart:convert';

class CourtModel {
  final String id;
  final String name;
  final String location;
  final String sport;
  final bool isAvailable;
  final List<String> availableSlots;
  final String imageUrl;

  CourtModel({
    required this.id,
    required this.name,
    required this.location,
    this.sport = 'Badminton',
    this.isAvailable = true,
    this.availableSlots = const [],
    this.imageUrl = '',
  });

  CourtModel copyWith({
    String? id,
    String? name,
    String? location,
    String? sport,
    bool? isAvailable,
    List<String>? availableSlots,
    String? imageUrl,
  }) {
    return CourtModel(
      id: id ?? this.id,
      name: name ?? this.name,
      location: location ?? this.location,
      sport: sport ?? this.sport,
      isAvailable: isAvailable ?? this.isAvailable,
      availableSlots: availableSlots ?? this.availableSlots,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'location': location,
      'sport': sport,
      'is_available': isAvailable,
      'available_slots': availableSlots,
      'image_url': imageUrl,
    };
  }

  factory CourtModel.fromJson(Map<String, dynamic> json) {
    return CourtModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      location: json['location'] as String? ?? '',
      sport: json['sport'] as String? ?? 'Badminton',
      isAvailable: json['is_available'] as bool? ?? json['isAvailable'] as bool? ?? true,
      availableSlots: (json['available_slots'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          (json['availableSlots'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          const [],
      imageUrl: json['image_url'] as String? ?? json['imageUrl'] as String? ?? '',
    );
  }

  /// Factory parser for Firestore REST API document format
  factory CourtModel.fromFirestoreDoc(Map<String, dynamic> doc) {
    final namePath = doc['name'] as String? ?? '';
    final docId = namePath.isNotEmpty ? namePath.split('/').last : '';
    final fields = doc['fields'] as Map<String, dynamic>? ?? {};

    final id = fields['id']?['stringValue'] as String? ?? docId;
    final name = fields['name']?['stringValue'] as String? ?? 'Unnamed Court';
    final location = fields['location']?['stringValue'] as String? ?? '';
    final sport = fields['sport']?['stringValue'] as String? ?? 'Badminton';
    final isAvailable = fields['is_available']?['booleanValue'] as bool? ?? true;
    final imageUrl = fields['image_url']?['stringValue'] as String? ?? '';

    List<String> availableSlots = [];
    final arrayValues = fields['available_slots']?['arrayValue']?['values'] as List<dynamic>?;
    if (arrayValues != null) {
      availableSlots = arrayValues
          .map((v) => v['stringValue'] as String? ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return CourtModel(
      id: id,
      name: name,
      location: location,
      sport: sport,
      isAvailable: isAvailable,
      availableSlots: availableSlots,
      imageUrl: imageUrl,
    );
  }

  /// Converts model into Firestore REST API fields format
  Map<String, dynamic> toFirestoreFields() {
    return {
      'id': {'stringValue': id},
      'name': {'stringValue': name},
      'location': {'stringValue': location},
      'sport': {'stringValue': sport},
      'is_available': {'booleanValue': isAvailable},
      'image_url': {'stringValue': imageUrl},
      'available_slots': {
        'arrayValue': {
          'values': availableSlots.map((s) => {'stringValue': s}).toList()
        }
      }
    };
  }

  static String encodeList(List<CourtModel> list) {
    return jsonEncode(list.map((item) => item.toJson()).toList());
  }

  static List<CourtModel> decodeList(String jsonString) {
    if (jsonString.isEmpty) return [];
    try {
      final decoded = jsonDecode(jsonString) as List;
      return decoded.map((item) => CourtModel.fromJson(item as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }
}
