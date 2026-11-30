import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/models/user_account.dart';

/// Custom Painter for the exact Crown icon shown in Image 2
class CrownPainter extends CustomPainter {
  final Color color;
  const CrownPainter({this.color = const Color(0xFF4F46E5)});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    // Bottom base bar
    canvas.drawLine(
      Offset(1.5, h - 1.5),
      Offset(w - 1.5, h - 1.5),
      strokePaint,
    );

    // Crown peaks path
    final path = Path()
      ..moveTo(2.2, h - 3.2)
      ..lineTo(2.0, 3.8)
      ..lineTo(w * 0.35, h * 0.58)
      ..lineTo(w * 0.5, 2.0)
      ..lineTo(w * 0.65, h * 0.58)
      ..lineTo(w - 2.0, 3.8)
      ..lineTo(w - 2.2, h - 3.2)
      ..close();

    canvas.drawPath(path, strokePaint);

    // Small circular dots on top of the 3 peaks
    canvas.drawCircle(const Offset(2.0, 3.6), 1.2, dotPaint);
    canvas.drawCircle(Offset(w * 0.5, 2.0), 1.2, dotPaint);
    canvas.drawCircle(Offset(w - 2.0, 3.6), 1.2, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CrownPainter oldDelegate) => oldDelegate.color != color;
}

