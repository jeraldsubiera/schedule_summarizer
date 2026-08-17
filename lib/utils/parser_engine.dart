import '../models/session_model.dart';

class ParserEngine {
  /// Default mock sessions from the Stitch design mockup
  static List<BadmintonSession> get defaultSessions => [
        BadmintonSession(
          date: 'May 31, Sun',
          time: '2pm - 5pm',
          location: 'Pek Kio CC',
          court: 'Court 3',
          players: ['Kat', 'Lita', 'JP', 'Sherwin'],
          month: 'MAY',
          isIncomplete: false,
          maxPlayers: 4,
        ),
        BadmintonSession(
          date: 'June 7, Sun',
          time: '3pm - 6pm',
          location: 'KFF',
          court: '2 courts',
          players: ['Kat', 'Lita', 'JP'],
          month: 'JUNE',
          isIncomplete: true,
          maxPlayers: 4,
        ),
      ];

  /// Parses raw text into a list of BadmintonSessions
  static List<BadmintonSession> parse(String text, {String sport = 'Badminton'}) {
    if (text.trim().isEmpty) {
      return [];
    }

    final List<BadmintonSession> sessions = [];
    
    // Split the text into segments by looking for double newlines or block dividers
    // e.g., sections divided by empty lines, or lines containing a date.
    final blocks = _splitIntoBlocks(text);

    for (var block in blocks) {
      if (block.trim().isEmpty) continue;
      
      final parsed = _parseSingleBlock(block, sport: sport);
      if (parsed != null) {
        final lowerLocation = parsed.location.toLowerCase();
        final lowerDate = parsed.date.toLowerCase();
        final lowerTime = parsed.time.toLowerCase();
        if (lowerLocation.contains('gamelist') ||
            lowerDate.contains('gamelist') ||
            lowerTime.contains('gamelist')) {
          continue;
        }
        sessions.add(parsed);
      }
    }

    // If parsing failed to find anything, return the default sessions
    return sessions;
  }

  static List<String> _splitIntoBlocks(String text) {
    final lines = text.split('\n');
    final List<String> blocks = [];
    String currentBlock = '';

    final monthRegex = RegExp(
      r'\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\b',
      caseSensitive: false,
    );
    final digitRegex = RegExp(r'\d');

    for (var line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        if (currentBlock.isNotEmpty) {
          currentBlock += '\n$line';
        }
        continue;
      }

      // Identify a new session header line
      final isNewHeader = monthRegex.hasMatch(trimmed) && 
                          digitRegex.hasMatch(trimmed) &&
                          !trimmed.contains(RegExp(r'^\d+\s*[\.\)]')) &&
                          !trimmed.toLowerCase().contains('pending') &&
                          !trimmed.toLowerCase().contains('closed') &&
                          !trimmed.toLowerCase().contains('gamelist');

      if (isNewHeader && currentBlock.isNotEmpty) {
        blocks.add(currentBlock);
        currentBlock = line;
      } else {
        if (currentBlock.isEmpty) {
          currentBlock = line;
        } else {
          currentBlock += '\n$line';
        }
      }
    }
    if (currentBlock.isNotEmpty) {
      blocks.add(currentBlock);
    }
    
