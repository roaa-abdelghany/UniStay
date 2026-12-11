import 'package:flutter/material.dart';

import 'layout.dart';

/// What every list shows while it is being read. [label] is what screen readers hear (translated).
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: CircularProgressIndicator(semanticsLabel: label),
        ),
      );
}

/// What every list shows when it could not be read, in place of saying that it is empty. Both texts
/// are translated; without [onRetry] there is no button.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.title, this.retryLabel, this.onRetry, this.boxed = true});

  final String title;
  final String? retryLabel;
  final VoidCallback? onRetry;
  final bool boxed;

  @override
  Widget build(BuildContext context) => StatePanel(
        icon: Icons.cloud_off_outlined,
        title: title,
        actionLabel: onRetry == null ? null : retryLabel,
        onAction: onRetry,
        boxed: boxed,
      );
}

/// A state that stands for a whole page: centred, and scrolling where large text does not fit.
class PageState extends StatelessWidget {
  const PageState({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: (box.maxHeight - 32).clamp(0, double.infinity).toDouble()),
            child: Center(child: child),
          ),
        ),
      );
}
