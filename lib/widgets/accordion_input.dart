import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';
import '../utils/whatsapp_launcher.dart' as helper;

class AccordionInput extends StatefulWidget {
  final Function(String text, bool remember) onProcess;
  final VoidCallback? onClear;
  final String initialText;
  final bool initialRemember;
  final bool isLoggedIn;

  const AccordionInput({
    Key? key,
    required this.onProcess,
    this.onClear,
    this.initialText = '',
    this.initialRemember = false,
    this.isLoggedIn = false,
  }) : super(key: key);

  @override
  State<AccordionInput> createState() => _AccordionInputState();
}

class _AccordionInputState extends State<AccordionInput> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _chevronRotation;
  late Animation<double> _expandAnimation;
  bool _isExpanded = false;
  late TextEditingController _textController;
  bool _remember = false;

  @override
  void initState() {
    super.initState();
    _remember = widget.initialRemember;
    _textController = TextEditingController(text: widget.initialText);

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _chevronRotation = Tween<double>(begin: 0.0, end: 0.5).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeInOut,
      ),
    );

    _expandAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    if (widget.initialText.isNotEmpty) {
      _isExpanded = true;
      _animationController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AccordionInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialText != oldWidget.initialText) {
      _textController.text = widget.initialText;
      if (widget.initialText.isNotEmpty && !_isExpanded) {
        setState(() {
          _isExpanded = true;
        });
        _animationController.forward();
      }
    }
    if (widget.initialRemember != oldWidget.initialRemember) {
      _remember = widget.initialRemember;
    }
  }

  void _toggleExpanded() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        _animationController.forward();
      } else {
        _animationController.reverse();
      }
    });
  }

  void _copyScheduleToClipboard() {
    final text = _textController.text;
    if (text.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: text));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Schedule text copied to clipboard!',
            style: ShuttleTheme.bodyMd.copyWith(color: Colors.white),
          ),
          backgroundColor: ShuttleTheme.neonTeal,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _clearSchedule() {
    setState(() {
      _textController.clear();
      _remember = false;
    });
    if (widget.onClear != null) {
      widget.onClear!();
    }
  }

  void _showPreviewDialog() {
    final text = _textController.text;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please paste a schedule first!',
            style: ShuttleTheme.bodyMd.copyWith(color: Colors.white),
          ),
          backgroundColor: ShuttleTheme.neonPink,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: ShuttleTheme.surfaceContainerLowest,
          surfaceTintColor: ShuttleTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
            side: const BorderSide(color: ShuttleTheme.neonPink, width: 1.5),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.visibility_outlined,
                color: ShuttleTheme.neonPink,
                size: 24,
              ),
              const SizedBox(width: 8),
              Text(
                'SCHEDULE PREVIEW',
                style: ShuttleTheme.headlineSm.copyWith(
                  color: ShuttleTheme.neonPink,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          content: Container(
            width: double.maxFinite,
            constraints: const BoxConstraints(maxHeight: 350),
            padding: const EdgeInsets.all(ShuttleTheme.sm),
            decoration: BoxDecoration(
              color: ShuttleTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
              border: Border.all(
                color: ShuttleTheme.outline,
                width: 1.0,
              ),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                text,
                style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
              ),
            ),
          ),
          actions: [
            if (widget.isLoggedIn)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _shareSchedule();
                },
                icon: const Icon(
                  Icons.share_outlined,
                  color: ShuttleTheme.neonYellow,
                  size: 16,
                ),
                label: Text(
                  'SHARE',
                  style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonYellow),
                ),
              ),
            TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(
                Icons.close,
                color: ShuttleTheme.neonTeal,
                size: 16,
              ),
              label: Text(
                'CLOSE',
                style: ShuttleTheme.labelCaps.copyWith(color: ShuttleTheme.neonTeal),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _shareSchedule() async {
    final text = _textController.text;
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    if (text.isEmpty) {
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(
            'Please paste a schedule first!',
            style: ShuttleTheme.bodyMd.copyWith(color: Colors.white),
          ),
          backgroundColor: ShuttleTheme.neonPink,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final box = context.findRenderObject() as RenderBox?;

    // Try using share_plus first on mobile platforms
    // On Web, navigator.share might not be supported or fail silently
    // So on Web we can try it, but we can also detect if we should fallback to WhatsApp direct URL
    if (kIsWeb) {
      // Launch directly in the current tab synchronously using JS location assignment to bypass Safari's popup blocker completely.
      helper.launchWhatsApp(text);
      return;
    }

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          sharePositionOrigin: box != null ? (box.localToGlobal(Offset.zero) & box.size) : null,
        ),
      );
    } catch (e) {
      // Fallback for native devices if share_plus fails
      final whatsappUrl = Uri.parse("whatsapp://send?text=${Uri.encodeComponent(text)}");
      if (await canLaunchUrl(whatsappUrl)) {
        await launchUrl(whatsappUrl, mode: LaunchMode.externalApplication);
      } else {
        // Try wa.me link as last resort
        final webUrl = Uri.parse("https://wa.me/?text=${Uri.encodeComponent(text)}");
        if (await canLaunchUrl(webUrl)) {
          await launchUrl(webUrl, mode: LaunchMode.externalApplication);
        } else {
          _copyScheduleToClipboard();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ShuttleTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(ShuttleTheme.radiusLarge),
        border: Border.all(
          color: _isExpanded 
              ? ShuttleTheme.neonPink.withOpacity(0.8) 
              : ShuttleTheme.neonPink.withOpacity(0.2), 
          width: 1.2,
        ),
        boxShadow: _isExpanded ? [
          BoxShadow(
            color: ShuttleTheme.neonPink.withOpacity(0.1),
            blurRadius: 16,
            spreadRadius: 1,
          )
        ] : [],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Accordion Header button
          InkWell(
            onTap: _toggleExpanded,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ShuttleTheme.md,
                vertical: ShuttleTheme.md,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.content_paste_outlined,
                        color: ShuttleTheme.neonPink,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Paste Schedule',
                        style: ShuttleTheme.headlineSm.copyWith(
                          color: ShuttleTheme.onBackground,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  RotationTransition(
                    turns: _chevronRotation,
                    child: const Icon(
                      Icons.expand_more,
                      color: ShuttleTheme.neonTeal,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          // Collapsible Content
          SizeTransition(
            sizeFactor: _expandAnimation,
            axisAlignment: 1.0,
            child: Container(
              padding: const EdgeInsets.only(
                left: ShuttleTheme.md,
                right: ShuttleTheme.md,
                bottom: ShuttleTheme.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  // Text Area Input
                  TextField(
                    controller: _textController,
                    maxLines: 5,
                    onChanged: (text) {
                      setState(() {});
                      widget.onProcess(text, true);
                    },
                    style: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onBackground),
                    decoration: InputDecoration(
                      hintText: 'Paste your raw schedule here...',
                      hintStyle: ShuttleTheme.bodyMd.copyWith(color: ShuttleTheme.onSurfaceVariant.withOpacity(0.5)),
                      filled: true,
                      fillColor: ShuttleTheme.surfaceContainerLow,
                      contentPadding: const EdgeInsets.all(ShuttleTheme.md),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                        borderSide: BorderSide(color: ShuttleTheme.neonPink.withOpacity(0.2), width: 1.0),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                        borderSide: const BorderSide(color: ShuttleTheme.neonTeal, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: ShuttleTheme.md),
                  
                  Row(
                    children: [
                      // Preview Button
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _showPreviewDialog,
                          icon: const Icon(
                            Icons.visibility_outlined,
                            color: ShuttleTheme.neonPink,
                            size: 18,
                          ),
                          label: Text(
                            'Preview',
                            style: ShuttleTheme.bodySm.copyWith(
                              color: ShuttleTheme.neonPink,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(color: ShuttleTheme.neonPink.withOpacity(0.3)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                            ),
                          ),
                        ),
                      ),
                      if (widget.isLoggedIn) ...[
                        const SizedBox(width: ShuttleTheme.sm),
                        // Share Button
                        Expanded(
                          child: TextButton.icon(
                            onPressed: _shareSchedule,
                            icon: const Icon(
                              Icons.share_outlined,
                              color: const Color(0xFF25D366),
                              size: 18,
                            ),
                            label: Text(
                              'Share',
                              style: ShuttleTheme.bodySm.copyWith(
                                color: const Color(0xFF25D366),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: BorderSide(color: const Color(0xFF25D366).withOpacity(0.3)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: ShuttleTheme.sm),
                  Row(
                    children: [
                      if (widget.isLoggedIn) ...[
                        // Copy Button
                        Expanded(
                          child: TextButton.icon(
                            onPressed: _copyScheduleToClipboard,
                            icon: const Icon(
                              Icons.copy_outlined,
                              color: ShuttleTheme.neonYellow,
                              size: 18,
                            ),
                            label: Text(
                              'Copy',
                              style: ShuttleTheme.bodySm.copyWith(
                                color: ShuttleTheme.neonYellow,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: BorderSide(color: ShuttleTheme.neonYellow.withOpacity(0.3)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: ShuttleTheme.sm),
                      ],
                      // Clear Button
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _clearSchedule,
                          icon: const Icon(
                            Icons.delete_sweep_outlined,
                            color: ShuttleTheme.neonTeal,
                            size: 18,
                          ),
                          label: Text(
                            'Clear',
                            style: ShuttleTheme.bodySm.copyWith(
                              color: ShuttleTheme.neonTeal,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(color: ShuttleTheme.neonTeal.withOpacity(0.3)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(ShuttleTheme.radiusDefault),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