    return blocks;
  }

  static BadmintonSession? _parseSingleBlock(String block, {String sport = 'Badminton'}) {
    final lines = block.split('\n').map((l) => l.trim()).toList();
    if (lines.isEmpty) return null;

    String date = '';
    String time = '';
    String location = '';
    String court = '';
    List<String> players = [];
    String month = 'UPCOMING';
    double? price;
    String currency = 'SGD';

    final priceRegex = RegExp(r'\b(?:price|fee|cost)\s*[:\-]?\s*(rm|\$|sgd|myr|usd)?\s*(\d+(?:\.\d{1,2})?)\b', caseSensitive: false);
    final priceMatch = priceRegex.firstMatch(block);
    if (priceMatch != null) {
      final currencyPrefix = priceMatch.group(1)?.toLowerCase();
      if (currencyPrefix == 'rm' || currencyPrefix == 'myr') {
        currency = 'RM';
      } else if (currencyPrefix == 'usd') {
        currency = 'USD';
      } else if (currencyPrefix == '\$' || currencyPrefix == 'sgd') {
        currency = 'SGD';
      }
      price = double.tryParse(priceMatch.group(2) ?? '');
    } else {
      final inlinePriceRegex = RegExp(r'\((?:price|fee|cost)\s*[:\-]\s*(rm|\$|sgd|myr|usd)?\s*(\d+(?:\.\d{1,2})?)\)', caseSensitive: false);
      final inlineMatch = inlinePriceRegex.firstMatch(block);
      if (inlineMatch != null) {
        final currencyPrefix = inlineMatch.group(1)?.toLowerCase();
        if (currencyPrefix == 'rm' || currencyPrefix == 'myr') {
          currency = 'RM';
        } else if (currencyPrefix == 'usd') {
          currency = 'USD';
        } else if (currencyPrefix == '\$' || currencyPrefix == 'sgd') {
          currency = 'SGD';
        }
        price = double.tryParse(inlineMatch.group(2) ?? '');
      }
    }
    String status = 'released';
    final statusRegex = RegExp(r'\bstatus\s*[:\-]\s*(\w+)\b', caseSensitive: false);
    final statusMatch = statusRegex.firstMatch(block);
    if (statusMatch != null) {
      final parsedStatus = statusMatch.group(1)!.toLowerCase();
      if (parsedStatus == 'draft' || parsedStatus == 'released') {
        status = parsedStatus;
      }
    } else {
      final inlineStatusRegex = RegExp(r'\(status\s*[:\-]\s*(\w+)\)', caseSensitive: false);
      final inlineMatch = inlineStatusRegex.firstMatch(block);
      if (inlineMatch != null) {
        final parsedStatus = inlineMatch.group(1)!.toLowerCase();
        if (parsedStatus == 'draft' || parsedStatus == 'released') {
          status = parsedStatus;
        }
      }
    }

    // Regex patterns
    final monthRegex = RegExp(r'\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\b', caseSensitive: false);
    final timeRegex = RegExp(r'\b(\d{1,2}(?::\d{2})?\s*(?:am|pm)?\s*(?:-|to)\s*\d{1,2}(?::\d{2})?\s*(?:am|pm))\b', caseSensitive: false);
    final courtRegex = RegExp(r'\b(court\s*\d+|ct\s*\d+|\d+\s*courts)\b', caseSensitive: false);
    final playersLabelRegex = RegExp(r'(?:players|roster|names|with|attendees)\s*:\s*(.*)', caseSensitive: false);

    // Heuristics: Scan for player entries
    final numberedPlayerRegex = RegExp(r'^(\d+)\s*[\.\)]\s*(.*)');
    final List<String> numberedLines = [];
    final List<String> pendingLines = [];
    int maxSlotNumber = 0;
    bool hasEmptyNumberedSlot = false;
    bool inPendingSection = false;
    for (var line in lines) {
      if (line.toLowerCase().contains('pending')) {
        inPendingSection = true;
        // Check if there are player names on the same line after a colon/dash
        final pendingLabelRegex = RegExp(r'pending\s*[:\-]\s*(.*)', caseSensitive: false);
        final matchPending = pendingLabelRegex.firstMatch(line);
        if (matchPending != null) {
          final rawPart = matchPending.group(1)!.trim();
          if (rawPart.isNotEmpty) {
            if (rawPart.contains(',')) {
              final parts = rawPart.split(',');
              for (var part in parts) {
                final trimmedPart = part.trim();
                if (trimmedPart.isNotEmpty) {
                  pendingLines.add(trimmedPart);
                }
              }
            } else {
              pendingLines.add(rawPart);
            }
          }
        }
        continue;
      }
      final match = numberedPlayerRegex.firstMatch(line);
      if (match != null) {
        final slotNum = int.tryParse(match.group(1) ?? '') ?? 0;
        final playerPart = match.group(2)!.trim();
        
        if (!inPendingSection) {
          if (slotNum > maxSlotNumber) {
            maxSlotNumber = slotNum;
          }
          if (playerPart.isNotEmpty) {
            numberedLines.add(playerPart);
          } else {
            hasEmptyNumberedSlot = true;
            numberedLines.add('');
          }
        } else {
          if (playerPart.isNotEmpty) {
            pendingLines.add(playerPart);
          }
        }
      } else if (inPendingSection && line.isNotEmpty) {
        final lower = line.toLowerCase();
        if (!lower.contains('closed') &&
            !lower.contains('gamelist') &&
            !monthRegex.hasMatch(line) &&
            !timeRegex.hasMatch(line) &&
            !courtRegex.hasMatch(line) &&
            !line.contains(RegExp(r'\b(CC|Club|Hall|Sports|KFF|Arena)\b', caseSensitive: false))) {
          if (line.contains(',')) {
            final parts = line.split(',');
            for (var part in parts) {
              final trimmedPart = part.trim();
              if (trimmedPart.isNotEmpty) {
                pendingLines.add(trimmedPart);
              }
            }
          } else {
            pendingLines.add(line);
          }
        }
      }
    }

    final List<String> pendingPlayers = [];

    if (numberedLines.isNotEmpty) {
      for (var playerPart in numberedLines) {
        if (playerPart.isEmpty) {
          players.add('');
        } else {
          final cleaned = _capitalizeWords(playerPart);
          if (cleaned.isNotEmpty) {
            players.add(cleaned);
          }
        }
      }
    } else {
      // Fallback: Comma-separated or labeled lines
      for (var line in lines) {
        final playerMatch = playersLabelRegex.firstMatch(line);
        if (playerMatch != null) {
          final rawPlayers = playerMatch.group(1) ?? '';
          players.addAll(_extractPlayers(rawPlayers));
          continue;
        }
        
        if (line.contains(',') && !line.contains(RegExp(r'\d')) && line.split(',').length >= 2) {
          players.addAll(_extractPlayers(line));
          continue;
        }
      }
    }

    final seen = <String>{};
    final List<String> uniquePlayers = [];
    for (var p in players) {
      if (p.isEmpty) {
        uniquePlayers.add(p);
      } else if (seen.add(p)) {
        uniquePlayers.add(p);
      }
    }
    players = uniquePlayers;

    if (pendingLines.isNotEmpty) {
      for (var playerPart in pendingLines) {
        final cleaned = _capitalizeWords(playerPart);
        if (cleaned.isNotEmpty) {
          pendingPlayers.add(cleaned);
        }
      }
    }

    // Remove the player line from active parsing lines if found
    final activeLines = lines.where((line) {
      return !playersLabelRegex.hasMatch(line) && 
             !numberedPlayerRegex.hasMatch(line) &&
             !line.toLowerCase().contains('closed') &&
             !line.toLowerCase().contains('pending');
    }).toList();

    // Scan lines for time, court, date, and location
    for (var line in activeLines) {
      if (line.isEmpty) continue;

      // Extract Time if not found yet
      if (time.isEmpty) {
        final timeMatch = timeRegex.firstMatch(line);
        if (timeMatch != null) {
          time = timeMatch.group(1) ?? '';
        }
      }

      // Extract Court if not found yet
      if (court.isEmpty) {
        final courtMatch = courtRegex.firstMatch(line);
        if (courtMatch != null) {
          court = courtMatch.group(1) ?? '';
        }
      }

      // Extract Month & Date if not found yet
      if (date.isEmpty) {
        final monthMatch = monthRegex.firstMatch(line);
        if (monthMatch != null) {
          final rawMonth = monthMatch.group(1)!.toUpperCase();
          month = rawMonth.substring(0, rawMonth.length > 4 ? 4 : rawMonth.length);
          if (month == 'JUNE') month = 'JUNE'; // Keep full name for June

          var dateCandidate = line;
          dateCandidate = dateCandidate.replaceAll(timeRegex, '');
          dateCandidate = dateCandidate.replaceAll(courtRegex, '');
          dateCandidate = dateCandidate.split(RegExp(r'[,|-]')).first.trim();
          
          if (dateCandidate.isNotEmpty) {
            final dayMatch = RegExp(r'\b(sun|mon|tue|tues|wed|weds|thu|thurs|fri|sat|sunday|monday|tuesday|wednesday|thursday|friday|saturday)\b', caseSensitive: false).firstMatch(line);
            if (dayMatch != null) {
              final formattedDay = _formatWeekdayName(dayMatch.group(1)!);
              date = '${dateCandidate.trim()}, $formattedDay';
            } else {
              final calculatedDay = _tryGetDayOfWeek(dateCandidate, rawMonth);
              if (calculatedDay != null) {
                date = '${dateCandidate.trim()}, $calculatedDay';
              } else {
                date = dateCandidate.trim();
              }
            }
          }
        }
      }
    }

    // Determine Location
    List<String> locationCandidates = [];
    for (var line in activeLines) {
      var cleanedLine = line
          .replaceAll(timeRegex, '')
          .replaceAll(courtRegex, '');
          
      if (date.isNotEmpty) {
        final dateBase = date.split(',').first;
        cleanedLine = cleanedLine.replaceAll(dateBase, '');
        cleanedLine = cleanedLine.replaceAll(RegExp(r'\b(sun|mon|tue|tues|wed|weds|thu|thurs|fri|sat|sunday|monday|tuesday|wednesday|thursday|friday|saturday)\b', caseSensitive: false), '');
      }

      cleanedLine = cleanedLine.replaceAll(RegExp(r'[,;|\-()]'), ' ').trim();
      cleanedLine = cleanedLine.replaceAll(RegExp(r'\s+'), ' ');
      
      if (cleanedLine.length > 2) {
        locationCandidates.add(cleanedLine);
      }
    }

    if (locationCandidates.isNotEmpty) {
      location = locationCandidates.firstWhere(
        (c) => c.contains(RegExp(r'\b(CC|Club|Hall|Sports|KFF|Arena)\b', caseSensitive: false)),
        orElse: () => locationCandidates.first,
      );
    }

    // Final clean-ups and fallbacks
    if (date.isEmpty) date = 'Upcoming';
    if (time.isEmpty) time = 'TBD';
    if (location.isEmpty) location = 'Badminton Court';
    if (court.isEmpty) court = '1 court';
    if (month == 'UPCOMING' && date.isNotEmpty) {
      final monthMatch = monthRegex.firstMatch(date);
      if (monthMatch != null) {
        month = monthMatch.group(1)!.toUpperCase();
        if (month.length > 4 && month != 'JUNE') {
          month = month.substring(0, 3);
        }
      }
    }

    final int activePlayerCount = players.where((p) => p.isNotEmpty).length;
    final bool isIncomplete = activePlayerCount < 4 || hasEmptyNumberedSlot || players.any((p) => p.isEmpty);

    final int maxPlayers = maxSlotNumber > 0
        ? maxSlotNumber
        : (isIncomplete ? 4 : activePlayerCount);

    return BadmintonSession(
      date: _capitalizeWords(date),
      time: time.trim(),
      location: location.trim(),
      court: _capitalizeWords(court),
      players: players,
      pendingPlayers: pendingPlayers,
      month: month,
      isIncomplete: isIncomplete,
      maxPlayers: maxPlayers,
      price: price,
      status: status,
      currency: currency,
      sport: sport,
    );
  }

  static List<String> _extractPlayers(String rawText) {
    // Find all alphabetical words
    final wordRegex = RegExp(r'\b[a-zA-Z]+\b');
    final matches = wordRegex.allMatches(rawText);
    final List<String> names = [];
    
    // Common noise words in roster listings
    final noiseWords = {
      'pending', 'closed', 'court', 'courts', 'cc', 'kff', 'pm', 'am', 
      'hr', 'hrs', 'plus', 'with', 'and', 'gamelist', 'list', 'the', 'for'
    };

    for (var match in matches) {
      final word = match.group(0)!;
      final lowerWord = word.toLowerCase();
      
      // Skip single letters
      if (word.length <= 1) continue;
      
      // Skip noise words
      if (noiseWords.contains(lowerWord)) continue;
      
      names.add(_capitalizeWords(word));
    }
    
    return names;
  }

  static String _capitalizeWords(String str) {
    if (str.isEmpty) return str;
    return str.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
  }

  static String? _tryGetDayOfWeek(String dateText, String rawMonth) {
    final Map<String, int> monthMap = {
      'JAN': 1, 'JANUARY': 1,
      'FEB': 2, 'FEBRUARY': 2,
      'MAR': 3, 'MARCH': 3,
      'APR': 4, 'APRIL': 4,
      'MAY': 5,
      'JUN': 6, 'JUNE': 6,
      'JUL': 7, 'JULY': 7,
      'AUG': 8, 'AUGUST': 8,
      'SEP': 9, 'SEPTEMBER': 9,
      'OCT': 10, 'OCTOBER': 10,
      'NOV': 11, 'NOVEMBER': 11,
      'DEC': 12, 'DECEMBER': 12,
    };

    final monthKey = rawMonth.toUpperCase();
    final monthInt = monthMap[monthKey];
    if (monthInt == null) return null;

    final dayRegex = RegExp(r'\b\d{1,2}\b');
    final match = dayRegex.firstMatch(dateText);
    if (match == null) return null;
    final dayInt = int.tryParse(match.group(0)!);
    if (dayInt == null || dayInt < 1 || dayInt > 31) return null;

    final year = DateTime.now().year;

    try {
      final dateTime = DateTime(year, monthInt, dayInt);
      if (dateTime.month == monthInt && dateTime.day == dayInt) {
        final List<String> weekdays = ['Mon', 'Tues', 'Wed', 'Thurs', 'Fri', 'Sat', 'Sun'];
        return weekdays[dateTime.weekday - 1];
      }
    } catch (_) {
      // Ignore conversion exceptions
    }
    return null;
  }

  static String _formatWeekdayName(String day) {
    final lower = day.toLowerCase();
    if (lower.startsWith('sun')) return 'Sun';
    if (lower.startsWith('mon')) return 'Mon';
    if (lower.startsWith('tue')) return 'Tues';
    if (lower.startsWith('wed')) return 'Wed';
    if (lower.startsWith('thu')) return 'Thurs';
    if (lower.startsWith('fri')) return 'Fri';
    if (lower.startsWith('sat')) return 'Sat';
    return day;
  }
}