/// The reusable "Make Primary" button styled exactly as shown in Image 2
class MakePrimaryButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final EdgeInsetsGeometry? padding;
  final double? fontSize;
  final double? iconSize;

  const MakePrimaryButton({
    super.key,
    this.onPressed,
    this.padding,
    this.fontSize,
    this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        hoverColor: const Color(0xFFE0E7FF),
        splashColor: const Color(0xFFC7D2FE),
        child: Container(
          padding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF2FF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFC7D2FE), width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: Size(iconSize ?? 15, (iconSize ?? 15) * 0.85),
                painter: const CrownPainter(color: Color(0xFF4F46E5)),
              ),
              const SizedBox(width: 7),
              Text(
                'Make Primary',
                style: TextStyle(
                  fontSize: fontSize ?? 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF4F46E5),
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Helper method to open the Make Primary modal flow
Future<void> showMakePrimaryModal(
  BuildContext context, {
  UserAccount? account,
  VoidCallback? onCompleted,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: (ctx) => MakePrimaryFlowDialog(
      account: account,
      onCompleted: onCompleted,
    ),
  );
}

enum MakePrimaryStep {
  selectType,
  verifyGstin,
  verifyPan,
}

/// Comprehensive, responsive dialog handling all 3 modal screens from images
class MakePrimaryFlowDialog extends StatefulWidget {
  final UserAccount? account;
  final VoidCallback? onCompleted;
  final MakePrimaryStep initialStep;

  const MakePrimaryFlowDialog({
    super.key,
    this.account,
    this.onCompleted,
    this.initialStep = MakePrimaryStep.selectType,
  });

  @override
  State<MakePrimaryFlowDialog> createState() => _MakePrimaryFlowDialogState();
}

class _MakePrimaryFlowDialogState extends State<MakePrimaryFlowDialog> {
  late MakePrimaryStep _currentStep;

  // Form controllers
  final TextEditingController _gstinController = TextEditingController();
  final TextEditingController _panController = TextEditingController();

  String? _gstinError;
  String? _panError;
  bool _isFetchingGstin = false;
  String? _fetchedGstinNotice;
  Timer? _fetchTimer;

  @override
  void initState() {
    super.initState();
    _currentStep = widget.initialStep;
  }

  @override
  void dispose() {
    _fetchTimer?.cancel();
    _gstinController.dispose();
    _panController.dispose();
    super.dispose();
  }

  void _onGstinSubmit() {
    final gstin = _gstinController.text.trim().toUpperCase();
    if (gstin.isEmpty) {
      setState(() => _gstinError = 'Please enter a valid GSTIN');
      return;
    }
    setState(() => _gstinError = null);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('GSTIN "$gstin" submitted for verification'),
        backgroundColor: const Color(0xFF4F46E5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    Navigator.of(context).pop();
    widget.onCompleted?.call();
  }

  void _onPanSubmit() {
    final pan = _panController.text.trim().toUpperCase();
    if (pan.isEmpty || pan.length < 10) {
      setState(() => _panError = 'Please enter a valid 10-digit PAN');
      return;
    }
    setState(() => _panError = null);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Organization PAN "$pan" submitted for verification'),
        backgroundColor: const Color(0xFF4F46E5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    Navigator.of(context).pop();
    widget.onCompleted?.call();
  }

  void _onFetchGstins() {
    final pan = _panController.text.trim().toUpperCase();
    if (pan.length < 10) {
      setState(() => _panError = 'Enter complete 10-digit PAN first');
      return;
    }
    setState(() {
      _panError = null;
      _isFetchingGstin = true;
      _fetchedGstinNotice = null;
    });

    _fetchTimer?.cancel();
    _fetchTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _isFetchingGstin = false;
          _fetchedGstinNotice = '1 active GSTIN found linked to $pan';
        });
      }
    });
  }

  Widget _buildLogo() {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          'assets/beta_logo_withname.jpg',
          height: 48,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => Image.asset(
            'assets/beta_logo.jpg',
            height: 48,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => Image.asset(
              'assets/beta_logo_hd.png',
              height: 48,
              fit: BoxFit.contain,
              errorBuilder: (ctx, err, st) => const Text(
                'B',
                style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: 34,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E3A8A),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final dialogWidth = math.min(screenWidth - 32, 450.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Center(
        child: Container(
          width: dialogWidth,
          constraints: const BoxConstraints(maxWidth: 450),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Row: Back button (if on step 2/3) + Close button '✕'
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (_currentStep != MakePrimaryStep.selectType)
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20, color: Color(0xFF64748B)),
                          tooltip: 'Back',
                          onPressed: () {
                            setState(() {
                              _currentStep = MakePrimaryStep.selectType;
                            });
                          },
                        )
                      else
                        const SizedBox(width: 32, height: 32),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF94A3B8)),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),

                  // Step Content
                  if (_currentStep == MakePrimaryStep.selectType)
                    _buildSelectBusinessTypeStep()
                  else if (_currentStep == MakePrimaryStep.verifyGstin)
                    _buildVerifyGstinStep()
                  else if (_currentStep == MakePrimaryStep.verifyPan)
                    _buildVerifyPanStep(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Step 1: Select Business Type (Image 3)
  Widget _buildSelectBusinessTypeStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLogo(),
        const SizedBox(height: 16),
        const Text(
          'Select Business Type',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'Choose your business structure to proceed with primary account verification.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF64748B),
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Option 1: Sole Proprietorship
        _buildTypeCard(
          icon: Icons.person_outline_rounded,
          iconBgColor: const Color(0xFF6366F1), // Purple
          title: 'Sole Proprietorship',
          subtitle: 'For individual business owners & freelancers (Requires GSTIN)',
          onTap: () {
            setState(() {
              _currentStep = MakePrimaryStep.verifyGstin;
            });
          },
        ),
        const SizedBox(height: 16),

        // Option 2: Organization
        _buildTypeCard(
          icon: Icons.domain_rounded,
          iconBgColor: const Color(0xFF2563EB), // Blue
          title: 'Organization',
          subtitle: 'For registered companies, LLPs, etc. (Requires PAN)',
          onTap: () {
            setState(() {
              _currentStep = MakePrimaryStep.verifyPan;
            });
          },
        ),
      ],
    );
  }

  Widget _buildTypeCard({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        hoverColor: const Color(0xFFF8FAFC),
        splashColor: const Color(0xFFEEF2FF),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Step 2: Verify GSTIN (Image 4)
  Widget _buildVerifyGstinStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLogo(),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.verified_user_outlined, color: Color(0xFF4F46E5), size: 20),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Verify GSTIN',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            'Please verify your active GSTIN to secure and upgrade this email as your primary business account.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF64748B),
              height: 1.45,
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Label
        const Text(
          'Enter GSTIN',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 8),

        // GSTIN TextField
        TextField(
          controller: _gstinController,
          textCapitalization: TextCapitalization.characters,
          maxLength: 15,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: Color(0xFF0F172A),
          ),
          decoration: InputDecoration(
            counterText: '',
            hintText: 'E.G. 22AAAAA0000A1Z5',
            hintStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Color(0xFF94A3B8),
              letterSpacing: 0.5,
            ),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF4F46E5), width: 1.5),
            ),
            errorText: _gstinError,
          ),
          onSubmitted: (_) => _onGstinSubmit(),
        ),
        const SizedBox(height: 22),

        // Action Button: Verify GSTIN
        SizedBox(
          height: 46,
          child: ElevatedButton(
            onPressed: _onGstinSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Verify GSTIN',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Step 3: Verify Organization PAN (Image 5)
  Widget _buildVerifyPanStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLogo(),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.verified_user_outlined, color: Color(0xFF4F46E5), size: 20),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Verify Organization PAN',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            "Please verify your organization's PAN to link this email as your primary business account.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF64748B),
              height: 1.45,
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Label
        const Text(
          'Organization PAN Number',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 8),

        // PAN Input Row with "Fetch GSTINs" Button
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _panController,
                textCapitalization: TextCapitalization.characters,
                maxLength: 10,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'ENTER 10-DIGIT PAN',
                  hintStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF94A3B8),
                    letterSpacing: 0.5,
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF4F46E5), width: 1.5),
                  ),
                  errorText: _panError,
                ),
                onChanged: (val) {
                  if (_panError != null) setState(() => _panError = null);
                },
                onSubmitted: (_) => _onPanSubmit(),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 46,
              child: OutlinedButton(
                onPressed: _isFetchingGstin ? null : _onFetchGstins,
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFF1F5F9),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: _isFetchingGstin
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF64748B)),
                      )
                    : const Text(
                        'Fetch GSTINs',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
              ),
            ),
          ],
        ),

        if (_fetchedGstinNotice != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF16A34A)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _fetchedGstinNotice!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF16A34A), fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 22),

        // Action Button: Complete Verification
        SizedBox(
          height: 46,
          child: ElevatedButton(
            onPressed: _onPanSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Complete Verification',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
