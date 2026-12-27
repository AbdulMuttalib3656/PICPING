import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../services/api_client.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen>
    with SingleTickerProviderStateMixin {
  final _nameCtrl  = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _loading    = false;
  bool _obscure    = true;
  String? _error;

  late final AnimationController _bgCtrl;

  @override
  void initState() {
    super.initState();
    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _bgCtrl.dispose();
    super.dispose();
  }

  Future<void> _signup() async {
    final name  = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass  = _passCtrl.text;
    if (name.isEmpty || email.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Please fill in all fields');
      return;
    }
    if (pass.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await ApiClient.signup(email, pass, name);
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/home');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Connection failed. Check your internet.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDeep,
      body: Stack(
        children: [
          _buildAnimatedBg(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 48),
                  _buildHeader(),
                  const SizedBox(height: 40),
                  _buildForm(),
                  const SizedBox(height: 24),
                  _buildSignupButton(),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _buildError(),
                  ],
                  const SizedBox(height: 32),
                  _buildLoginLink(),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedBg() {
    return AnimatedBuilder(
      animation: _bgCtrl,
      builder: (_, __) => Stack(
        children: [
          Positioned(
            top: -60 + _bgCtrl.value * 30,
            right: -80,
            child: _GlowOrb(size: 260, color: AppTheme.coral.withOpacity(0.1)),
          ),
          Positioned(
            bottom: 80 - _bgCtrl.value * 20,
            left: -60,
            child: _GlowOrb(size: 220, color: AppTheme.primary.withOpacity(0.09)),
          ),
          Positioned(
            top: 280 + _bgCtrl.value * 25,
            right: 80,
            child: _GlowOrb(size: 140, color: AppTheme.gold.withOpacity(0.07)),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => Navigator.of(context).maybePop(),
          child: const Icon(Icons.arrow_back_ios_rounded,
              color: AppTheme.textSecondary, size: 20),
        ),
        const SizedBox(height: 28),
        Text('Create account', style: AppTheme.displayLg)
            .animate().fadeIn(delay: 100.ms).slideY(begin: 0.3),
        const SizedBox(height: 8),
        Text(
          'Stored photos are encrypted on your device.\nFace embeddings are stored on the server for matching.',
          style: AppTheme.subheading,
        ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.3),
      ],
    );
  }

  Widget _buildForm() {
    return Column(
      children: [
        _InputField(
          controller: _nameCtrl,
          label: 'Display Name',
          hint: 'Your name',
          icon: Icons.person_outline_rounded,
        ),
        const SizedBox(height: 14),
        _InputField(
          controller: _emailCtrl,
          label: 'Email',
          hint: 'you@example.com',
          icon: Icons.alternate_email_rounded,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 14),
        _InputField(
          controller: _passCtrl,
          label: 'Password',
          hint: 'At least 8 characters',
          icon: Icons.lock_outline_rounded,
          obscureText: _obscure,
          suffix: IconButton(
            icon: Icon(
              _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              color: AppTheme.textMuted,
              size: 18,
            ),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
          onSubmitted: (_) => _signup(),
        ),
      ],
    ).animate().fadeIn(delay: 250.ms).slideY(begin: 0.2);
  }

  Widget _buildSignupButton() {
    return GestureDetector(
      onTap: _loading ? null : _signup,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 56,
        decoration: BoxDecoration(
          gradient: _loading ? null : AppTheme.coralGradient,
          color: _loading ? AppTheme.glassLight : null,
          borderRadius: AppTheme.radiusMd,
          boxShadow: _loading ? null : AppTheme.coralGlow,
        ),
        child: Center(
          child: _loading
              ? const SizedBox(
                  width: 22, height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(Colors.white),
                  ),
                )
              : Text('Create Account',
                  style: AppTheme.buttonText.copyWith(fontSize: 16)),
        ),
      ),
    ).animate().fadeIn(delay: 350.ms).slideY(begin: 0.3);
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.error.withOpacity(0.08),
        borderRadius: AppTheme.radiusSm,
        border: Border.all(color: AppTheme.error.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppTheme.error, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_error!,
                style: AppTheme.body.copyWith(color: AppTheme.error, fontSize: 13)),
          ),
        ],
      ),
    ).animate().shake(hz: 4, offset: const Offset(4, 0));
  }

  Widget _buildLoginLink() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('Already have an account? ', style: AppTheme.body),
        GestureDetector(
          onTap: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          ),
          child: Text(
            'Sign in',
            style: AppTheme.body.copyWith(
              color: AppTheme.primary,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: AppTheme.primary,
            ),
          ),
        ),
      ],
    ).animate().fadeIn(delay: 450.ms);
  }
}

// Reuse from login_screen.dart — duplicated here to avoid barrel exports
class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final bool obscureText;
  final TextInputType? keyboardType;
  final IconData icon;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;

  const _InputField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.suffix,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      onSubmitted: onSubmitted,
      style: AppTheme.body.copyWith(color: AppTheme.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: AppTheme.textMuted, size: 18),
        suffixIcon: suffix,
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;
  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color, blurRadius: size * 0.8, spreadRadius: size * 0.2),
        ],
      ),
    );
  }
}
