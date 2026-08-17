import 'dart:convert';

class BadmintonSession {
  final String date;
  final String time;
  final String location;
  final String court;
  final List<String> players;
  final List<String> pendingPlayers;
  final String month;
  final bool isIncomplete;
  final int maxPlayers;
  final double? price;
  final String status;
  final String currency;
  final String? firestoreId;
  final bool isPrivate;
  final String? clubId;
  final Map<String, dynamic> payments;
  final String sport;

  BadmintonSession({
    required this.date,
    required this.time,
    required this.location,
    required this.court,
    required this.players,
    this.pendingPlayers = const [],
    required this.month,
    this.isIncomplete = false,
    this.maxPlayers = 0,
    this.price,
    this.status = 'released',
    this.currency = 'SGD',
    this.firestoreId,
    this.isPrivate = true,
    this.clubId,
    this.payments = const {},
    this.sport = 'Badminton',
  });

  BadmintonSession copyWith({
    String? date,
    String? time,
    String? location,
    String? court,
    List<String>? players,
    List<String>? pendingPlayers,
    String? month,
    bool? isIncomplete,
    int? maxPlayers,
    double? price,
    String? status,
    String? currency,
    String? firestoreId,
    bool? isPrivate,
    String? clubId,
    Map<String, dynamic>? payments,
    String? sport,
  }) {
    final newPlayers = players ?? this.players;
    final activePlayerCount = newPlayers.where((p) => p.isNotEmpty).length;
    final hasEmptySlot = newPlayers.any((p) => p.isEmpty);
    
    // Automatically revalidate incomplete status
    final computedIsIncomplete = isIncomplete ?? (activePlayerCount < 4 || hasEmptySlot);
    final computedMaxPlayers = maxPlayers ?? (computedIsIncomplete ? (newPlayers.length > 4 ? newPlayers.length : 4) : activePlayerCount);

    return BadmintonSession(
      date: date ?? this.date,
      time: time ?? this.time,
      location: location ?? this.location,
      court: court ?? this.court,
      players: newPlayers,
      pendingPlayers: pendingPlayers ?? this.pendingPlayers,
      month: month ?? this.month,
      isIncomplete: computedIsIncomplete,
      maxPlayers: computedMaxPlayers,
      price: price ?? this.price,
      status: status ?? this.status,
      currency: currency ?? this.currency,
      firestoreId: firestoreId ?? this.firestoreId,
      isPrivate: isPrivate ?? this.isPrivate,
      clubId: clubId ?? this.clubId,
      payments: payments ?? this.payments,
      sport: sport ?? this.sport,
    );
  }

  String toRawTextBlock() {
    final buffer = StringBuffer();
    String header = date;
    if (time.isNotEmpty) {
      header += ', $time';
    }
    if (court.isNotEmpty && court.toLowerCase() != '1 court' && !court.toLowerCase().contains('court 1')) {
      if (court.startsWith('(') && court.endsWith(')')) {
        header += ' $court';
      } else {
        header += ' ($court)';
      }
    }
    if (location.isNotEmpty) {
      header += ', $location';
    }
    if (price != null && price! > 0) {
      header += ' (Price: $currency ${price!.toStringAsFixed(2)})';
    }
    if (status != 'released') {
      header += ' (Status: $status)';
    }
    buffer.writeln(header);

    for (int i = 0; i < players.length; i++) {
      buffer.writeln('${i + 1}.${players[i]}');
    }
    buffer.writeln('CLOSED!');

    if (pendingPlayers.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('(Pending)');
      for (int i = 0; i < pendingPlayers.length; i++) {
        buffer.writeln('${i + 1}.${pendingPlayers[i]}');
      }
    }
    return buffer.toString();
  }

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      'time': time,
      'location': location,
      'court': court,
      'players': players,
      'pendingPlayers': pendingPlayers,
      'month': month,
      'isIncomplete': isIncomplete,
      'maxPlayers': maxPlayers,
      'price': price,
      'status': status,
      'currency': currency,
      'firestoreId': firestoreId,
      'isPrivate': isPrivate,
      'clubId': clubId,
      'payments': payments,
      'sport': sport,
    };
  }

  factory BadmintonSession.fromJson(Map<String, dynamic> json) {
    final playersList = List<String>.from(json['players'] ?? []);
    final pendingPlayersList = List<String>.from(json['pendingPlayers'] ?? []);
    return BadmintonSession(
      date: json['date'] as String? ?? '',
      time: json['time'] as String? ?? '',
      location: json['location'] as String? ?? '',
      court: json['court'] as String? ?? '',
      players: playersList,
      pendingPlayers: pendingPlayersList,
      month: json['month'] as String? ?? '',
      isIncomplete: json['isIncomplete'] as bool? ?? (playersList.length < 4),
      maxPlayers: json['maxPlayers'] as int? ?? 0,
      price: json['price'] != null ? (json['price'] as num).toDouble() : null,
      status: json['status'] as String? ?? 'released',
      currency: json['currency'] as String? ?? 'SGD',
      firestoreId: json['firestoreId'] as String?,
      isPrivate: json['isPrivate'] as bool? ?? true,
      clubId: json['clubId'] as String?,
      payments: Map<String, dynamic>.from(json['payments'] ?? {}),
      sport: json['sport'] as String? ?? 'Badminton',
    );
  }

  static String encodeList(List<BadmintonSession> list) {
    return jsonEncode(list.map((item) => item.toJson()).toList());
  }

  static List<BadmintonSession> decodeList(String jsonString) {
    if (jsonString.isEmpty) return [];
    try {
      final decoded = jsonDecode(jsonString) as List;
      return decoded.map((item) => BadmintonSession.fromJson(item as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }
}
