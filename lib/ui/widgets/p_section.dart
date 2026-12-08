import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../tokens.dart';

/// The heading above a section of a screen.
class PSectionHeader extends StatelessWidget {
  const PSectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style: MelaText.title.copyWith(
          color: ShadTheme.of(context).colorScheme.foreground,
        ),
      ),
    );
    final action = trailing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MelaSpace.s4,
        MelaSpace.s4,
        MelaSpace.s4,
        MelaSpace.s1,
      ),
      child: action == null
          ? heading
          : Row(
              children: [
                Expanded(child: heading),
                action,
              ],
            ),
    );
  }
}
