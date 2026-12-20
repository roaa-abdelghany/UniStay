import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:url_launcher/url_launcher.dart';

/// Call and WhatsApp buttons for a phone number the viewer may read. WhatsApp is left out when the
/// number cannot have one (a landline); both are left out for an empty number.
class PhoneButtons extends StatelessWidget {
  const PhoneButtons({super.key, required this.phone, required this.message, this.launch = _launchExternally});

  final String phone;

  /// Typed into the WhatsApp chat for the sender to send.
  final String message;

  /// Opens a link in the app that handles it; false when none could. Tests replace it.
  final Future<bool> Function(Uri uri) launch;

  static Future<bool> _launchExternally(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<void> _call(BuildContext context) async {
    final l = context.l10n;
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return showToast(context, l.detailNoPhone, ToastType.info);
    final ok = await launch(Uri(scheme: 'tel', path: digits)).catchError((_) => false);
    if (!ok && context.mounted) showToast(context, l.detailCallNumber(phone), ToastType.info);
  }

  Future<void> _whatsApp(BuildContext context) async {
    final l = context.l10n;
    final uri = whatsAppUri(phone, message: message);
    if (uri == null) return showToast(context, l.detailNoPhone, ToastType.info);
    final ok = await launch(uri).catchError((_) => false);
    if (!ok && context.mounted) showToast(context, l.contactWhatsAppFailed, ToastType.error);
  }

  @override
  Widget build(BuildContext context) {
    if (phone.trim().isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          key: const Key('phone-call'),
          onPressed: () => _call(context),
          icon: const Icon(Icons.call_outlined, size: 18),
          label: Text(l.contactCall),
          style: OutlinedButton.styleFrom(foregroundColor: p.primaryText, minimumSize: const Size(48, 48)),
        ),
        if (whatsAppNumber(phone) != null)
          OutlinedButton.icon(
            key: const Key('phone-whatsapp'),
            onPressed: () => _whatsApp(context),
            icon: const Icon(Icons.perm_phone_msg_outlined, size: 18),
            label: Text(l.contactWhatsApp),
            style: OutlinedButton.styleFrom(foregroundColor: p.primaryText, minimumSize: const Size(48, 48)),
          ),
      ],
    );
  }
}
