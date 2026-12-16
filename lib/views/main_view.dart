import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';
import 'dart:async';
import 'dart:convert';
import '../utils/sharing.dart';
import '../models/session_model.dart';
import '../utils/parser_engine.dart';
import '../theme.dart';
import '../widgets/accordion_input.dart';
import '../widgets/search_autocomplete.dart';
import '../widgets/schedule_card.dart';
import '../widgets/platform_image.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/manage_players_view.dart';
import '../widgets/manage_courts_view.dart';
import '../models/court_model.dart';
import '../utils/court_matcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../helpers/google_sso.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../utils/image_upload_helper.dart';
import '../utils/image_compressor.dart';

class MainView extends StatefulWidget {
  final String initialSharedText;
  final String initialInviteEmail;
  final String initialInviteClubId;
  const MainView({
    super.key,
    this.initialSharedText = '',
    this.initialInviteEmail = '',
    this.initialInviteClubId = '',
  });

  @override
  State<MainView> createState() => _MainViewState();
}

class _MainViewState extends State<MainView> {
  // Temporarily hide Create New Schedule tab and show Paste Schedule in this section.
  final bool _showCreateScheduleTab = false;
  int _currentTab = 0;
  List<BadmintonSession> _sessions = [];
  String _searchQuery = '';
  String _pastedText = '';
  bool _rememberSchedule = false;
  bool _filterIncompleteRoster = false;
  bool _filterMyGames = false;
  String _scheduleCategory = 'released'; // 'released', 'draft', or 'completed'
  String _createSelectedCurrency = 'SGD';

  Timer? _notificationSyncTimer;

  static const String _prefSessionsKey = 'shuttle_sessions';
  static const String _prefPastedTextKey = 'shuttle_pasted_text';
  static const String _prefRememberKey = 'shuttle_remember';
  static const String _prefChangeLogsKey = 'shuttle_change_logs';
  static const String _prefChangeLogsSeenKey = 'shuttle_changelogs_seen';

  List<ChangeLogEntry> _changeLogs = [];
  bool _changeLogsSeen = false;
  final Set<String> _collapsedDates = {};

  bool _isLoggedIn = false;
  String? _loggedInUser;
  String? _loginProvider;
  String? _loginEmail;
  String? _loginPicture;
  String _userRole = 'Player';
  bool _memberRequest = false;
  String _userNickname = '';
  bool _userHideEmail = false;
  String _userWhatsapp = '';
  String _clubId = '';
  String _clubName = '';
  String _clubSport = 'Badminton';
  String _registerSelectedSport = 'Badminton';
  List<CourtModel> _courts = [];
  final TextEditingController _clubNameController = TextEditingController();
  List<Map<String, String>> _availableClubs = [];
  String? _selectedClubId;
  bool _isFetchingClubs = false;
  bool _isRegisteringClub = false;
  Map<String, String> _playerWhatsappMap = {};
  Set<String> _sentReminderKeys = {};
  bool _showWhatsappRemindersSection = true;
  bool _showWhatsappRemindersForMembers = false;

  final TextEditingController _createDateController = TextEditingController();
  final TextEditingController _createTimeController = TextEditingController();
  final TextEditingController _createLocationController = TextEditingController();
  final TextEditingController _createCourtController = TextEditingController();
  final TextEditingController _createPriceController = TextEditingController();
  final TextEditingController _createMaxPlayersController = TextEditingController(text: '4');
  String _createSelectedStatus = 'draft';
  bool _createSelectedIsPrivate = true;
  String _createSelectedSport = 'Badminton';

  List<String> _notifications = [];
  bool _hasUnreadNotifications = false;

