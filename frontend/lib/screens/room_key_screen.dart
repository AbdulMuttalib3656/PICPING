import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../services/room_key_service.dart';
import '../theme/app_theme.dart';

/// Displays the room QR code for the room creator to share with guests.
/// The QR encodes both the 6-digit join code and the AES-256 encryption key
/// in the URI fragment — the fragment is never sent to any server.
class RoomKeyScreen extends StatefulWidget {
  final String roomCode;
  final String roomName;
  final Uint8List roomKey;

  const RoomKeyScreen({
    super.key,
    required this.roomCode,
    required this.roomName,
    required this.roomKey,
  });

  @override
  State<RoomKeyScreen> createState() => _RoomKeyScreenState();
}

class _RoomKeyScreenState extends State<RoomKeyScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  bool _keyVisible = false;

  String get _joinUri =>
      RoomKeyService.instance.buildJoinUri(widget.roomCode, widget.roomKey);

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final text =
        RoomKeyService.instance.buildShareText(widget.roomCode, widget.roomKey);
    await Share.share(text, subject: 'Join ${widget.roomName} on FaceLinkAI');
  }

  void _copyUri() {
    Clipboard.setData(ClipboardData(text: _joinUri));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Join link copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDeep,
      body: AppTheme.gradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_ios_rounded,
                color: AppTheme.textPrimary, size: 20),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Room Key', style: AppTheme.heading),
                Text(
                  widget.roomName.isNotEmpty
                      ? widget.roomName
                      : 'Room #${widget.roomCode}',
                  style: AppTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _share,
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppTheme.coralGradient,
                borderRadius: AppTheme.radiusSm,
                boxShadow: AppTheme.coralGlow,
              ),
              child: const Icon(Icons.ios_share_rounded,
                  color: Colors.white, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          _buildQrCard(),
          const SizedBox(height: 24),
          _buildSecurityNotice(),
          const SizedBox(height: 20),
          _buildKeyPreview(),
          const SizedBox(height: 20),
          _buildActions(),
        ],
      ),
    );
  }

  Widget _buildQrCard() {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (_, child) {
        final glow = _pulseCtrl.value;
        return Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: AppTheme.radiusXl,
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary
                    .withOpacity(0.2 + glow * 0.25),
                blurRadius: 40 + glow * 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: child,
        );
      },
      child: QrImageView(
        data: _joinUri,
        version: QrVersions.auto,
        size: 240,
        backgroundColor: Colors.white,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: Color(0xFF060408),
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.circle,
          color: Color(0xFF060408),
        ),
      ),
    ).animate().scale(
          begin: const Offset(0.85, 0.85),
          duration: 600.ms,
          curve: Curves.elasticOut,
        );
  }

  Widget _buildSecurityNotice() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.gold.withOpacity(0.08),
        borderRadius: AppTheme.radiusMd,
        border: Border.all(color: AppTheme.gold.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.shield_outlined, color: AppTheme.gold, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Share securely',
                  style: AppTheme.label
                      .copyWith(color: AppTheme.gold, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  'This QR code contains the room encryption key. '
                  'Only share it in person or via an end-to-end encrypted channel. '
                  'Anyone who scans it can decrypt room photos.',
                  style: AppTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 300.ms);
  }

  Widget _buildKeyPreview() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded,
                  color: AppTheme.textMuted, size: 14),
              const SizedBox(width: 6),
              Text('Encryption Key',
                  style: AppTheme.bodySmall.copyWith(fontSize: 11)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _keyVisible = !_keyVisible),
                child: Text(
                  _keyVisible ? 'Hide' : 'Reveal',
                  style: AppTheme.bodySmall.copyWith(
                    color: AppTheme.primary,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _keyVisible
                ? _joinUri
                    .split('key=')
                    .last
                    .replaceAll(RegExp(r'.{8}'), r'$0 ')
                : '•' * 44,
            style: AppTheme.bodySmall.copyWith(
              fontFamily: 'monospace',
              fontSize: 10,
              color: _keyVisible ? AppTheme.textSecondary : AppTheme.textMuted,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    ).animate().fadeIn(delay: 400.ms);
  }

  Widget _buildActions() {
    return Row(
      children: [
        Expanded(
          child: _ActionButton(
            onTap: _copyUri,
            icon: Icons.copy_rounded,
            label: 'Copy Link',
            gradient: AppTheme.primaryGradient,
            glow: AppTheme.primaryGlow,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ActionButton(
            onTap: _share,
            icon: Icons.ios_share_rounded,
            label: 'Share',
            gradient: AppTheme.coralGradient,
            glow: AppTheme.coralGlow,
          ),
        ),
      ],
    ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.3);
  }
}

class _ActionButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final String label;
  final Gradient gradient;
  final List<BoxShadow> glow;

  const _ActionButton({
    required this.onTap,
    required this.icon,
    required this.label,
    required this.gradient,
    required this.glow,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: AppTheme.radiusMd,
          boxShadow: glow,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Text(label, style: AppTheme.buttonText),
          ],
        ),
      ),
    );
  }
}
