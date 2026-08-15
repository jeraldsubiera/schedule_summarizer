import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/session_model.dart';
import '../theme.dart';
import 'platform_image.dart';

class ScheduleCard extends StatefulWidget {
  final BadmintonSession session;
  final String searchQuery;
  final ValueChanged<String>? onAddPendingPlayer;
  final Function(String playerName, bool isPending)? onRemovePlayer;
  final Function(int index, String playerName)? onAddRegularPlayer;
  final bool isLoggedIn;
  final bool isAdmin;
  final Map<String, String> playerWhatsappMap;
  final Set<String> sentReminderKeys;
  final Function(String nickname, String number, BadmintonSession session)? onWhatsAppReminderPressed;
  final ValueChanged<BadmintonSession>? onReleasePressed;
  final ValueChanged<BadmintonSession>? onEditPressed;
  final ValueChanged<BadmintonSession>? onDeletePressed;
  final bool isStoredOnFirestore;
  final VoidCallback? onAddSchedulePressed;
  final VoidCallback? onToggleStatusPressed;
  
  final String currentUserNickname;
  final Function(BadmintonSession session, List<String> players, String remarks)? onUploadReceiptPressed;
  final Function(BadmintonSession session, String player, String status)? onConfirmPaymentPressed;

  const ScheduleCard({
    super.key,
    required this.session,
    this.searchQuery = '',
    this.onAddPendingPlayer,
    this.onRemovePlayer,
    this.onAddRegularPlayer,
    this.isLoggedIn = false,
    this.isAdmin = false,
    this.playerWhatsappMap = const {},
    this.sentReminderKeys = const {},
    this.onWhatsAppReminderPressed,
    this.onReleasePressed,
    this.onEditPressed,
    this.onDeletePressed,
    this.isStoredOnFirestore = false,
    this.onAddSchedulePressed,
    this.onToggleStatusPressed,
    
    this.currentUserNickname = '',
    this.onUploadReceiptPressed,
    this.onConfirmPaymentPressed,
  });

  @override
  State<ScheduleCard> createState() => _ScheduleCardState();
}

class _ScheduleCardState extends State<ScheduleCard> {
  bool _isHovered = false;

