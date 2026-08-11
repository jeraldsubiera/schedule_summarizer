import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';

class ManagePlayersView extends StatefulWidget {
  final String firebaseApiKey;
  final VoidCallback onSessionExpired;
  final String clubId;
  const ManagePlayersView({
    super.key,
    required this.firebaseApiKey,
    required this.onSessionExpired,
    required this.clubId,
  });

  @override
  State<ManagePlayersView> createState() => _ManagePlayersViewState();
}

class _ManagePlayersViewState extends State<ManagePlayersView> {
  List<Map<String, String>> _users = [];
  bool _isLoading = true;
  final _emailController = TextEditingController();
  final String _selectedAddRole = 'Player';
  String _currentUserEmail = '';

  String? _pendingDeleteEmail;
  Map<String, String>? _pendingDeleteUser;
  int _deleteCountdown = 10;
  Timer? _deleteTimer;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _deleteTimer?.cancel();
    super.dispose();
  }

  Future<bool> _verifyAdminSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString('login_email');
      if (email == null || email.isEmpty) return true;

      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?key=${widget.firebaseApiKey}'
      )).timeout(const Duration(seconds: 4));

      if (response.statusCode == 404) {
        widget.onSessionExpired();
        return false;
      } else if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final fields = data['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          final role = (fields['role'] != null)
              ? (fields['role']['stringValue'] as String? ?? 'Player')
              : 'Player';
          if (role != 'Admin' && role != 'Member') {
            widget.onSessionExpired();
            return false;
          }
        }
      }
    } catch (_) {}
    return true;
  }

  Future<void> _loadUsers() async {
    final valid = await _verifyAdminSession();
    if (!valid) return;
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString('login_email') ?? '';
    setState(() {
      _isLoading = true;
      _currentUserEmail = email;
    });
    final users = await _fetchFirestoreUsers();
    if (!mounted) return;
    setState(() {
      _users = users;
      _isLoading = false;
    });
  }

  Future<List<Map<String, String>>> _fetchFirestoreUsers() async {
    try {
      final response = await http.get(Uri.parse(
        'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users?key=${widget.firebaseApiKey}'
      )).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final docs = data['documents'] as List<dynamic>?;
        if (docs != null) {
          final mapped = docs.map((doc) {
            final namePath = doc['name'] as String;
            final email = namePath.split('/').last;
            final fields = doc['fields'] as Map<String, dynamic>?;
            print("Firestore user fields for $email: $fields");
            final role = (fields != null && fields['role'] != null)
                ? (fields['role']['stringValue'] as String? ?? 'Player')
                : 'Player';
            final memberRequest = (fields != null && fields['memberRequest'] != null)
                ? (fields['memberRequest']['booleanValue'] as bool? ?? false)
                : false;
            final nickname = (fields != null && fields['nickname'] != null)
                ? (fields['nickname']['stringValue'] as String? ?? '')
                : '';
            final hideEmail = (fields != null && fields['hideEmail'] != null)
                ? (fields['hideEmail']['booleanValue'] as bool? ?? false)
                : false;
            final clubId = (fields != null && fields['clubId'] != null)
                ? (fields['clubId']['stringValue'] as String? ?? '')
                : '';
            return {
              'email': email,
              'role': role,
              'memberRequest': memberRequest ? 'true' : 'false',
              'nickname': nickname,
              'hideEmail': hideEmail ? 'true' : 'false',
              'clubId': clubId
            };
          }).toList();
          return mapped.where((u) => u['clubId'] == widget.clubId).toList();
        }
      }
    } catch (e) {
      print("Error fetching firestore users: $e");
    }
    return [];
  }

  Future<bool> _updateFirestoreUserRole(String email, String role, {bool clearRequest = false}) async {
    final valid = await _verifyAdminSession();
    if (!valid) return false;

    try {
      final encodedEmail = Uri.encodeComponent(email);
      final fields = <String, dynamic>{
        'role': {
          'stringValue': role
        }
      };
      String updateMask = 'updateMask.fieldPaths=role';
      if (clearRequest) {
        fields['memberRequest'] = {
          'booleanValue': false
        };
        updateMask += '&updateMask.fieldPaths=memberRequest';
        if (role == 'Member') {
          fields['admittedNotification'] = {
            'booleanValue': true
          };
          updateMask += '&updateMask.fieldPaths=admittedNotification';
          fields['rejectedNotification'] = {
            'booleanValue': false
          };
          updateMask += '&updateMask.fieldPaths=rejectedNotification';
        } else if (role == 'Player') {
          fields['rejectedNotification'] = {
            'booleanValue': true
          };
          updateMask += '&updateMask.fieldPaths=rejectedNotification';
          fields['demotedNotification'] = {
            'booleanValue': false
          };
          updateMask += '&updateMask.fieldPaths=demotedNotification';
          fields['admittedNotification'] = {
            'booleanValue': false
          };
          updateMask += '&updateMask.fieldPaths=admittedNotification';
        }
      } else {
        if (role == 'Player') {
          fields['demotedNotification'] = {
            'booleanValue': true
          };
          updateMask += '&updateMask.fieldPaths=demotedNotification';
          fields['admittedNotification'] = {
            'booleanValue': false
          };
          updateMask += '&updateMask.fieldPaths=admittedNotification';
          fields['rejectedNotification'] = {
            'booleanValue': false
          };
          updateMask += '&updateMask.fieldPaths=rejectedNotification';
        }
      }

      final response = await http.patch(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?$updateMask&key=${widget.firebaseApiKey}'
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

  Future<bool> _deleteFirestoreUser(String email) async {
    final valid = await _verifyAdminSession();
    if (!valid) return false;

    try {
      final encodedEmail = Uri.encodeComponent(email);
      final response = await http.delete(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/users/$encodedEmail?key=${widget.firebaseApiKey}'
        )
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      print("Error deleting user from Firestore: $e");
      return false;
    }
  }

  Future<bool> _sendInvitationEmail(String toEmail, String deepLink) async {
    final valid = await _verifyAdminSession();
    if (!valid) {
      print("Admin session verification failed.");
      return false;
    }

    try {
      final response = await http.post(
        Uri.parse(
          'https://firestore.googleapis.com/v1/projects/project-que-bf45e/databases/(default)/documents/mail?key=${widget.firebaseApiKey}'
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'fields': {
            'to': {
              'stringValue': toEmail
            },
            'from': {
              'stringValue': _currentUserEmail
            },
            'message': {
              'mapValue': {
                'fields': {
                  'subject': {
                    'stringValue': 'Invitation to join Play Play Lah!'
                  },
                  'text': {
                    'stringValue': 'Hello!\n\nYou have been invited to use the Play Play Lah Application.\n'
                                   'Click the link below to accept the invitation and automatically be added as a Member:\n\n'
                                   '$deepLink\n\n'
                                   'Best regards,\n'
                                   '$_currentUserEmail'
                  }
                }
              }
            }
          }
        })
      ).timeout(const Duration(seconds: 5));
      print("Firestore POST response status: ${response.statusCode}");
      print("Firestore POST response body: ${response.body}");
      return response.statusCode == 200;
    } catch (e) {
      print("Error sending invitation email: $e");
      return false;
    }
  }


  void _startDeleteCountdown(Map<String, String> user) async {
    final valid = await _verifyAdminSession();
    if (!valid) return;

    _deleteTimer?.cancel();
    final email = user['email'] ?? '';
    setState(() {
      _pendingDeleteEmail = email;
      _pendingDeleteUser = user;
      _deleteCountdown = 10;
      _users.removeWhere((u) => u['email'] == email);
    });

    _deleteTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_deleteCountdown > 1) {
          _deleteCountdown--;
        } else {
          _deleteTimer?.cancel();
          _commitDeletion();
        }
      });
    });
  }

  Future<void> _commitDeletion() async {
    final email = _pendingDeleteEmail;
    if (email == null) return;
    final success = await _deleteFirestoreUser(email);
    if (!mounted) return;
    setState(() {
      _pendingDeleteEmail = null;
      _pendingDeleteUser = null;
    });
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted $email successfully!'),
          backgroundColor: ShuttleTheme.neonPink,
        ),
      );
    } else {
      _loadUsers();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete $email from Firestore.'),
          backgroundColor: ShuttleTheme.neonPink,
        ),
      );
    }
  }

  void _skipCountdown() async {
    final valid = await _verifyAdminSession();
    if (!valid) return;

    _deleteTimer?.cancel();
    _commitDeletion();
  }

  void _undoDeletion() async {
    final valid = await _verifyAdminSession();
    if (!valid) return;

    _deleteTimer?.cancel();
    final user = _pendingDeleteUser;
    if (user != null) {
      setState(() {
        _users.add(user);
        _pendingDeleteEmail = null;
        _pendingDeleteUser = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.all(ShuttleTheme.marginMobile),
          children: [
            // Title header
            Row(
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
            const SizedBox(height: 20),

            // Invite Player Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ShuttleTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                border: Border.all(
                  color: ShuttleTheme.outline.withValues(alpha: 0.1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'INVITE PLAYER',
                    style: ShuttleTheme.labelCaps.copyWith(
                      color: ShuttleTheme.neonYellow,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _emailController,
                          style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                          decoration: InputDecoration(
                            hintText: 'Enter player email to invite',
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
                      IconButton(
                        icon: Icon(Icons.mail_outline, color: ShuttleTheme.neonYellow),
                        onPressed: () async {
                          try {
                            final email = _emailController.text.trim();
                            if (email.isEmpty || !email.contains('@')) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Please enter a valid email address.'),
                                  backgroundColor: ShuttleTheme.neonPink,
                                ),
                              );
                              return;
                            }
                            
                            setState(() {
                              _isLoading = true;
                            });

                            final origin = Uri.base.origin;
                            final deepLink = '$origin/?invite=${Uri.encodeComponent(email)}&club=${Uri.encodeComponent(widget.clubId)}';
                            
                            final success = await _sendInvitationEmail(email, deepLink);
                            
                            if (mounted) {
                              setState(() {
                                _isLoading = false;
                              });
                              
                              if (success) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Invitation email sent to $email successfully.'),
                                    backgroundColor: ShuttleTheme.neonTeal,
                                  ),
                                );
                                _emailController.clear();
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to send invitation email.'),
                                    backgroundColor: ShuttleTheme.neonPink,
                                  ),
                                );
                              }
                            }
                          } catch (e, stack) {
                            print("Exception in invite onPressed: $e");
                            print("Stack trace: $stack");
                            if (mounted) {
                              setState(() {
                                _isLoading = false;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Error: $e'),
                                  backgroundColor: ShuttleTheme.neonPink,
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Pending Club Admissions section (only show if there are any pending requests!)
            if (!_isLoading && _users.any((u) => u['role'] == 'Player' && u['memberRequest'] == 'true')) ...[
              Text(
                'PENDING CLUB ADMISSIONS',
                style: ShuttleTheme.labelCaps.copyWith(
                  color: ShuttleTheme.neonYellow,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              ..._users.where((u) => u['role'] == 'Player' && u['memberRequest'] == 'true').map((user) {
                 final email = user['email'] ?? '';
                 final nickname = user['nickname'] ?? '';
                 final displayName = nickname.isNotEmpty
                     ? '$nickname ($email)'
                     : email;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8.0),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: ShuttleTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                    border: Border.all(
                      color: ShuttleTheme.neonYellow.withValues(alpha: 0.3),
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
                       TextButton(
                        onPressed: () async {
                          setState(() {
                            _isLoading = true;
                          });
                          final success = await _updateFirestoreUserRole(email, 'Member', clearRequest: true);
                          if (success) {
                            _loadUsers();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Approved $email as Member!'),
                                backgroundColor: ShuttleTheme.neonTeal,
                              ),
                            );
                          } else {
                            setState(() {
                              _isLoading = false;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to approve admission.'),
                                backgroundColor: ShuttleTheme.neonPink,
                              ),
                            );
                          }
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: ShuttleTheme.neonTeal,
                          side: BorderSide(color: ShuttleTheme.neonTeal, width: 1.0),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        ),
                        child: const Text('APPROVE'),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          setState(() {
                            _isLoading = true;
                          });
                          final success = await _updateFirestoreUserRole(email, 'Player', clearRequest: true);
                          if (success) {
                            _loadUsers();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Rejected membership request from $email.'),
                                backgroundColor: ShuttleTheme.neonPink,
                              ),
                            );
                          } else {
                            setState(() {
                              _isLoading = false;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to reject admission.'),
                                backgroundColor: ShuttleTheme.neonPink,
                              ),
                            );
                          }
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: ShuttleTheme.neonPink,
                          side: BorderSide(color: ShuttleTheme.neonPink, width: 1.0),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        ),
                        child: const Text('REJECT'),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 24),
            ],

            // Registered Athletes Section
            Text(
              'REGISTERED PLAYERS',
              style: ShuttleTheme.labelCaps.copyWith(
                color: ShuttleTheme.neonTeal,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),

            if (_isLoading)
              Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 40.0),
                  child: CircularProgressIndicator(color: ShuttleTheme.neonPink),
                ),
              )
            else if (_users.where((u) => (u['role'] == 'Admin' || u['role'] == 'Member') && u['email'] != _currentUserEmail).isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40.0),
                  child: Text(
                    'No registered players found.',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              )
            else
              ..._users.where((u) => (u['role'] == 'Admin' || u['role'] == 'Member') && u['email'] != _currentUserEmail).map((user) {
                final email = user['email'] ?? '';
                final role = user['role'] ?? 'Player';
                final nickname = user['nickname'] ?? '';
                final displayName = nickname.isNotEmpty
                    ? '$nickname ($email)'
                    : email;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8.0),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: ShuttleTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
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
                      if (role == 'Player' && user['memberRequest'] == 'true') ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: ShuttleTheme.neonYellow.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                            border: Border.all(color: ShuttleTheme.neonYellow, width: 1.0),
                          ),
                          child: Text(
                            'PENDING ADMISSION',
                            style: ShuttleTheme.labelCaps.copyWith(
                              color: ShuttleTheme.neonYellow,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () async {
                            setState(() {
                              _isLoading = true;
                            });
                            final success = await _updateFirestoreUserRole(email, 'Member', clearRequest: true);
                            if (success) {
                              _loadUsers();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Approved $email as Member!'),
                                  backgroundColor: ShuttleTheme.neonTeal,
                                ),
                              );
                            } else {
                              setState(() {
                                _isLoading = false;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to approve admission.'),
                                  backgroundColor: ShuttleTheme.neonPink,
                                ),
                              );
                            }
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: ShuttleTheme.neonTeal,
                            side: BorderSide(color: ShuttleTheme.neonTeal, width: 1.0),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                          child: const Text('APPROVE'),
                        ),
                        const SizedBox(width: 8),
                      ],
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
                            setState(() {
                              _isLoading = true;
                            });
                            final success = await _updateFirestoreUserRole(email, newValue);
                            if (success) {
                              _loadUsers();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Updated $email to $newValue!'),
                                  backgroundColor: ShuttleTheme.neonTeal,
                                ),
                              );
                            } else {
                              setState(() {
                                _isLoading = false;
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
                      const SizedBox(width: 8),
                      IconButton(
                        icon: Icon(Icons.delete_outline, color: ShuttleTheme.secondary),
                        onPressed: () => _startDeleteCountdown(user),
                      ),
                    ],
                  ),
                );
              }),

            const SizedBox(height: 24),
            // Unadmitted Players Section
            Text(
              'UNADMITTED PLAYERS',
              style: ShuttleTheme.labelCaps.copyWith(
                color: ShuttleTheme.neonYellow,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),

            if (_isLoading)
              Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 40.0),
                  child: CircularProgressIndicator(color: ShuttleTheme.neonPink),
                ),
              )
            else if (_users.where((u) => u['role'] == 'Player' && u['memberRequest'] != 'true').isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40.0),
                  child: Text(
                    'No unadmitted players found.',
                    style: ShuttleTheme.bodyMd.copyWith(
                      color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              )
            else
              ..._users.where((u) => u['role'] == 'Player' && u['memberRequest'] != 'true').map((user) {
                 final email = user['email'] ?? '';
                 final role = user['role'] ?? 'Player';
                 final nickname = user['nickname'] ?? '';
                 final displayName = nickname.isNotEmpty
                     ? '$nickname ($email)'
                     : email;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8.0),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: ShuttleTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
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
                            setState(() {
                              _isLoading = true;
                            });
                            final success = await _updateFirestoreUserRole(email, newValue);
                            if (success) {
                              _loadUsers();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Updated $email to $newValue!'),
                                  backgroundColor: ShuttleTheme.neonTeal,
                                ),
                              );
                            } else {
                              setState(() {
                                _isLoading = false;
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
                      const SizedBox(width: 8),
                      IconButton(
                        icon: Icon(Icons.delete_outline, color: ShuttleTheme.secondary),
                        onPressed: () => _startDeleteCountdown(user),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
        if (_pendingDeleteEmail != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: ShuttleTheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                border: Border.all(
                  color: ShuttleTheme.neonPink,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: ShuttleTheme.neonPink.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: Row(
                children: [
                  Icon(Icons.delete, color: ShuttleTheme.neonPink, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Removed $_pendingDeleteEmail',
                          style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Deleting document in ${_deleteCountdown}s...',
                          style: ShuttleTheme.bodySm.copyWith(
                            color: ShuttleTheme.onBackground.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _undoDeletion,
                    style: TextButton.styleFrom(
                      foregroundColor: ShuttleTheme.neonTeal,
                    ),
                    child: Text(
                      'UNDO',
                      style: ShuttleTheme.bodyMd.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _skipCountdown,
                    style: TextButton.styleFrom(
                      foregroundColor: ShuttleTheme.neonPink,
                    ),
                    child: Text(
                      'SKIP',
                      style: ShuttleTheme.bodyMd.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
