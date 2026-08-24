import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// Biometric consent dialog — re-styled with premium dark theme.
/// Returns true only if the user checks the box AND taps Agree.
/// Actual enforcement is server-side; this is a UX layer only.
Future<bool> showConsentDialog(BuildContext context) async {
  bool checked = false;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(0.8),
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.bgCard,
                borderRadius: AppTheme.radiusLg,
                border: Border.all(color: AppTheme.glassBorder),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withOpacity(0.2),
                    blurRadius: 40,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.primary.withOpacity(0.2),
                          AppTheme.secondary.withOpacity(0.1),
                        ],
                      ),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(24),
                        topRight: Radius.circular(24),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withOpacity(0.2),
                            borderRadius: AppTheme.radiusSm,
                          ),
                          child: const Icon(Icons.security_rounded,
                              color: AppTheme.primary, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Face Matching Consent',
                            style: AppTheme.heading,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Body
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'To find your photos we process face data:',
                          style: AppTheme.body.copyWith(color: AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 16),
                        ..._bulletPoints.map((text) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 4),
                                width: 6, height: 6,
                                decoration: const BoxDecoration(
                                  color: AppTheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(text, style: AppTheme.body)),
                            ],
                          ),
                        )),
                        const SizedBox(height: 16),
                        GestureDetector(
                          onTap: () => setState(() => checked = !checked),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: checked
                                  ? AppTheme.primary.withOpacity(0.1)
                                  : AppTheme.glassWhite,
                              borderRadius: AppTheme.radiusSm,
                              border: Border.all(
                                color: checked ? AppTheme.primary : AppTheme.glassBorder,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: checked ? AppTheme.primary : Colors.transparent,
                                    borderRadius: const BorderRadius.all(Radius.circular(6)),
                                    border: Border.all(
                                      color: checked ? AppTheme.primary : AppTheme.textMuted,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: checked
                                      ? const Icon(Icons.check, color: Colors.white, size: 14)
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'I understand and agree to face data processing.',
                                    style: AppTheme.label,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Actions
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.textSecondary,
                              side: const BorderSide(color: AppTheme.glassBorder),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: AppTheme.radiusSm),
                            ),
                            child: Text('Cancel',
                                style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AnimatedOpacity(
                            opacity: checked ? 1.0 : 0.4,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: checked ? AppTheme.primaryGradient : null,
                                color: checked ? null : AppTheme.textMuted,
                                borderRadius: AppTheme.radiusSm,
                                boxShadow: checked ? AppTheme.primaryGlow : null,
                              ),
                              child: ElevatedButton(
                                onPressed: checked
                                    ? () => Navigator.of(context).pop(true)
                                    : null,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: AppTheme.radiusSm),
                                ),
                                child: Text('Agree & Continue',
                                    style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white)),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  return result ?? false;
}

const _bulletPoints = [
  'Your photo is converted to a math vector — never shown to others.',
  'Room photos are scanned for faces and matched against your vector.',
  'Only you can view or download your own matched photos.',
  'You can withdraw consent at any time in Settings.',
];
