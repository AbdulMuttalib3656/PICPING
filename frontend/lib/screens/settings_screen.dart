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
                          label: 'How PICPING Works',
                          subtitle: 'Client-side encryption & on-device ArcFace',
                          onTap: () => _showFaceInfo(context),
                        ),
                      ]).animate().fadeIn(delay: 200.ms).slideY(begin: 0.2),
                      const SizedBox(height: 16),
                      _buildSection('About', [
                        _buildTile(
                          icon: Icons.face_retouching_natural_rounded,
                          iconColor: AppTheme.primary,
                          label: 'PICPING',
                          subtitle: 'Version 2.1.0 · Privacy-First Edition',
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
                ('🔒 Client-Side Encrypted Storage',
                 'Photos are encrypted with AES-256-GCM on the uploader\'s device before being stored in private Supabase Storage. We store ciphertext blobs only — not plaintext photo files.'),
                ('🔑 Random Invite-Only Room Keys',
                 'Each room has its own random 256-bit key, generated on the creator\'s device and shared only via QR code or invite URI fragment (#key=...). Keys are never derived from the room code and never sent to the server.'),
                ('👤 Face Detection & Stored Embeddings',
                 'On mobile, event-photo face detection and 5-point aligned ArcFace embedding extraction run on-device. During live selfie enrollment (mobile & web) and web automatic matching, unencrypted images are sent to the server, processed in RAM to compute 512-dim embeddings, and discarded. The server stores those 512-dim face embeddings in Postgres for matching.'),
                ('📐 Server-Side Matching & Metadata',
                 'Our server performs cosine-similarity matching between stored face embeddings to determine which encrypted photos belong to you. Metadata (memberships, timestamps, sizes) is processed on the server.'),
                ('📄 Model License Notice',
                 'Pretrained InsightFace models (buffalo_sc / w600k_mbf.onnx) are for non-commercial research use only.'),
                ('📡 Nearby Sharing',
                 'Nearby sharing is peer-to-peer over local Wi-Fi Direct on Android only. No photos or embeddings are sent to our servers during Nearby transfer.'),
                ('🗑️ Your Control & Rights',
                 'You can remove your face profile embedding at any time from your Profile page, withdraw consent and leave a room, or permanently delete your account from Settings.'),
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
              ('📱', 'Mobile event uploads align faces with 5 landmarks and compute 512-d ArcFace embeddings on-device.'),
              ('🌐', 'Web uploads with automatic matching send unencrypted photos to the server in RAM to compute embeddings, then discard them.'),
              ('🔒', 'Event photos are encrypted with AES-256-GCM on the client before storage; only ciphertext is saved in Supabase.'),
              ('🔑', 'The random room key is shared only via invite link or QR code — never derived from the room code.'),
              ('⚡', 'The server stores 512-d embeddings and compares them with cosine similarity (default threshold 0.35).'),
              ('🖼️', 'Your device downloads the encrypted photo and decrypts it locally.'),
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