  void _sendWhatsAppReminder(String nickname, String number) async {
    if (widget.onWhatsAppReminderPressed != null) {
      widget.onWhatsAppReminderPressed!(nickname, number, widget.session);
      return;
    }
    final session = widget.session;
    String cleanNumber = number.replaceAll(RegExp(r'[^\d+]'), '');
    if (!cleanNumber.startsWith('+') && cleanNumber.isNotEmpty) {
      cleanNumber = '+$cleanNumber';
    }
    final text = 'Hi $nickname! Just a reminder that you have a badminton session scheduled for ${session.date} at ${session.time} at ${session.location} (${session.court}). See you!';
    final url = Uri.parse("https://wa.me/${Uri.encodeComponent(cleanNumber)}?text=${Uri.encodeComponent(text)}");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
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

  bool _isPlayerMatch(String playerName, String userNickname) {
    final nick = userNickname.trim().toLowerCase();
    if (nick.isEmpty) return false;
    
    String cleanPlayer = playerName.toLowerCase();
    cleanPlayer = cleanPlayer.replaceAll(RegExp(r'\(.*?\)'), '');
    cleanPlayer = cleanPlayer.replaceAll(RegExp(r'\+\s*\d+'), '');
    cleanPlayer = cleanPlayer.trim();
    
    if (cleanPlayer == nick) return true;
    
    if (nick.length >= 3) {
      if (cleanPlayer.contains(nick) || nick.contains(cleanPlayer)) {
        return true;
      }
    }
    
    return false;
  }

  void _showReceiptDialog(BuildContext context, String player, String imageUrl, bool isAdminConfirm, BadmintonSession session) {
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
            'PAYMENT RECEIPT - ${player.toUpperCase()}',
            style: ShuttleTheme.headlineSm.copyWith(
              color: ShuttleTheme.neonPink,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                child: SizedBox(
                  width: 300,
                  height: 300,
                  child: buildPlatformImage(imageUrl),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Verify payment of ${session.currency} ${session.price?.toStringAsFixed(2)}',
                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
              ),
              Builder(
                builder: (context) {
                  final pKey = player.trim().toLowerCase();
                  final payment = session.payments[pKey] as Map<String, dynamic>?;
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
            if (isAdminConfirm && widget.isAdmin) ...[
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  if (widget.onConfirmPaymentPressed != null) {
                    widget.onConfirmPaymentPressed!(session, player, 'unpaid');
                  }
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
                  if (widget.onConfirmPaymentPressed != null) {
                    widget.onConfirmPaymentPressed!(session, player, 'paid');
                  }
                },
                child: const Text('CONFIRM PAID'),
              ),
            ] else ...[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('CLOSE'),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPaymentBadge(String player, String status, String? receiptUrl, bool isCurrentUser, BadmintonSession session) {
    if (session.price == null || session.price! <= 0) {
      return const SizedBox.shrink();
    }
    
    if (status == 'paid') {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (receiptUrl != null && receiptUrl.isNotEmpty) {
            _showReceiptDialog(context, player, receiptUrl, false, session);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: ShuttleTheme.neonTeal.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: ShuttleTheme.neonTeal.withValues(alpha: 0.5), width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check, size: 11, color: ShuttleTheme.neonTeal),
              const SizedBox(width: 3),
              Text(
                'PAID',
                style: ShuttleTheme.bodyMd.copyWith(
                  color: ShuttleTheme.neonTeal,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (status == 'pending') {
      final showVerify = widget.isAdmin;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (receiptUrl != null && receiptUrl.isNotEmpty) {
            _showReceiptDialog(context, player, receiptUrl, widget.isAdmin, session);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: ShuttleTheme.neonYellow.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: ShuttleTheme.neonYellow.withValues(alpha: 0.5), width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hourglass_empty, size: 11, color: ShuttleTheme.neonYellow),
              const SizedBox(width: 3),
              Text(
                showVerify ? 'VERIFY' : 'PENDING',
                style: ShuttleTheme.bodyMd.copyWith(
                  color: ShuttleTheme.neonYellow,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      if (isCurrentUser) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (widget.onUploadReceiptPressed != null) {
              widget.onUploadReceiptPressed!(session, [player], '');
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: ShuttleTheme.neonPink.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: ShuttleTheme.neonPink.withValues(alpha: 0.5), width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.upload, size: 11, color: ShuttleTheme.neonPink),
                const SizedBox(width: 3),
                Text(
                  'PAY',
                  style: ShuttleTheme.bodyMd.copyWith(
                    color: ShuttleTheme.neonPink,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.isAdmin
              ? () {
                  showDialog(
                    context: context,
                    builder: (context) => AlertDialog(
                      backgroundColor: ShuttleTheme.surfaceContainerLowest,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
                        side: BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
                      ),
                      title: Text(
                        'MARK AS PAID',
                        style: TextStyle(
                          color: ShuttleTheme.neonPink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      content: Text('Mark $player as Paid for this session?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('CANCEL'),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            if (widget.onConfirmPaymentPressed != null) {
                              widget.onConfirmPaymentPressed!(session, player, 'paid');
                            }
                          },
                          child: Text(
                            'YES, PAID',
                            style: TextStyle(
                              color: ShuttleTheme.neonTeal,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
              : () {
                  if (widget.onUploadReceiptPressed != null) {
                    widget.onUploadReceiptPressed!(session, [player], '');
                  }
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2), width: 0.8),
            ),
            child: Text(
              'UNPAID',
              style: ShuttleTheme.bodyMd.copyWith(
                color: ShuttleTheme.onBackground.withValues(alpha: 0.4),
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;

    // Detect if this is a single court or multiple courts
    final isMultiCourt = session.court.toLowerCase().contains('courts') || 
                         session.court.toLowerCase().contains('cts') ||
                         session.court.startsWith('2') || 
                         session.court.startsWith('3');

    // Cyberpunk themed badge mappings
    final badgeColor = isMultiCourt 
        ? ShuttleTheme.neonTeal 
        : ShuttleTheme.neonPink;
        
    final badgeTextColor = isMultiCourt 
        ? const Color(0xFF06070C) 
        : const Color(0xFFFFFFFF);

    // Glowing border color depending on hover state
    final borderColor = _isHovered 
        ? ShuttleTheme.neonTeal.withValues(alpha: 0.8) 
        : ShuttleTheme.neonPink.withValues(alpha: 0.2);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: ShuttleTheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
          border: Border.all(color: borderColor, width: 1.2),
          boxShadow: _isHovered ? [
            BoxShadow(
              color: ShuttleTheme.neonTeal.withValues(alpha: 0.15),
              blurRadius: 12,
              spreadRadius: 1,
            )
          ] : [],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Left pink glowing indicator bar on hover
            AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              left: 0,
              top: 0,
              bottom: 0,
              width: _isHovered ? 4.0 : 0.0,
              child: Container(
                color: ShuttleTheme.neonPink,
              ),
            ),
            
            // Card Content
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ShuttleTheme.md,
                vertical: ShuttleTheme.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Date header
                        Row(
                          children: [
                            Text(
                              session.date,
                              style: ShuttleTheme.bodyLg.copyWith(
                                fontWeight: FontWeight.w800,
                                color: ShuttleTheme.onBackground,
                                letterSpacing: 0.2,
                              ),
                            ),
                            if (widget.isAdmin) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  if (widget.onEditPressed != null) {
                                    widget.onEditPressed!(session);
                                  }
                                },
                                child: Icon(
                                  Icons.edit,
                                  size: 16,
                                  color: ShuttleTheme.neonTeal,
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  if (widget.onDeletePressed != null) {
                                    widget.onDeletePressed!(session);
                                  }
                                },
                                child: Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                  color: ShuttleTheme.neonPink,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        
                        // Time row
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              size: 16,
                              color: ShuttleTheme.neonYellow,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              session.time,
                              style: ShuttleTheme.bodyMd.copyWith(
                                color: ShuttleTheme.onBackground.withValues(alpha: 0.9),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        
                        // Location row
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: ShuttleTheme.neonTeal,
                            ),
                            const SizedBox(width: 6),
                            _buildHighlightedText(
                              text: session.location,
                              query: widget.searchQuery,
                              baseStyle: ShuttleTheme.bodyMd.copyWith(
                                color: ShuttleTheme.neonTeal,
                                fontWeight: FontWeight.bold,
                              ),
                              highlightStyle: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold,
                                backgroundColor: ShuttleTheme.neonYellow.withValues(alpha: 0.3),
                              ),
                            ),
                          ],
                        ),

                        //Price row
                        if (session.price != null && session.price! > 0) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.attach_money,
                                size: 16,
                                color: ShuttleTheme.neonYellow,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${session.currency} ${session.price!.toStringAsFixed(2)}',
                                style: ShuttleTheme.bodyMd.copyWith(
                                  color: ShuttleTheme.neonYellow,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],

                        // Roster Display (Smart Enhancement)
                        if (session.players.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: session.players.asMap().entries.map((entry) {
                              final index = entry.key;
                              final player = entry.value;
                              final isEmpty = player.trim().isEmpty;
                              final playerDisplay = '${index + 1}. ${isEmpty ? '(Open)' : player}';
                              
                              final hasMatch = widget.searchQuery.isNotEmpty &&
                                  !isEmpty &&
                                  player.toLowerCase().contains(widget.searchQuery.toLowerCase());

                              final waNumber = isEmpty ? null : widget.playerWhatsappMap[player.trim().toLowerCase()];

                              final pKey = player.trim().toLowerCase();
                              final payment = session.payments[pKey] as Map<String, dynamic>?;
                              final paymentStatus = payment?['status'] as String? ?? 'unpaid';

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: SelectionContainer.disabled(
                                  child: GestureDetector(
                                    onTap: widget.isLoggedIn
                                        ? () {
                                            if (isEmpty) {
                                              _showAddRegularPlayerDialog(context, targetIndex: index);
                                            }
                                          }
                                        : null,
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isEmpty
                                            ? Colors.transparent
                                            : (hasMatch
                                                ? ShuttleTheme.neonPink.withValues(alpha: 0.2)
                                                : ShuttleTheme.surfaceContainerLow),
                                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                        border: Border.all(
                                          color: isEmpty
                                              ? ShuttleTheme.outline.withValues(alpha: 0.2)
                                              : (hasMatch
                                                  ? ShuttleTheme.neonPink.withValues(alpha: 0.8)
                                                  : ShuttleTheme.outline.withValues(alpha: 0.4)),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              playerDisplay,
                                              style: ShuttleTheme.bodyMd.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: isEmpty
                                                    ? ShuttleTheme.onBackground.withValues(alpha: 0.3)
                                                    : (hasMatch ? Colors.white : ShuttleTheme.neonYellow),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (!isEmpty && waNumber != null && waNumber.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Builder(
                                              builder: (context) {
                                                final keyDayBefore = '${widget.session.date}_${widget.session.time}_${player}_dayBefore';
                                                final keySameDay = '${widget.session.date}_${widget.session.time}_${player}_sameDay';
                                                final isSent = widget.sentReminderKeys.contains(keyDayBefore) || widget.sentReminderKeys.contains(keySameDay);
                                                return GestureDetector(
                                                  onTap: () => _sendWhatsAppReminder(player, waNumber),
                                                  child: Tooltip(
                                                    message: isSent ? 'Reminder Sent (Click to resend)' : 'Send WhatsApp Reminder',
                                                    child: Icon(
                                                      isSent ? Icons.check_circle : Icons.chat_bubble_outline,
                                                      size: 12,
                                                      color: isSent ? ShuttleTheme.neonYellow : ShuttleTheme.neonTeal,
                                                    ),
                                                  ),
                                                );
                                              }
                                            ),
                                          ],
                                          Builder(
                                            builder: (context) {
                                              if (isEmpty || session.price == null || session.price! <= 0) {
                                                return const SizedBox.shrink();
                                              }
                                              final receiptUrl = payment?['receiptUrl'] as String?;
                                              final isCurrentUser = _isPlayerMatch(player, widget.currentUserNickname);
                                              
                                              return Padding(
                                                padding: const EdgeInsets.only(left: 6.0),
                                                child: _buildPaymentBadge(player, paymentStatus, receiptUrl, isCurrentUser, session),
                                              );
                                            }
                                          ),
                                          if (!isEmpty && widget.isLoggedIn && (paymentStatus == 'unpaid' || paymentStatus == 'rejected')) ...[
                                            const SizedBox(width: 8),
                                            GestureDetector(
                                              onTap: () => _confirmDeletePlayer(context, player, false),
                                              child: Icon(
                                                Icons.close,
                                                size: 14,
                                                color: ShuttleTheme.neonPink,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        
                        // pending roster header
                        Row(
                          children: [
                            Text(
                              'PENDING ROSTER',
                              style: ShuttleTheme.bodyMd.copyWith(
                                color: ShuttleTheme.onBackground.withValues(alpha: 0.4),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ...session.pendingPlayers.asMap().entries.map((entry) {
                              final index = entry.key;
                              final player = entry.value;
                              final hasMatch = widget.searchQuery.isNotEmpty &&
                                  player.toLowerCase().contains(widget.searchQuery.toLowerCase());
                              final playerDisplay = '${index + 1}. $player';
                              final waNumber = widget.playerWhatsappMap[player.trim().toLowerCase()];

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: SelectionContainer.disabled(
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: hasMatch
                                          ? ShuttleTheme.neonPink.withValues(alpha: 0.2)
                                          : ShuttleTheme.surfaceContainerLow.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                      border: Border.all(
                                        color: hasMatch
                                            ? ShuttleTheme.neonPink.withValues(alpha: 0.8)
                                            : ShuttleTheme.outline.withValues(alpha: 0.2),
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            playerDisplay,
                                            style: ShuttleTheme.bodyMd.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: hasMatch 
                                                  ? Colors.white 
                                                  : ShuttleTheme.onBackground.withValues(alpha: 0.5),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (waNumber != null && waNumber.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Builder(
                                            builder: (context) {
                                              final keyDayBefore = '${widget.session.date}_${widget.session.time}_${player}_dayBefore';
                                              final keySameDay = '${widget.session.date}_${widget.session.time}_${player}_sameDay';
                                              final isSent = widget.sentReminderKeys.contains(keyDayBefore) || widget.sentReminderKeys.contains(keySameDay);
                                              return GestureDetector(
                                                onTap: () => _sendWhatsAppReminder(player, waNumber),
                                                child: Tooltip(
                                                  message: isSent ? 'Reminder Sent (Click to resend)' : 'Send WhatsApp Reminder',
                                                  child: Icon(
                                                    isSent ? Icons.check_circle : Icons.chat_bubble_outline,
                                                    size: 12,
                                                    color: isSent ? ShuttleTheme.neonYellow : ShuttleTheme.neonTeal,
                                                  ),
                                                ),
                                              );
                                            }
                                          ),
                                        ],
                                        Builder(
                                          builder: (context) {
                                            if (session.price == null || session.price! <= 0) {
                                              return const SizedBox.shrink();
                                            }
                                            final pKey = player.trim().toLowerCase();
                                            final payment = session.payments[pKey] as Map<String, dynamic>?;
                                            final status = payment?['status'] as String? ?? 'unpaid';
                                            final receiptUrl = payment?['receiptUrl'] as String?;
                                            final isCurrentUser = _isPlayerMatch(player, widget.currentUserNickname);
                                            
                                            return Padding(
                                              padding: const EdgeInsets.only(left: 6.0),
                                              child: _buildPaymentBadge(player, status, receiptUrl, isCurrentUser, session),
                                            );
                                          }
                                        ),
                                        if (widget.isLoggedIn) ...[
                                          const SizedBox(width: 8),
                                          GestureDetector(
                                            onTap: () => _confirmDeletePlayer(context, player, true),
                                            child: Icon(
                                              Icons.close,
                                              size: 14,
                                              color: ShuttleTheme.neonPink,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                            if (widget.isLoggedIn)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: SelectionContainer.disabled(
                                  child: GestureDetector(
                                    onTap: () => _showAddPendingPlayerDialog(context),
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.transparent,
                                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                        border: Border.all(
                                          color: ShuttleTheme.outline.withValues(alpha: 0.2),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${session.pendingPlayers.length + 1}. (Open)',
                                            style: ShuttleTheme.bodyMd.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: ShuttleTheme.onBackground.withValues(alpha: 0.3),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  
                  // Court & Status Badges (Stretched to equal width)
                  SizedBox(
                    width: 120,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor,
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                            boxShadow: [
                              BoxShadow(
                                color: badgeColor.withValues(alpha: 0.3),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              )
                            ],
                          ),
                          child: _buildHighlightedText(
                            text: session.court.toUpperCase(),
                            query: widget.searchQuery,
                            baseStyle: ShuttleTheme.labelCaps.copyWith(
                              color: badgeTextColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                            highlightStyle: ShuttleTheme.labelCaps.copyWith(
                              color: badgeTextColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              backgroundColor: badgeTextColor.withValues(alpha: 0.25),
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: ShuttleTheme.neonTeal.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                            border: Border.all(
                              color: ShuttleTheme.neonTeal.withValues(alpha: 0.6),
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            '${session.players.where((p) => p.isNotEmpty).length}/${session.maxPlayers > 0 ? session.maxPlayers : 4} PLAYERS',
                            style: ShuttleTheme.labelCaps.copyWith(
                              color: ShuttleTheme.neonTeal,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (!session.isPrivate) ...[
                          const SizedBox(height: 8),
                          Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: ShuttleTheme.neonYellow.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                              border: Border.all(
                                color: ShuttleTheme.neonYellow.withValues(alpha: 0.6),
                                width: 1.0,
                              ),
                            ),
                            child: Text(
                              'PUBLIC',
                              style: ShuttleTheme.labelCaps.copyWith(
                                color: ShuttleTheme.neonYellow,
                                fontSize: 8,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                        if (widget.isAdmin) ...[
                          if (widget.isAdmin && !widget.isStoredOnFirestore && session.firestoreId == null) ...[
                            const SizedBox(height: 6),
                            ElevatedButton(
                              onPressed: widget.onAddSchedulePressed,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ShuttleTheme.neonYellow,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                                minimumSize: const Size(130, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                ),
                              ),
                              child: Text(
                                'SAVE SCHEDULE',
                                style: ShuttleTheme.labelCaps.copyWith(
                                  color: Colors.black,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                          if (widget.isAdmin) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'RELEASED',
                                  style: ShuttleTheme.labelCaps.copyWith(
                                    color: session.status == 'released'
                                        ? ShuttleTheme.neonTeal
                                        : ShuttleTheme.onBackground.withValues(alpha: 0.5),
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                SizedBox(
                                  height: 20,
                                  child: Transform.scale(
                                    scale: 0.75,
                                    child: Switch(
                                      value: session.status == 'released',
                                      onChanged: widget.onToggleStatusPressed != null
                                          ? (_) => widget.onToggleStatusPressed!()
                                          : null,
                                      activeColor: ShuttleTheme.neonTeal,
                                      activeTrackColor: ShuttleTheme.neonTeal.withValues(alpha: 0.3),
                                      inactiveThumbColor: Colors.grey,
                                      inactiveTrackColor: Colors.grey.withValues(alpha: 0.3),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                        if (widget.isLoggedIn) ...[
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 12,
                                  color: ShuttleTheme.onBackground.withValues(alpha: 0.4),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'To join the roster, tap any (Open) slot.',
                                    style: ShuttleTheme.bodySm.copyWith(
                                      color: ShuttleTheme.onBackground.withValues(alpha: 0.5),
                                      fontSize: 10,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
              ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddRegularPlayerDialog(BuildContext context, {int? targetIndex}) {
    final textController = TextEditingController();
    final int selectedIndex = targetIndex ?? widget.session.players.indexWhere((p) => p.isEmpty);
    if (selectedIndex == -1) return;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
            side: BorderSide(color: ShuttleTheme.neonYellow, width: 1.0),
          ),
          title: Text(
            'Add Roster Player (Slot ${selectedIndex + 1})',
            style: ShuttleTheme.headlineSm.copyWith(color: ShuttleTheme.onBackground),
          ),
          content: TextField(
            controller: textController,
            autofocus: true,
            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
            decoration: InputDecoration(
              hintText: 'Enter player name',
              hintStyle: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.3)),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.outline),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.neonYellow),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'CANCEL',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.6)),
              ),
            ),
            TextButton(
              onPressed: () {
                final name = textController.text.trim();
                if (name.isNotEmpty) {
                  if (widget.onAddRegularPlayer != null) {
                    widget.onAddRegularPlayer!(selectedIndex, name);
                  }
                  Navigator.pop(ctx);
                }
              },
              child: Text(
                'ADD',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonYellow, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showAddPendingPlayerDialog(BuildContext context) {
    final textController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
            side: BorderSide(color: ShuttleTheme.neonYellow, width: 1.0),
          ),
          title: Text(
            'Add Pending Player',
            style: ShuttleTheme.headlineSm.copyWith(color: ShuttleTheme.onBackground),
          ),
          content: TextField(
            controller: textController,
            autofocus: true,
            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
            decoration: InputDecoration(
              hintText: 'Enter name (e.g. Robin)',
              hintStyle: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.3)),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.outline),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.neonYellow),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'CANCEL',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.6)),
              ),
            ),
            TextButton(
              onPressed: () {
                final name = textController.text.trim();
                if (name.isNotEmpty) {
                  if (widget.onAddPendingPlayer != null) {
                    widget.onAddPendingPlayer!(name);
                  }
                }
                Navigator.pop(context);
              },
              child: Text(
                'ADD',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonYellow),
              ),
            ),
          ],
        );
      },
    );
  }

  void _confirmDeletePlayer(BuildContext context, String playerName, bool isPending) {
    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
            side: BorderSide(color: ShuttleTheme.neonPink, width: 1),
          ),
          title: Text(
            'Remove Player',
            style: ShuttleTheme.headlineSm.copyWith(color: Colors.white),
          ),
          content: Text(
            'Are you sure you want to remove $playerName from the ${isPending ? "pending" : "regular"} roster?',
            style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'CANCEL',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground.withValues(alpha: 0.5)),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                if (widget.onRemovePlayer != null) {
                  widget.onRemovePlayer!(playerName, isPending);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ShuttleTheme.neonPink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                ),
              ),
              child: Text(
                'REMOVE',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHighlightedText({
    required String text,
    required String query,
    required TextStyle baseStyle,
    required TextStyle highlightStyle,
  }) {
    if (query.isEmpty) {
      return Text(text, style: baseStyle);
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();

    if (!lowerText.contains(lowerQuery)) {
      return Text(text, style: baseStyle);
    }

    final List<InlineSpan> spans = [];
    int start = 0;

    while (true) {
      final int index = lowerText.indexOf(lowerQuery, start);
      if (index == -1) {
        spans.add(TextSpan(
          text: text.substring(start),
          style: baseStyle,
        ));
        break;
      }

      if (index > start) {
        spans.add(TextSpan(
          text: text.substring(start, index),
          style: baseStyle,
        ));
      }

      spans.add(TextSpan(
        text: text.substring(index, index + query.length),
        style: highlightStyle,
      ));

      start = index + query.length;
    }

    return RichText(
      text: TextSpan(
        children: spans,
        style: baseStyle, // Set fallback base style for default text behavior
      ),
    );
  }
}
