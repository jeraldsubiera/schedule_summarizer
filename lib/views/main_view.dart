import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:convert';
import '../utils/sharing.dart';
import '../models/session_model.dart';
import '../utils/parser_engine.dart';
import '../theme.dart';
import '../widgets/accordion_input.dart';
import '../widgets/search_autocomplete.dart';
import '../widgets/schedule_card.dart';
import '../widgets/bottom_nav_bar.dart';

class MainView extends StatefulWidget {
  final String initialSharedText;
  const MainView({Key? key, this.initialSharedText = ''}) : super(key: key);

  @override
  State<MainView> createState() => _MainViewState();
}

class _MainViewState extends State<MainView> {
  int _currentTab = 0;
  List<BadmintonSession> _sessions = [];
  String _searchQuery = '';
  String _pastedText = '';
  bool _rememberSchedule = false;
  bool _filterIncompleteRoster = false;

  String? _undoPlayerName;
  String? _undoOldText;
  int _undoCountdown = 10;
  Timer? _undoTimer;
  bool _showUndoBanner = false;

  static const String _prefSessionsKey = 'shuttle_sessions';
  static const String _prefPastedTextKey = 'shuttle_pasted_text';
  static const String _prefRememberKey = 'shuttle_remember';
  static const String _prefChangeLogsKey = 'shuttle_change_logs';
  static const String _prefChangeLogsSeenKey = 'shuttle_changelogs_seen';

  List<ChangeLogEntry> _changeLogs = [];
  bool _changeLogsSeen = false;

