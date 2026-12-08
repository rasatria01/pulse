import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../../ui/widgets/widgets.dart';

/// A captioned control in a finance form.
class LabelledField extends StatelessWidget {
  const LabelledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MelaSpace.s1,
    children: [
      Text(
        label,
        style: MelaText.captionStrong.copyWith(
          color: ShadTheme.of(context).colorScheme.mutedForeground,
        ),
      ),
      Semantics(label: label, child: child),
    ],
  );
}

/// The button that adds a row to a section: outlined, so it reads as one.
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: MelaSpace.s2),
    child: Center(
      child: PButton.outline(
        label: label,
        icon: LucideIcons.plus,
        size: PButtonSize.sm,
        onPressed: onPressed,
      ),
    ),
  );
}

class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: MelaText.caption.copyWith(
        color: ShadTheme.of(context).colorScheme.destructive,
      ),
    ),
  );
}