  static const String _googleClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
    defaultValue: '17735781926-2ret17cfqtret021ucf1kvsu9ihsnpol.apps.googleusercontent.com',
  );

  static const String _firebaseApiKey = 'AIzaSyByJGZFUWTFERkx7lwd5mCGyo87kQGXx-M';

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      registerGoogleSignInView((String name, String email, String picture) {
        _handleGoogleSignInSuccess(name, email, picture);
      });
    }
    _loadPreferences();
    _fetchGlobalSettings();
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
                  style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold,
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
    _createDateController.dispose();
    _createTimeController.dispose();
    _createLocationController.dispose();
    _createCourtController.dispose();
    _createPriceController.dispose();
    _createMaxPlayersController.dispose();
    _clubNameController.dispose();
    _textIntentSub?.cancel();
    _notificationSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    
    final String? changeLogsJson = prefs.getString(_prefChangeLogsKey);
    List<ChangeLogEntry> loadedLogs = [];
    if (changeLogsJson != null) {
      try {
        final List<dynamic> decoded = jsonDecode(changeLogsJson);
        loadedLogs = decoded.map((e) => ChangeLogEntry.fromJson(e)).toList();
      } catch (_) {}
    }

    final latestLogs = await _fetchChangelogsFromFirestore();
    bool forceResetSeen = false;
    if (latestLogs.isNotEmpty) {
      if (latestLogs.length != loadedLogs.length) {
        forceResetSeen = true;
      }
      loadedLogs = latestLogs;
      await prefs.setString(_prefChangeLogsKey, jsonEncode(loadedLogs.map((e) => e.toJson()).toList()));
    }

    if (loadedLogs.isEmpty) {
      loadedLogs = [
        ChangeLogEntry(
          date: '2026-08-07',
          title: 'Profile Nicknames & Hide Email Option',
          description: 'Implemented profile editing with unique Nicknames and a Hide Email option.\n\n[INSTRUCTIONS]: Click your profile avatar to configure.',
        )
      ];
    }

    if (forceResetSeen) {
      await prefs.setBool(_prefChangeLogsSeenKey, false);
    }
    final bool seen = forceResetSeen ? false : (prefs.getBool(_prefChangeLogsSeenKey) ?? false);
    final inviteEmailParam = widget.initialInviteEmail.trim().toLowerCase();
    if (inviteEmailParam.isNotEmpty) {
      await prefs.setString('pending_invite_email', inviteEmailParam);
    }
    final inviteClubParam = widget.initialInviteClubId.trim();
    if (inviteClubParam.isNotEmpty) {
      await prefs.setString('pending_invite_club_id', inviteClubParam);
    }
    final bool isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    final String? loggedInUser = prefs.getString('logged_in_user');
    final String? loginProvider = prefs.getString('login_provider');
    final String? loginEmail = prefs.getString('login_email');
    final String? loginPicture = prefs.getString('login_picture');
    final String userRole = prefs.getString('login_role') ?? 'Player';
    final bool memberRequest = prefs.getBool('login_member_request') ?? false;
    final String nickname = prefs.getString('login_nickname') ?? '';
    final bool hideEmail = prefs.getBool('login_hide_email') ?? false;
    final String whatsapp = prefs.getString('login_whatsapp') ?? '';
    final String clubId = prefs.getString('login_club_id') ?? '';

    String? resolvedPicture = loginPicture;
    if (isLoggedIn && (resolvedPicture == null || resolvedPicture.isEmpty)) {
      final pLower = (loginProvider ?? '').toLowerCase();
      if (pLower.contains('google')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c1/Google_%22G%22_logo.svg/1024px-Google_%22G%22_logo.svg.png';
      } else if (pLower.contains('meta') || pLower.contains('facebook')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b8/2021_Facebook_icon.svg/1024px-2021_Facebook_icon.svg.png';
      } else if (pLower.contains('x') || pLower.contains('twitter')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/5/57/X_logo_2023_%28white%29.svg/1024px-X_logo_2023_%28white%29.svg.png';
      } else if (pLower.contains('phone')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/6/6b/WhatsApp.svg/1024px-WhatsApp.svg.png';
      }
    }

    if (kIsWeb) {
      initializeGoogleSignIn(_googleClientId, (String name, String email, String picture) {
        _handleGoogleSignInSuccess(name, email, picture);
      });
    }

    final sentList = prefs.getStringList('sent_whatsapp_reminders') ?? [];
    final sentSet = sentList.toSet();

    setState(() {
      _changeLogs = loadedLogs;
      _changeLogsSeen = seen;
      _isLoggedIn = isLoggedIn;
      _loggedInUser = loggedInUser;
      _loginProvider = loginProvider;
      _loginEmail = loginEmail;
      _loginPicture = resolvedPicture;
      _userRole = userRole;
      _memberRequest = memberRequest;
      _userNickname = nickname;
      _userHideEmail = hideEmail;
      _userWhatsapp = whatsapp;
      _clubId = clubId;
      _sentReminderKeys = sentSet;
      _showWhatsappRemindersSection = prefs.getBool('show_whatsapp_reminders_section') ?? true;
      _rememberSchedule = prefs.getBool(_prefRememberKey) ?? false;
      final List<BadmintonSession> localPastedSessions;
      if (_rememberSchedule) {
        _pastedText = prefs.getString(_prefPastedTextKey) ?? '';
        final sessionsJson = prefs.getString(_prefSessionsKey) ?? '';
        if (sessionsJson.isNotEmpty) {
          localPastedSessions = BadmintonSession.decodeList(sessionsJson).where((s) => s.firestoreId == null).toList();
        } else {
          localPastedSessions = [];
        }
      } else {
        localPastedSessions = [];
      }
      _sessions = localPastedSessions;
    });

    if (clubId.isNotEmpty) {
      _fetchClubNameOfUser(clubId);
    }
    _fetchCourtsFromFirestore();

    _fetchSchedulesFromFirestore().then((firestoreSchedules) {
      if (mounted) {
        setState(() {
          final localPasted = _sessions.where((s) => s.firestoreId == null).toList();
          _sessions = [...localPasted, ...firestoreSchedules];
        });
      }
    });

    _fetchFirestoreUsers().then((users) {
      if (mounted) {
        setState(() {
          _playerWhatsappMap = {
            for (var u in users)
              if (u['nickname'] != null && u['nickname']!.isNotEmpty)
                u['nickname']!.toLowerCase(): u['whatsapp'] ?? ''
          };
        });
      }
    });

    if (isLoggedIn && loginEmail != null && loginEmail.isNotEmpty) {
      _fetchLatestRoleAndSetState(loginEmail).then((_) {
        _syncNotifications();
        _startNotificationPolling();
        _checkAndProcessInvite(loginEmail);
      });
    }
  }

  Future<void> _fetchLatestRoleAndSetState(String email) async {
    try {
      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final fields = data['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final roleVal = fields['role'] != null ? (fields['role']['stringValue'] as String?) : null;
          final reqVal = fields['memberRequest'] != null ? (fields['memberRequest']['booleanValue'] as bool? ?? false) : false;
          final nickVal = fields['nickname'] != null ? (fields['nickname']['stringValue'] as String? ?? '') : '';
          final hideEmailVal = fields['hideEmail'] != null ? (fields['hideEmail']['booleanValue'] as bool? ?? false) : false;
          final whatsappVal = fields['whatsapp'] != null ? (fields['whatsapp']['stringValue'] as String? ?? '') : '';
          final clubIdVal = fields['clubId'] != null ? (fields['clubId']['stringValue'] as String? ?? '') : '';
          final prefs = await SharedPreferences.getInstance();
          if (roleVal != null) {
            await prefs.setString('login_role', roleVal);
          }
          await prefs.setBool('login_member_request', reqVal);
          await prefs.setString('login_nickname', nickVal);
          await prefs.setBool('login_hide_email', hideEmailVal);
          await prefs.setString('login_whatsapp', whatsappVal);
          await prefs.setString('login_club_id', clubIdVal);
          if (mounted) {
            setState(() {
              if (roleVal != null) _userRole = roleVal;
              _memberRequest = reqVal;
              _userNickname = nickVal;
              _userHideEmail = hideEmailVal;
              _userWhatsapp = whatsappVal;
              _clubId = clubIdVal;
            });
            if (clubIdVal.isNotEmpty) {
              _fetchClubNameOfUser(clubIdVal);
            }
          }
        }
      } else if (response.statusCode == 404) {
        await _forceLogoutDeletedUser();
      }
    } catch (e) {
      print("Failed to fetch latest role on startup: $e");
    }
  }

  Future<bool> _validateSessionAndPermissions() async {
    if (!_isLoggedIn) return true;
    final email = _loginEmail;
    if (email == null || email.isEmpty) return true;

    try {
      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 4));

      if (response.statusCode == 404) {
        await _forceLogoutDeletedUser();
        return false;
      } else if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final fields = data['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final role = (fields['role'] != null)
              ? (fields['role']['stringValue'] as String? ?? 'Player')
              : 'Player';
          final reqVal = (fields['memberRequest'] != null)
              ? (fields['memberRequest']['booleanValue'] as bool? ?? false)
              : false;
          final clubIdVal = (fields['clubId'] != null)
              ? (fields['clubId']['stringValue'] as String? ?? '')
              : '';

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('login_role', role);
          await prefs.setBool('login_member_request', reqVal);
          await prefs.setString('login_club_id', clubIdVal);

          if (mounted && (role != _userRole || reqVal != _memberRequest || clubIdVal != _clubId)) {
            setState(() {
              _userRole = role;
              _memberRequest = reqVal;
              _clubId = clubIdVal;
            });
          }
          _syncNotifications();
        }
        return true;
      }
    } catch (e) {
      print("Session check error: $e");
    }
    return true;
  }

  Future<void> _syncNotifications() async {
    if (!_isLoggedIn) {
      if (mounted) {
        setState(() {
          _notifications = [];
          _hasUnreadNotifications = false;
        });
      }
      return;
    }

    final email = _loginEmail;
    if (email == null || email.isEmpty) return;

    List<String> newNotifications = [];
    bool hasUnread = false;

    try {
      if (_userRole == 'Admin') {
        final response = await http.get(Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users?key=$_firebaseApiKey'
        )).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final docs = data['documents'] as List<dynamic>?;
          if (docs != null) {
            for (var doc in docs) {
              final fields = doc['fields'] as Map<String, dynamic>?;
              if (fields != null) {
                final role = (fields['role'] != null)
                    ? (fields['role']['stringValue'] as String? ?? 'Player')
                    : 'Player';
                final isPending = (fields['memberRequest'] != null)
                    ? (fields['memberRequest']['booleanValue'] as bool? ?? false)
                    : false;

                if (role == 'Player' && isPending) {
                  final namePath = doc['name'] as String;
                  final uEmail = namePath.split('/').last;
                  newNotifications.add('Admission Request: $uEmail is asking for club admission.');
                  hasUnread = true;
                }
              }
            }
          }
        }
      } else {
        final encodedEmail = Uri.encodeComponent(email);
        final response = await http.get(Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?key=$_firebaseApiKey'
        )).timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final fields = data['fields'] as Map<String, dynamic>?;
          if (fields != null) {
            final notifyAdmitted = (fields['admittedNotification'] != null)
                ? (fields['admittedNotification']['booleanValue'] as bool? ?? false)
                : false;
            final notifyDemoted = (fields['demotedNotification'] != null)
                ? (fields['demotedNotification']['booleanValue'] as bool? ?? false)
                : false;
            final notifyRejected = (fields['rejectedNotification'] != null)
                ? (fields['rejectedNotification']['booleanValue'] as bool? ?? false)
                : false;
            if (notifyAdmitted && _userRole == 'Member') {
              newNotifications.add('Congratulations! You have been admitted as a Club Member!');
              hasUnread = true;
            }
            if (notifyDemoted && _userRole == 'Player') {
              newNotifications.add('Attention: Your role has been demoted to Player.');
              hasUnread = true;
            }
            if (notifyRejected && _userRole == 'Player') {
              newNotifications.add('Your request for membership has been rejected.');
              hasUnread = true;
            }
          }
        }
      }
      
      if (mounted) {
        setState(() {
          _notifications = newNotifications;
          _hasUnreadNotifications = hasUnread;
        });
      }
    } catch (e) {
      print("Sync notifications error: $e");
    }
  }

  void _startNotificationPolling() {
    _notificationSyncTimer?.cancel();
    _notificationSyncTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_isLoggedIn) {
        _syncNotifications();
      }
    });
  }

  void _stopNotificationPolling() {
    _notificationSyncTimer?.cancel();
  }

  Future<void> _clearPlayerNotifications() async {
    final email = _loginEmail;
    if (email == null || email.isEmpty) return;
    try {
      final encodedEmail = Uri.encodeComponent(email);
      await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?updateMask.fieldPaths=admittedNotification&updateMask.fieldPaths=demotedNotification&updateMask.fieldPaths=rejectedNotification&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'admittedNotification': {
              'booleanValue': false
            },
            'demotedNotification': {
              'booleanValue': false
            },
            'rejectedNotification': {
              'booleanValue': false
            }
          }
        })
      ).timeout(const Duration(seconds: 4));
    } catch (e) {
      print("Error clearing notifications: $e");
    }
  }

  Future<void> _forceLogoutDeletedUser() async {
    _stopNotificationPolling();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('is_logged_in');
    await prefs.remove('logged_in_user');
    await prefs.remove('login_provider');
    await prefs.remove('login_email');
    await prefs.remove('login_picture');
    await prefs.remove('login_role');
    await prefs.remove('login_member_request');
    await prefs.remove('login_whatsapp');
    await prefs.remove('login_club_id');

    if (mounted) {
      setState(() {
        _isLoggedIn = false;
        _loggedInUser = null;
        _loginProvider = null;
        _loginEmail = null;
        _loginPicture = null;
        _userRole = 'Player';
        _memberRequest = false;
        _userWhatsapp = '';
        _clubId = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Your account has been deleted by an administrator. You have been logged out.'),
          backgroundColor: ShuttleTheme.neonPink,
          duration: Duration(seconds: 5),
        ),
      );
    }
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



  void _processPastedSchedule(String text, bool remember) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    setState(() {
      _pastedText = text;
      _rememberSchedule = remember;
      final createdSchedules = _sessions.where((s) => s.firestoreId != null).toList();
      final parsed = ParserEngine.parse(text, sport: _clubSport);
      final autoDetected = parsed.map((s) {
        final matchedCourt = CourtMatcher.findBestMatch('${s.location} ${s.court}', _courts, sport: _clubSport, minThreshold: 0.70);
        if (matchedCourt != null) {
          return s.copyWith(location: matchedCourt.name);
        }
        return s;
      }).toList();
      _sessions = [...autoDetected, ...createdSchedules];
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
              style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold),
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
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefPastedTextKey);
    await prefs.setBool(_prefRememberKey, false);

    setState(() {
      _pastedText = '';
      _rememberSchedule = false;
      _sessions = _sessions.where((s) => s.firestoreId != null).toList();
      _searchQuery = '';
      _filterIncompleteRoster = false;
      _filterMyGames = false;
    });

    await prefs.setString(_prefSessionsKey, BadmintonSession.encodeList(_sessions));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.delete_sweep_outlined, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Schedule cleared.',
                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold),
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

    if (_userRole != 'Admin' && _scheduleCategory == 'draft') {
      _scheduleCategory = 'released';
    }

    if (_filterIncompleteRoster) {
      filtered = filtered.where((session) => session.isIncomplete).toList();
    }

    if (_scheduleCategory == 'released') {
      filtered = filtered.where((session) => !_isSessionCompleted(session) && session.status == 'released' && session.isPrivate).toList();
    } else if (_scheduleCategory == 'public') {
      filtered = filtered.where((session) => !_isSessionCompleted(session) && session.status == 'released' && !session.isPrivate).toList();
    } else if (_scheduleCategory == 'draft') {
      filtered = filtered.where((session) => !_isSessionCompleted(session) && session.status == 'draft').toList();
    } else { // 'completed'
      filtered = filtered.where((session) => _isSessionCompleted(session)).toList();
      if (_userRole != 'Admin' && _userRole != 'Member') {
        filtered = filtered.where((session) => session.status == 'released').toList();
      }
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

    // Sort ASC by date and time
    filtered.sort((a, b) {
      final dtA = _getSessionDateTime(a);
      final dtB = _getSessionDateTime(b);
      return dtA.compareTo(dtB);
    });

    return filtered;
  }

  void _releaseSession(BadmintonSession session) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    if (_isSessionCompleted(session)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Completed schedules cannot be released.'),
          backgroundColor: ShuttleTheme.neonPink,
        ),
      );
      return;
    }

    setState(() {
      final index = _sessions.indexOf(session);
      if (index != -1) {
        _sessions[index] = session.copyWith(status: 'released');
      }
      final buffer = StringBuffer();
      for (var s in _sessions) {
        buffer.writeln(s.toRawTextBlock());
        buffer.writeln();
      }
      _pastedText = buffer.toString();
    });
    await _savePreferences();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Schedule released successfully! It is now visible to all members.'),
        backgroundColor: ShuttleTheme.neonTeal,
      ),
    );
  }

  void _addSessionToFirestore(BadmintonSession session) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    final bool isDuplicate = _sessions.any((s) =>
        s.firestoreId != null &&
        s.date.trim().toLowerCase() == session.date.trim().toLowerCase() &&
        s.location.trim().toLowerCase() == session.location.trim().toLowerCase() &&
        s.time.trim().toLowerCase() == session.time.trim().toLowerCase());

    if (isDuplicate) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: ShuttleTheme.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
            ),
            title: Text(
              'DUPLICATE SCHEDULE',
              style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold),
            ),
            content: Text(
              'A schedule with the same Date, Venue, and Time already exists in Firestore. Duplicates are not allowed.',
              style: TextStyle(color: ShuttleTheme.onBackground),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('OK', style: TextStyle(color: ShuttleTheme.neonTeal)),
              ),
            ],
          ),
        );
      }
      return;
    }

    final isLinked = _courts.isEmpty || CourtMatcher.isCourtLinked(session, _courts);
    if (!isLinked && mounted) {
      final shouldProceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
            side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
          ),
          title: Row(
            children: [
              Icon(Icons.info_outline, color: ShuttleTheme.neonPink, size: 24),
              const SizedBox(width: 8),
              Text(
                'UNLINKED COURT VENUE',
                style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ],
          ),
          content: Text(
            'This schedule\'s court venue ("${session.location}") is not yet linked to any registered court in Court Management.\n\nYou can edit this schedule now to link it to the correct venue, or proceed saving anyway.',
            style: TextStyle(color: ShuttleTheme.onBackground),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
                _showEditScheduleDialog(session);
              },
              child: Text('EDIT SCHEDULE', style: TextStyle(color: ShuttleTheme.neonTeal, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ShuttleTheme.neonPink,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('SAVE ANYWAY', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (shouldProceed != true) return;
    }

    final docId = await _saveScheduleToFirestore(session);
    if (docId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save schedule to Firestore. Check connection.'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
      return;
    }

    setState(() {
      final idx = _sessions.indexOf(session);
      if (idx != -1) {
        _sessions[idx] = session.copyWith(firestoreId: docId);
      }
    });

    await _savePreferences();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Schedule successfully added to Firestore!'),
          backgroundColor: ShuttleTheme.neonTeal,
        ),
      );
    }
  }

  void _toggleSessionStatus(BadmintonSession session) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    final newStatus = session.status == 'draft' ? 'released' : 'draft';
    final updatedSession = session.copyWith(status: newStatus);

    if (session.firestoreId != null) {
      final success = await _updateScheduleInFirestore(updatedSession);
      if (!success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to update status on Firestore.'),
              backgroundColor: ShuttleTheme.neonPink,
            ),
          );
        }
        return;
      }
    }

    setState(() {
      final idx = _sessions.indexOf(session);
      if (idx != -1) {
        _sessions[idx] = updatedSession;
      }
    });
    await _savePreferences();

    final firestoreSchedules = await _fetchSchedulesFromFirestore();
    if (mounted) {
      setState(() {
        final localPasted = _sessions.where((s) => s.firestoreId == null).toList();
        _sessions = [...localPasted, ...firestoreSchedules];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status toggled to ${newStatus.toUpperCase()}!'),
          backgroundColor: ShuttleTheme.neonTeal,
        ),
      );
    }
  }

  Future<BadmintonSession?> _syncSingleScheduleFromFirestore(BadmintonSession session) async {
    if (session.firestoreId == null) return session;
    try {
      final response = await http.get(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/${session.firestoreId}?key=$_firebaseApiKey'
        )
      ).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final doc = jsonDecode(response.body);
        final fields = doc['fields'] as Map?;
        if (fields != null && fields['jsonString'] != null) {
          final jsonStr = fields['jsonString']['stringValue'] as String;
          final sessionMap = jsonDecode(jsonStr) as Map<String, dynamic>;
          sessionMap['firestoreId'] = session.firestoreId;
          final updated = BadmintonSession.fromJson(sessionMap);
          
          setState(() {
            final idx = _sessions.indexWhere((s) => s.firestoreId == session.firestoreId);
            if (idx != -1) {
              _sessions[idx] = updated;
            }
          });
          return updated;
        }
      }
    } catch (e) {
      print("Failed to sync single schedule: $e");
    }
    return session;
  }

  void _addPendingPlayerToSession(BadmintonSession session, String playerName) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    final latestSession = await _syncSingleScheduleFromFirestore(session) ?? session;

    if (_isSessionCompleted(latestSession)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Completed schedules cannot be modified.'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
      return;
    }

    final cleanName = playerName.trim();
    if (latestSession.players.any((p) => p.trim().toLowerCase() == cleanName.toLowerCase()) ||
        latestSession.pendingPlayers.any((p) => p.trim().toLowerCase() == cleanName.toLowerCase())) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: ShuttleTheme.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
            ),
            title: Text(
              'DUPLICATE PLAYER',
              style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold),
            ),
            content: Text('"$playerName" is already in the roster for this session.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('OK', style: TextStyle(color: ShuttleTheme.neonTeal)),
              ),
            ],
          ),
        );
      }
      return;
    }

    setState(() {
      final newPending = List<String>.from(latestSession.pendingPlayers)..add(playerName);
      final updatedSession = latestSession.copyWith(pendingPlayers: newPending);
      
      final index = _sessions.indexWhere((s) => s.firestoreId == latestSession.firestoreId && s.date == latestSession.date && s.time == latestSession.time);
      if (index != -1) {
        _sessions[index] = updatedSession;
        _saveUpdatedSession(updatedSession);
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
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    final latestSession = await _syncSingleScheduleFromFirestore(session) ?? session;

    if (_isSessionCompleted(latestSession)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Completed schedules cannot be modified.'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
      return;
    }

    final cleanName = playerName.trim();
    if (latestSession.players.any((p) => p.trim().toLowerCase() == cleanName.toLowerCase()) ||
        latestSession.pendingPlayers.any((p) => p.trim().toLowerCase() == cleanName.toLowerCase())) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: ShuttleTheme.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
            ),
            title: Text(
              'DUPLICATE PLAYER',
              style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold),
            ),
            content: Text('"$playerName" is already in the roster for this session.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('OK', style: TextStyle(color: ShuttleTheme.neonTeal)),
              ),
            ],
          ),
        );
      }
      return;
    }

    int targetIndex = index;
    if (index >= 0 && index < latestSession.players.length && latestSession.players[index].isNotEmpty) {
      final firstEmptyIdx = latestSession.players.indexOf('');
      if (firstEmptyIdx != -1) {
        targetIndex = firstEmptyIdx;
      } else {
        targetIndex = -1;
      }
    }

    if (targetIndex == -1) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) {
            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
              ),
              title: Text(
                'ROSTER FULL',
                style: ShuttleTheme.headlineSm.copyWith(color: ShuttleTheme.neonPink, fontWeight: FontWeight.w900),
              ),
              content: Text(
                'The regular roster for this session is already full. Would you like to join the pending roster instead?',
                style: ShuttleTheme.bodyMd,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('CANCEL', style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.6))),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _addPendingPlayerToSession(latestSession, playerName);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ShuttleTheme.neonTeal,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('JOIN PENDING'),
                ),
              ],
            );
          },
        );
      }
      return;
    }

    setState(() {
      final indexInSessions = _sessions.indexWhere((s) => s.firestoreId == latestSession.firestoreId && s.date == latestSession.date && s.time == latestSession.time);
      if (indexInSessions == -1) return;

      final currentSession = _sessions[indexInSessions];
      final newPlayers = List<String>.from(latestSession.players);
      
      if (targetIndex >= 0 && targetIndex < newPlayers.length) {
        newPlayers[targetIndex] = playerName;
      }
      
      final updatedSession = currentSession.copyWith(players: newPlayers);
      _sessions[indexInSessions] = updatedSession;
      _saveUpdatedSession(updatedSession);
      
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
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;

    final String oldText = _pastedText;
    final latestSession = await _syncSingleScheduleFromFirestore(session) ?? session;

    if (_isSessionCompleted(latestSession)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Completed schedules cannot be modified.'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
      return;
    }

    final bool stillExists = isPending 
        ? latestSession.pendingPlayers.contains(playerName)
        : latestSession.players.contains(playerName);

    if (!stillExists) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) {
            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
              ),
              title: Text(
                'ROSTER UPDATE',
                style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold),
              ),
              content: Text(
                'The player "$playerName" has already been removed from this session by another user.',
                style: TextStyle(color: ShuttleTheme.onBackground),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('OK', style: TextStyle(color: ShuttleTheme.neonTeal)),
                ),
              ],
            );
          },
        );
      }
      return;
    }

    setState(() {
      final index = _sessions.indexWhere((s) => s.firestoreId == latestSession.firestoreId && s.date == latestSession.date && s.time == latestSession.time);
      if (index == -1) return;

      BadmintonSession updatedSession;

      if (isPending) {
        final newPending = List<String>.from(latestSession.pendingPlayers)..remove(playerName);
        updatedSession = latestSession.copyWith(pendingPlayers: newPending);
      } else {
        final newPlayers = List<String>.from(latestSession.players);
        final playerIndex = newPlayers.indexOf(playerName);
        if (playerIndex != -1) {
          if (latestSession.pendingPlayers.isNotEmpty) {
            final promotedPlayer = latestSession.pendingPlayers.first;
            newPlayers[playerIndex] = promotedPlayer;
            final newPending = List<String>.from(latestSession.pendingPlayers)..removeAt(0);
            updatedSession = latestSession.copyWith(players: newPlayers, pendingPlayers: newPending);
            
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('"$promotedPlayer" has been auto-promoted to the regular roster!'),
                    backgroundColor: ShuttleTheme.neonTeal,
                  ),
                );
              }
            });
          } else {
            newPlayers[playerIndex] = '';
            updatedSession = latestSession.copyWith(players: newPlayers);
          }
        } else {
          updatedSession = latestSession;
        }
      }

      _sessions[index] = updatedSession;
      _saveUpdatedSession(updatedSession);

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
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final bool isDesktop = screenWidth > 800;

    return Scaffold(
      backgroundColor: ShuttleTheme.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64.0),
        child: Container(
          decoration: BoxDecoration(
            color: ShuttleTheme.surfaceContainerLowest,
            border: Border(
              bottom: BorderSide(color: ShuttleTheme.neonPink.withValues(alpha: 0.2), width: 1.2),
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
                    Icon(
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
                if (isDesktop && _isLoggedIn)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _buildDesktopTabs(),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            Icons.article_outlined,
                            color: ShuttleTheme.onBackground,
                            size: 24,
                          ),
                          if (!_changeLogsSeen)
                            Positioned(
                              right: -2,
                              top: -2,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: ShuttleTheme.neonYellow,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () {
                        setState(() {
                          _changeLogsSeen = true;
                          _markChangelogsAsSeen();
                        });
                        _showChangelogsDialog();
                      },
                    ),
                    if (_isLoggedIn) ...[
                      const SizedBox(width: 16),
                      IconButton(
                        icon: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              Icons.notifications_outlined,
                              color: ShuttleTheme.onBackground,
                              size: 24,
                            ),
                            if (_hasUnreadNotifications)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: ShuttleTheme.neonPink,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: _showNotificationsDialog,
                      ),
                    ],
                    const SizedBox(width: 16),
                    GestureDetector(
                      onTap: _showProfileDialog,
                      child: _isLoggedIn && _loginPicture != null && _loginPicture!.isNotEmpty
                          ? Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _getProviderColor(_loginProvider),
                                  width: 1.5,
                                ),
                                image: DecorationImage(
                                  image: NetworkImage(_loginPicture!),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.account_circle_outlined,
                              color: ShuttleTheme.neonTeal,
                              size: 26,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: isDesktop
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: _buildBody(),
              ),
            )
          : _buildBody(),
      bottomNavigationBar: (isDesktop || !_isLoggedIn)
          ? null
          : BottomNavBar(
              currentIndex: _currentTab,
              isAdmin: _userRole == 'Admin',
              showCreateScheduleTab: _showCreateScheduleTab,
              onTap: (index) {
                setState(() {
                  _currentTab = index;
                });
              },
            ),
    );
  }

  List<Widget> _buildDesktopTabs() {
    final bool isAdmin = _userRole == 'Admin';
    final List<Map<String, dynamic>> tabs = [
      {
        'index': 0,
        'label': 'Schedule',
        'icon': Icons.calendar_today_outlined,
      },
      if (isAdmin) ...[
        if (_showCreateScheduleTab)
          {
            'index': 1,
            'label': 'Create Schedule',
            'icon': Icons.add_box_outlined,
          }
        else
          {
            'index': 1,
            'label': 'Paste Schedule',
            'icon': Icons.content_paste_outlined,
          },
        {
          'index': 2,
          'label': 'Courts',
          'icon': Icons.stadium_outlined,
        },
        {
          'index': 3,
          'label': 'Manage Club',
          'icon': Icons.admin_panel_settings_outlined,
        },
        {
          'index': 4,
          'label': 'Payments',
          'icon': Icons.receipt_long_outlined,
        },
      ] else ...[
        {
          'index': 1,
          'label': 'Payments',
          'icon': Icons.receipt_long_outlined,
        },
        {
          'index': 2,
          'label': 'Info',
          'icon': Icons.help_outline_outlined,
        },
      ],
    ];

    return tabs.map((tab) {
      final int idx = tab['index'] as int;
      final String label = tab['label'] as String;
      final IconData icon = tab['icon'] as IconData;
      final bool isActive = _currentTab == idx;

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: InkWell(
          onTap: () {
            setState(() {
              _currentTab = idx;
            });
          },
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusFull),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            decoration: BoxDecoration(
              color: isActive ? ShuttleTheme.neonPink : Colors.transparent,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusFull),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: isActive ? Colors.white : ShuttleTheme.secondary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: ShuttleTheme.bodyMd.copyWith(
                    color: isActive ? Colors.white : ShuttleTheme.secondary,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  bool get _hasWriteAccess => _isLoggedIn && (_userRole == 'Admin' || _userRole == 'Member');

  Widget _buildClubRegistrationScreen() {
    return StatefulBuilder(
      builder: (context, setStateScreen) {
        if (_memberRequest && _clubId.isNotEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: ShuttleTheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                  border: Border.all(color: ShuttleTheme.neonYellow.withValues(alpha: 0.3)),
                ),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hourglass_empty, size: 64, color: ShuttleTheme.neonYellow),
                    const SizedBox(height: 16),
                    Text(
                      'ADMISSION REQUEST PENDING',
                      style: ShuttleTheme.headlineSm.copyWith(
                        color: ShuttleTheme.neonYellow,
                        fontWeight: FontWeight.w900,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Your request to join the club (ID: $_clubId) is pending approval from the club Admin.\n\nOnce approved, you will be admitted as a Club Member.',
                      style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.7)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: ShuttleTheme.neonPink),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                      onPressed: () async {
                        final success = await _requestToJoinClub(''); // Clear request
                        if (success) {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool('login_member_request', false);
                          await prefs.setString('login_club_id', '');
                          setState(() {
                            _memberRequest = false;
                            _clubId = '';
                            _clubName = '';
                          });
                        }
                      },
                      child: Text(
                        'CANCEL REQUEST',
                        style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonPink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GET STARTED',
                style: ShuttleTheme.headlineMd.copyWith(
                  color: ShuttleTheme.neonTeal,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You are currently logged in as a Player. To use the application, you can either register a new club (and become its admin) or join an existing club.',
                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.7)),
              ),
              const SizedBox(height: 24),
              // Register Club Card
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: ShuttleTheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                  border: Border.all(color: ShuttleTheme.neonPink.withValues(alpha: 0.3)),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'REGISTER A NEW CLUB',
                      style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonPink, fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _clubNameController,
                      style: TextStyle(color: ShuttleTheme.onBackground),
                      decoration: InputDecoration(
                        labelText: 'Club Name',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.neonPink),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _registerSelectedSport,
                      dropdownColor: ShuttleTheme.surfaceContainerLowest,
                      style: TextStyle(color: ShuttleTheme.onBackground),
                      decoration: InputDecoration(
                        labelText: 'Club Sports Category',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.neonPink),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Badminton', child: Text('Badminton')),
                        DropdownMenuItem(value: 'Pickleball', child: Text('Pickleball')),
                        DropdownMenuItem(value: 'Tennis', child: Text('Tennis')),
                        DropdownMenuItem(value: 'Squash', child: Text('Squash')),
                        DropdownMenuItem(value: 'Table Tennis', child: Text('Table Tennis')),
                        DropdownMenuItem(value: 'Basketball', child: Text('Basketball')),
                        DropdownMenuItem(value: 'Volleyball', child: Text('Volleyball')),
                        DropdownMenuItem(value: 'Padel', child: Text('Padel')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setStateScreen(() {
                            _registerSelectedSport = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ShuttleTheme.neonPink,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                          ),
                        ),
                        onPressed: _isRegisteringClub ? null : () async {
                          final name = _clubNameController.text.trim();
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text('Please enter a club name.'),
                                backgroundColor: ShuttleTheme.neonPink,
                              ),
                            );
                            return;
                          }
                          setStateScreen(() {
                            _isRegisteringClub = true;
                          });
                          final clubId = await _createClubInFirestore(name, sport: _registerSelectedSport);
                          if (clubId != null) {
                            final success = await _updateFirestoreUserRoleAndClub(_loginEmail!, 'Admin', clubId);
                            if (success) {
                              final prefs = await SharedPreferences.getInstance();
                              await prefs.setString('login_role', 'Admin');
                              await prefs.setString('login_club_id', clubId);
                              setState(() {
                                _userRole = 'Admin';
                                _clubId = clubId;
                                _clubName = name;
                                _clubSport = _registerSelectedSport;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Successfully registered club "$name"!'),
                                  backgroundColor: ShuttleTheme.neonTeal,
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Failed to update user role to Admin.'),
                                  backgroundColor: ShuttleTheme.neonPink,
                                ),
                              );
                            }
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text('Failed to create club. Please try again.'),
                                backgroundColor: ShuttleTheme.neonPink,
                              ),
                            );
                          }
                          setStateScreen(() {
                            _isRegisteringClub = false;
                          });
                        },
                        child: _isRegisteringClub
                            ? const CircularProgressIndicator(color: Colors.white)
                            : Text(
                                'REGISTER CLUB',
                                style: ShuttleTheme.labelCaps.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Join Club Card
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: ShuttleTheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                  border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.3)),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'JOIN AN EXISTING CLUB',
                      style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonTeal, fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    if (_isFetchingClubs)
                      const Center(child: CircularProgressIndicator())
                    else if (_availableClubs.isEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No clubs available to join.',
                            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.6)),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: ShuttleTheme.neonTeal),
                            onPressed: () async {
                              setStateScreen(() {
                                _isFetchingClubs = true;
                              });
                              final clubs = await _fetchClubsFromFirestore();
                              setStateScreen(() {
                                _availableClubs = clubs;
                                _isFetchingClubs = false;
                              });
                            },
                            child: const Text('REFRESH CLUBS'),
                          ),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            dropdownColor: ShuttleTheme.surfaceContainerLowest,
                            value: _selectedClubId,
                            style: TextStyle(color: ShuttleTheme.onBackground),
                            decoration: InputDecoration(
                              labelText: 'Select Club',
                              labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                              enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                              ),
                            ),
                            items: _availableClubs.map((club) {
                              return DropdownMenuItem<String>(
                                value: club['id'],
                                child: Text(club['name'] ?? '', style: TextStyle(color: ShuttleTheme.onBackground)),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setStateScreen(() {
                                _selectedClubId = val;
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ShuttleTheme.neonTeal,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                                ),
                              ),
                              onPressed: _selectedClubId == null ? null : () async {
                                final selectedClubName = _availableClubs.firstWhere((c) => c['id'] == _selectedClubId)['name'];
                                final success = await _requestToJoinClub(_selectedClubId!);
                                if (success) {
                                  final prefs = await SharedPreferences.getInstance();
                                  await prefs.setBool('login_member_request', true);
                                  await prefs.setString('login_club_id', _selectedClubId!);
                                  setState(() {
                                    _memberRequest = true;
                                    _clubId = _selectedClubId!;
                                    _clubName = selectedClubName ?? '';
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Requested to join "$selectedClubName" successfully!'),
                                      backgroundColor: ShuttleTheme.neonTeal,
                                    ),
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: const Text('Failed to submit admission request.'),
                                      backgroundColor: ShuttleTheme.neonPink,
                                    ),
                                  );
                                }
                              },
                              child: Text(
                                'REQUEST TO JOIN',
                                style: ShuttleTheme.labelCaps.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEnticingLoginPage() {
    final bool hasPendingInvite = widget.initialInviteClubId.isNotEmpty || widget.initialInviteEmail.isNotEmpty;
    
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: ShuttleTheme.marginMobile,
        vertical: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Pending Invite Banner (if applicable)
          if (hasPendingInvite) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    ShuttleTheme.neonYellow.withValues(alpha: 0.15),
                    ShuttleTheme.neonTeal.withValues(alpha: 0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                border: Border.all(
                  color: ShuttleTheme.neonYellow.withValues(alpha: 0.6),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: ShuttleTheme.neonYellow.withValues(alpha: 0.1),
                    blurRadius: 12,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ShuttleTheme.neonYellow.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.mail_rounded, color: ShuttleTheme.neonYellow, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CLUB INVITATION WAITING!',
                          style: ShuttleTheme.labelCaps.copyWith(
                            color: ShuttleTheme.neonYellow,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'You were invited to join a club! Sign in with Google below to accept and gain instant access to your club schedule.',
                          style: ShuttleTheme.bodySm.copyWith(
                            color: ShuttleTheme.onBackground.withValues(alpha: 0.9),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 2. Hero Section
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  ShuttleTheme.surfaceContainerLowest,
                  ShuttleTheme.surfaceContainerLow,
                ],
              ),
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              border: Border.all(
                color: ShuttleTheme.neonPink.withValues(alpha: 0.35),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: ShuttleTheme.neonPink.withValues(alpha: 0.08),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              children: [
                // Top Icon Badge
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        ShuttleTheme.neonPink.withValues(alpha: 0.3),
                        ShuttleTheme.neonTeal.withValues(alpha: 0.2),
                      ],
                    ),
                    border: Border.all(
                      color: ShuttleTheme.neonPink,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: ShuttleTheme.neonPink.withValues(alpha: 0.35),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      Icons.sports_tennis_rounded,
                      color: ShuttleTheme.neonPink,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'PLAY PLAY LAH!',
                  textAlign: TextAlign.center,
                  style: ShuttleTheme.headlineLg.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: ShuttleTheme.onBackground,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Your All-In-One Racket Sports & Court Schedule Companion',
                  textAlign: TextAlign.center,
                  style: ShuttleTheme.bodyMd.copyWith(
                    color: ShuttleTheme.neonTeal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Only registered members can view live court sessions, reserve slots, join club rosters, and receive instant match alerts.',
                  textAlign: TextAlign.center,
                  style: ShuttleTheme.bodySm.copyWith(
                    color: ShuttleTheme.onBackground.withValues(alpha: 0.75),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 3. Fast Sign-In Card (Prominent CTA)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              border: Border.all(
                color: ShuttleTheme.neonTeal.withValues(alpha: 0.5),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: ShuttleTheme.neonTeal.withValues(alpha: 0.12),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_open_rounded, color: ShuttleTheme.neonTeal, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'SIGN IN TO GET STARTED',
                      style: ShuttleTheme.headlineSm.copyWith(
                        color: ShuttleTheme.neonTeal,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Sign in with your Google account for instant one-tap access. No passwords required.',
                  style: ShuttleTheme.bodySm.copyWith(
                    color: ShuttleTheme.onBackground.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 16),
                if (kIsWeb) ...[
                  Container(
                    height: 46,
                    alignment: Alignment.center,
                    child: const HtmlElementView(viewType: 'google-signin-button'),
                  ),
                  if (_googleClientId.contains('xxxxxx')) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: ShuttleTheme.neonYellow.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                        border: Border.all(color: ShuttleTheme.neonYellow.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: ShuttleTheme.neonYellow, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Default placeholder Client ID is active. Configure your valid Client ID inside the root .env file and relaunch the app to avoid 401 errors. Make sure to add "${getPlatformOrigin()}" to your Authorized JavaScript Origins.',
                              style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.neonYellow, fontSize: 10),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ] else ...[
                  _buildSSOButton(
                    provider: 'Google Sign In',
                    icon: Icons.g_mobiledata,
                    color: ShuttleTheme.neonYellow,
                    onTap: () => _handleMockLogin('Google', 'Google Player'),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.verified_user_outlined, size: 14, color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                    const SizedBox(width: 6),
                    Text(
                      '100% Free • Safe Google SSO • Instant Activation',
                      style: ShuttleTheme.bodySm.copyWith(
                        fontSize: 11,
                        color: ShuttleTheme.onBackground.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // 4. Enticing Registered User Benefits Showcase
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: ShuttleTheme.neonPink,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'WHY SIGN IN? EXCLUSIVE MEMBER BENEFITS',
                style: ShuttleTheme.labelCaps.copyWith(
                  color: ShuttleTheme.neonPink,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Benefits List
          _buildBenefitItem(
            icon: Icons.calendar_month_rounded,
            color: ShuttleTheme.neonPink,
            title: 'Live Court Schedules & Availability',
            description: 'View real-time court schedules, assigned slot times, location details, and open player vacancies across all your sports clubs.',
          ),
          const SizedBox(height: 12),
          _buildBenefitItem(
            icon: Icons.touch_app_rounded,
            color: ShuttleTheme.neonTeal,
            title: 'Instant RSVPs & Transparent Queues',
            description: 'Claim your court spot with a single tap or join waitlists. No more double bookings or messy WhatsApp text-based lists.',
          ),
          const SizedBox(height: 12),
          _buildBenefitItem(
            icon: Icons.notifications_active_rounded,
            color: ShuttleTheme.neonYellow,
            title: 'Automated Match Alerts & Reminders',
            description: 'Receive proactive match alerts and WhatsApp notifications for upcoming sessions so you never miss a game.',
          ),
          const SizedBox(height: 12),
          _buildBenefitItem(
            icon: Icons.groups_rounded,
            color: ShuttleTheme.neonTeal,
            title: 'Dedicated Club Hubs & Multi-Sport Play',
            description: 'Join badminton, pickleball, tennis, squash, and padel clubs with private rosters and custom court setups.',
          ),
          const SizedBox(height: 12),
          _buildBenefitItem(
            icon: Icons.qr_code_2_rounded,
            color: ShuttleTheme.neonPink,
            title: 'Transparent Fee & Payment Tracking',
            description: 'Easily track session rates, scan organizer DuitNow/bank QR codes directly, and view verified payment statuses.',
          ),
          const SizedBox(height: 12),
          _buildBenefitItem(
            icon: Icons.badge_rounded,
            color: ShuttleTheme.neonYellow,
            title: 'Custom Gamer Profile & Privacy Control',
            description: 'Set your in-game nickname, choose your favorite cyber/dark UI theme, and keep your email completely private from other players.',
          ),

          const SizedBox(height: 28),

          // 5. Theme Preview & Switcher
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              border: Border.all(
                color: ShuttleTheme.onBackground.withValues(alpha: 0.12),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.palette_outlined, size: 18, color: ShuttleTheme.neonTeal),
                    const SizedBox(width: 8),
                    Text(
                      'PREVIEW APP THEMES',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: ShuttleTheme.neonTeal,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildThemeChip('Cyber Glow', ShuttleThemeMode.cyber, ShuttleTheme.neonPink),
                    _buildThemeChip('Dark Mode', ShuttleThemeMode.dark, ShuttleTheme.neonTeal),
                    _buildThemeChip('Plain (Light)', ShuttleThemeMode.plain, ShuttleTheme.neonYellow),
                    _buildThemeChip('High Contrast', ShuttleThemeMode.contrast, Colors.white),
                    _buildThemeChip('White Christmas', ShuttleThemeMode.whiteChristmas, const Color(0xFFDC2626)),
                    _buildThemeChip('Red Christmas', ShuttleThemeMode.redChristmas, const Color(0xFFFF4D4D)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Footer
          Center(
            child: TextButton.icon(
              onPressed: _showChangelogsDialog,
              icon: Icon(Icons.history_rounded, size: 16, color: ShuttleTheme.onBackground.withValues(alpha: 0.6)),
              label: Text(
                'View Latest Updates & Changelog',
                style: ShuttleTheme.bodySm.copyWith(
                  color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildBenefitItem({
    required IconData icon,
    required Color color,
    required String title,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ShuttleTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: color.withValues(alpha: 0.3),
              ),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ShuttleTheme.bodyMd.copyWith(
                    fontWeight: FontWeight.w800,
                    color: ShuttleTheme.onBackground,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: ShuttleTheme.bodySm.copyWith(
                    color: ShuttleTheme.onBackground.withValues(alpha: 0.7),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeChip(String label, ShuttleThemeMode mode, Color activeColor) {
    final bool isSelected = ShuttleTheme.currentMode == mode;
    return InkWell(
      onTap: () async {
        setState(() {
          ShuttleTheme.currentMode = mode;
        });
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('app_theme_mode', mode.name);
      },
      borderRadius: BorderRadius.circular(ShuttleTheme.radiusFull),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? activeColor.withValues(alpha: 0.2) : ShuttleTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusFull),
          border: Border.all(
            color: isSelected ? activeColor : ShuttleTheme.onBackground.withValues(alpha: 0.2),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              Icon(Icons.check_circle, size: 14, color: activeColor),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: ShuttleTheme.bodySm.copyWith(
                color: isSelected ? activeColor : ShuttleTheme.onBackground.withValues(alpha: 0.8),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (!_isLoggedIn) {
      return _buildEnticingLoginPage();
    }
    if (_userRole == 'Player' && (_clubId.isEmpty || _memberRequest)) {
      return _buildClubRegistrationScreen();
    }
    if (_userRole == 'Admin') {
      switch (_currentTab) {
        case 0:
          return _buildScheduleTab();
        case 1:
          return _showCreateScheduleTab
              ? _buildCreateScheduleScreen()
              : _buildPasteScheduleScreen();
        case 2:
          return ManageCourtsView(
            firebaseApiKey: _firebaseApiKey,
            onSessionExpired: _forceLogoutDeletedUser,
            clubId: _clubId,
            clubSport: _clubSport,
            onCourtsUpdated: (updated) {
              setState(() {
                _courts = updated;
              });
            },
          );
        case 3:
          return ManagePlayersView(
            firebaseApiKey: _firebaseApiKey,
            onSessionExpired: _forceLogoutDeletedUser,
            clubId: _clubId,
          );
        case 4:
          return _buildPaymentsTab();
        default:
          return _buildScheduleTab();
      }
    } else {
      switch (_currentTab) {
        case 0:
          return _buildScheduleTab();
        case 1:
          return _buildPaymentsTab();
        case 2:
          return _buildInfoTab();
        default:
          return _buildScheduleTab();
      }
    }
  }

  Widget _buildPasteScheduleScreen() {
    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        Text(
          'PASTE SCHEDULE',
          style: ShuttleTheme.headlineMd.copyWith(
            color: ShuttleTheme.neonPink,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: ShuttleTheme.md),
        AccordionInput(
          onProcess: _processPastedSchedule,
          onClear: _clearSchedule,
          initialText: _pastedText,
          initialRemember: _rememberSchedule,
          isLoggedIn: _hasWriteAccess,
          initiallyExpanded: true,
        ),
      ],
    );
  }

  Widget _buildCreateScheduleScreen() {
    return StatefulBuilder(
      builder: (context, setStateScreen) {
        return ListView(
          padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
          children: [
            Text(
              'CREATE NEW SCHEDULE',
              style: ShuttleTheme.headlineMd.copyWith(
                color: ShuttleTheme.neonPink,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: ShuttleTheme.md),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ShuttleTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.2), width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _createDateController,
                    readOnly: true,
                    style: TextStyle(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      labelText: 'Date (tap to select)',
                      labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                      suffixIcon: Icon(Icons.calendar_today, color: ShuttleTheme.neonPink),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                      ),
                    ),
                    onTap: () async {
                      final DateTime? picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                        builder: (context, child) {
                          return Theme(
                            data: Theme.of(context).copyWith(
                              colorScheme: ColorScheme.dark(
                                primary: ShuttleTheme.neonTeal,
                                onPrimary: Colors.black,
                                surface: ShuttleTheme.surfaceContainerLowest,
                                onSurface: Colors.white,
                              ),
                            ),
                            child: child!,
                          );
                        },
                      );
                      if (picked != null) {
                        final List<String> months = [
                          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
                        ];
                        final List<String> weekdays = [
                          'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
                        ];
                        final monthStr = months[picked.month - 1];
                        final weekdayStr = weekdays[picked.weekday - 1];
                        _createDateController.text = '$monthStr ${picked.day}, $weekdayStr';
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _createTimeController,
                    style: TextStyle(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      labelText: 'Time (e.g. 2pm - 5pm)',
                      labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_courts.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      dropdownColor: ShuttleTheme.surfaceContainerLowest,
                      style: TextStyle(color: ShuttleTheme.onBackground),
                      decoration: InputDecoration(
                        labelText: 'Select Registered Court Venue (Optional)',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                        prefixIcon: Icon(Icons.stadium_outlined, color: ShuttleTheme.neonTeal),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                        ),
                      ),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('-- Custom / Other Venue --')),
                        ..._courts.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))),
                      ],
                      onChanged: (val) {
                        if (val != null && val.isNotEmpty) {
                          setStateScreen(() {
                            _createLocationController.text = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: _createLocationController,
                    style: TextStyle(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      labelText: 'Location (e.g. Pek Kio CC)',
                      labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _createCourtController,
                    style: TextStyle(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      labelText: 'Court (e.g. Court 3)',
                      labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                      ),
                    ),
                  ),
                   Row(
                    children: [
                      SizedBox(
                        width: 100,
                        child: DropdownButtonFormField<String>(
                          initialValue: _createSelectedCurrency,
                          dropdownColor: ShuttleTheme.surfaceContainerLowest,
                          style: TextStyle(color: ShuttleTheme.onBackground),
                          decoration: InputDecoration(
                            labelText: 'Currency',
                            labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'SGD', child: Text('SGD')),
                            DropdownMenuItem(value: 'RM', child: Text('RM')),
                            DropdownMenuItem(value: 'USD', child: Text('USD')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setStateScreen(() {
                                _createSelectedCurrency = val;
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextField(
                          controller: _createPriceController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: TextStyle(color: ShuttleTheme.onBackground),
                          decoration: InputDecoration(
                            labelText: 'Price (e.g. 15.00)',
                            labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _createMaxPlayersController,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      labelText: 'Max Players (e.g. 4)',
                      labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _createSelectedStatus,
                    dropdownColor: ShuttleTheme.surfaceContainerLowest,
                    style: TextStyle(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      labelText: 'Status',
                      labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'draft', child: Text('DRAFT')),
                      DropdownMenuItem(value: 'released', child: Text('RELEASED')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setStateScreen(() {
                          _createSelectedStatus = val;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    title: Text(
                      'Private Schedule (Club Members Only)',
                      style: TextStyle(color: ShuttleTheme.onBackground),
                    ),
                    value: _createSelectedIsPrivate,
                    activeColor: ShuttleTheme.neonPink,
                    onChanged: (val) {
                      setStateScreen(() {
                        _createSelectedIsPrivate = val;
                      });
                    },
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final date = _createDateController.text.trim();
                        final time = _createTimeController.text.trim();
                        final location = _createLocationController.text.trim();
                        final court = _createCourtController.text.trim();
                        final price = double.tryParse(_createPriceController.text.trim()) ?? 0.0;
                        final maxP = int.tryParse(_createMaxPlayersController.text.trim()) ?? 4;

                        if (date.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Date cannot be empty.'),
                              backgroundColor: ShuttleTheme.neonPink,
                            ),
                          );
                          return;
                        }

                        String month = 'UPCOMING';
                        final monthRegex = RegExp(r'\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\b', caseSensitive: false);
                        final monthMatch = monthRegex.firstMatch(date);
                        if (monthMatch != null) {
                          final rawMonth = monthMatch.group(1)!.toUpperCase();
                          month = rawMonth.substring(0, rawMonth.length > 4 ? 4 : rawMonth.length);
                          if (month == 'JUNE') month = 'JUNE';
                        }

                        final newSession = BadmintonSession(
                          date: date,
                          time: time.isEmpty ? 'TBD' : time,
                          location: location.isEmpty ? 'Badminton Court' : location,
                          court: court.isEmpty ? '1 court' : court,
                          players: List.filled(maxP, ''),
                          pendingPlayers: [],
                          month: month,
                          isIncomplete: true,
                          maxPlayers: maxP,
                          price: price > 0 ? price : null,
                          status: _createSelectedStatus,
                          currency: _createSelectedCurrency,
                          isPrivate: _createSelectedIsPrivate,
                          sport: _clubSport,
                        );

                        final docId = await _saveScheduleToFirestore(newSession);
                        if (docId == null) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to save schedule to Firestore. Check connection.'),
                                backgroundColor: ShuttleTheme.neonPink,
                              ),
                            );
                          }
                          return;
                        }

                        final sessionWithId = newSession.copyWith(firestoreId: docId);

                        setState(() {
                          _sessions.add(sessionWithId);
                          _rememberSchedule = true;
                          
                          // Rebuild _pastedText only from pasted/parsed sessions (where firestoreId == null)
                          final localPasted = _sessions.where((s) => s.firestoreId == null).toList();
                          final buffer = StringBuffer();
                          for (var s in localPasted) {
                            buffer.writeln(s.toRawTextBlock());
                            buffer.writeln();
                          }
                          _pastedText = buffer.toString();
                          
                          _createDateController.clear();
                          _createTimeController.clear();
                          _createLocationController.clear();
                          _createCourtController.clear();
                          _createPriceController.clear();
                          _createMaxPlayersController.text = '4';
                          _createSelectedStatus = 'draft';
                          _createSelectedIsPrivate = true;
                          
                          _currentTab = 0;
                        });
                        await _savePreferences();

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('New schedule created successfully!'),
                            backgroundColor: ShuttleTheme.neonTeal,
                          ),
                        );
                      },
                      icon: const Icon(Icons.check, color: Colors.black),
                      label: Text(
                        'CREATE SCHEDULE',
                        style: ShuttleTheme.labelCaps.copyWith(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ShuttleTheme.neonTeal,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPaymentsTab() {
    if (_userRole == 'Admin') {
      return _buildAdminPaymentReport();
    } else {
      return _buildPlayerPaymentHistory();
    }
  }

// Moved PaymentHistoryEntry to bottom of file

  Widget _buildPlayerPaymentHistory() {
    final String userNickLower = _userNickname.trim().toLowerCase();
    final String loggedInUserLower = (_loggedInUser ?? '').trim().toLowerCase();

    final List<PaymentHistoryEntry> historyEntries = [];

    for (var session in _sessions) {
      if (session.price == null || session.price! <= 0) continue;

      // 1. Gather existing payment records for this user or paid by this user
      session.payments.forEach((pKey, pVal) {
        final paymentRecord = pVal as Map<String, dynamic>?;
        if (paymentRecord == null) return;

        final status = paymentRecord['status'] as String? ?? 'unpaid';
        final receiptUrl = paymentRecord['receiptUrl'] as String?;
        final remarks = paymentRecord['remarks'] as String? ?? '';
        final paidBy = paymentRecord['paidBy'] as String?;
        final updatedAt = paymentRecord['updatedAt'] as int? ?? 0;

        final isRosterUser = pKey.trim().toLowerCase() == userNickLower ||
            (loggedInUserLower.isNotEmpty && pKey.trim().toLowerCase() == loggedInUserLower);

        final isPayerUser = paidBy != null &&
            (paidBy.trim().toLowerCase() == userNickLower ||
                (loggedInUserLower.isNotEmpty && paidBy.trim().toLowerCase() == loggedInUserLower));

        if (isRosterUser || isPayerUser) {
          historyEntries.add(PaymentHistoryEntry(
            session: session,
            player: pKey,
            status: status,
            receiptUrl: receiptUrl,
            remarks: remarks,
            paidBy: paidBy,
            updatedAt: updatedAt,
          ));
        }
      });

      // 2. Gather unpaid entries if the current user is on the roster but hasn't initiated payment yet
      final userRosterNames = <String>{};
      for (var p in session.players) {
        final pTrim = p.trim();
        if (pTrim.isNotEmpty &&
            (pTrim.toLowerCase() == userNickLower ||
                (loggedInUserLower.isNotEmpty && pTrim.toLowerCase() == loggedInUserLower))) {
          userRosterNames.add(pTrim);
        }
      }
      for (var p in session.pendingPlayers) {
        final pTrim = p.trim();
        if (pTrim.isNotEmpty &&
            (pTrim.toLowerCase() == userNickLower ||
                (loggedInUserLower.isNotEmpty && pTrim.toLowerCase() == loggedInUserLower))) {
          userRosterNames.add(pTrim);
        }
      }

      for (var userRosterName in userRosterNames) {
        final rKey = userRosterName.toLowerCase();
        if (!session.payments.containsKey(rKey)) {
          historyEntries.add(PaymentHistoryEntry(
            session: session,
            player: userRosterName,
            status: 'unpaid',
            remarks: '',
            updatedAt: 0,
          ));
        }
      }
    }

    // Sort entries: most recent date/time first
    historyEntries.sort((a, b) {
      int dateCmp = b.session.date.compareTo(a.session.date);
      if (dateCmp != 0) return dateCmp;
      return b.session.time.compareTo(a.session.time);
    });

    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        Text(
          'PAYMENT HISTORY',
          style: ShuttleTheme.headlineMd.copyWith(
            color: ShuttleTheme.neonPink,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Track your payments for all club schedules.',
          style: ShuttleTheme.bodyMd.copyWith(
            color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 20),
        if (historyEntries.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 48.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.payment_outlined, size: 64, color: ShuttleTheme.outline),
                  const SizedBox(height: 16),
                  Text(
                    'No sessions with payment requirements found.',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...historyEntries.map((entry) {
            Color statusColor = ShuttleTheme.neonPink;
            IconData statusIcon = Icons.error_outline;
            if (entry.status == 'paid') {
              statusColor = ShuttleTheme.neonTeal;
              statusIcon = Icons.check_circle_outline;
            } else if (entry.status == 'pending') {
              statusColor = ShuttleTheme.neonYellow;
              statusIcon = Icons.hourglass_empty;
            }

            final isSelf = entry.player.trim().toLowerCase() == userNickLower ||
                (loggedInUserLower.isNotEmpty && entry.player.trim().toLowerCase() == loggedInUserLower);

            final subtitleParts = <String>[];
            if (isSelf) {
              subtitleParts.add('For: Self (${entry.player})');
              if (entry.paidBy != null && entry.paidBy!.isNotEmpty && entry.paidBy!.toLowerCase() != userNickLower && entry.paidBy!.toLowerCase() != loggedInUserLower) {
                subtitleParts.add('Paid by: ${entry.paidBy}');
              }
            } else {
              subtitleParts.add('Paid for: ${entry.player}');
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ShuttleTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.3),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.session.date.toUpperCase(),
                          style: ShuttleTheme.headlineSm.copyWith(
                            color: ShuttleTheme.onBackground,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.session.time} @ ${entry.session.location}',
                          style: ShuttleTheme.bodyMd.copyWith(
                            color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitleParts.join(' • '),
                          style: ShuttleTheme.bodyMd.copyWith(
                            color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                            fontSize: 12,
                          ),
                        ),
                        if (entry.remarks.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Remarks: "${entry.remarks}"',
                            style: ShuttleTheme.bodyMd.copyWith(
                              color: ShuttleTheme.neonYellow,
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              'Fee: ${entry.session.currency} ${entry.session.price?.toStringAsFixed(2)}',
                              style: ShuttleTheme.bodyMd.copyWith(
                                color: ShuttleTheme.neonYellow,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                border: Border.all(color: statusColor.withValues(alpha: 0.5), width: 0.8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(statusIcon, size: 10, color: statusColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    entry.status.toUpperCase(),
                                    style: ShuttleTheme.labelCaps.copyWith(
                                      color: statusColor,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (entry.status == 'unpaid')
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ShuttleTheme.neonPink,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      onPressed: () => _handleUploadReceipt(entry.session, [entry.player], ''),
                      icon: const Icon(Icons.upload, size: 16),
                      label: const Text('PAY', style: TextStyle(fontWeight: FontWeight.bold)),
                    )
                  else if (entry.receiptUrl != null && entry.receiptUrl!.isNotEmpty)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ShuttleTheme.neonTeal,
                        side: BorderSide(color: ShuttleTheme.neonTeal),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            backgroundColor: ShuttleTheme.surfaceContainerLowest,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                              side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
                            ),
                            title: Text('UPLOADED RECEIPT', style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold)),
                            content: SizedBox(
                              width: 300,
                              height: 300,
                              child: buildPlatformImage(entry.receiptUrl!),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('CLOSE'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.receipt_long, size: 16),
                      label: const Text('RECEIPT', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAdminPaymentReport() {
    final paidSessions = _sessions.where((session) => session.price != null && session.price! > 0).toList();
    
    // Sort ASC by date and time (upcoming first)
    paidSessions.sort((a, b) {
      final dtA = _getSessionDateTime(a);
      final dtB = _getSessionDateTime(b);
      return dtA.compareTo(dtB);
    });

    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        Text(
          'CLUB PAYMENT REPORT',
          style: ShuttleTheme.headlineMd.copyWith(
            color: ShuttleTheme.neonPink,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Track and verify roster payments for all sessions.',
          style: ShuttleTheme.bodyMd.copyWith(
            color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 20),
        if (paidSessions.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 48.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.analytics_outlined, size: 64, color: ShuttleTheme.outline),
                  const SizedBox(height: 16),
                  Text(
                    'No sessions with payment requirements found.',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...paidSessions.map((session) {
            final activeRoster = [...session.players.where((p) => p.isNotEmpty), ...session.pendingPlayers];
            
            int paidCount = 0;
            int pendingCount = 0;
            int unpaidCount = 0;
            
            for (var p in activeRoster) {
              final pKey = p.trim().toLowerCase();
              final payment = session.payments[pKey] as Map<String, dynamic>?;
              final status = payment?['status'] as String? ?? 'unpaid';
              if (status == 'paid') {
                paidCount++;
              } else if (status == 'pending') {
                pendingCount++;
              } else {
                unpaidCount++;
              }
            }

            final double priceVal = session.price ?? 0.0;
            final double collectedAmt = paidCount * priceVal;
            final double pendingAmt = pendingCount * priceVal;
            final double unpaidAmt = unpaidCount * priceVal;

            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: ShuttleTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                border: Border.all(
                  color: ShuttleTheme.outline.withValues(alpha: 0.15),
                  width: 1.2,
                ),
              ),
              child: ExpansionTile(
                backgroundColor: ShuttleTheme.surfaceContainerLowest,
                collapsedBackgroundColor: ShuttleTheme.surfaceContainerLowest,
                iconColor: ShuttleTheme.neonPink,
                collapsedIconColor: ShuttleTheme.neonTeal,
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.date.toUpperCase(),
                      style: ShuttleTheme.headlineSm.copyWith(
                        color: ShuttleTheme.onBackground,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${session.time} @ ${session.location}',
                      style: ShuttleTheme.bodyMd.copyWith(
                        color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        'COLLECTED: ${session.currency} ${collectedAmt.toStringAsFixed(2)}',
                        style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.neonTeal, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'PENDING: ${session.currency} ${pendingAmt.toStringAsFixed(2)}',
                        style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.neonYellow, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'UNPAID: ${session.currency} ${unpaidAmt.toStringAsFixed(2)}',
                        style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.neonPink, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    color: ShuttleTheme.surfaceContainerLow.withValues(alpha: 0.3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ROSTER PAYMENT DETAILS',
                          style: ShuttleTheme.labelCaps.copyWith(
                            color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (activeRoster.isEmpty)
                          Text(
                            'No players in roster.',
                            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          )
                        else
                          ...activeRoster.map((player) {
                            final pKey = player.trim().toLowerCase();
                            final payment = session.payments[pKey] as Map<String, dynamic>?;
                            final status = payment?['status'] as String? ?? 'unpaid';
                            final receiptUrl = payment?['receiptUrl'] as String?;

                            Color statusColor = ShuttleTheme.neonPink;
                            if (status == 'paid') statusColor = ShuttleTheme.neonTeal;
                            if (status == 'pending') statusColor = ShuttleTheme.neonYellow;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: ShuttleTheme.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 0.8),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      player,
                                      style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: statusColor.withValues(alpha: 0.5), width: 0.8),
                                    ),
                                    child: Text(
                                      status.toUpperCase(),
                                      style: ShuttleTheme.labelCaps.copyWith(color: statusColor, fontSize: 8),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  if (status == 'pending' && receiptUrl != null && receiptUrl.isNotEmpty)
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: ShuttleTheme.neonYellow,
                                        foregroundColor: const Color(0xFF06070C),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      onPressed: () {
                                        showDialog(
                                          context: context,
                                          builder: (context) => AlertDialog(
                                            backgroundColor: ShuttleTheme.surfaceContainerLowest,
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                                              side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
                                            ),
                                            title: Text('VERIFY RECEIPT - $player', style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold)),
                                            content: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                SizedBox(
                                                  width: 300,
                                                  height: 300,
                                                  child: buildPlatformImage(receiptUrl),
                                                ),
                                                const SizedBox(height: 12),
                                                Text(
                                                  'Verify payment of ${session.currency} ${session.price?.toStringAsFixed(2)}',
                                                  style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                                                ),
                                                Builder(
                                                  builder: (context) {
                                                    final remarks = payment?['remarks'] as String? ?? '';
                                                    if (remarks.isNotEmpty) {
                                                      return Padding(
                                                        padding: const EdgeInsets.only(top: 8.0),
                                                        child: Text(
                                                          'Remarks: "$remarks"',
                                                          style: ShuttleTheme.bodyMd.copyWith(
                                                            color: ShuttleTheme.neonYellow,
                                                            fontStyle: FontStyle.italic,
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                    return const SizedBox.shrink();
                                                  }
                                                ),
                                              ],
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () {
                                                  Navigator.of(context).pop();
                                                  _handleConfirmPayment(session, player, 'unpaid');
                                                },
                                                child: Text('MARK UNPAID', style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold)),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: ShuttleTheme.neonTeal,
                                                  foregroundColor: const Color(0xFF06070C),
                                                ),
                                                onPressed: () {
                                                  Navigator.of(context).pop();
                                                  _handleConfirmPayment(session, player, 'paid');
                                                },
                                                child: const Text('CONFIRM PAID'),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                      child: const Text('VERIFY', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                                    )
                                  else if (status == 'paid' && receiptUrl != null && receiptUrl.isNotEmpty)
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: ShuttleTheme.neonTeal,
                                        side: BorderSide(color: ShuttleTheme.neonTeal),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () {
                                        showDialog(
                                          context: context,
                                          builder: (context) => AlertDialog(
                                            backgroundColor: ShuttleTheme.surfaceContainerLowest,
                                            title: Text('PAID RECEIPT - $player', style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold)),
                                            content: SizedBox(
                                              width: 300,
                                              height: 300,
                                              child: buildPlatformImage(receiptUrl),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () {
                                                  Navigator.of(context).pop();
                                                  _handleConfirmPayment(session, player, 'unpaid');
                                                },
                                                child: Text('REVOKE TO UNPAID', style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold)),
                                              ),
                                              TextButton(
                                                onPressed: () => Navigator.of(context).pop(),
                                                child: const Text('CLOSE'),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                      child: const Text('RECEIPT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                                    )
                                  else if (status == 'unpaid')
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: ShuttleTheme.neonTeal,
                                        foregroundColor: const Color(0xFF06070C),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () => _handleConfirmPayment(session, player, 'paid'),
                                      child: const Text('MARK PAID', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10)),
                                    ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildScheduleTab() {
    final filtered = _getFilteredSessions();
    final grouped = _groupSessionsByMonth(filtered);
    final allPlayers = _getDistinctPlayers();
    final bool isDesktop = MediaQuery.sizeOf(context).width > 800;

    Widget buildCard(BadmintonSession session) {
      final isCompleted = _isSessionCompleted(session);
      final bool isStoredOnFirestore = session.firestoreId != null || _sessions.any((s) =>
          s.firestoreId != null &&
          s.date.trim().toLowerCase() == session.date.trim().toLowerCase() &&
          s.location.trim().toLowerCase() == session.location.trim().toLowerCase() &&
          s.time.trim().toLowerCase() == session.time.trim().toLowerCase());

      final clubIdVal = session.clubId ?? 'boBpQLSySd3kFaWSq6Wp';
      final bool isCurrentClubSchedule = (clubIdVal == _clubId) || 
                                         (clubIdVal == 'boBpQLSySd3kFaWSq6Wp' && _clubName.toLowerCase() == 'ppl') ||
                                         (clubIdVal == 'boBpQLSySd3kFaWSq6Wp' && _clubId == 'boBpQLSySd3kFaWSq6Wp');

      return ScheduleCard(
        session: session,
        searchQuery: _searchQuery,
        isLoggedIn: _hasWriteAccess && !isCompleted && isCurrentClubSchedule,
        isAdmin: (_userRole == 'Admin') && !isCompleted && isCurrentClubSchedule,
        playerWhatsappMap: _playerWhatsappMap,
        sentReminderKeys: _sentReminderKeys,
        onWhatsAppReminderPressed: (nick, num, sess) => _sendWhatsAppReminder(nick, num, sess),
        onReleasePressed: _releaseSession,
        onEditPressed: _showEditScheduleDialog,
        onDeletePressed: _deleteSchedule,
        isStoredOnFirestore: isStoredOnFirestore,
        onAddSchedulePressed: () => _addSessionToFirestore(session),
        onToggleStatusPressed: () => _toggleSessionStatus(session),
        onAddPendingPlayer: (playerName) {
          if (isCompleted) return;
          _addPendingPlayerToSession(session, playerName);
        },
        onRemovePlayer: (playerName, isPending) {
          if (isCompleted) return;
          _removePlayerFromSession(session, playerName, isPending);
        },
        onAddRegularPlayer: (index, playerName) {
          if (isCompleted) return;
          _addRegularPlayerToSession(session, index, playerName);
        },
        currentUserNickname: _userNickname.isNotEmpty ? _userNickname : (_loggedInUser ?? ''),
        onUploadReceiptPressed: (sess, players, remarks) => _handleUploadReceipt(sess, players, remarks),
        onConfirmPaymentPressed: (sess, player, status) => _handleConfirmPayment(sess, player, status),
      );
    }

    final sessionsToUse = (_userRole == 'Admin' || _userRole == 'Member')
        ? _sessions
        : _sessions.where((session) => session.status == 'released').toList();

    final String userNickLower = _userNickname.trim().toLowerCase();
    
    // User Tomorrow Reminders
    final bool hasSessionTomorrow = _isLoggedIn && userNickLower.isNotEmpty && sessionsToUse.any((session) {
      if (!_isSessionTomorrow(session)) return false;
      return session.players.any((p) => p.trim().toLowerCase() == userNickLower) ||
             session.pendingPlayers.any((p) => p.trim().toLowerCase() == userNickLower);
    });
    final userTomorrowSessions = sessionsToUse.where((session) {
      if (!_isSessionTomorrow(session)) return false;
      return session.players.any((p) => p.trim().toLowerCase() == userNickLower) ||
             session.pendingPlayers.any((p) => p.trim().toLowerCase() == userNickLower);
    }).toList();

    // User Today Upcoming Reminders
    final bool hasSessionTodayUpcoming = _isLoggedIn && userNickLower.isNotEmpty && sessionsToUse.any((session) {
      return _isSessionToday(session) &&
             _isSessionTimeUpcomingToday(session) &&
             (session.players.any((p) => p.trim().toLowerCase() == userNickLower) ||
              session.pendingPlayers.any((p) => p.trim().toLowerCase() == userNickLower));
    });
    final userTodayUpcomingSessions = sessionsToUse.where((session) {
      return _isSessionToday(session) &&
             _isSessionTimeUpcomingToday(session) &&
             (session.players.any((p) => p.trim().toLowerCase() == userNickLower) ||
              session.pendingPlayers.any((p) => p.trim().toLowerCase() == userNickLower));
    }).toList();

    // Reminders lists
    final tomorrowSessions = sessionsToUse.where((session) => _isSessionTomorrow(session)).toList();
    final todayUpcomingSessions = sessionsToUse.where((session) => _isSessionToday(session) && _isSessionTimeUpcomingToday(session)).toList();

    final List<Map<String, dynamic>> pendingReminders = [];

    void addRemindersForSessions(List<BadmintonSession> sessionsList, String reminderType) {
      for (var session in sessionsList) {
        for (var player in session.players) {
          final pTrim = player.trim();
          if (pTrim.isNotEmpty) {
            final wa = _playerWhatsappMap[pTrim.toLowerCase()];
            if (wa != null && wa.isNotEmpty) {
              pendingReminders.add({
                'nickname': pTrim,
                'whatsapp': wa,
                'session': session,
                'type': reminderType,
                'key': '${session.date}_${session.time}_${pTrim}_$reminderType',
              });
            }
          }
        }
        for (var player in session.pendingPlayers) {
          final pTrim = player.trim();
          if (pTrim.isNotEmpty) {
            final wa = _playerWhatsappMap[pTrim.toLowerCase()];
            if (wa != null && wa.isNotEmpty) {
              pendingReminders.add({
                'nickname': pTrim,
                'whatsapp': wa,
                'session': session,
                'type': reminderType,
                'key': '${session.date}_${session.time}_${pTrim}_$reminderType',
              });
            }
          }
        }
      }
    }

    addRemindersForSessions(tomorrowSessions, 'dayBefore');
    addRemindersForSessions(todayUpcomingSessions, 'sameDay');

    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        if (hasSessionTodayUpcoming) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ShuttleTheme.neonPink.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonPink, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: ShuttleTheme.neonPink.withValues(alpha: 0.05),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.alarm, color: ShuttleTheme.neonPink, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'TODAY\'S SCHEDULE REMINDER',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: ShuttleTheme.neonPink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...userTodayUpcomingSessions.map((session) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4.0),
                    child: Text(
                      '• TODAY at ${session.time} at ${session.location} (${session.court})',
                      style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: ShuttleTheme.md),
        ],

        if (hasSessionTomorrow) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ShuttleTheme.neonYellow.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonYellow, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: ShuttleTheme.neonYellow.withValues(alpha: 0.05),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.event_note, color: ShuttleTheme.neonYellow, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'TOMORROW\'S SCHEDULE REMINDER',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: ShuttleTheme.neonYellow,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...userTomorrowSessions.map((session) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4.0),
                    child: Text(
                      '• TOMORROW at ${session.time} at ${session.location} (${session.court})',
                      style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: ShuttleTheme.md),
        ],

        if (pendingReminders.isNotEmpty && _shouldShowRemindersPanel) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.3), width: 1.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.chat_bubble_outline, color: ShuttleTheme.neonTeal, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'UPCOMING WHATSAPP REMINDERS',
                          style: ShuttleTheme.labelCaps.copyWith(
                            color: ShuttleTheme.neonTeal,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _showWhatsappRemindersSection = !_showWhatsappRemindersSection;
                        });
                        _saveWhatsappReminderVisibility(_showWhatsappRemindersSection);
                      },
                      icon: Icon(
                        _showWhatsappRemindersSection ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                        color: ShuttleTheme.neonTeal,
                        size: 20,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                if (_userRole == 'Admin' && _showWhatsappRemindersSection) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'ALLOW MEMBERS TO VIEW THIS SECTION',
                        style: ShuttleTheme.labelCaps.copyWith(
                          color: ShuttleTheme.neonYellow,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Switch(
                        value: _showWhatsappRemindersForMembers,
                        activeThumbColor: ShuttleTheme.neonTeal,
                        activeTrackColor: ShuttleTheme.neonTeal.withValues(alpha: 0.3),
                        onChanged: (val) => _updateGlobalSettings(val),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white10),
                ],
                if (_showWhatsappRemindersSection) ...[
                  const SizedBox(height: 8),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: pendingReminders.length,
                    itemBuilder: (context, index) {
                      final r = pendingReminders[index];
                      final nick = r['nickname'] as String;
                      final wa = r['whatsapp'] as String;
                      final session = r['session'] as BadmintonSession;
                      final rType = r['type'] as String;
                      final rKey = r['key'] as String;
                      final isSent = _sentReminderKeys.contains(rKey);
                      final typeLabel = rType == 'sameDay' ? 'TODAY' : 'TOMORROW';
                      final typeColor = rType == 'sameDay' ? ShuttleTheme.neonPink : ShuttleTheme.neonYellow;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: typeColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: typeColor.withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                typeLabel,
                                style: ShuttleTheme.labelCaps.copyWith(
                                  color: typeColor,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$nick (${session.time} @ ${session.location})',
                                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.7)),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isSent) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: ShuttleTheme.neonYellow.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                  border: Border.all(color: ShuttleTheme.neonYellow.withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.check, size: 10, color: ShuttleTheme.neonYellow),
                                    const SizedBox(width: 4),
                                    Text(
                                      'SENT',
                                      style: ShuttleTheme.bodySm.copyWith(
                                        color: ShuttleTheme.neonYellow,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                onPressed: () => _sendWhatsAppReminder(nick, wa, session),
                                icon: const Icon(Icons.replay, size: 14, color: Colors.white70),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                tooltip: 'Resend Reminder',
                              ),
                            ] else ...[
                              ElevatedButton.icon(
                                onPressed: () => _sendWhatsAppReminder(nick, wa, session),
                                icon: const Icon(Icons.chat_bubble_outline, size: 12, color: Colors.black),
                                label: const Text('SEND'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: ShuttleTheme.neonTeal,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: ShuttleTheme.md),
        ],

        SearchAutocomplete(
          allPlayers: allPlayers,
          initialValue: _searchQuery,
          myGamesEnabled: _filterMyGames,
          onMyGamesChanged: (enabled) {
            if (enabled) {
              final nick = _userNickname.trim().isNotEmpty
                  ? _userNickname.trim()
                  : (_loggedInUser?.trim() ?? '');
              if (nick.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Please set your nickname in Profile first.',
                      style: ShuttleTheme.bodyMd.copyWith(
                        color: ShuttleTheme.onBackground,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    backgroundColor: ShuttleTheme.neonPink,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              setState(() {
                _filterMyGames = true;
                _searchQuery = nick;
              });
            } else {
              setState(() {
                _filterMyGames = false;
                _searchQuery = '';
              });
            }
          },
          onSearch: (query) {
            setState(() {
              _searchQuery = query;
              final nick = _userNickname.trim().isNotEmpty
                  ? _userNickname.trim()
                  : (_loggedInUser?.trim() ?? '');
              if (_filterMyGames &&
                  query.trim().toLowerCase() != nick.toLowerCase()) {
                _filterMyGames = false;
              }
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
                    color: _filterIncompleteRoster ? ShuttleTheme.neonPink : ShuttleTheme.neonTeal.withValues(alpha: 0.5),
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

        Container(
          height: 38,
          decoration: BoxDecoration(
            color: ShuttleTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
            border: Border.all(color: ShuttleTheme.neonPink.withValues(alpha: 0.2), width: 1.2),
          ),
          padding: const EdgeInsets.all(3),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _scheduleCategory = 'released';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _scheduleCategory == 'released'
                          ? ShuttleTheme.neonPink.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                      border: Border.all(
                        color: _scheduleCategory == 'released'
                            ? ShuttleTheme.neonPink
                            : Colors.transparent,
                        width: 1.0,
                      ),
                    ),
                    child: Text(
                      'ACTIVE',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: _scheduleCategory == 'released'
                            ? ShuttleTheme.neonPink
                            : ShuttleTheme.secondary,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _scheduleCategory = 'public';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _scheduleCategory == 'public'
                          ? ShuttleTheme.neonTeal.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                      border: Border.all(
                        color: _scheduleCategory == 'public'
                            ? ShuttleTheme.neonTeal
                            : Colors.transparent,
                        width: 1.0,
                      ),
                    ),
                    child: Text(
                      'PUBLIC',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: _scheduleCategory == 'public'
                            ? ShuttleTheme.neonTeal
                            : ShuttleTheme.secondary,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (_userRole == 'Admin') ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _scheduleCategory = 'draft';
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _scheduleCategory == 'draft'
                            ? ShuttleTheme.neonYellow.withValues(alpha: 0.15)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        border: Border.all(
                          color: _scheduleCategory == 'draft'
                              ? ShuttleTheme.neonYellow
                              : Colors.transparent,
                          width: 1.0,
                        ),
                      ),
                      child: Text(
                        'DRAFT',
                        style: ShuttleTheme.labelCaps.copyWith(
                          color: _scheduleCategory == 'draft'
                              ? ShuttleTheme.neonYellow
                              : ShuttleTheme.secondary,
                          fontWeight: FontWeight.w900,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _scheduleCategory = 'completed';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _scheduleCategory == 'completed'
                          ? ShuttleTheme.neonTeal.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                      border: Border.all(
                        color: _scheduleCategory == 'completed'
                            ? ShuttleTheme.neonTeal
                            : Colors.transparent,
                        width: 1.0,
                      ),
                    ),
                    child: Text(
                      'COMPLETED',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: _scheduleCategory == 'completed'
                            ? ShuttleTheme.neonTeal
                            : ShuttleTheme.secondary,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ShuttleTheme.md),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(ShuttleTheme.xl),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonPink.withValues(alpha: 0.3)),
            ),
            alignment: Alignment.center,
            child: Column(
              children: [
                Icon(Icons.search_off_outlined, size: 48, color: ShuttleTheme.neonPink),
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
                      Expanded(child: Divider(color: ShuttleTheme.neonPink.withValues(alpha: 0.2), height: 1.2)),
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
                      Expanded(child: Divider(color: ShuttleTheme.neonPink.withValues(alpha: 0.2), height: 1.2)),
                    ],
                  ),
                ),
                
                isDesktop
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                for (int i = 0; i < sessionsInMonth.length; i += 2)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: ShuttleTheme.sm),
                                    child: buildCard(sessionsInMonth[i]),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: ShuttleTheme.sm),
                          Expanded(
                            child: Column(
                              children: [
                                for (int i = 1; i < sessionsInMonth.length; i += 2)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: ShuttleTheme.sm),
                                    child: buildCard(sessionsInMonth[i]),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: sessionsInMonth.length,
                        separatorBuilder: (_, __) => const SizedBox(height: ShuttleTheme.sm),
                        itemBuilder: (context, idx) => buildCard(sessionsInMonth[idx]),
                      ),
                const SizedBox(height: ShuttleTheme.sm),
              ],
            );
          }),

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
                  Colors.black.withValues(alpha: 0.85),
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
                    color: ShuttleTheme.neonPink.withValues(alpha: 0.8),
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



  String _formatChangelogDate(String dateStr) {
    try {
      final parts = dateStr.split('-');
      if (parts.length == 3) {
        final year = parts[0];
        final monthInt = int.tryParse(parts[1]) ?? 1;
        final day = int.tryParse(parts[2]) ?? 1;
        const months = [
          'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
          'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'
        ];
        final monthName = months[monthInt - 1];
        return '$monthName $day, $year';
      }
    } catch (_) {}
    return dateStr.toUpperCase();
  }

  Widget _buildChangelogsTab() {
    // Group logs by date
    final Map<String, List<ChangeLogEntry>> groupedLogs = {};
    for (var log in _changeLogs) {
      groupedLogs.putIfAbsent(log.date, () => []).add(log);
    }

    final sortedDates = groupedLogs.keys.toList();

    return ListView(
      padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
      children: [
        Text(
          'SYSTEM LOGS & CHRONICLES',
          style: ShuttleTheme.headlineMd.copyWith(color: ShuttleTheme.neonPink, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: ShuttleTheme.md),
        
        if (_changeLogs.isEmpty)
          Container(
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.2), width: 1.2),
            ),
            padding: const EdgeInsets.all(ShuttleTheme.md),
            child: Text(
              'No system logs recorded.',
              style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.4)),
            ),
          )
        else
          ...sortedDates.map((dateKey) {
            final logs = groupedLogs[dateKey] ?? [];
            final isCollapsed = _collapsedDates.contains(dateKey);
            final formattedDate = _formatChangelogDate(dateKey);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: ShuttleTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                border: Border.all(
                  color: isCollapsed 
                      ? ShuttleTheme.neonTeal.withValues(alpha: 0.15) 
                      : ShuttleTheme.neonTeal.withValues(alpha: 0.4),
                  width: 1.2,
                ),
              ),
              child: Column(
                children: [
                  // Collapsible Date Header
                  InkWell(
                    onTap: () {
                      setState(() {
                        if (isCollapsed) {
                          _collapsedDates.remove(dateKey);
                        } else {
                          _collapsedDates.add(dateKey);
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(ShuttleTheme.md),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isCollapsed ? Icons.folder_outlined : Icons.folder_open_outlined,
                                color: ShuttleTheme.neonTeal,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                formattedDate,
                                style: ShuttleTheme.bodyMd.copyWith(
                                  color: ShuttleTheme.neonYellow,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          Icon(
                            isCollapsed ? Icons.expand_more : Icons.expand_less,
                            color: ShuttleTheme.neonTeal,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                  
                  // Collapsible Content
                  if (!isCollapsed) ...[
                    const Divider(color: Colors.white10, height: 1),
                    Padding(
                      padding: const EdgeInsets.all(ShuttleTheme.md),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: logs.length,
                        separatorBuilder: (context, index) => const Divider(
                          color: Colors.white10,
                          height: 24,
                        ),
                        itemBuilder: (context, index) {
                          final log = logs[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                log.title,
                                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                log.description,
                                style: ShuttleTheme.bodySm.copyWith(
                                  color: ShuttleTheme.onBackground.withValues(alpha: 0.7),
                                  height: 1.4,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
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
            border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.2), width: 1.2),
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
              Divider(color: ShuttleTheme.neonTeal.withValues(alpha: 0.15), height: 24),
              _buildInfoSection(
                icon: Icons.sports_tennis,
                title: 'Slay or Sashay Away',
                desc: 'Badminton is all about energy and precision! Match courts with intense, robust play, follow guidelines, and represent absolute athletic readiness. Keep your racquet swinging and stay on top of the list.',
              ),
              Divider(color: ShuttleTheme.neonTeal.withValues(alpha: 0.15), height: 24),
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

  void _handleGoogleSignInSuccess(String name, String email, String picture) {
    _handleLogin('Google', name, email: email, picture: picture);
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
          border: Border.all(color: color.withValues(alpha: 0.3), width: 1),
          color: color.withValues(alpha: 0.05),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Text(
              'Sign in with $provider',
              style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Icon(Icons.chevron_right, color: color, size: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _handleLogin(String provider, String name, {String? email, String? picture}) async {
    _userNickname = '';
    _userHideEmail = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_logged_in', true);
    await prefs.setString('logged_in_user', name);
    await prefs.setString('login_provider', provider);
    String resolvedPicture = picture ?? '';
    if (resolvedPicture.isEmpty) {
      final pLower = provider.toLowerCase();
      if (pLower.contains('google')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c1/Google_%22G%22_logo.svg/1024px-Google_%22G%22_logo.svg.png';
      } else if (pLower.contains('meta') || pLower.contains('facebook')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b8/2021_Facebook_icon.svg/1024px-2021_Facebook_icon.svg.png';
      } else if (pLower.contains('x') || pLower.contains('twitter')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/5/57/X_logo_2023_%28white%29.svg/1024px-X_logo_2023_%28white%29.svg.png';
      } else if (pLower.contains('phone')) {
        resolvedPicture = 'https://upload.wikimedia.org/wikipedia/commons/thumb/6/6b/WhatsApp.svg/1024px-WhatsApp.svg.png';
      }
    }

    if (email != null) await prefs.setString('login_email', email);
    if (resolvedPicture.isNotEmpty) {
      await prefs.setString('login_picture', resolvedPicture);
    }

    String userRole = 'Player';
    String clubId = '';
    if (email != null && email.isNotEmpty) {
      try {
        final encodedEmail = Uri.encodeComponent(email);
        final response = await http.get(Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?key=$_firebaseApiKey'
        )).timeout(const Duration(seconds: 5));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final fields = data['fields'] as Map<String, dynamic>?;
          if (fields != null) {
            if (fields['role'] != null) {
              final roleVal = fields['role']['stringValue'] as String?;
              if (roleVal != null) {
                userRole = roleVal;
              }
            }
            if (fields['memberRequest'] != null) {
              _memberRequest = fields['memberRequest']['booleanValue'] as bool? ?? false;
            }
            if (fields['nickname'] != null) {
              _userNickname = fields['nickname']['stringValue'] as String? ?? '';
            }
            if (fields['hideEmail'] != null) {
              _userHideEmail = fields['hideEmail']['booleanValue'] as bool? ?? false;
            }
            if (fields['whatsapp'] != null) {
              _userWhatsapp = fields['whatsapp']['stringValue'] as String? ?? '';
            }
            if (fields['clubId'] != null) {
              clubId = fields['clubId']['stringValue'] as String? ?? '';
            }
          }
        } else if (response.statusCode == 404) {
          // Auto register since they don't exist yet
          await _updateFirestoreUserRole(email, 'Player');
          userRole = 'Player';
          _memberRequest = false;
          _userWhatsapp = '';
          clubId = '';
        }
      } catch (e) {
        print("Failed to fetch user role from Firestore: $e");
      }
    }
    await prefs.setString('login_role', userRole);
    await prefs.setBool('login_member_request', _memberRequest);
    await prefs.setString('login_nickname', _userNickname);
    await prefs.setBool('login_hide_email', _userHideEmail);
    await prefs.setString('login_whatsapp', _userWhatsapp);
    await prefs.setString('login_club_id', clubId);

    setState(() {
      _isLoggedIn = true;
      _loggedInUser = name;
      _loginProvider = provider;
      _loginEmail = email;
      _loginPicture = resolvedPicture.isNotEmpty ? resolvedPicture : null;
      _userRole = userRole;
      _userNickname = _userNickname;
      _userHideEmail = _userHideEmail;
      _userWhatsapp = _userWhatsapp;
      _clubId = clubId;
    });

    if (clubId.isNotEmpty) {
      _fetchClubNameOfUser(clubId);
    }

    _startNotificationPolling();
    _syncNotifications();

    if (email != null) {
      await _checkAndProcessInvite(email);
    }

    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Successfully signed in via $provider!'),
        backgroundColor: ShuttleTheme.neonTeal,
      ),
    );
  }

  Future<void> _handleMockLogin(String provider, String name) async {
    _handleLogin(provider, name);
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
                side: BorderSide(color: ShuttleTheme.neonTeal, width: 1.5),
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
                      style: TextStyle(color: ShuttleTheme.onBackground),
                      decoration: InputDecoration(
                        labelText: 'Phone Number',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                        prefixText: '+65 ',
                        prefixStyle: TextStyle(color: ShuttleTheme.onBackground),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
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
                      style: TextStyle(color: ShuttleTheme.onBackground),
                      decoration: InputDecoration(
                        labelText: '6-digit Verification Code',
                        labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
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

  void _showChangelogsDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            final Map<String, List<ChangeLogEntry>> groupedLogs = {};
            for (var log in _changeLogs) {
              groupedLogs.putIfAbsent(log.date, () => []).add(log);
            }

            final sortedDates = groupedLogs.keys.toList();

            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              surfaceTintColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(
                  color: ShuttleTheme.neonTeal,
                  width: 1.5,
                ),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.article_outlined,
                    color: ShuttleTheme.neonTeal,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'SYSTEM LOGS',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: ShuttleTheme.neonTeal,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: 400,
                child: _changeLogs.isEmpty
                    ? Center(
                        child: Text(
                          'No system logs recorded.',
                          style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.4)),
                        ),
                      )
                    : ListView.builder(
                        itemCount: sortedDates.length,
                        itemBuilder: (context, index) {
                          final dateKey = sortedDates[index];
                          final logs = groupedLogs[dateKey] ?? [];
                          final isCollapsed = _collapsedDates.contains(dateKey);
                          final formattedDate = _formatChangelogDate(dateKey);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: ShuttleTheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                              border: Border.all(
                                color: isCollapsed 
                                    ? ShuttleTheme.neonTeal.withValues(alpha: 0.15) 
                                    : ShuttleTheme.neonTeal.withValues(alpha: 0.4),
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              children: [
                                InkWell(
                                  onTap: () {
                                    setStateDialog(() {
                                      if (isCollapsed) {
                                        _collapsedDates.remove(dateKey);
                                      } else {
                                        _collapsedDates.add(dateKey);
                                      }
                                    });
                                    setState(() {});
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          formattedDate,
                                          style: ShuttleTheme.labelCaps.copyWith(
                                            color: ShuttleTheme.neonYellow,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 10,
                                          ),
                                        ),
                                        Icon(
                                          isCollapsed ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                                          color: ShuttleTheme.neonTeal,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (!isCollapsed) ...[
                                  const Divider(color: Colors.white10, height: 1),
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: logs.map((log) {
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 8.0),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                log.title,
                                                style: ShuttleTheme.bodyMd.copyWith(
                                                  color: ShuttleTheme.neonTeal,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                log.description,
                                                style: ShuttleTheme.bodySm.copyWith(color: Colors.white70),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'CLOSE',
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

  void _showCreateScheduleDialog() {
    final dateController = TextEditingController();
    final timeController = TextEditingController();
    final locationController = TextEditingController();
    final courtController = TextEditingController();
    final priceController = TextEditingController();
    final maxPlayersController = TextEditingController(text: '4');
    String selectedStatus = 'draft';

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
                side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.calendar_today,
                    color: ShuttleTheme.neonPink,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'CREATE NEW SCHEDULE',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: ShuttleTheme.neonPink,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: dateController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Date (e.g. May 31, Sun)',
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
                        controller: timeController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Time (e.g. 2pm - 5pm)',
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
                        decoration: InputDecoration(
                          labelText: 'Location (e.g. Pek Kio CC)',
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
                        controller: courtController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Court (e.g. Court 3)',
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
                        controller: priceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Price RM (e.g. 15.00)',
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
                        controller: maxPlayersController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Max Players (e.g. 4)',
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
                      DropdownButtonFormField<String>(
                        initialValue: selectedStatus,
                        dropdownColor: ShuttleTheme.surfaceContainerLowest,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Status',
                          labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'draft', child: Text('DRAFT')),
                          DropdownMenuItem(value: 'released', child: Text('RELEASED')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setStateDialog(() {
                              selectedStatus = val;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'CANCEL',
                    style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.6)),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final date = dateController.text.trim();
                    final time = timeController.text.trim();
                    final location = locationController.text.trim();
                    final court = courtController.text.trim();
                    final price = double.tryParse(priceController.text.trim()) ?? 0.0;
                    final maxP = int.tryParse(maxPlayersController.text.trim()) ?? 4;

                    if (date.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Date cannot be empty.'),
                          backgroundColor: ShuttleTheme.neonPink,
                        ),
                      );
                      return;
                    }

                    String month = 'UPCOMING';
                    final monthRegex = RegExp(r'\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\b', caseSensitive: false);
                    final monthMatch = monthRegex.firstMatch(date);
                    if (monthMatch != null) {
                      final rawMonth = monthMatch.group(1)!.toUpperCase();
                      month = rawMonth.substring(0, rawMonth.length > 4 ? 4 : rawMonth.length);
                      if (month == 'JUNE') month = 'JUNE';
                    }

                    final newSession = BadmintonSession(
                      date: date,
                      time: time.isEmpty ? 'TBD' : time,
                      location: location.isEmpty ? 'Badminton Court' : location,
                      court: court.isEmpty ? '1 court' : court,
                      players: List.filled(maxP, ''),
                      pendingPlayers: [],
                      month: month,
                      isIncomplete: true,
                      maxPlayers: maxP,
                      price: price > 0 ? price : null,
                      status: selectedStatus,
                    );

                    setState(() {
                      _sessions.add(newSession);
                      _rememberSchedule = true;
                      final buffer = StringBuffer();
                      for (var s in _sessions) {
                        buffer.writeln(s.toRawTextBlock());
                        buffer.writeln();
                      }
                      _pastedText = buffer.toString();
                    });
                    await _savePreferences();
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ShuttleTheme.neonTeal,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('CREATE'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showEditScheduleDialog(BadmintonSession session) {
    if (_userRole != 'Admin') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Only administrators can edit the schedule.'),
          backgroundColor: ShuttleTheme.neonPink,
        ),
      );
      return;
    }

    if (_isSessionCompleted(session)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Completed schedules cannot be modified.'),
          backgroundColor: ShuttleTheme.neonPink,
        ),
      );
      return;
    }

    final dateController = TextEditingController(text: session.date);
    final timeController = TextEditingController(text: session.time);
    final locationController = TextEditingController(text: session.location);
    final courtController = TextEditingController(text: session.court);
    final priceController = TextEditingController(text: session.price?.toStringAsFixed(2) ?? '');
    final maxPlayersController = TextEditingController(text: session.maxPlayers.toString());
    String selectedStatus = (session.status == 'draft') ? 'draft' : 'released';
    String selectedCurrency = session.currency;
    bool selectedIsPrivate = session.isPrivate;
    String selectedSport = session.sport.isNotEmpty ? session.sport : (_clubSport.isNotEmpty ? _clubSport : 'Badminton');

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            final bestMatch = CourtMatcher.findBestMatch('${locationController.text} ${courtController.text}', _courts, sport: selectedSport);
            final isExactLinked = bestMatch != null && locationController.text.trim().toLowerCase() == bestMatch.name.trim().toLowerCase();

            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              surfaceTintColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(color: ShuttleTheme.neonTeal, width: 1.5),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.edit,
                    color: ShuttleTheme.neonTeal,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'EDIT SCHEDULE',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: ShuttleTheme.neonTeal,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (bestMatch != null && !isExactLinked) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: ShuttleTheme.neonTeal.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                            border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.lightbulb_outline, color: ShuttleTheme.neonTeal, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Is this the court you want to use?', style: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.7), fontSize: 11)),
                                    Text(bestMatch.name, style: TextStyle(color: ShuttleTheme.neonTeal, fontWeight: FontWeight.bold, fontSize: 13)),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: ShuttleTheme.neonTeal,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  minimumSize: const Size(0, 28),
                                ),
                                onPressed: () {
                                  setStateDialog(() {
                                    locationController.text = bestMatch.name;
                                  });
                                },
                                child: const Text('Apply', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_courts.isNotEmpty) ...[
                        DropdownButtonFormField<String>(
                          dropdownColor: ShuttleTheme.surfaceContainerLowest,
                          style: TextStyle(color: ShuttleTheme.onBackground),
                          decoration: InputDecoration(
                            labelText: 'Link to Court Venue (Optional)',
                            labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                            prefixIcon: Icon(Icons.stadium_outlined, color: ShuttleTheme.neonTeal),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('-- Custom / Other Venue --')),
                            ..._courts.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))),
                          ],
                          onChanged: (val) {
                            if (val != null && val.isNotEmpty) {
                              setStateDialog(() {
                                locationController.text = val;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: dateController,
                        readOnly: true,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Date (tap to select)',
                          labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          suffixIcon: Icon(Icons.calendar_today, color: ShuttleTheme.neonPink),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                          ),
                        ),
                        onTap: () async {
                          final parsedDate = RegExp(r'\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d+)').firstMatch(dateController.text);
                          DateTime initial = DateTime.now();
                          if (parsedDate != null) {
                            try {
                              final monthStr = parsedDate.group(1);
                              final dayVal = int.parse(parsedDate.group(2) ?? '1');
                              final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
                              final monthVal = months.indexOf(monthStr ?? 'Jan') + 1;
                              initial = DateTime(DateTime.now().year, monthVal, dayVal);
                            } catch (_) {}
                          }

                          final DateTime? picked = await showDatePicker(
                            context: context,
                            initialDate: initial,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2030),
                            builder: (context, child) {
                              return Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: ColorScheme.dark(
                                    primary: ShuttleTheme.neonTeal,
                                    onPrimary: Colors.black,
                                    surface: ShuttleTheme.surfaceContainerLowest,
                                    onSurface: Colors.white,
                                  ),
                                ),
                                child: child!,
                              );
                            },
                          );
                          if (picked != null) {
                            final List<String> months = [
                              'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                              'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
                            ];
                            final List<String> weekdays = [
                              'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
                            ];
                            final monthStr = months[picked.month - 1];
                            final weekdayStr = weekdays[picked.weekday - 1];
                            dateController.text = '$monthStr ${picked.day}, $weekdayStr';
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: timeController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Time (e.g. 2pm - 5pm)',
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
                        decoration: InputDecoration(
                          labelText: 'Location (e.g. Pek Kio CC)',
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
                        controller: courtController,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Court (e.g. Court 3)',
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
                          SizedBox(
                            width: 100,
                            child: DropdownButtonFormField<String>(
                              initialValue: selectedCurrency,
                              dropdownColor: ShuttleTheme.surfaceContainerLowest,
                              style: TextStyle(color: ShuttleTheme.onBackground),
                              decoration: InputDecoration(
                                labelText: 'Currency',
                                labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'SGD', child: Text('SGD')),
                                DropdownMenuItem(value: 'RM', child: Text('RM')),
                                DropdownMenuItem(value: 'USD', child: Text('USD')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setStateDialog(() {
                                    selectedCurrency = val;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: priceController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: TextStyle(color: ShuttleTheme.onBackground),
                              decoration: InputDecoration(
                                labelText: 'Price (e.g. 15.00)',
                                labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: maxPlayersController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Max Players (e.g. 4)',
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
                      DropdownButtonFormField<String>(
                        initialValue: selectedStatus,
                        dropdownColor: ShuttleTheme.surfaceContainerLowest,
                        style: TextStyle(color: ShuttleTheme.onBackground),
                        decoration: InputDecoration(
                          labelText: 'Status',
                          labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'draft', child: Text('DRAFT')),
                          DropdownMenuItem(value: 'released', child: Text('RELEASED')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setStateDialog(() {
                              selectedStatus = val;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: selectedSport,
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
                        items: const [
                          DropdownMenuItem(value: 'Badminton', child: Text('Badminton')),
                          DropdownMenuItem(value: 'Pickleball', child: Text('Pickleball')),
                          DropdownMenuItem(value: 'Tennis', child: Text('Tennis')),
                          DropdownMenuItem(value: 'Squash', child: Text('Squash')),
                          DropdownMenuItem(value: 'Table Tennis', child: Text('Table Tennis')),
                          DropdownMenuItem(value: 'Basketball', child: Text('Basketball')),
                          DropdownMenuItem(value: 'Volleyball', child: Text('Volleyball')),
                          DropdownMenuItem(value: 'Padel', child: Text('Padel')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setStateDialog(() {
                              selectedSport = val;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        title: Text(
                          'Private Schedule (Club Members Only)',
                          style: TextStyle(color: ShuttleTheme.onBackground),
                        ),
                        value: selectedIsPrivate,
                        activeColor: ShuttleTheme.neonPink,
                        onChanged: (val) {
                          setStateDialog(() {
                            selectedIsPrivate = val;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'CANCEL',
                    style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.6)),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final date = dateController.text.trim();
                    final time = timeController.text.trim();
                    final location = locationController.text.trim();
                    final court = courtController.text.trim();
                    final price = double.tryParse(priceController.text.trim()) ?? 0.0;
                    final maxP = int.tryParse(maxPlayersController.text.trim()) ?? 4;

                    if (date.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Date cannot be empty.'),
                          backgroundColor: ShuttleTheme.neonPink,
                        ),
                      );
                      return;
                    }

                    String month = 'UPCOMING';
                    final monthRegex = RegExp(r'\b(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\b', caseSensitive: false);
                    final monthMatch = monthRegex.firstMatch(date);
                    if (monthMatch != null) {
                      final rawMonth = monthMatch.group(1)!.toUpperCase();
                      month = rawMonth.substring(0, rawMonth.length > 4 ? 4 : rawMonth.length);
                      if (month == 'JUNE') month = 'JUNE';
                    }

                    List<String> newPlayers = List<String>.from(session.players);
                    if (newPlayers.length != maxP) {
                      if (newPlayers.length < maxP) {
                        newPlayers.addAll(List.filled(maxP - newPlayers.length, ''));
                      } else {
                        newPlayers = newPlayers.sublist(0, maxP);
                      }
                    }

                    final updatedSession = session.copyWith(
                      date: date,
                      time: time.isEmpty ? 'TBD' : time,
                      location: location.isEmpty ? 'Badminton Court' : location,
                      court: court.isEmpty ? '1 court' : court,
                      players: newPlayers,
                      month: month,
                      maxPlayers: maxP,
                      price: price > 0 ? price : null,
                      status: selectedStatus,
                      currency: selectedCurrency,
                      isPrivate: selectedIsPrivate,
                      sport: selectedSport,
                    );

                    setState(() {
                      final index = _sessions.indexWhere((s) =>
                          (s.firestoreId != null && s.firestoreId == session.firestoreId) ||
                          (s.firestoreId == null && s.date == session.date && s.time == session.time && s.location == session.location));
                      if (index != -1) {
                        _sessions[index] = updatedSession;
                      }
                      _saveUpdatedSession(updatedSession);
                      
                      final localPasted = _sessions.where((s) => s.firestoreId == null).toList();
                      final buffer = StringBuffer();
                      for (var s in localPasted) {
                        buffer.writeln(s.toRawTextBlock());
                        buffer.writeln();
                      }
                      _pastedText = buffer.toString();
                    });
                    await _savePreferences();

                    if (context.mounted) Navigator.pop(context);
                    
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Schedule updated successfully!'),
                          backgroundColor: ShuttleTheme.neonTeal,
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ShuttleTheme.neonTeal,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('SAVE'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showNotificationsDialog() {
    if (!_isLoggedIn) {
      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            backgroundColor: ShuttleTheme.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
              side: BorderSide(
                color: ShuttleTheme.neonPink,
                width: 1.5,
              ),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.notifications_none,
                  color: ShuttleTheme.neonPink,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  'NOTIFICATIONS',
                  style: ShuttleTheme.headlineSm.copyWith(
                    color: ShuttleTheme.neonPink,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            content: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Text(
                'Please log in to view notification alerts.',
                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.7)),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'CLOSE',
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
      return;
    }

    if (_userRole == 'Member' || _userRole == 'Player') {
      _clearPlayerNotifications();
    }

    setState(() {
      _hasUnreadNotifications = false;
    });

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLowest,
          surfaceTintColor: ShuttleTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
            side: BorderSide(
              color: ShuttleTheme.neonPink,
              width: 1.5,
            ),
          ),
          title: Row(
            children: [
              Icon(
                Icons.notifications_active,
                color: ShuttleTheme.neonPink,
                size: 24,
              ),
              const SizedBox(width: 8),
              Text(
                'NOTIFICATIONS',
                style: ShuttleTheme.headlineSm.copyWith(
                  color: ShuttleTheme.neonPink,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          content: Container(
            width: double.maxFinite,
            constraints: const BoxConstraints(maxHeight: 300),
            child: _notifications.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24.0),
                    child: Text(
                      'No notifications yet.',
                      style: ShuttleTheme.bodyMd.copyWith(
                        color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _notifications.length,
                    itemBuilder: (context, index) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8.0),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: ShuttleTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                        ),
                        child: Text(
                          _notifications[index],
                          style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _syncNotifications();
              },
              child: Text(
                'CLOSE',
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
  }

  void _showProfileDialog() async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;
    if (!mounted) return;

    final nicknameController = TextEditingController(text: _userNickname);
    final whatsappController = TextEditingController(text: _userWhatsapp);
    bool hideEmailTemp = _userHideEmail;
    bool isSavingProfile = false;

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
                    _isLoggedIn ? 'PLAYER DETAILS' : 'PLAYER PROFILE',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: _isLoggedIn ? _getProviderColor(_loginProvider) : ShuttleTheme.neonPink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              content: _isLoggedIn
                  ? SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _getProviderColor(_loginProvider).withValues(alpha: 0.15),
                              border: Border.all(color: _getProviderColor(_loginProvider), width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: _getProviderColor(_loginProvider).withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                              image: (_loginPicture != null && _loginPicture!.isNotEmpty)
                                  ? DecorationImage(
                                      image: NetworkImage(_loginPicture!),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: (_loginPicture == null || _loginPicture!.isEmpty)
                                ? Center(
                                    child: Icon(
                                      _getProviderIcon(_loginProvider),
                                      color: _getProviderColor(_loginProvider),
                                      size: 36,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _loggedInUser ?? '',
                            style: ShuttleTheme.headlineSm.copyWith(
                              color: ShuttleTheme.onBackground,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (_loginEmail != null && _loginEmail!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              _loginEmail!,
                              style: ShuttleTheme.bodySm.copyWith(
                                color: ShuttleTheme.onBackground.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            'Signed in via $_loginProvider',
                            style: ShuttleTheme.bodySm.copyWith(
                              color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: _userRole == 'Admin'
                                  ? ShuttleTheme.neonPink.withValues(alpha: 0.15)
                                  : ShuttleTheme.neonTeal.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                              border: Border.all(
                                color: _userRole == 'Admin'
                                    ? ShuttleTheme.neonPink
                                    : ShuttleTheme.neonTeal,
                                width: 1.0,
                              ),
                            ),
                            child: Text(
                              'ROLE: ${_userRole.toUpperCase()}',
                              style: ShuttleTheme.labelCaps.copyWith(
                                color: _userRole == 'Admin'
                                    ? ShuttleTheme.neonPink
                                    : ShuttleTheme.neonTeal,
                              ),
                            ),
                          ),
                          if (_clubId.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: ShuttleTheme.neonYellow.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                border: Border.all(
                                  color: ShuttleTheme.neonYellow,
                                  width: 1.0,
                                ),
                              ),
                              child: Text(
                                'CLUB: ${_clubName.isNotEmpty ? _clubName.toUpperCase() : _clubId.toUpperCase()}${(_userRole == 'Player' && _memberRequest) ? " (PENDING ADMISSION)" : ""}',
                                style: ShuttleTheme.labelCaps.copyWith(
                                  color: ShuttleTheme.neonYellow,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (_userRole == 'Player') ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Checkbox(
                                  value: _memberRequest,
                                  activeColor: ShuttleTheme.neonYellow,
                                  checkColor: Colors.black,
                                  onChanged: (bool? newValue) async {
                                    if (newValue != null) {
                                      final success = await _updateFirestoreMemberRequest(_loginEmail ?? '', newValue);
                                      if (success) {
                                        final prefs = await SharedPreferences.getInstance();
                                        await prefs.setBool('login_member_request', newValue);
                                        setStateDialog(() {
                                          _memberRequest = newValue;
                                        });
                                      } else {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Failed to update request status.'),
                                            backgroundColor: ShuttleTheme.neonPink,
                                          ),
                                        );
                                      }
                                    }
                                  },
                                ),
                                Text(
                                  'Apply for Club Member Admission',
                                  style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_isLoggedIn) ...[
                            const Divider(color: Colors.white10),
                            const SizedBox(height: 12),
                            Text(
                              'PROFILE DETAILS',
                              style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonTeal, fontSize: 8),
                            ),
                            const SizedBox(height: 8),
                             TextField(
                              controller: nicknameController,
                              style: TextStyle(color: ShuttleTheme.onBackground),
                              decoration: InputDecoration(
                                labelText: 'Nickname',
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
                              controller: whatsappController,
                              style: TextStyle(color: ShuttleTheme.onBackground),
                              decoration: InputDecoration(
                                labelText: 'WhatsApp Number (e.g. +60123456789)',
                                labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                                ),
                              ),
                              keyboardType: TextInputType.phone,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Checkbox(
                                  value: hideEmailTemp,
                                  activeColor: ShuttleTheme.neonTeal,
                                  checkColor: Colors.black,
                                  onChanged: (bool? val) {
                                    if (val != null) {
                                      setStateDialog(() {
                                        hideEmailTemp = val;
                                      });
                                    }
                                  },
                                ),
                                Text(
                                  'Hide my email from others',
                                  style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                                ),
                              ],
                            ),
                            const Divider(color: Colors.white10),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'APP THEME',
                                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonTeal, fontSize: 8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<ShuttleThemeMode>(
                              initialValue: ShuttleTheme.currentMode,
                              dropdownColor: ShuttleTheme.surfaceContainerLow,
                              style: TextStyle(color: ShuttleTheme.onBackground),
                              decoration: InputDecoration(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.onBackground.withValues(alpha: 0.2)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: ShuttleTheme.neonTeal),
                                ),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: ShuttleThemeMode.cyber,
                                  child: Text('Cyber Glow', style: TextStyle(color: ShuttleTheme.onBackground)),
                                ),
                                DropdownMenuItem(
                                  value: ShuttleThemeMode.dark,
                                  child: Text('Dark Mode', style: TextStyle(color: ShuttleTheme.onBackground)),
                                ),
                                DropdownMenuItem(
                                  value: ShuttleThemeMode.plain,
                                  child: Text('Plain (Light)', style: TextStyle(color: ShuttleTheme.onBackground)),
                                ),
                                DropdownMenuItem(
                                  value: ShuttleThemeMode.contrast,
                                  child: Text('High Contrast', style: TextStyle(color: ShuttleTheme.onBackground)),
                                ),
                                DropdownMenuItem(
                                  value: ShuttleThemeMode.whiteChristmas,
                                  child: Text('White Christmas', style: TextStyle(color: ShuttleTheme.onBackground)),
                                ),
                                DropdownMenuItem(
                                  value: ShuttleThemeMode.redChristmas,
                                  child: Text('Red Christmas', style: TextStyle(color: ShuttleTheme.onBackground)),
                                ),
                              ],
                              onChanged: (ShuttleThemeMode? newMode) async {
                                if (newMode != null) {
                                  setStateDialog(() {});
                                  ShuttleTheme.currentMode = newMode;
                                  final prefs = await SharedPreferences.getInstance();
                                  await prefs.setString('app_theme_mode', newMode.name);
                                }
                              },
                            ),
                          const SizedBox(height: 12),
                          if (isSavingProfile)
                            Center(child: CircularProgressIndicator(color: ShuttleTheme.neonTeal))
                          else
                            ElevatedButton(
                              onPressed: () async {
                                final email = _loginEmail;
                                if (email == null || email.isEmpty) return;

                                final nick = nicknameController.text.trim();
                                if (hideEmailTemp && nick.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Nickname is required when hiding email.'),
                                      backgroundColor: ShuttleTheme.neonPink,
                                    ),
                                  );
                                  return;
                                }

                                setStateDialog(() {
                                  isSavingProfile = true;
                                });

                                try {
                                  // 1. Check uniqueness of the nickname
                                  if (nick.isNotEmpty) {
                                    final response = await http.get(Uri.parse(
                                      'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users?key=$_firebaseApiKey'
                                    )).timeout(const Duration(seconds: 5));

                                    if (response.statusCode == 200) {
                                      final data = jsonDecode(response.body);
                                      final docs = data['documents'] as List<dynamic>?;
                                      if (docs != null) {
                                        bool taken = false;
                                        for (var doc in docs) {
                                          final namePath = doc['name'] as String;
                                          final docEmail = namePath.split('/').last;
                                          if (docEmail != email) {
                                            final fields = doc['fields'] as Map<String, dynamic>?;
                                            if (fields != null && fields['nickname'] != null) {
                                              final existingNick = fields['nickname']['stringValue'] as String?;
                                              final existingClubId = fields['clubId'] != null ? fields['clubId']['stringValue'] as String? : '';
                                              
                                              // Only enforce uniqueness if the other user belongs to the same club.
                                              // If the user hasn't joined a club yet (_clubId is empty), we can either skip or check against other unassigned users.
                                              // We'll enforce it strictly if _clubId matches.
                                              if (existingNick != null && existingNick.toLowerCase() == nick.toLowerCase()) {
                                                if (_clubId.isNotEmpty && existingClubId == _clubId) {
                                                  taken = true;
                                                  break;
                                                }
                                              }
                                            }
                                          }
                                        }
                                        if (taken) {
                                          setStateDialog(() {
                                            isSavingProfile = false;
                                          });
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text("Nickname '$nick' is already taken. Please choose another."),
                                              backgroundColor: ShuttleTheme.neonPink,
                                            ),
                                          );
                                          return;
                                        }
                                      }
                                    }
                                  }

                                  // 2. Patch Firestore user document
                                  final encodedEmail = Uri.encodeComponent(email);
                                  final whatsapp = whatsappController.text.trim();
                                  final updateMask = 'updateMask.fieldPaths=nickname&updateMask.fieldPaths=hideEmail&updateMask.fieldPaths=whatsapp';
                                  final patchResponse = await http.patch(
                                    Uri.parse(
                                      'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?$updateMask&key=$_firebaseApiKey'
                                    ),
                                    headers: {'Content-Type': 'application/json'},
                                    body: jsonEncode({
                                      'fields': {
                                        'nickname': { 'stringValue': nick },
                                        'hideEmail': { 'booleanValue': hideEmailTemp },
                                        'whatsapp': { 'stringValue': whatsapp }
                                      }
                                    })
                                  ).timeout(const Duration(seconds: 5));

                                  if (patchResponse.statusCode == 200) {
                                    final prefs = await SharedPreferences.getInstance();
                                    await prefs.setString('login_nickname', nick);
                                    await prefs.setBool('login_hide_email', hideEmailTemp);
                                    await prefs.setString('login_whatsapp', whatsapp);

                                    setState(() {
                                      _userNickname = nick;
                                      _userHideEmail = hideEmailTemp;
                                      _userWhatsapp = whatsapp;
                                    });

                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Profile saved successfully!'),
                                        backgroundColor: ShuttleTheme.neonTeal,
                                      ),
                                    );
                                  } else {
                                    throw Exception("Firestore patch error");
                                  }
                                } catch (e) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Failed to save profile: $e'),
                                      backgroundColor: ShuttleTheme.neonPink,
                                    ),
                                  );
                                } finally {
                                  setStateDialog(() {
                                    isSavingProfile = false;
                                  });
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ShuttleTheme.neonTeal,
                                foregroundColor: Colors.black,
                                minimumSize: const Size(double.infinity, 36),
                              ),
                              child: const Text('SAVE PROFILE'),
                            ),
                        ],
                        const Divider(color: Colors.white10),
                        const SizedBox(height: 8),
                        Text(
                          'Good luck, play hard, and check schedule listings to guarantee court slot bookings.',
                          textAlign: TextAlign.center,
                          style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground),
                        ),
                      ],
                    ),
                  )
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SIGN IN WITH GOOGLE',
                            style: ShuttleTheme.bodyMd.copyWith(fontWeight: FontWeight.w900, color: ShuttleTheme.neonTeal),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sign in with your Google account to access your sports clubs, live court schedules, and RSVPs.',
                            style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.7)),
                          ),
                          const SizedBox(height: 16),
                          if (kIsWeb) ...[
                            Text(
                              'GOOGLE SIGN IN',
                              style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonYellow, fontSize: 8),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: 44,
                              alignment: Alignment.center,
                              child: const HtmlElementView(viewType: 'google-signin-button'),
                            ),
                            const SizedBox(height: 8),
                            if (_googleClientId.contains('xxxxxx')) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: ShuttleTheme.neonYellow.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                                  border: Border.all(color: ShuttleTheme.neonYellow.withOpacity(0.3)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.warning_amber_rounded, color: ShuttleTheme.neonYellow, size: 16),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Default placeholder Client ID is active. Configure your valid Client ID inside the root .env file and relaunch the app to avoid 401 errors. Make sure to add "${getPlatformOrigin()}" to your Authorized JavaScript Origins.',
                                        style: ShuttleTheme.bodySm.copyWith(color: ShuttleTheme.neonYellow, fontSize: 10),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ] else ...[
                            _buildSSOButton(
                              provider: 'Google Sign In',
                              icon: Icons.g_mobiledata,
                              color: ShuttleTheme.neonYellow,
                              onTap: () => _handleMockLogin('Google', 'Google Player'),
                            ),
                          ],

                        ],
                      ),
                    ),
              actions: [
                if (_isLoggedIn)
                  TextButton(
                    onPressed: () async {
                      _stopNotificationPolling();
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.remove('is_logged_in');
                      await prefs.remove('logged_in_user');
                      await prefs.remove('login_provider');
                      await prefs.remove('login_email');
                      await prefs.remove('login_picture');
                      await prefs.remove('login_role');
                      await prefs.remove('login_member_request');
                      await prefs.remove('login_club_id');
                      setState(() {
                        _isLoggedIn = false;
                        _loggedInUser = null;
                        _loginProvider = null;
                        _loginEmail = null;
                        _loginPicture = null;
                        _userRole = 'Player';
                        _memberRequest = false;
                        _clubId = '';
                      });
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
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

  void _showManagePlayersDialog() {
    List<Map<String, String>> users0 = [];
    bool isLoading = true;
    final emailController = TextEditingController();
    String selectedAddRole = 'Player';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            void loadUsers() async {
              setStateDialog(() {
                isLoading = true;
              });
              final users = await _fetchFirestoreUsers();
              setStateDialog(() {
                users0 = users;
                isLoading = false;
              });
            }

            // Trigger fetch on first build
            if (isLoading && users0.isEmpty) {
              Future.microtask(() => loadUsers());
            }

            return AlertDialog(
              backgroundColor: ShuttleTheme.surfaceContainerLowest,
              surfaceTintColor: ShuttleTheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                side: BorderSide(
                  color: ShuttleTheme.neonPink,
                  width: 1.5,
                ),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.admin_panel_settings,
                    color: ShuttleTheme.neonPink,
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                   Text(
                    'MANAGE CLUB',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: ShuttleTheme.neonPink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Add New Player Section
                    Text(
                      'ADD NEW PLAYER',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: ShuttleTheme.neonYellow,
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: emailController,
                            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                            decoration: InputDecoration(
                              hintText: 'Enter player email',
                              hintStyle: ShuttleTheme.bodyMd.copyWith(
                                color: ShuttleTheme.onBackground.withValues(alpha: 0.3),
                              ),
                              enabledBorder: UnderlineInputBorder(
                                borderSide: BorderSide(color: ShuttleTheme.outline),
                              ),
                              focusedBorder: UnderlineInputBorder(
                                borderSide: BorderSide(color: ShuttleTheme.neonYellow),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        DropdownButton<String>(
                          value: selectedAddRole,
                          dropdownColor: ShuttleTheme.surfaceContainerLow,
                          underline: Container(),
                          style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold),
                          items: <String>['Admin', 'Member', 'Player']
                              .map<DropdownMenuItem<String>>((String value) {
                            return DropdownMenuItem<String>(
                              value: value,
                              child: Text(
                                value.toUpperCase(),
                                style: TextStyle(
                                  color: value == 'Admin'
                                      ? ShuttleTheme.neonPink
                                      : value == 'Member'
                                          ? ShuttleTheme.neonYellow
                                          : ShuttleTheme.neonTeal,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (String? newValue) {
                            if (newValue != null) {
                              setStateDialog(() {
                                selectedAddRole = newValue;
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: Icon(Icons.add, color: ShuttleTheme.neonYellow),
                          onPressed: () async {
                            final email = emailController.text.trim();
                            if (email.isEmpty || !email.contains('@')) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Please enter a valid email address.'),
                                  backgroundColor: ShuttleTheme.neonPink,
                                ),
                              );
                              return;
                            }
                            setStateDialog(() {
                              isLoading = true;
                            });
                            final success = await _updateFirestoreUserRole(email, selectedAddRole);
                            if (success) {
                              emailController.clear();
                              loadUsers();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Added $email as $selectedAddRole successfully!'),
                                  backgroundColor: ShuttleTheme.neonTeal,
                                ),
                              );
                            } else {
                              setStateDialog(() {
                                isLoading = false;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to add player.'),
                                  backgroundColor: ShuttleTheme.neonPink,
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Divider(color: Colors.white10),
                    const SizedBox(height: 12),
                    Text(
                      'REGISTERED PLAYERS',
                      style: ShuttleTheme.labelCaps.copyWith(
                        color: ShuttleTheme.neonTeal,
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isLoading)
                      Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 24.0),
                          child: CircularProgressIndicator(color: ShuttleTheme.neonPink),
                        ),
                      )
                    else if (users0.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24.0),
                          child: Text(
                            'No registered players found.',
                            style: ShuttleTheme.bodyMd.copyWith(
                              color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: users0.length,
                          itemBuilder: (context, index) {
                            final user = users0[index];
                            final email = user['email'] ?? '';
                            final role = user['role'] ?? 'Player';
                            final nickname = user['nickname'] ?? '';
                            final displayName = nickname.isNotEmpty
                                ? '$nickname ($email)'
                                : email;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8.0),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: ShuttleTheme.surfaceContainerLow.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                border: Border.all(
                                  color: ShuttleTheme.outline.withValues(alpha: 0.1),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      displayName,
                                      style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  DropdownButton<String>(
                                    value: role,
                                    dropdownColor: ShuttleTheme.surfaceContainerLow,
                                    underline: Container(),
                                    style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold),
                                    items: <String>['Admin', 'Member', 'Player']
                                        .map<DropdownMenuItem<String>>((String value) {
                                      return DropdownMenuItem<String>(
                                        value: value,
                                        child: Text(
                                          value.toUpperCase(),
                                          style: TextStyle(
                                            color: value == 'Admin'
                                                ? ShuttleTheme.neonPink
                                                : value == 'Member'
                                                    ? ShuttleTheme.neonYellow
                                                    : ShuttleTheme.neonTeal,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (String? newValue) async {
                                      if (newValue != null && newValue != role) {
                                        setStateDialog(() {
                                          isLoading = true;
                                        });
                                        final hadReq = user['memberRequest'] == 'true';
                                        final success = await _updateFirestoreUserRole(email, newValue, hadMemberRequest: hadReq);
                                        if (success) {
                                          loadUsers();
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Updated $email to $newValue!'),
                                              backgroundColor: ShuttleTheme.neonTeal,
                                            ),
                                          );
                                        } else {
                                          setStateDialog(() {
                                            isLoading = false;
                                          });
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Failed to update role.'),
                                              backgroundColor: ShuttleTheme.neonPink,
                                            ),
                                          );
                                        }
                                      }
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    emailController.dispose();
                    Navigator.of(context).pop();
                    _showProfileDialog(); // Go back to profile view
                  },
                  child: Text(
                    'BACK',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: Colors.white70,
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

  Future<List<BadmintonSession>> _fetchSchedulesFromFirestore() async {
    try {
      final response = await http.get(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/schedules?key=$_firebaseApiKey'
        )
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final documents = data['documents'] as List?;
        if (documents != null) {
          final List<BadmintonSession> list = [];
          for (var doc in documents) {
            final docName = doc['name'] as String;
            final relativePath = docName.split('/documents/').last;
            final fields = doc['fields'] as Map?;
            var clubIdVal = '';
            if (fields != null && fields['club_id'] != null) {
              clubIdVal = fields['club_id']['stringValue'] as String? ?? '';
            }
            if (clubIdVal.isEmpty) {
              clubIdVal = 'boBpQLSySd3kFaWSq6Wp';
            }
            if (fields != null && fields['jsonString'] != null) {
              final jsonStr = fields['jsonString']['stringValue'] as String;
              final sessionMap = jsonDecode(jsonStr) as Map<String, dynamic>;
              sessionMap['firestoreId'] = relativePath;
              var session = BadmintonSession.fromJson(sessionMap);
              
              final isPrivateVal = (fields != null && fields['isPrivate'] != null)
                  ? (fields['isPrivate']['booleanValue'] as bool? ?? session.isPrivate)
                  : session.isPrivate;
              session = session.copyWith(isPrivate: isPrivateVal, clubId: clubIdVal);
              
              final isMatch = (clubIdVal == _clubId) || 
                              (clubIdVal == 'boBpQLSySd3kFaWSq6Wp' && _clubName.toLowerCase() == 'ppl') ||
                              (clubIdVal == 'boBpQLSySd3kFaWSq6Wp' && _clubId == 'boBpQLSySd3kFaWSq6Wp');
              if (isMatch || !isPrivateVal) {
                list.add(session);
              }
            }
          }
          return list;
        }
      }
    } catch (e) {
      print("Error fetching schedules from Firestore: $e");
    }
    return [];
  }

  Future<bool> _deleteScheduleFromFirestore(String docName) async {
    try {
      final response = await http.delete(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/$docName?key=$_firebaseApiKey'
        )
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      print("Error deleting schedule: $e");
      return false;
    }
  }

  void _deleteSchedule(BadmintonSession session) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return;
    
    // Check if session datetime is upcoming
    final dt = _getSessionDateTime(session);
    if (dt.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cannot remove past schedules.'),
          backgroundColor: ShuttleTheme.neonPink,
        ),
      );
      return;
    }
    
    // Show confirmation dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ShuttleTheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
          side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
        ),
        title: Text('DELETE SCHEDULE', style: TextStyle(color: ShuttleTheme.neonPink, fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to delete this schedule? This action is permanent.', style: TextStyle(color: ShuttleTheme.onBackground)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('CANCEL', style: TextStyle(color: ShuttleTheme.secondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ShuttleTheme.neonPink),
            onPressed: () => Navigator.pop(context, true),
            child: Text('DELETE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    
    if (confirm == true) {
      if (session.firestoreId != null) {
        final success = await _deleteScheduleFromFirestore(session.firestoreId!);
        if (success) {
          setState(() {
            _sessions.removeWhere((s) => s.firestoreId == session.firestoreId);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Schedule deleted successfully.'),
              backgroundColor: ShuttleTheme.neonTeal,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete schedule.'),
              backgroundColor: ShuttleTheme.neonPink,
            ),
          );
        }
      } else {
        // Local only
        setState(() {
          _sessions.remove(session);
        });
      }
    }
  }

  Future<String?> _saveScheduleToFirestore(BadmintonSession session) async {
    try {
      final defaultClubId = _clubId.trim().isEmpty ? 'boBpQLSySd3kFaWSq6Wp' : _clubId.trim();
      final response = await http.post(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/schedules?key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'jsonString': {
              'stringValue': jsonEncode(session.toJson())
            },
            'status': {
              'stringValue': session.status
            },
            'club_id': {
              'stringValue': defaultClubId
            },
            'isPrivate': {
              'booleanValue': session.isPrivate
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docName = data['name'] as String;
        return docName.split('/documents/').last;
      }
    } catch (e) {
      print("Error saving schedule to Firestore: $e");
    }
    return null;
  }

  Future<bool> _updateScheduleInFirestore(BadmintonSession session) async {
    if (session.firestoreId == null) {
      final docId = await _saveScheduleToFirestore(session);
      return docId != null;
    }
    try {
      String docPath = session.firestoreId!.trim();
      if (!docPath.contains('/')) {
        docPath = 'schedules/$docPath';
      }
      final defaultClubId = _clubId.trim().isEmpty ? 'boBpQLSySd3kFaWSq6Wp' : _clubId.trim();
      final response = await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/$docPath?updateMask.fieldPaths=jsonString&updateMask.fieldPaths=status&updateMask.fieldPaths=club_id&updateMask.fieldPaths=isPrivate&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'jsonString': {
              'stringValue': jsonEncode(session.toJson())
            },
            'status': {
              'stringValue': session.status
            },
            'club_id': {
              'stringValue': defaultClubId
            },
            'isPrivate': {
              'booleanValue': session.isPrivate
            }
          }
        })
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return true;
      } else {
        print("Firestore update error ${response.statusCode}: ${response.body}");
        return false;
      }
    } catch (e) {
      print("Error updating schedule in Firestore: $e");
      return false;
    }
  }

  Future<void> _refreshSessionsList() async {
    final firestoreSchedules = await _fetchSchedulesFromFirestore();
    if (mounted) {
      setState(() {
        final localPasted = _sessions.where((s) => s.firestoreId == null).toList();
        _sessions = [...localPasted, ...firestoreSchedules];
      });
    }
  }

  Future<void> _handleUploadReceipt(BadmintonSession session, List<String> players, String remarks) async {
    final String userNickLower = _userNickname.trim().toLowerCase();
    final String loggedInUserLower = (_loggedInUser ?? '').trim().toLowerCase();
    
    if (players.isEmpty) return;

    final remarksController = TextEditingController(text: remarks);
    bool? fromCameraChoice;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ShuttleTheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(ShuttleTheme.radiusLarge)),
      ),
      builder: (sheetContext) {
        final numPlayers = players.length;
        final totalAmount = (session.price ?? 0) * (numPlayers > 1 ? numPlayers : 1);
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'SUBMIT PAYMENT RECEIPT',
                    style: ShuttleTheme.headlineSm.copyWith(
                      color: ShuttleTheme.neonPink,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: ShuttleTheme.onBackground, size: 20),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ShuttleTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                  border: Border.all(color: ShuttleTheme.neonPink.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          session.date.toUpperCase(),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Text(
                          '${session.currency} ${totalAmount.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: ShuttleTheme.neonYellow,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'For: ${players.join(', ')}',
                      style: TextStyle(
                        color: ShuttleTheme.onBackground.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: remarksController,
                style: TextStyle(color: ShuttleTheme.onBackground, fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Payment Note / Ref # (Optional)',
                  labelStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.6), fontSize: 12),
                  hintText: 'e.g. GCash Ref #123456789',
                  hintStyle: TextStyle(color: ShuttleTheme.onBackground.withValues(alpha: 0.3), fontSize: 12),
                  isDense: true,
                  filled: true,
                  fillColor: ShuttleTheme.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                    borderSide: BorderSide(color: ShuttleTheme.outline.withValues(alpha: 0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                    borderSide: BorderSide(color: ShuttleTheme.outline.withValues(alpha: 0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                    borderSide: BorderSide(color: ShuttleTheme.neonPink),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'SELECT RECEIPT IMAGE',
                style: ShuttleTheme.labelCaps.copyWith(
                  color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ShuttleTheme.surfaceContainerLow,
                        foregroundColor: ShuttleTheme.neonYellow,
                        side: BorderSide(color: ShuttleTheme.neonYellow.withValues(alpha: 0.6)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        ),
                      ),
                      onPressed: () {
                        fromCameraChoice = true;
                        Navigator.of(sheetContext).pop();
                      },
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('CAMERA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ShuttleTheme.neonPink,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                        ),
                      ),
                      onPressed: () {
                        fromCameraChoice = false;
                        Navigator.of(sheetContext).pop();
                      },
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('GALLERY', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (fromCameraChoice == null) return;
    final String selectedRemarks = remarksController.text.trim();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Opening file selector...'),
        duration: Duration(seconds: 2),
      ),
    );

    Uint8List? rawBytes;
    try {
      rawBytes = await pickImageBytes(fromCamera: fromCameraChoice!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file picker: $e'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
      return;
    }

    if (rawBytes == null || rawBytes.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
      }
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Compressing and uploading receipt...'),
        duration: Duration(days: 1),
      ),
    );

    try {
      final compressedBytes = compressReceiptImage(rawBytes);
      
      final now = DateTime.now().millisecondsSinceEpoch;
      final firstPlayerKey = players.first.trim().replaceAll(' ', '_').toLowerCase();
      final sanitizedDocId = (session.firestoreId ?? 'session').replaceAll('/', '_');
      final storagePath = 'receipts/${sanitizedDocId}_${firstPlayerKey}_$now.jpg';
      final uploadUrl = 'https://firebasestorage.googleapis.com/v0/b/project-que-bf45e.firebasestorage.app/o?uploadType=media&name=${Uri.encodeComponent(storagePath)}';
      
      final response = await http.post(
        Uri.parse(uploadUrl),
        headers: {'Content-Type': 'image/jpeg'},
        body: compressedBytes,
      ).timeout(const Duration(seconds: 20));
      
      if (response.statusCode == 200) {
        final metadata = jsonDecode(response.body);
        final customMetadata = metadata['metadata'] as Map<String, dynamic>?;
        final downloadToken = (metadata['downloadTokens'] as String?) ?? (customMetadata?['firebaseStorageDownloadTokens'] as String?);
        
        String downloadUrl = 'https://firebasestorage.googleapis.com/v0/b/project-que-bf45e.firebasestorage.app/o/${Uri.encodeComponent(storagePath)}?alt=media';
        if (downloadToken != null && downloadToken.isNotEmpty) {
          downloadUrl += '&token=$downloadToken';
        }
        
        final updatedPayments = Map<String, dynamic>.from(session.payments);
        for (var player in players) {
          final pTrim = player.trim();
          final pKey = pTrim.toLowerCase();
          
          final isCurrentUser = pKey == userNickLower || pKey == loggedInUserLower;
          
          String remarksToUse = selectedRemarks;
          String? paidByToUse;
          
          if (!isCurrentUser) {
            final payerName = _userNickname.isNotEmpty ? _userNickname : (_loggedInUser ?? 'Unknown');
            remarksToUse = selectedRemarks.isNotEmpty ? selectedRemarks : 'Paid by $payerName';
            paidByToUse = payerName;
          }
          
          updatedPayments[pKey] = {
            'status': 'pending',
            'receiptUrl': downloadUrl,
            'remarks': remarksToUse,
            if (paidByToUse != null) 'paidBy': paidByToUse,
            'updatedAt': now,
          };
        }
        
        final updatedSession = session.copyWith(payments: updatedPayments);
        final success = await _updateScheduleInFirestore(updatedSession);
        
        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          if (success) {
            setState(() {
              final idx = _sessions.indexWhere((s) => (s.firestoreId != null && s.firestoreId == session.firestoreId) || (s.date == session.date && s.time == session.time && s.location == session.location));
              if (idx != -1) {
                _sessions[idx] = updatedSession;
              }
            });
            final targetPlayers = players.join(', ');
            final payerName = _userNickname.isNotEmpty ? _userNickname : (_loggedInUser ?? 'Unknown');
            final isPayingSelf = players.first.trim().toLowerCase() == userNickLower || players.first.trim().toLowerCase() == loggedInUserLower;
            final msg = isPayingSelf
                ? 'Receipt uploaded successfully for yourself! Pending admin confirmation.'
                : 'Receipt uploaded successfully for $targetPlayers! Paid by $payerName. Admin has been notified.';
                
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(msg),
                backgroundColor: ShuttleTheme.neonTeal,
                duration: const Duration(seconds: 4),
              ),
            );
            _refreshSessionsList();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Failed to update payment status in database.'),
                backgroundColor: ShuttleTheme.neonPink,
              ),
            );
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Upload failed: ${response.statusCode}'),
              backgroundColor: ShuttleTheme.neonPink,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error uploading receipt: $e'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
    }
  }

  Future<void> _handleConfirmPayment(BadmintonSession session, String player, String status) async {
    final updatedPayments = Map<String, dynamic>.from(session.payments);
    final currentRecord = updatedPayments[player.trim().toLowerCase()] ?? {};
    
    updatedPayments[player.trim().toLowerCase()] = {
      ...Map<String, dynamic>.from(currentRecord),
      'status': status,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    
    final updatedSession = session.copyWith(payments: updatedPayments);
    final success = await _updateScheduleInFirestore(updatedSession);
    
    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Payment status for $player marked as $status!'),
            backgroundColor: ShuttleTheme.neonTeal,
          ),
        );
        _refreshSessionsList();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to update payment status.'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
    }
  }

  void _saveUpdatedSession(BadmintonSession updatedSession) {
    if (updatedSession.firestoreId != null) {
      _updateScheduleInFirestore(updatedSession);
    }
  }

  Future<List<Map<String, String>>> _fetchFirestoreUsers() async {
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docs = data['documents'] as List<dynamic>?;
        if (docs != null) {
          return docs.map((doc) {
            final namePath = doc['name'] as String;
            final email = namePath.split('/').last;
            final fields = doc['fields'] as Map<String, dynamic>?;
            print("main_view Firestore user fields for $email: $fields");
            final role = (fields != null && fields['role'] != null)
                ? (fields['role']['stringValue'] as String? ?? 'Player')
                : 'Player';
            final nickname = (fields != null && fields['nickname'] != null)
                ? (fields['nickname']['stringValue'] as String? ?? '')
                : '';
            final whatsapp = (fields != null && fields['whatsapp'] != null)
                ? (fields['whatsapp']['stringValue'] as String? ?? '')
                : '';
            final memberRequest = (fields != null && fields['memberRequest'] != null)
                ? (fields['memberRequest']['booleanValue'] as bool? ?? false)
                : false;
            return {
              'email': email,
              'role': role,
              'nickname': nickname,
              'whatsapp': whatsapp,
              'memberRequest': memberRequest ? 'true' : 'false'
            };
          }).toList();
        }
      }
    } catch (e) {
      print("Error fetching firestore users: $e");
    }
    return [];
  }

  Future<List<ChangeLogEntry>> _fetchChangelogsFromFirestore() async {
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/changelogs?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docs = data['documents'] as List<dynamic>?;
        if (docs != null) {
          final List<ChangeLogEntry> loadedLogs = [];
          for (var doc in docs) {
            final fields = doc['fields'] as Map<String, dynamic>?;
            if (fields != null) {
              final date = fields['date'] != null ? (fields['date']['stringValue'] as String? ?? '') : '';
              final title = fields['title'] != null ? (fields['title']['stringValue'] as String? ?? '') : '';
              final description = fields['description'] != null ? (fields['description']['stringValue'] as String? ?? '') : '';
              final timestampStr = fields['timestamp'] != null 
                  ? (fields['timestamp']['integerValue'] as String? ?? 
                     fields['timestamp']['stringValue'] as String? ?? '0')
                  : '0';
              final timestamp = int.tryParse(timestampStr) ?? 0;
              loadedLogs.add(ChangeLogEntry(
                date: date,
                title: title,
                description: description,
                timestamp: timestamp,
              ));
            }
          }
          loadedLogs.sort((a, b) => (b.timestamp ?? 0).compareTo(a.timestamp ?? 0));
          return loadedLogs;
        }
      }
    } catch (e) {
      print("Failed to fetch changelogs from Firestore: $e");
    }
    return [];
  }

  Future<String?> _createClubInFirestore(String name, {String sport = 'Badminton'}) async {
    try {
      final docId = DateTime.now().millisecondsSinceEpoch.toString();
      final response = await http.post(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/clubs?documentId=$docId&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'id': {
              'stringValue': docId
            },
            'name': {
              'stringValue': name
            },
            'sport': {
              'stringValue': sport
            },
            'adminEmail': {
              'stringValue': _loginEmail ?? ''
            },
            'createdAt': {
              'stringValue': DateTime.now().toIso8601String()
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docName = data['name'] as String;
        return docName.split('/documents/').last.split('/').last;
      }
    } catch (e) {
      print("Error creating club in Firestore: $e");
    }
    return null;
  }

  Future<void> _fetchCourtsFromFirestore() async {
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/courts?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docs = data['documents'] as List<dynamic>?;
        if (docs != null) {
          final loaded = docs.map((d) => CourtModel.fromFirestoreDoc(d as Map<String, dynamic>)).toList();
          loaded.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          if (mounted) {
            setState(() {
              _courts = loaded;
            });
          }
        }
      }
    } catch (e) {
      print("Error fetching courts: $e");
    }
  }

  Future<List<Map<String, String>>> _fetchClubsFromFirestore() async {
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/clubs?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docs = data['documents'] as List<dynamic>?;
        if (docs != null) {
          return docs.map((doc) {
            final namePath = doc['name'] as String;
            final clubId = namePath.split('/').last;
            final fields = doc['fields'] as Map<String, dynamic>?;
            final name = (fields != null && fields['name'] != null)
                ? (fields['name']['stringValue'] as String? ?? 'Unnamed Club')
                : 'Unnamed Club';
            return {
              'id': clubId,
              'name': name,
            };
          }).toList();
        }
      }
    } catch (e) {
      print("Error fetching clubs: $e");
    }
    return [];
  }

  Future<void> _fetchClubNameOfUser(String clubId) async {
    if (clubId.isEmpty) {
      setState(() {
        _clubName = '';
        _clubSport = 'Badminton';
      });
      return;
    }
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/clubs/$clubId?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final fields = data['fields'] as Map<String, dynamic>?;
        final name = (fields != null && fields['name'] != null)
            ? (fields['name']['stringValue'] as String? ?? 'Unnamed Club')
            : 'Unnamed Club';
        final sport = (fields != null && fields['sport'] != null)
            ? (fields['sport']['stringValue'] as String? ?? 'Badminton')
            : 'Badminton';

        // Auto-tag current clubs without sport as Badminton in Firestore
        if (fields != null && fields['sport'] == null) {
          http.patch(
            Uri.parse('https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/clubs/$clubId?updateMask.fieldPaths=sport&key=$_firebaseApiKey'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'fields': {
                'sport': {'stringValue': 'Badminton'}
              }
            }),
          ).catchError((_) => http.Response('', 500));
        }

        setState(() {
          _clubName = name;
          _clubSport = sport;
        });
      } else {
        setState(() {
          _clubName = clubId;
        });
      }
    } catch (_) {
      setState(() {
        _clubName = clubId;
      });
    }
  }

  Future<bool> _requestToJoinClub(String clubId) async {
    try {
      final email = _loginEmail;
      if (email == null) return false;
      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?updateMask.fieldPaths=clubId&updateMask.fieldPaths=memberRequest&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'clubId': {
              'stringValue': clubId
            },
            'memberRequest': {
              'booleanValue': true
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      print("Error requesting to join club: $e");
      return false;
    }
  }

  Future<bool> _updateFirestoreUserRoleAndClub(String email, String role, String clubId) async {
    try {
      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?updateMask.fieldPaths=role&updateMask.fieldPaths=clubId&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'role': {
              'stringValue': role
            },
            'clubId': {
              'stringValue': clubId
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      print("Error updating user role and club: $e");
      return false;
    }
  }

  Future<bool> _updateFirestoreUserRole(String email, String role, {bool hadMemberRequest = false}) async {
    try {
      final encodedEmail = Uri.encodeComponent(email);
      
      final Map<String, dynamic> fields = {
        'role': {
          'stringValue': role
        }
      };
      
      String mask = 'updateMask.fieldPaths=role';
      
      if (role == 'Member' || role == 'Admin') {
        fields['admittedNotification'] = {'booleanValue': true};
        fields['demotedNotification'] = {'booleanValue': false};
        fields['rejectedNotification'] = {'booleanValue': false};
        fields['memberRequest'] = {'booleanValue': false};
        fields['clubId'] = {'stringValue': _clubId.isEmpty ? 'boBpQLSySd3kFaWSq6Wp' : _clubId};
        mask += '&updateMask.fieldPaths=admittedNotification&updateMask.fieldPaths=demotedNotification&updateMask.fieldPaths=rejectedNotification&updateMask.fieldPaths=memberRequest&updateMask.fieldPaths=clubId';
      } else if (role == 'Player') {
        if (hadMemberRequest) {
          fields['rejectedNotification'] = {'booleanValue': true};
          fields['admittedNotification'] = {'booleanValue': false};
          fields['demotedNotification'] = {'booleanValue': false};
          fields['memberRequest'] = {'booleanValue': false};
          mask += '&updateMask.fieldPaths=rejectedNotification&updateMask.fieldPaths=admittedNotification&updateMask.fieldPaths=demotedNotification&updateMask.fieldPaths=memberRequest';
        } else {
          fields['demotedNotification'] = {'booleanValue': true};
          fields['admittedNotification'] = {'booleanValue': false};
          fields['rejectedNotification'] = {'booleanValue': false};
          fields['memberRequest'] = {'booleanValue': false};
          mask += '&updateMask.fieldPaths=demotedNotification&updateMask.fieldPaths=admittedNotification&updateMask.fieldPaths=rejectedNotification&updateMask.fieldPaths=memberRequest';
        }
      }

      final response = await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?$mask&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': fields
        })
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      print("Error updating user role: $e");
      return false;
    }
  }

  Future<bool> _updateFirestoreMemberRequest(String email, bool value) async {
    final sessionValid = await _validateSessionAndPermissions();
    if (!sessionValid) return false;

    try {
      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?updateMask.fieldPaths=memberRequest&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'memberRequest': {
              'booleanValue': value
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      print("Error updating member request: $e");
      return false;
    }
  }

  void _showWelcomeInviteDialog(String email) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
            side: BorderSide(color: ShuttleTheme.neonYellow, width: 1.5),
          ),
          title: Row(
            children: [
              Icon(Icons.celebration, color: ShuttleTheme.neonYellow),
              const SizedBox(width: 8),
              Text(
                'WELCOME!',
                style: ShuttleTheme.headlineSm.copyWith(
                  color: ShuttleTheme.neonYellow,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          content: Text(
            'Welcome to the Play Play Lah Application!\n\n'
            'You have successfully accepted the invitation and been added as a Member of the club.',
            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'LET\'S PLAY!',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonTeal, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _checkAndProcessInvite(String email) async {
    final prefs = await SharedPreferences.getInstance();
    final inviteEmail = (widget.initialInviteEmail.isNotEmpty
        ? widget.initialInviteEmail
        : (prefs.getString('pending_invite_email') ?? '')).trim().toLowerCase();

    final inviteClub = (widget.initialInviteClubId.isNotEmpty
        ? widget.initialInviteClubId
        : (prefs.getString('pending_invite_club_id') ?? '')).trim();

    if (inviteEmail.isNotEmpty && inviteEmail == email.trim().toLowerCase()) {
      final welcomedKey = 'invite_welcomed_${email.toLowerCase()}';
      final alreadyWelcomed = prefs.getBool(welcomedKey) ?? false;
      if (!alreadyWelcomed) {
        if (inviteClub.isNotEmpty) {
          await _updateFirestoreUserRoleAndClub(email, 'Member', inviteClub);
          await prefs.setString('login_club_id', inviteClub);
        } else {
          await _updateFirestoreUserRole(email, 'Member');
        }
        await prefs.setString('login_role', 'Member');
        if (mounted) {
          setState(() {
            _userRole = 'Member';
            if (inviteClub.isNotEmpty) {
              _clubId = inviteClub;
            }
            _notifications.insert(0, 'Welcome to Play Play Lah! You have accepted the invitation and are now a Member.');
            _hasUnreadNotifications = true;
          });
        }
        await prefs.setBool(welcomedKey, true);
        await prefs.remove('pending_invite_email');
        await prefs.remove('pending_invite_club_id');
        
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showWelcomeInviteDialog(email);
        });
      }
    }
  }

  bool _isSessionTomorrow(BadmintonSession session) {
    try {
      final now = DateTime.now();
      final tomorrow = now.add(const Duration(days: 1));
      
      final datePart = session.date.split(',').first.trim().toLowerCase();
      final parts = datePart.split(RegExp(r'\s+'));
      if (parts.length < 2) return false;
      
      final monthStr = parts[0];
      final dayStr = parts[1];
      final day = int.tryParse(dayStr);
      if (day == null) return false;
      
      int? monthNum;
      final months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
      for (int i = 0; i < months.length; i++) {
        if (monthStr.startsWith(months[i])) {
          monthNum = i + 1;
          break;
        }
      }
      if (monthNum == null) return false;
      
      int year = now.year;
      if (now.month == 12 && monthNum == 1) {
        year = now.year + 1;
      } else if (now.month == 1 && monthNum == 12) {
        year = now.year - 1;
      }
      
      return tomorrow.day == day && tomorrow.month == monthNum && tomorrow.year == year;
    } catch (_) {
      return false;
    }
  }

  bool _isSessionToday(BadmintonSession session) {
    try {
      final now = DateTime.now();
      final datePart = session.date.split(',').first.trim().toLowerCase();
      final parts = datePart.split(RegExp(r'\s+'));
      if (parts.length < 2) return false;
      
      final monthStr = parts[0];
      final dayStr = parts[1];
      final day = int.tryParse(dayStr);
      if (day == null) return false;
      
      int? monthNum;
      final months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
      for (int i = 0; i < months.length; i++) {
        if (monthStr.startsWith(months[i])) {
          monthNum = i + 1;
          break;
        }
      }
      if (monthNum == null) return false;
      
      return now.day == day && now.month == monthNum && now.year == now.year;
    } catch (_) {
      return false;
    }
  }

  DateTime _getSessionDateTime(BadmintonSession session) {
    try {
      final now = DateTime.now();
      final datePart = session.date.split(',').first.trim().toLowerCase();
      final parts = datePart.split(RegExp(r'\s+'));
      if (parts.length < 2) return DateTime(1970);
      
      final monthStr = parts[0];
      final dayStr = parts[1];
      final day = int.tryParse(dayStr);
      if (day == null) return DateTime(1970);
      
      int? monthNum;
      final months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
      for (int i = 0; i < months.length; i++) {
        if (monthStr.startsWith(months[i])) {
          monthNum = i + 1;
          break;
        }
      }
      if (monthNum == null) return DateTime(1970);

      int hour = 0;
      int minute = 0;
      if (session.time.isNotEmpty) {
        try {
          final timeParts = session.time.split(RegExp(r'\s*(?:-|to)\s*'));
          final startPart = timeParts[0].trim().toLowerCase();
          final amPm = startPart.contains('pm') ? 'pm' : (startPart.contains('am') ? 'am' : '');
          final timeNumbers = startPart.replaceAll(RegExp(r'[^\d:]'), '');
          final numParts = timeNumbers.split(':');
          int parsedHour = int.parse(numParts[0]);
          int parsedMinute = numParts.length > 1 ? int.parse(numParts[1]) : 0;
          
          if (amPm == 'pm' && parsedHour < 12) {
            parsedHour += 12;
          } else if (amPm == 'am' && parsedHour == 12) {
            parsedHour = 0;
          }
          hour = parsedHour;
          minute = parsedMinute;
        } catch (_) {}
      }
      
      int year = now.year;
      if (now.month == 1 && monthNum == 12) {
        year = now.year - 1;
      } else if (now.month == 12 && monthNum == 1) {
        year = now.year + 1;
      }

      return DateTime(year, monthNum, day, hour, minute);
    } catch (_) {
      return DateTime(1970);
    }
  }

  bool _isSessionCompleted(BadmintonSession session) {
    try {
      final now = DateTime.now();
      final datePart = session.date.split(',').first.trim().toLowerCase();
      final parts = datePart.split(RegExp(r'\s+'));
      if (parts.length < 2) return false;
      
      final monthStr = parts[0];
      final dayStr = parts[1];
      final day = int.tryParse(dayStr);
      if (day == null) return false;
      
      int? monthNum;
      final months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
      for (int i = 0; i < months.length; i++) {
        if (monthStr.startsWith(months[i])) {
          monthNum = i + 1;
          break;
        }
      }
      if (monthNum == null) return false;

      int hour = 23;
      int minute = 59;
      if (session.time.isNotEmpty) {
        try {
          final timeParts = session.time.split(RegExp(r'\s*(?:-|to)\s*'));
          final endPart = (timeParts.length > 1 ? timeParts[1] : timeParts[0]).trim().toLowerCase();
          final amPm = endPart.contains('pm') ? 'pm' : (endPart.contains('am') ? 'am' : '');
          final timeNumbers = endPart.replaceAll(RegExp(r'[^\d:]'), '');
          final numParts = timeNumbers.split(':');
          int parsedHour = int.parse(numParts[0]);
          int parsedMinute = numParts.length > 1 ? int.parse(numParts[1]) : 0;
          
          if (amPm == 'pm' && parsedHour < 12) {
            parsedHour += 12;
          } else if (amPm == 'am' && parsedHour == 12) {
            parsedHour = 0;
          }
          hour = parsedHour;
          minute = parsedMinute;
        } catch (_) {}
      }
      
      int year = now.year;
      if (now.month == 1 && monthNum == 12) {
        year = now.year - 1;
      } else if (now.month == 12 && monthNum == 1) {
        year = now.year + 1;
      }

      final sessionDateTime = DateTime(year, monthNum, day, hour, minute);
      return now.isAfter(sessionDateTime);
    } catch (_) {
      return false;
    }
  }

  bool _isSessionTimeUpcomingToday(BadmintonSession session) {
    try {
      final now = DateTime.now();
      if (!_isSessionToday(session)) return false;
      
      final timePart = session.time.split(RegExp(r'\s*-\s*')).first.trim().toLowerCase();
      final amPm = timePart.contains('pm') ? 'pm' : (timePart.contains('am') ? 'am' : '');
      final timeNumbers = timePart.replaceAll(RegExp(r'[^\d:]'), '');
      final timeParts = timeNumbers.split(':');
      int hour = int.parse(timeParts[0]);
      int minute = timeParts.length > 1 ? int.parse(timeParts[1]) : 0;
      
      if (amPm == 'pm' && hour < 12) {
        hour += 12;
      } else if (amPm == 'am' && hour == 12) {
        hour = 0;
      }
      
      final sessionTime = DateTime(now.year, now.month, now.day, hour, minute);
      return now.isBefore(sessionTime);
    } catch (_) {
      return true;
    }
  }

  void _sendWhatsAppReminder(String nickname, String number, BadmintonSession session) async {
    final isToday = _isSessionToday(session);
    final isTomorrow = _isSessionTomorrow(session);
    final reminderType = isToday ? 'sameDay' : (isTomorrow ? 'dayBefore' : 'manual');

    String cleanNumber = number.replaceAll(RegExp(r'[^\d+]'), '');
    if (!cleanNumber.startsWith('+') && cleanNumber.isNotEmpty) {
      cleanNumber = '+$cleanNumber';
    }
    final text = 'Hi $nickname! Just a reminder that you have a badminton session scheduled for ${session.date} at ${session.time} at ${session.location} (${session.court}). See you!';
    final url = Uri.parse("https://wa.me/${Uri.encodeComponent(cleanNumber)}?text=${Uri.encodeComponent(text)}");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
      
      final key = '${session.date}_${session.time}_${nickname}_$reminderType';
      final prefs = await SharedPreferences.getInstance();
      final currentList = prefs.getStringList('sent_whatsapp_reminders') ?? [];
      if (!currentList.contains(key)) {
        currentList.add(key);
        await prefs.setStringList('sent_whatsapp_reminders', currentList);
        if (mounted) {
          setState(() {
            _sentReminderKeys.add(key);
          });
        }
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open WhatsApp.'),
            backgroundColor: ShuttleTheme.neonPink,
          ),
        );
      }
    }
  }

  Future<void> _saveWhatsappReminderVisibility(bool visible) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('show_whatsapp_reminders_section', visible);
  }

  bool get _shouldShowRemindersPanel {
    if (!_isLoggedIn) return false;
    if (_userRole == 'Admin') return true;
    if (_userRole == 'Member') {
      return _showWhatsappRemindersForMembers;
    }
    return false;
  }

  Future<void> _fetchGlobalSettings() async {
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/settings/global?key=$_firebaseApiKey'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final fields = data['fields'] as Map<String, dynamic>?;
        if (fields != null && fields['showWhatsappRemindersForMembers'] != null) {
          final val = fields['showWhatsappRemindersForMembers']['booleanValue'] as bool? ?? false;
          setState(() {
            _showWhatsappRemindersForMembers = val;
          });
        }
      }
    } catch (e) {
      print("Error fetching global settings: $e");
    }
  }

  Future<void> _updateGlobalSettings(bool val) async {
    setState(() {
      _showWhatsappRemindersForMembers = val;
    });
    try {
      await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/settings/global?updateMask.fieldPaths=showWhatsappRemindersForMembers&key=$_firebaseApiKey'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'showWhatsappRemindersForMembers': {
              'booleanValue': val
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
    } catch (e) {
      print("Error updating global settings: $e");
    }
  }
}

class ChangeLogEntry {
  final String date;
  final String title;
  final String description;
  final int? timestamp;

  ChangeLogEntry({
    required this.date,
    required this.title,
    required this.description,
    this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'date': date,
    'title': title,
    'description': description,
    'timestamp': timestamp,
  };

  factory ChangeLogEntry.fromJson(Map<String, dynamic> json) => ChangeLogEntry(
    date: json['date'] as String,
    title: json['title'] as String,
    description: json['description'] as String,
    timestamp: json['timestamp'] as int?,
  );
}

class PaymentHistoryEntry {
  final BadmintonSession session;
  final String player;
  final String status;
  final String? receiptUrl;
  final String remarks;
  final String? paidBy;
  final int updatedAt;

  PaymentHistoryEntry({
    required this.session,
    required this.player,
    required this.status,
    this.receiptUrl,
    required this.remarks,
    this.paidBy,
    required this.updatedAt,
  });
}
