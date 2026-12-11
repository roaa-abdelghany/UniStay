import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';
import 'package:url_launcher/url_launcher.dart';

/// The ways to reach a listing's landlord: chat at once, and email and a phone call once the
/// landlord has accepted a visit or move-in request.
class ContactChoices extends StatefulWidget {
  const ContactChoices({
    super.key,
    required this.property,
    required this.phone,
    required this.phoneKnown,
    required this.onChat,
    required this.onCall,
  });

  final Property property;

  /// The listing's number while this account may read it ('' when none was added), else null.
  final String? phone;

  /// False while it is still being found out whether the number may be read.
  final bool phoneKnown;

  final VoidCallback onChat;
  final ValueChanged<String> onCall;

  @override
  State<ContactChoices> createState() => _ContactChoicesState();
}

class _ContactChoicesState extends State<ContactChoices> {
  bool _asking = false;

  void _tellLocked() => showToast(context, context.l10n.contactLocked, ToastType.info);

  Future<void> _email(LandlordContactRepository contacts) async {
    if (_asking) return;
    setState(() => _asking = true);
    String? address;
    var failed = false;
    try {
      address = await contacts.email(widget.property.id);
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() => _asking = false);
    final l = context.l10n;
    if (failed) return showToast(context, l.contactEmailFailed, ToastType.error);
    if (address == null) return _tellLocked();
    if (address.isEmpty) return showToast(context, l.contactNoEmail, ToastType.info);
    final uri = Uri(
        scheme: 'mailto', path: address, query: 'subject=${Uri.encodeComponent(widget.property.title)}');
    final opened = await launchUrl(uri).catchError((_) => false);
    if (opened || !mounted) return;
    // No mail app took it: the address is there to be pasted.
    await Clipboard.setData(ClipboardData(text: address));
    if (mounted) showToast(context, context.l10n.contactEmailCopied(address), ToastType.info);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final name = widget.property.landlordName;
    final phone = widget.phone;
    final locked = phone == null;
    final contacts = context.services.landlordContact;
    final choices = [
      _Choice(
        key: const Key('contact-chat'),
        icon: Icons.chat_bubble_outline_rounded,
        label: l.contactChat,
        tooltip: l.contactChatLandlord(name),
        onTap: widget.onChat,
      ),
      if (contacts != null)
        _Choice(
          key: const Key('contact-email'),
          icon: locked ? Icons.lock_outline_rounded : Icons.mail_outline_rounded,
          label: l.contactEmail,
          tooltip: locked ? l.contactLocked : l.contactEmailLandlord(name),
          locked: locked,
          busy: _asking,
          // Asked of the server even when locked: a listing may have a stay and no phone number.
          onTap: () => _email(contacts),
        ),
      _Choice(
        key: const Key('contact-call'),
        icon: locked ? Icons.phone_locked_outlined : Icons.call_outlined,
        label: l.contactCall,
        tooltip: locked ? l.contactLocked : l.detailCallLandlord(name),
        locked: locked,
        onTap: locked ? _tellLocked : () => widget.onCall(phone),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, choice) in choices.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: choice),
              ],
            ],
          ),
        ),
        if (locked && widget.phoneKnown) ...[
          const SizedBox(height: 8),
          Text(l.detailPhoneAfterVisit,
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.textSecondary)),
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.locked = false,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;
  final bool locked;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = locked ? p.textSecondary : p.primaryText;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: locked ? p.surface : p.primarySoft,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.borderStrong)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (busy)
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    else
                      Icon(icon, size: 20, color: color),
                    const SizedBox(height: 4),
                    Text(label,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
