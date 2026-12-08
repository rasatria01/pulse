import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../strings.dart';
import '../theme.dart';
import '../tokens.dart';
import 'common.dart';
import 'p_button.dart';

/// The floating confirmation card with Undo. Show it with [showPSnackbar].
class PSnackbar extends StatelessWidget {
  const PSnackbar({
    super.key,
    required this.message,
    this.onAction,
    this.actionLabel = MelaStrings.undo,
    this.seconds,
  });

  final String message;

  /// Null for a notice with nothing to undo.
  final VoidCallback? onAction;
  final String actionLabel;

  /// Optional countdown.
  final int? seconds;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: MelaSize.touch),
      padding: const EdgeInsets.only(left: MelaSpace.s4, right: MelaSpace.s2),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(MelaRadius.xl2),
        boxShadow: MelaShadow.float(theme.brightness),
      ),
      child: Row(
        spacing: MelaSpace.s3,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: MelaSpace.s2),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: MelaText.body.copyWith(color: colors.foreground),
                ),
              ),
            ),
          ),
          if (seconds != null)
            Text(
              MelaStrings.seconds(seconds!),
              style: MelaText.caption.copyWith(
                color: colors.inkSubtle,
                fontFeatures: MelaText.amount.fontFeatures,
              ),
            ),
          if (onAction != null)
            PButton.ghost(
              label: actionLabel,
              icon: LucideIcons.undo2,
              size: PButtonSize.sm,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }
}

/// Shows a [PSnackbar] above the capture bar for 5 seconds. A new one replaces
/// the old one.
void showPSnackbar(
  BuildContext context, {
  required String message,
  VoidCallback? onUndo,
  String actionLabel = MelaStrings.undo,
}) {
  final toaster = ShadToaster.of(context);
  final colors = ShadTheme.of(context).colorScheme;
  final fade = reduceMotion(context)
      ? const Duration(milliseconds: 1)
      : const Duration(milliseconds: 200);
  var used = false;
  toaster.show(
    ShadToast(
      displayDuration: const Duration(seconds: 5),
      alignment: Alignment.bottomCenter,
      offset: Offset(
        MelaSpace.s4,
        MediaQuery.paddingOf(context).bottom + MelaSize.capture + MelaSpace.s2,
      ),
      animateIn: [FadeEffect(duration: fade)],
      animateOut: [FadeEffect(begin: 1, end: 0, duration: fade)],
      padding: EdgeInsets.zero,
      backgroundColor: colors.background.withValues(alpha: 0),
      border: ShadBorder.none,
      shadows: const [],
      closeIcon: const SizedBox.shrink(),
      description: PSnackbar(
        message: message,
        actionLabel: actionLabel,
        onAction: onUndo == null
            ? null
            : () {
                // The card stays tappable while it fades out; undo only once.
                if (used) return;
                used = true;
                toaster.hide();
                onUndo();
              },
      ),
    ),
  );
}