  bool _isLoggedIn = false;
  String? _loggedInUser;
  String? _loginProvider;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _initSharingListener();
    // Handle web share target via initialSharedText passed from main.dart
    if (widget.initialSharedText.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleSharedText(Uri.decodeComponent(widget.initialSharedText));
      });
    }

    // WhatsApp schedule toast reminder on load
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Please get the latest schedule from the WhatsApp group!',
                  style: ShuttleTheme.bodyMd.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: ShuttleTheme.neonPink,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
          ),
        ),
      );
    });
  }

  StreamSubscription<String>? _textIntentSub;

  void _initSharingListener() {
    // Handle cold-start share (when app launched via share)
    Sharing.getInitialText().then((String? value) {
      if (value != null && value.isNotEmpty) {
        _handleSharedText(value);
      }
    }).catchError((_) {});

    // Handle incoming share while app running
    _textIntentSub = Sharing.getTextStream().listen((String value) {
      if (mounted) _handleSharedText(value);
    }, onError: (_) {});
  }


  @override
  void dispose() {
    _textIntentSub?.cancel();
    _undoTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Define the default logs with instructions
    final defaultLogs = [
      ChangeLogEntry(
        date: '2026-08-05',
        title: ' WhatsApp Schedule Load Notification',
        description: 'Added a floating neon-pink toast reminder on page load informing the user to fetch the latest schedule from their WhatsApp group.\n\n[INSTRUCTIONS]: A floating toast notification automatically appears at the bottom of the screen upon initial app load.',
      ),
      ChangeLogEntry(
        date: '2026-08-05',
        title: ' App Title renamed to "Play Play Lah!"',
        description: 'Renamed the application title to "Play Play Lah!" throughout systems, main AppBar, and philosophy descriptions.\n\n[INSTRUCTIONS]: Check the new branding header at the top of the main screen.',
      ),
      ChangeLogEntry(
        date: '2026-08-05',
        title: ' Dialog Share Button & Icons',
        description: 'Added a native SHARE action button inside the schedule preview dialog, complete with visual icon indicators.\n\n[INSTRUCTIONS]: Click "Preview" under any parsed schedule block, then tap the yellow "SHARE" button inside the preview pop-up to share the text directly.',
      ),
      ChangeLogEntry(
        date: '2026-08-05',
        title: ' Numbered Column Pending Roster',
        description: 'Formatted the pending roster in a single vertical numbered column. Aligned label typography and removed the header ADD button in favor of an inline (Open) chip.\n\n[INSTRUCTIONS]: Click on the numbered "(Open)" placeholder chip at the end of the pending list to add a name.',
      ),
      ChangeLogEntry(
        date: '2026-08-05',
        title: ' Permanent Roster Delete Buttons',
        description: 'Replaced long-press deletion gestures with a permanent "X" icon next to confirmed players in both regular and pending lists.\n\n[INSTRUCTIONS]: Tap the red "X" next to any confirmed player\'s name chip to immediately prompt for removal.',
      ),
      ChangeLogEntry(
        date: '2026-08-05',
        title: ' Roster Numbered Columns & Equal Width Badges',
        description: 'Formatted regular roster names in a numbered vertical column layout, and stretched the right-side Court, Player Count, and ADD buttons to a uniform 120px layout.\n\n[INSTRUCTIONS]: Regular names are now cleanly formatted vertically (e.g. 1. Player), and all right-side badge action targets share identical alignment widths.',
      ),
      ChangeLogEntry(
        date: '2026-08-03',
        title: ' Roster Deletion & Re-ordering',
        description: 'Added support for removing players from rosters via long-press.\n\n[INSTRUCTIONS]: Long-press on any player name chip in the schedule. A bin icon will appear; tap it to confirm deletion. Vacated regular slots are left blank to preserve indices, while pending slots automatically shift and re-index.',
      ),
      ChangeLogEntry(
        date: '2026-08-03',
        title: ' Interactive Roster Additions',
        description: 'Replaced the static INCOMPLETE badge with an interactive ADD PLAYER button, and enabled vacant chip taps.\n\n[INSTRUCTIONS]: Tap the glowing "ADD PLAYER" button on any incomplete card, or tap directly on any vacant "(Open)" player chip to add a name.',
      ),
      ChangeLogEntry(
        date: '2026-08-03',
        title: ' Roster Auto-Revalidation',
        description: 'Updated session model copyWith to automatically recalculate incomplete status in real time.\n\n[INSTRUCTIONS]: Once you add enough players to fill all vacant slots, the card status automatically revalidates and disappears from the incomplete filtered screen.',
      ),
      ChangeLogEntry(
        date: '2026-08-03',
        title: ' Ticking 10s Undo Overlay',
        description: 'Implemented a glowing bottom overlay with a ticking 10s progress bar countdown.\n\n[INSTRUCTIONS]: After performing a deletion, tap "UNDO" in the glowing bottom banner to restore the player, or click "X" to dismiss the timer instantly.',
      ),
      ChangeLogEntry(
        date: '2026-08-03',
        title: ' Touch Interception Fixes (iOS)',
        description: 'Configured CSS touch callout overrides and Flutter disabled selection container wraps.\n\n[INSTRUCTIONS]: Perform long-press events on physical iOS device screens without text-selection magnifier overlays hijacking your gestures.',
      ),
      ChangeLogEntry(
        date: '2026-08-03',
        title: ' Changelogs Tab Indicator',
        description: 'Added a dedicated Changelogs tab in the navigation bar with notification badges.\n\n[INSTRUCTIONS]: Tapping the "Changelogs" tab icon automatically clears the pulsing neon-pink exclamation mark "!" badge indicator once the logs are seen.',
      ),
    ];

    // Keep logs synced, and reset seen notification badge if log length has changed
    final String? changeLogsJson = prefs.getString(_prefChangeLogsKey);
    bool forceResetSeen = false;
    if (changeLogsJson != null) {
      try {
        final List<dynamic> decoded = jsonDecode(changeLogsJson);
        final tempLogs = decoded.map((e) => ChangeLogEntry.fromJson(e)).toList();
        if (tempLogs.length != defaultLogs.length) {
          forceResetSeen = true;
        }
      } catch (_) {
        forceResetSeen = true;
      }
    } else {
      forceResetSeen = true;
    }

    await prefs.setString(_prefChangeLogsKey, jsonEncode(defaultLogs.map((e) => e.toJson()).toList()));
    final List<ChangeLogEntry> loadedLogs = defaultLogs;

    if (forceResetSeen) {
      await prefs.setBool(_prefChangeLogsSeenKey, false);
    }
    final bool seen = forceResetSeen ? false : (prefs.getBool(_prefChangeLogsSeenKey) ?? false);
    final bool isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    final String? loggedInUser = prefs.getString('logged_in_user');
    final String? loginProvider = prefs.getString('login_provider');

    setState(() {
      _changeLogs = loadedLogs;
      _changeLogsSeen = seen;
      _isLoggedIn = isLoggedIn;
      _loggedInUser = loggedInUser;
      _loginProvider = loginProvider;
      _rememberSchedule = prefs.getBool(_prefRememberKey) ?? false;
      if (_rememberSchedule) {
        _pastedText = prefs.getString(_prefPastedTextKey) ?? '';
        final sessionsJson = prefs.getString(_prefSessionsKey) ?? '';
        if (sessionsJson.isNotEmpty) {
          _sessions = BadmintonSession.decodeList(sessionsJson);
        } else {
          _sessions = ParserEngine.defaultSessions;
        }
      } else {
        _sessions = ParserEngine.defaultSessions;
      }
    });
  }

  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefRememberKey, _rememberSchedule);
    if (_rememberSchedule) {
      await prefs.setString(_prefPastedTextKey, _pastedText);
      await prefs.setString(_prefSessionsKey, BadmintonSession.encodeList(_sessions));
    } else {
      await prefs.remove(_prefPastedTextKey);
      await prefs.remove(_prefSessionsKey);
    }
  }

  void _processPastedSchedule(String text, bool remember) {
    setState(() {
      _pastedText = text;
      _rememberSchedule = remember;
      _sessions = ParserEngine.parse(text);
    });
    _savePreferences();
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.flash_on, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              'SLAY! Schedule parsed successfully.',
              style: ShuttleTheme.bodyMd.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        backgroundColor: ShuttleTheme.neonPink,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault)),
        margin: const EdgeInsets.all(ShuttleTheme.md),
      ),
    );
  }

  void _handleSharedText(String text) async {
    // Clear any previous schedule first
    _clearSchedule();
    // Reuse existing process flow so UI behaves the same as manual processing
    _processPastedSchedule(text, true);
  }

  void _clearSchedule() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefPastedTextKey);
    await prefs.remove(_prefSessionsKey);
    await prefs.setBool(_prefRememberKey, false);

    setState(() {
      _pastedText = '';
      _rememberSchedule = false;
      // Clear parsed sessions so summarized schedule is empty
      _sessions = [];
      // Reset search and filters
      _searchQuery = '';
      _filterIncompleteRoster = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.delete_sweep_outlined, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Schedule cleared.',
                style: ShuttleTheme.bodyMd.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          backgroundColor: ShuttleTheme.neonPink,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault)),
          margin: const EdgeInsets.all(ShuttleTheme.md),
        ),
      );
    }
  }

  List<String> _getDistinctPlayers() {
    final Set<String> players = {};
    for (var session in _sessions) {
      players.addAll(session.players);
      players.addAll(session.pendingPlayers);
    }
    return players.toList()..sort();
  }



  List<BadmintonSession> _getFilteredSessions() {
    List<BadmintonSession> filtered = _sessions;

    if (_filterIncompleteRoster) {
      filtered = filtered.where((session) => session.isIncomplete).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered.where((session) {
        return session.players.any((p) => p.toLowerCase().contains(query)) ||
               session.pendingPlayers.any((p) => p.toLowerCase().contains(query)) ||
               session.location.toLowerCase().contains(query) ||
               session.court.toLowerCase().contains(query);
      }).toList();
    }

    return filtered;
  }

  void _addPendingPlayerToSession(BadmintonSession session, String playerName) async {
    setState(() {
      final newPending = List<String>.from(session.pendingPlayers)..add(playerName);
      final updatedSession = session.copyWith(pendingPlayers: newPending);
      
      final index = _sessions.indexOf(session);
      if (index != -1) {
        _sessions[index] = updatedSession;
      }
      
      final buffer = StringBuffer();
      for (int i = 0; i < _sessions.length; i++) {
        buffer.write(_sessions[i].toRawTextBlock());
        if (i < _sessions.length - 1) {
          buffer.writeln();
        }
      }
      _pastedText = buffer.toString();
    });

    final prefs = await SharedPreferences.getInstance();
    if (_rememberSchedule) {
      await prefs.setString(_prefPastedTextKey, _pastedText);
    }
  }

  Future<void> _markChangelogsAsSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefChangeLogsSeenKey, true);
  }

  void _addRegularPlayerToSession(BadmintonSession session, int index, String playerName) async {
    setState(() {
      final indexInSessions = _sessions.indexOf(session);
      if (indexInSessions == -1) return;

      final currentSession = _sessions[indexInSessions];
      final newPlayers = List<String>.from(currentSession.players);
      
      if (index >= 0 && index < newPlayers.length) {
        newPlayers[index] = playerName;
      }
      
      final updatedSession = currentSession.copyWith(players: newPlayers);
      _sessions[indexInSessions] = updatedSession;
      
      final buffer = StringBuffer();
      for (int i = 0; i < _sessions.length; i++) {
        buffer.write(_sessions[i].toRawTextBlock());
        if (i < _sessions.length - 1) {
          buffer.writeln();
        }
      }
      _pastedText = buffer.toString();
    });

    final prefs = await SharedPreferences.getInstance();
    if (_rememberSchedule) {
      await prefs.setString(_prefPastedTextKey, _pastedText);
    }
  }

  void _removePlayerFromSession(BadmintonSession session, String playerName, bool isPending) async {
    final String oldText = _pastedText;

    setState(() {
      final index = _sessions.indexOf(session);
      if (index == -1) return;

      final currentSession = _sessions[index];
      BadmintonSession updatedSession;

      if (isPending) {
        // Pending roster: remove and re-order (just remove from list)
        final newPending = List<String>.from(currentSession.pendingPlayers)..remove(playerName);
        updatedSession = currentSession.copyWith(pendingPlayers: newPending);
      } else {
        // Regular roster: replace name with empty string to keep numbering
        final newPlayers = List<String>.from(currentSession.players);
        final playerIndex = newPlayers.indexOf(playerName);
        if (playerIndex != -1) {
          newPlayers[playerIndex] = '';
        }
        updatedSession = currentSession.copyWith(players: newPlayers);
      }

      _sessions[index] = updatedSession;

      // Rebuild the raw text block representation of the schedule
      final buffer = StringBuffer();
      for (int i = 0; i < _sessions.length; i++) {
        buffer.write(_sessions[i].toRawTextBlock());
        if (i < _sessions.length - 1) {
          buffer.writeln();
        }
      }
      _pastedText = buffer.toString();

      // Configure Undo state
      _undoPlayerName = playerName;
      _undoOldText = oldText;
      _undoCountdown = 10;
      _showUndoBanner = true;
    });

    final prefs = await SharedPreferences.getInstance();
    if (_rememberSchedule) {
      await prefs.setString(_prefPastedTextKey, _pastedText);
    }

    // Start 10-second countdown timer
    _undoTimer?.cancel();
    _undoTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_undoCountdown > 1) {
          _undoCountdown--;
        } else {
          _showUndoBanner = false;
          _undoTimer?.cancel();
        }
      });
    });
  }

  void _triggerUndo() {
    if (_undoOldText != null) {
      setState(() {
        _pastedText = _undoOldText!;
        _sessions = ParserEngine.parse(_undoOldText!);
        _showUndoBanner = false;
      });
      _savePreferences();
      _undoTimer?.cancel();
    }
  }

  void _closeUndoBanner() {
    setState(() {
      _showUndoBanner = false;
    });
    _undoTimer?.cancel();
  }

  Widget _buildUndoBanner() {
    if (!_showUndoBanner) return const SizedBox.shrink();

    return Positioned(
      bottom: 16.0,
      left: 16.0,
      right: 16.0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        decoration: BoxDecoration(
          color: ShuttleTheme.surfaceBright.withOpacity(0.9),
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
          border: Border.all(color: ShuttleTheme.neonPink, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: ShuttleTheme.neonPink.withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.delete_outline, color: ShuttleTheme.neonPink, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Removed ${_undoPlayerName ?? "player"} from roster',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Auto-closing in ${_undoCountdown}s...',
                    style: ShuttleTheme.bodySm.copyWith(
                      fontSize: 10,
                      color: ShuttleTheme.onBackground.withOpacity(0.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _triggerUndo,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                backgroundColor: ShuttleTheme.neonYellow.withOpacity(0.1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                ),
              ),
              child: Text(
                'UNDO',
                style: ShuttleTheme.labelCaps.copyWith(
                  color: ShuttleTheme.neonYellow,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white70, size: 18),
              onPressed: _closeUndoBanner,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, List<BadmintonSession>> _groupSessionsByMonth(List<BadmintonSession> filtered) {
    final Map<String, List<BadmintonSession>> groups = {};
    for (var session in filtered) {
      final month = session.month.toUpperCase();
      if (!groups.containsKey(month)) {
        groups[month] = [];
      }
      groups[month]!.add(session);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShuttleTheme.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64.0),
        child: Container(
          decoration: BoxDecoration(
            color: ShuttleTheme.surfaceContainerLowest,
            border: Border(
              bottom: BorderSide(color: ShuttleTheme.neonPink.withOpacity(0.2), width: 1.2),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: ShuttleTheme.marginMobile),
          alignment: Alignment.center,
          child: SafeArea(
            bottom: false,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.sports_tennis,
                      color: ShuttleTheme.neonPink,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Play Play Lah!',
                      style: ShuttleTheme.headlineMd.copyWith(
                        color: ShuttleTheme.onBackground,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.account_circle_outlined,
                    color: ShuttleTheme.neonTeal,
                    size: 26,
                  ),
                  onPressed: () {
                    _showProfileDialog();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          _buildBody(),
          _buildUndoBanner(),
        ],
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currentTab,
        showChangelogsBadge: !_changeLogsSeen,
        onTap: (index) {
          setState(() {
            _currentTab = index;
            if (index == 1) {
              _changeLogsSeen = true;
              _markChangelogsAsSeen();
            }
          });
        },
      ),
    );
  }

  Widget _buildBody() {
    switch (_currentTab) {
      case 0:
        return _buildScheduleTab();
      case 1:
        return _buildChangelogsTab();
      case 2:
        return _buildInfoTab();
      default:
        return _buildScheduleTab();
    }
  }

  Widget _buildScheduleTab() {
    final filtered = _getFilteredSessions();
    final grouped = _groupSessionsByMonth(filtered);
    final allPlayers = _getDistinctPlayers();

    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        AccordionInput(
          onProcess: _processPastedSchedule,
          onClear: _clearSchedule,
          initialText: _pastedText,
          initialRemember: _rememberSchedule,
        ),
        const SizedBox(height: ShuttleTheme.md),

        SearchAutocomplete(
          allPlayers: allPlayers,
          initialValue: _searchQuery,
          onSearch: (query) {
            setState(() {
              _searchQuery = query;
            });
          },
        ),
        const SizedBox(height: ShuttleTheme.md),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: ShuttleTheme.xs),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SUMMARIZED SCHEDULE',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonYellow),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _filterIncompleteRoster = !_filterIncompleteRoster;
                  });
                },
                icon: Icon(
                  _filterIncompleteRoster ? Icons.filter_alt_off_outlined : Icons.filter_alt_outlined,
                  color: _filterIncompleteRoster ? ShuttleTheme.neonPink : ShuttleTheme.neonTeal,
                  size: 14,
                ),
                label: Text(
                  _filterIncompleteRoster ? 'SHOW ALL' : 'INCOMPLETE ROSTER',
                  style: ShuttleTheme.bodySm.copyWith(
                    color: _filterIncompleteRoster ? ShuttleTheme.neonPink : ShuttleTheme.neonTeal,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: _filterIncompleteRoster ? ShuttleTheme.neonPink : ShuttleTheme.neonTeal.withOpacity(0.5),
                    width: 1.0,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ShuttleTheme.sm),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(ShuttleTheme.xl),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonPink.withOpacity(0.3)),
            ),
            alignment: Alignment.center,
            child: Column(
              children: [
                const Icon(Icons.search_off_outlined, size: 48, color: ShuttleTheme.neonPink),
                const SizedBox(height: 8),
                Text(
                  'No sessions found matching "$_searchQuery"',
                  style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onSurfaceVariant),
                ),
              ],
            ),
          )
        else
          ...grouped.entries.map((entry) {
            final monthName = entry.key;
            final sessionsInMonth = entry.value;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: ShuttleTheme.sm),
                  child: Row(
                    children: [
                      Expanded(child: Divider(color: ShuttleTheme.neonPink.withOpacity(0.2), height: 1.2)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: ShuttleTheme.sm),
                        child: Text(
                          monthName,
                          style: ShuttleTheme.labelCaps.copyWith(
                            fontWeight: FontWeight.w900,
                            color: ShuttleTheme.neonYellow,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: ShuttleTheme.neonPink.withOpacity(0.2), height: 1.2)),
                    ],
                  ),
                ),
                
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: sessionsInMonth.length,
                  separatorBuilder: (_, __) => const SizedBox(height: ShuttleTheme.sm),
                  itemBuilder: (context, idx) {
                    return ScheduleCard(
                      session: sessionsInMonth[idx],
                      searchQuery: _searchQuery,
                      onAddPendingPlayer: (playerName) {
                        _addPendingPlayerToSession(sessionsInMonth[idx], playerName);
                      },
                      onRemovePlayer: (playerName, isPending) {
                        _removePlayerFromSession(sessionsInMonth[idx], playerName, isPending);
                      },
                      onAddRegularPlayer: (index, playerName) {
                        _addRegularPlayerToSession(sessionsInMonth[idx], index, playerName);
                      },
                    );
                  },
                ),
                const SizedBox(height: ShuttleTheme.sm),
              ],
            );
          }).toList(),

        const SizedBox(height: ShuttleTheme.md),

        Container(
          height: 160,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
            image: const DecorationImage(
              image: NetworkImage(
                'https://lh3.googleusercontent.com/aida-public/AB6AXuBlFhCt3gpgtbOFy3iDH8YQxmbZV2OWjXlCQj-hzDE-iSGLwmPMBBdz_bm7pm9sSmuNhp_FrpTPwp57TnkbKlX-xfGOVIyXoPiI7VNar6-WwZY-7LWNo1nMxG2KfVngI23f-eS9u_GHQj9nm6aNdaHU2229fTV2aTThTeGi_a1PdHLHMA1vq1LP7asbsI2lrl4M2HwmkKJWugCkZH3R0u7DsMpyp6GRsaapyaVf9bJ4g_shJnqCyhYiNDSA2CAHghwQRESsXc5Vb1M'
              ),
              fit: BoxFit.cover,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withOpacity(0.85),
                  Colors.transparent,
                ],
              ),
            ),
            padding: const EdgeInsets.all(ShuttleTheme.md),
            alignment: Alignment.bottomLeft,
            child: Text(
              'RALLY. SERVE. SLAY. REPEAT.',
              style: ShuttleTheme.headlineSm.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
                shadows: [
                  Shadow(
                    color: ShuttleTheme.neonPink.withOpacity(0.8),
                    blurRadius: 10,
                  )
                ],
              ),
            ),
          ),
        ),
        
        const SizedBox(height: 32),
      ],
    );
  }



  Widget _buildChangelogsTab() {
    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        Text(
          'SYSTEM LOGS & CHRONICLES',
          style: ShuttleTheme.headlineMd.copyWith(color: ShuttleTheme.neonPink, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: ShuttleTheme.md),
        
        Container(
          decoration: BoxDecoration(
            color: ShuttleTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
            border: Border.all(color: ShuttleTheme.neonTeal.withOpacity(0.2), width: 1.2),
          ),
          padding: const EdgeInsets.all(ShuttleTheme.md),
          child: _changeLogs.isEmpty
              ? Text(
                  'No system logs recorded.',
                  style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.4)),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _changeLogs.length,
                  separatorBuilder: (context, index) => Divider(
                    color: ShuttleTheme.neonTeal.withOpacity(0.15),
                    height: 24,
                  ),
                  itemBuilder: (context, index) {
                    final log = _changeLogs[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                log.title,
                                style: ShuttleTheme.bodyMd.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              log.date,
                              style: ShuttleTheme.labelCaps.copyWith(
                                color: ShuttleTheme.neonYellow,
                                fontSize: 8,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          log.description,
                          style: ShuttleTheme.bodySm.copyWith(
                            color: ShuttleTheme.onBackground.withOpacity(0.7),
                            height: 1.4,
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildInfoTab() {
    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        Text(
          'CYBER SYSTEM INFO',
          style: ShuttleTheme.headlineMd.copyWith(color: ShuttleTheme.neonPink, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: ShuttleTheme.md),

        Container(
          decoration: BoxDecoration(
            color: ShuttleTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
            border: Border.all(color: ShuttleTheme.neonTeal.withOpacity(0.2), width: 1.2),
          ),
          padding: const EdgeInsets.all(ShuttleTheme.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildInfoSection(
                icon: Icons.help_outline,
                title: 'How does parsing work?',
                desc: 'Simply paste any raw textual schedule containing court times, dates, and locations. Our smart heuristics search for times (like 2pm-5pm), location CC names (like Pek Kio CC), court details, and player rosters, converting them instantly into interactive dashboards.',
              ),
              Divider(color: ShuttleTheme.neonTeal.withOpacity(0.15), height: 24),
              _buildInfoSection(
                icon: Icons.sports_tennis,
                title: 'Slay or Sashay Away',
                desc: 'Badminton is all about energy and precision! Match courts with intense, robust play, follow guidelines, and represent absolute athletic readiness. Keep your racquet swinging and stay on top of the list.',
              ),
              Divider(color: ShuttleTheme.neonTeal.withOpacity(0.15), height: 24),
              _buildInfoSection(
                icon: Icons.star_border,
                title: 'Slay Philosophy',
                desc: 'Play Play Lah! matches a high-energy sport-glow design. The Neon Pink, Cyan, and Volt Yellow accents provide absolute visual scan-path readability under intense court environments, ensuring you always know where and when you play.',
              ),
            ],
          ),
        ),
        
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildInfoSection({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: ShuttleTheme.neonTeal, size: 24),
            const SizedBox(width: 8),
            Text(
              title,
              style: ShuttleTheme.headlineSm.copyWith(color: ShuttleTheme.onBackground),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          desc,
          style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onSurfaceVariant, height: 1.4),
        ),
      ],
    );
  }

  Color _getProviderColor(String? provider) {
    switch (provider?.toLowerCase()) {
      case 'google':
        return ShuttleTheme.neonYellow;
      case 'meta':
        return const Color(0xFF1877F2);
      case 'x':
        return Colors.white;
      case 'phone number':
      case 'phone':
        return ShuttleTheme.neonTeal;
      default:
        return ShuttleTheme.neonPink;
    }
  }

  IconData _getProviderIcon(String? provider) {
    switch (provider?.toLowerCase()) {
      case 'google':
        return Icons.g_mobiledata;
      case 'meta':
        return Icons.facebook;
      case 'x':
        return Icons.close;
      case 'phone number':
      case 'phone':
        return Icons.phone_iphone;
      default:
        return Icons.person;
    }
  }

  Widget _buildSSOButton({
    required String provider,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
          border: Border.all(color: color.withOpacity(0.3), width: 1),
          color: color.withOpacity(0.05),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Text(
              'Sign in with $provider',
              style: ShuttleTheme.bodyMd.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Icon(Icons.chevron_right, color: color, size: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _handleMockLogin(String provider, String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_logged_in', true);
    await prefs.setString('logged_in_user', name);
    await prefs.setString('login_provider', provider);

    setState(() {
      _isLoggedIn = true;
      _loggedInUser = name;
      _loginProvider = provider;
    });

    if (mounted) Navigator.of(context).pop();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Successfully signed in via $provider!'),
        backgroundColor: ShuttleTheme.neonTeal,
      ),
    );
  }

  void _showPhoneLoginPrompt() {
    Navigator.of(context).pop();

    final phoneController = TextEditingController();
    final codeController = TextEditingController();
    bool codeSent = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: const BorderSide(color: ShuttleTheme.neonTeal, width: 1.5),
              ),
              title: Text(
                codeSent ? 'ENTER OTP CODE' : 'PHONE NUMBER SIGN IN',
                style: ShuttleTheme.headlineSm.copyWith(
                  color: ShuttleTheme.neonTeal,
                  fontWeight: FontWeight.w900,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!codeSent) ...[
                    Text(
                      'Enter your phone number to receive a verification code.',
                      style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Phone Number',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withOpacity(0.5)),
                        prefixText: '+65 ',
                        prefixStyle: const TextStyle(color: Colors.white),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withOpacity(0.2)),
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                        ),
                      ),
                    ),
                  ] else ...[
                    Text(
                      'We sent a 6-digit code to +65 ${phoneController.text}.',
                      style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: '6-digit Verification Code',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withOpacity(0.5)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withOpacity(0.2)),
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'CANCEL',
                    style: ShuttleTheme.bodyMd.copyWith(color: Colors.white54),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    if (!codeSent) {
                      if (phoneController.text.trim().isEmpty) return;
                      setStateDialog(() {
                        codeSent = true;
                      });
                    } else {
                      if (codeController.text.trim().isEmpty) return;
                      Navigator.of(context).pop();
                      _handleMockLogin('Phone Number', '+65 ${phoneController.text}');
                    }
                  },
                  child: Text(
                    codeSent ? 'VERIFY' : 'SEND CODE',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: ShuttleTheme.neonTeal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showProfileDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              surfaceTintColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(
                  color: _isLoggedIn ? _getProviderColor(_loginProvider) : ShuttleTheme.neonPink,
                  width: 1.5,
                ),
              ),
              title: Row(
                children: [
                  Icon(
                    _isLoggedIn ? Icons.verified_user : Icons.flash_on,
                    color: _isLoggedIn ? _getProviderColor(_loginProvider) : ShuttleTheme.neonYellow,
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _isLoggedIn ? 'ATHLETE DETAILS' : 'ATHLETE PROFILE',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: _isLoggedIn ? _getProviderColor(_loginProvider) : ShuttleTheme.neonPink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              content: _isLoggedIn
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _getProviderColor(_loginProvider).withOpacity(0.15),
                            border: Border.all(color: _getProviderColor(_loginProvider), width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: _getProviderColor(_loginProvider).withOpacity(0.3),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              _getProviderIcon(_loginProvider),
                              color: _getProviderColor(_loginProvider),
                              size: 36,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _loggedInUser ?? '',
                          style: ShuttleTheme.headlineSm.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Signed in via $_loginProvider',
                          style: ShuttleTheme.bodySm.copyWith(
                            color: ShuttleTheme.onBackground.withOpacity(0.5),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Divider(color: Colors.white10),
                        const SizedBox(height: 8),
                        Text(
                          'Good luck, play hard, and check schedule listings to guarantee court slot bookings.',
                          textAlign: TextAlign.center,
                          style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OPTIONAL SIGN IN',
                          style: ShuttleTheme.bodyMd.copyWith(fontWeight: FontWeight.w900, color: ShuttleTheme.neonTeal),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Sync your profile stats and easily reserve court slots with other local players.',
                          style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.7)),
                        ),
                        const SizedBox(height: 16),
                        _buildSSOButton(
                          provider: 'Google',
                          icon: Icons.g_mobiledata,
                          color: ShuttleTheme.neonYellow,
                          onTap: () => _handleMockLogin('Google', 'Google Athlete'),
                        ),
                        const SizedBox(height: 8),
                        _buildSSOButton(
                          provider: 'Meta',
                          icon: Icons.facebook,
                          color: const Color(0xFF1877F2),
                          onTap: () => _handleMockLogin('Meta', 'Meta Player'),
                        ),
                        const SizedBox(height: 8),
                        _buildSSOButton(
                          provider: 'X',
                          icon: Icons.close,
                          color: Colors.white,
                          onTap: () => _handleMockLogin('X', 'X Pro Athlete'),
                        ),
                        const SizedBox(height: 8),
                        _buildSSOButton(
                          provider: 'Phone Number',
                          icon: Icons.phone_iphone,
                          color: ShuttleTheme.neonTeal,
                          onTap: () => _showPhoneLoginPrompt(),
                        ),
                      ],
                    ),
              actions: [
                if (_isLoggedIn)
                  TextButton(
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.remove('is_logged_in');
                      await prefs.remove('logged_in_user');
                      await prefs.remove('login_provider');
                      setState(() {
                        _isLoggedIn = false;
                        _loggedInUser = null;
                        _loginProvider = null;
                      });
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Successfully logged out.'),
                          backgroundColor: ShuttleTheme.neonPink,
                        ),
                      );
                    },
                    child: Text(
                      'LOG OUT',
                      style: ShuttleTheme.bodyMd.copyWith(
                        color: ShuttleTheme.neonPink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'CLOSE',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: _isLoggedIn ? Colors.white70 : ShuttleTheme.neonPink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class ChangeLogEntry {
  final String date;
  final String title;
  final String description;

  ChangeLogEntry({
    required this.date,
    required this.title,
    required this.description,
  });

  Map<String, dynamic> toJson() => {
    'date': date,
    'title': title,
    'description': description,
  };

  factory ChangeLogEntry.fromJson(Map<String, dynamic> json) => ChangeLogEntry(
    date: json['date'] as String,
    title: json['title'] as String,
    description: json['description'] as String,
  );
}
