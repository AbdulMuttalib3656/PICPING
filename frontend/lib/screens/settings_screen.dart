import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../services/api_client.dart';
import '../services/token_storage.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _deletingAccount = false;

  Future<void> _logout() async {
    await TokenStorage.clearToken();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, a, b) => const LoginScreen(),
        transitionsBuilder: (_, a, b, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
      (_) => false,
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final passwordCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.bgDark,
          shape: RoundedRectangleBorder(
            borderRadius: AppTheme.radiusLg,
            side: BorderSide(color: AppTheme.error.withOpacity(0.4)),
          ),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: AppTheme.error, size: 22),
              const SizedBox(width: 10),
              Text('Delete Account',
                  style: AppTheme.heading.copyWith(color: AppTheme.error)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This will permanently delete:\n'
                '• Your face profile embedding\n'
                '• All room memberships\n'
                '• All photo match records\n'
                '• Your account\n\n'
                'This cannot be undone. Enter your password to confirm.',
                style: AppTheme.body,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: passwordCtrl,
                obscureText: true,
                style: AppTheme.label,
                decoration: const InputDecoration(
                  labelText: 'Your password',
                  prefixIcon: Icon(Icons.lock_outline_rounded,
                      color: AppTheme.textMuted, size: 18),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel',
                  style: AppTheme.label.copyWith(color: AppTheme.textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Delete Forever',
                  style: AppTheme.label.copyWith(color: AppTheme.error)),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    final password = passwordCtrl.text;
    passwordCtrl.dispose();
    if (password.isEmpty) return;

    setState(() => _deletingAccount = true);
    try {
      await ApiClient.deleteAccount(password);
      await TokenStorage.clearToken();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          pageBuilder: (_, a, b) => const LoginScreen(),
          transitionsBuilder: (_, a, b, child) =>
              FadeTransition(opacity: a, child: child),
          transitionDuration: const Duration(milliseconds: 400),
        ),
        (_) => false,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppTheme.error,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to delete account. Please try again.'),
          backgroundColor: AppTheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingAccount = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDeep,
      body: AppTheme.gradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSection('Account', [
                        _buildTile(
                          icon: Icons.logout_rounded,
                          iconColor: AppTheme.primary,
                          label: 'Logout',
                          subtitle: 'Sign out of your account',
                          onTap: _logout,
                        ),
                        _buildDivider(),
                        _buildTile(
                          icon: Icons.delete_forever_rounded,
                          iconColor: AppTheme.error,
                          label: 'Delete Account',
                          subtitle: 'Permanently remove your account and all data',
                          labelColor: AppTheme.error,
                          onTap: _deletingAccount ? null : _confirmDeleteAccount,
                          trailing: _deletingAccount
                              ? const SizedBox(
                                  width: 18, height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppTheme.error))
                              : null,
                        ),
                      ]).animate().fadeIn(delay: 100.ms).slideY(begin: 0.2),
                      const SizedBox(height: 16),
                      _buildSection('Privacy & Security', [
                        _buildTile(
                          icon: Icons.shield_outlined,
                          iconColor: AppTheme.primary,
                          label: 'Privacy Policy',
                          subtitle: 'How encryption & biometric data are handled',
                          onTap: () => _showPrivacyPolicy(context),
                        ),
                        _buildDivider(),
                        _buildTile(
                          icon: Icons.lock_outline_rounded,
                          iconColor: AppTheme.gold,
                          label: 'How FaceLinkAI Works',
                          subtitle: 'Client-side encryption & on-device ArcFace',
                          onTap: () => _showFaceInfo(context),
                        ),
                      ]).animate().fadeIn(delay: 200.ms).slideY(begin: 0.2),
                      const SizedBox(height: 16),
                      _buildSection('About', [
                        _buildTile(
                          icon: Icons.face_retouching_natural_rounded,
                          iconColor: AppTheme.primary,
                          label: 'FaceLinkAI',
                          subtitle: 'Version 2.0.0 · Privacy-First Edition',
                          onTap: null,
                        ),
                      ]).animate().fadeIn(delay: 300.ms).slideY(begin: 0.2),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.glassLight,
                borderRadius: AppTheme.radiusSm,
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: AppTheme.textPrimary, size: 16),
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Settings', style: AppTheme.heading),
              Text('Manage your account & privacy',
                  style: AppTheme.bodySmall),
            ],
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: -0.3);
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title.toUpperCase(),
              style: AppTheme.bodySmall.copyWith(
                  color: AppTheme.textMuted, letterSpacing: 1.2)),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppTheme.glassLight,
            borderRadius: AppTheme.radiusLg,
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: AppTheme.cardShadow,
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildTile({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String subtitle,
    VoidCallback? onTap,
    Color? labelColor,
    Widget? trailing,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppTheme.radiusLg,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppTheme.radiusLg,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.12),
                  borderRadius: AppTheme.radiusSm,
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: AppTheme.label.copyWith(
                            color: labelColor ?? AppTheme.textPrimary)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppTheme.bodySmall),
                  ],
                ),
              ),
              trailing ??
                  (onTap != null
                      ? const Icon(Icons.chevron_right_rounded,
                          color: AppTheme.textMuted, size: 18)
                      : const SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return const Divider(
        height: 1, indent: 16, endIndent: 16, color: AppTheme.glassBorder);
  }

  void _showPrivacyPolicy(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        builder: (_, ctrl) => SingleChildScrollView(
          controller: ctrl,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Privacy & Security Policy', style: AppTheme.heading),
              const SizedBox(height: 16),
              ...[
                ('🔒 Client-Side Photo Encryption',
                 'Photos are encrypted with AES-256-GCM directly on the uploader\'s device before being sent to our servers. We store and serve ciphertext only — we cannot view the contents of any photo you upload.'),
                ('🔑 Room Encryption Keys',
                 'Each room has its own 256-bit symmetric key, generated on the creator\'s phone and distributed device-to-device via QR codes (or URI fragments). The encryption key never leaves your device and is never sent to or stored on our servers.'),
                ('👤 On-Device Face Detection & Vector Generation',
                 'Face detection and ArcFace embedding generation run entirely on your phone. Your selfie photo is never uploaded. Only the 512-dimensional mathematical vector is stored on our server for matching.'),
                ('📐 Server-Side Matching',
                 'Our server performs mathematical cosine-similarity comparisons between pre-computed face vectors to deliver your matches. Server-side metadata (room memberships, timestamps, and file sizes) is still processed for service operation.'),
                ('📡 Nearby Sharing',
                 'Nearby sharing is 100% peer-to-peer over local Wi-Fi Direct. No photos, face embeddings, or metadata are sent to our servers.'),
                ('🗑️ Your Control & Rights',
                 'You can remove your face profile embedding at any time from your Profile page. You can delete your account from Settings, which permanently purges your account, face vectors, and memberships.'),
              ].map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.$1,
                        style: AppTheme.label.copyWith(color: AppTheme.primaryLight)),
                    const SizedBox(height: 6),
                    Text(item.$2, style: AppTheme.body),
                  ],
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }

  void _showFaceInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.bgDark,
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.radiusLg,
          side: BorderSide(color: AppTheme.primary.withOpacity(0.3)),
        ),
        title: Row(
          children: [
            const Icon(Icons.face_retouching_natural_rounded,
                color: AppTheme.primary, size: 22),
            const SizedBox(width: 10),
            Text('How It Works', style: AppTheme.heading),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...const [
              ('📱', 'Your face is detected & embedded into a 512-dim vector directly on your device.'),
              ('🔒', 'Event photos are encrypted with AES-256-GCM on the uploader\'s phone before upload.'),
              ('🔑', 'The room key is shared device-to-device via QR code — the server never sees it.'),
              ('⚡', 'Our backend compares numeric vectors using cosine similarity to find your photos.'),
              ('🖼️', 'Your device downloads the encrypted photo and decrypts it locally for viewing.'),
            ].map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.$1, style: const TextStyle(fontSize: 16)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item.$2, style: AppTheme.body)),
                ],
              ),
            )),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Got it',
                style: AppTheme.label.copyWith(color: AppTheme.primaryLight)),
          ),
        ],
      ),
    );
  }
}
