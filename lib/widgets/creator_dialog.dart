import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../theme/app_dimens.dart';
import '../theme/app_fonts.dart';
import '../theme/app_motion.dart';
import '../theme/theme_context.dart';

// --- Messaggio dell'autore ---

Future<void> showCreatorDialog(BuildContext context, {String? version}) {
  HapticFeedback.mediumImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: AppMotion.medium,
    pageBuilder: (_, __, ___) => CreatorDialog(version: version),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: AppMotion.curve,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.88, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class CreatorDialog extends StatelessWidget {
  final String? version;

  const CreatorDialog({super.key, this.version});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = context.accent;
    final isDark = context.isDark;
    final l10n = context.l10n;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(colors.surface, accent, isDark ? 0.14 : 0.10)!,
                isDark ? colors.scaffold : colors.surface,
              ],
            ),
            border: Border.all(
              color: accent.withValues(alpha: 0.35),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: isDark ? 0.28 : 0.18),
                blurRadius: 40,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _LogoWithHeart(accent: accent),
              const SizedBox(height: 22),
              Text(
                l10n.creatorLabel.toUpperCase(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.sans,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: accent,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.creatorTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  color: colors.textHeading,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.creatorMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.sans,
                  fontSize: 15,
                  height: 1.4,
                  color: colors.textBody,
                ),
              ),
              if (version != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: AppAlphas.accentMuted),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    l10n.creatorVersion(version!),
                    style: TextStyle(
                      fontFamily: AppFonts.sans,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.field),
                      side: BorderSide(color: accent.withValues(alpha: 0.5)),
                    ),
                  ),
                  child: Text(
                    l10n.creatorDismiss,
                    style: const TextStyle(
                      fontFamily: AppFonts.sans,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoWithHeart extends StatefulWidget {
  final Color accent;

  const _LogoWithHeart({required this.accent});

  @override
  State<_LogoWithHeart> createState() => _LogoWithHeartState();
}

class _LogoWithHeartState extends State<_LogoWithHeart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _beat.stop();
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    final scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1, end: 1.18), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.18, end: 1), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1, end: 1.12), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 1), weight: 15),
      TweenSequenceItem(tween: ConstantTween(1), weight: 40),
    ]).animate(_beat);

    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.35),
                  blurRadius: 28,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/icon/logo_app.png',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
              ),
            ),
          ),
          Positioned(
            right: -6,
            bottom: -2,
            child: ScaleTransition(
              scale: scale,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: context.stats.time,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.surface, width: 3),
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
