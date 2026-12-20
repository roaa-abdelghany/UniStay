import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:url_launcher/url_launcher.dart';

import '../shell/app_root.dart';
import 'support_screens.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  Future<void> _email(BuildContext context) async {
    final l = context.l10n;
    final uri = Uri(
      scheme: 'mailto',
      path: supportEmail,
      query: 'subject=${Uri.encodeComponent(l.helpMailSubject)}',
    );
    final opened = await launchUrl(uri).catchError((_) => false);
    if (context.mounted && !opened) {
      showToast(context, l.helpEmailUs(supportEmail), ToastType.info);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final support = context.services.support;
    final faqs = [
      (l.helpFaq1Question, l.helpFaq1Answer),
      (l.helpFaq2Question, l.helpFaq2Answer),
      (l.helpFaq3Question, l.helpFaq3Answer),
    ];
    return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(title: l.helpTitle),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (support != null) ...[
            SupportHub(support: support, onEmail: () => _email(context)),
            const SizedBox(height: 20),
            Text(l.supportQuestions,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.textPrimary)),
            const SizedBox(height: 8),
          ],
          for (final (q, a) in faqs) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  const SizedBox(height: 6),
                  Text(a, style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (support == null)
            PrimaryButton(
              label: l.helpContactSupport,
              icon: Icons.mail_outline_rounded,
              fontSize: 14,
              onPressed: () => _email(context),
            ),
        ],
      ),
    );
  }
}
