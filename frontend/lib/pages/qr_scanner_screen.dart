import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../widgets/close_form.dart';
import '../theme/app_theme.dart';

/// QR scanner screen using the device camera via mobile_scanner.
/// Falls back to a manual entry dialog when the camera isn't available
/// (e.g. on the iOS Simulator).
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  late MobileScannerController _controller;
  bool _hasScanned = false;
  bool _cameraFailed = false;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasScanned) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode?.rawValue != null) {
      _hasScanned = true;
      Navigator.pop(context, barcode!.rawValue);
    }
  }

  //Edited by Vincent Nguyen
  //Can now dismiss using "x" on the top left corner
  void _showManualEntry() {
    final tc = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: CloseForm(
          title: 'Enter Pickup Code',
          onClose: () => Navigator.pop(ctx),
        ),
        content: TextField(
          controller: tc,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. DBA1E2A4',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              final id = tc.text.trim();
              Navigator.pop(ctx);
              if (id.isNotEmpty) Navigator.pop(context, id);
            },
            child: const Text('Verify'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Camera view (or fallback) ──
          if (_cameraFailed)
            _buildCameraFallback()
          else
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) {
                // Camera unavailable — show fallback
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_cameraFailed) {
                    setState(() => _cameraFailed = true);
                  }
                });
                return _buildCameraFallback();
              },
            ),

          // ── Scanner overlay frame ──
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
              ),
              child: _buildCorners(),
            ),
          ),

          // ── Top bar ──
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      'Scan Pickup QR',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (!_cameraFailed)
                      IconButton(
                        onPressed: () => _controller.toggleTorch(),
                        icon: const Icon(Icons.flash_on, color: Colors.white),
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
          ),

          // ── Bottom section ──
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      _cameraFailed
                          ? 'Camera not available'
                          : 'Point at customer\'s QR code',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _showManualEntry,
                      icon: const Icon(Icons.keyboard, color: Colors.white70),
                      label: const Text(
                        'Enter Code Manually',
                        style: TextStyle(color: Colors.white70),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shown when the camera can't start (simulator, permission denied, etc.)
  Widget _buildCameraFallback() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.grey.shade900, Colors.black],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.qr_code_2,
              size: 80,
              color: Colors.white.withOpacity(0.15),
            ),
            const SizedBox(height: 16),
            Text(
              'Camera not available',
              style: TextStyle(
                color: Colors.white.withOpacity(0.5),
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Use manual entry below',
              style: TextStyle(
                color: Colors.white.withOpacity(0.3),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCorners() {
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          child: _corner(borderTop: true, borderLeft: true, radiusTL: true),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: _corner(borderTop: true, borderRight: true, radiusTR: true),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          child: _corner(borderBottom: true, borderLeft: true, radiusBL: true),
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: _corner(borderBottom: true, borderRight: true, radiusBR: true),
        ),
      ],
    );
  }

  Widget _corner({
    bool borderTop = false,
    bool borderBottom = false,
    bool borderLeft = false,
    bool borderRight = false,
    bool radiusTL = false,
    bool radiusTR = false,
    bool radiusBL = false,
    bool radiusBR = false,
  }) {
    const w = 3.0;
    const color = AppTheme.accent;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        border: Border(
          top: borderTop
              ? const BorderSide(color: color, width: w)
              : BorderSide.none,
          bottom: borderBottom
              ? const BorderSide(color: color, width: w)
              : BorderSide.none,
          left: borderLeft
              ? const BorderSide(color: color, width: w)
              : BorderSide.none,
          right: borderRight
              ? const BorderSide(color: color, width: w)
              : BorderSide.none,
        ),
        borderRadius: BorderRadius.only(
          topLeft: radiusTL ? const Radius.circular(12) : Radius.zero,
          topRight: radiusTR ? const Radius.circular(12) : Radius.zero,
          bottomLeft: radiusBL ? const Radius.circular(12) : Radius.zero,
          bottomRight: radiusBR ? const Radius.circular(12) : Radius.zero,
        ),
      ),
    );
  }
}
