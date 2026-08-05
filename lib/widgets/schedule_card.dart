import 'package:flutter/material.dart';
import '../models/session_model.dart';
import '../theme.dart';

class ScheduleCard extends StatefulWidget {
  final BadmintonSession session;
  final String searchQuery;
  final ValueChanged<String>? onAddPendingPlayer;
  final Function(String playerName, bool isPending)? onRemovePlayer;
  final Function(int index, String playerName)? onAddRegularPlayer;

  const ScheduleCard({
    Key? key,
    required this.session,
    this.searchQuery = '',
    this.onAddPendingPlayer,
    this.onRemovePlayer,
    this.onAddRegularPlayer,
  }) : super(key: key);

  @override
  State<ScheduleCard> createState() => _ScheduleCardState();
}

class _ScheduleCardState extends State<ScheduleCard> {
  bool _isHovered = false;
  String? _activeDeletePlayer;

  @override
  void didUpdateWidget(covariant ScheduleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      _activeDeletePlayer = null;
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
        ? ShuttleTheme.neonTeal.withOpacity(0.8) 
        : ShuttleTheme.neonPink.withOpacity(0.2);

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
              color: ShuttleTheme.neonTeal.withOpacity(0.15),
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
                        Text(
                          session.date,
                          style: ShuttleTheme.bodyLg.copyWith(
                            fontWeight: FontWeight.w800,
                            color: ShuttleTheme.onBackground,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        
                        // Time row
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule_outlined,
                              size: 16,
                              color: ShuttleTheme.neonYellow,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              session.time,
                              style: ShuttleTheme.bodyMd.copyWith(
                                color: ShuttleTheme.onBackground.withOpacity(0.9),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        
                        // Location row
                        Row(
                          children: [
                            const Icon(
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
                              highlightStyle: ShuttleTheme.bodyMd.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                backgroundColor: ShuttleTheme.neonYellow.withOpacity(0.3),
                              ),
                            ),
                          ],
                        ),
                        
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

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: SelectionContainer.disabled(
                                  child: GestureDetector(
                                    onTap: () {
                                      if (isEmpty) {
                                        _showAddRegularPlayerDialog(context, targetIndex: index);
                                      }
                                    },
                                    onLongPress: () {
                                      if (!isEmpty) {
                                        setState(() {
                                          if (_activeDeletePlayer == player) {
                                            _activeDeletePlayer = null;
                                          } else {
                                            _activeDeletePlayer = player;
                                          }
                                        });
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isEmpty
                                            ? Colors.transparent
                                            : (hasMatch
                                                ? ShuttleTheme.neonPink.withOpacity(0.2)
                                                : ShuttleTheme.surfaceContainerLow),
                                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                        border: Border.all(
                                          color: isEmpty
                                              ? ShuttleTheme.outline.withOpacity(0.2)
                                              : (hasMatch
                                                  ? ShuttleTheme.neonPink.withOpacity(0.8)
                                                  : ShuttleTheme.outline.withOpacity(0.4)),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            playerDisplay,
                                            style: ShuttleTheme.bodyMd.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: isEmpty
                                                  ? ShuttleTheme.onBackground.withOpacity(0.3)
                                                  : (hasMatch ? Colors.white : ShuttleTheme.neonYellow),
                                            ),
                                          ),
                                          if (_activeDeletePlayer == player && !isEmpty) ...[
                                            const SizedBox(width: 4),
                                            GestureDetector(
                                              onTap: () => _confirmDeletePlayer(context, player, false),
                                              child: const Icon(
                                                Icons.cancel_outlined,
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'PENDING ROSTER',
                              style: ShuttleTheme.labelCaps.copyWith(
                                color: ShuttleTheme.onBackground.withOpacity(0.4),
                                fontSize: 8,
                                letterSpacing: 0.5,
                              ),
                            ),
                            InkWell(
                              onTap: () => _showAddPendingPlayerDialog(context),
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.add,
                                      size: 10,
                                      color: ShuttleTheme.neonYellow,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      'ADD',
                                      style: ShuttleTheme.labelCaps.copyWith(
                                        color: ShuttleTheme.neonYellow,
                                        fontSize: 8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (session.pendingPlayers.isNotEmpty)
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: session.pendingPlayers.map((player) {
                              final hasMatch = widget.searchQuery.isNotEmpty &&
                                  player.toLowerCase().contains(widget.searchQuery.toLowerCase());

                              return SelectionContainer.disabled(
                                child: GestureDetector(
                                onLongPress: () {
                                  setState(() {
                                    if (_activeDeletePlayer == player) {
                                      _activeDeletePlayer = null;
                                    } else {
                                      _activeDeletePlayer = player;
                                    }
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: hasMatch
                                        ? ShuttleTheme.neonPink.withOpacity(0.2)
                                        : ShuttleTheme.surfaceContainerLow.withOpacity(0.5),
                                    borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                    border: Border.all(
                                      color: hasMatch
                                          ? ShuttleTheme.neonPink.withOpacity(0.8)
                                          : ShuttleTheme.outline.withOpacity(0.2),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        player,
                                        style: ShuttleTheme.bodyMd.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: hasMatch 
                                              ? Colors.white 
                                              : ShuttleTheme.onBackground.withOpacity(0.5),
                                        ),
                                      ),
                                      if (_activeDeletePlayer == player) ...[
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () => _confirmDeletePlayer(context, player, true),
                                          child: const Icon(
                                            Icons.cancel_outlined,
                                            size: 14,
                                            color: ShuttleTheme.neonPink,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ));
                            }).toList(),
                          )
                        else
                          Text(
                            'No pending players',
                            style: ShuttleTheme.bodySm.copyWith(
                              fontSize: 9,
                              color: ShuttleTheme.onBackground.withOpacity(0.3),
                              fontStyle: FontStyle.italic,
                            ),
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
                                color: badgeColor.withOpacity(0.3),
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
                              backgroundColor: badgeTextColor.withOpacity(0.25),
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
                            color: ShuttleTheme.neonTeal.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                            border: Border.all(
                              color: ShuttleTheme.neonTeal.withOpacity(0.6),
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
                        if (session.isIncomplete) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () => _showAddRegularPlayerDialog(context),
                            borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: ShuttleTheme.neonYellow.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusSmall),
                                border: Border.all(
                                  color: ShuttleTheme.neonYellow.withOpacity(0.6),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.add,
                                    size: 10,
                                    color: ShuttleTheme.neonYellow,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'ADD PLAYER',
                                    style: ShuttleTheme.labelCaps.copyWith(
                                      color: ShuttleTheme.neonYellow,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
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
            side: const BorderSide(color: ShuttleTheme.neonYellow, width: 1.0),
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
              hintStyle: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.3)),
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.outline),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.neonYellow),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'CANCEL',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.6)),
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
            side: const BorderSide(color: ShuttleTheme.neonYellow, width: 1.0),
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
              hintStyle: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.3)),
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.outline),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: ShuttleTheme.neonYellow),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'CANCEL',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.6)),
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
            side: const BorderSide(color: ShuttleTheme.neonPink, width: 1),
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
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.onBackground.withOpacity(0.5)),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() {
                  _activeDeletePlayer = null;
                });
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
                style: ShuttleTheme.labelCaps.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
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
