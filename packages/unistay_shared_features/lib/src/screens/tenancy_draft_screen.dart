import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../tenancy_text.dart';

/// The tenancy agreement draft of an accepted move-in, in English and Arabic, to read, copy or
/// share. Nothing is stored and nothing is signed here.
class TenancyDraftScreen extends StatefulWidget {
  const TenancyDraftScreen({super.key, required this.booking, required this.me});

  final Booking booking;

  /// The signed-in party of the booking.
  final UserProfile me;

  @override
  State<TenancyDraftScreen> createState() => _TenancyDraftScreenState();
}

class _TenancyDraftScreenState extends State<TenancyDraftScreen> {
  late Future<TenancyTerms> _terms = _load();

  /// The language shown; null for the app's own.
  String? _language;

  Future<TenancyTerms> _load() async {
    final services = context.services;
    final booking = widget.booking;
    // A removed listing gives null, and its parts are left blank; a failed read is an error.
    final listing = await services.properties.getById(booking.propertyId);
    var landlordName = '';
    if (widget.me.id == booking.landlordId) {
      landlordName = widget.me.name;
    } else {
      // The name the server keeps from the landlord's profile; the listing's own stands in.
      try {
        final contact =
            await services.chat.contact(landlordId: booking.landlordId, studentId: booking.studentId);
        landlordName = contact?.landlordName ?? '';
      } catch (_) {}
    }
    return TenancyTerms.from(booking, listing: listing, landlordName: landlordName);
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showToast(context, context.l10n.tenancyCopied);
  }

  /// Opens the system share sheet, or copies the text where sharing is not available.
  Future<void> _share(String text) async {
    final title = context.l10n.tenancyTitle;
    try {
      await SharePlus.instance.share(ShareParams(text: text, title: title));
    } catch (_) {
      if (mounted) await _copy(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final language = _language ?? (l.localeName.startsWith('ar') ? 'ar' : 'en');
    final words = lookupAppLocalizations(Locale(language));
    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(title: l.tenancyTitle),
      body: FutureBuilder<TenancyTerms>(
        future: _terms,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return LoadingState(label: l.commonLoadingDots);
          }
          final terms = snapshot.data;
          if (terms == null) {
            return PageState(
              child: ErrorState(
                title: l.tenancyLoadFailed,
                retryLabel: l.commonRetry,
                onRetry: () => setState(() {
                  _terms = _load();
                }),
              ),
            );
          }
          final text = tenancyDocument(words, terms);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l.tenancyIntro, style: TextStyle(fontSize: 14, color: p.textSecondary)),
              const SizedBox(height: 12),
              SegmentedTabs<String>(
                value: language,
                options: const ['en', 'ar'],
                // Each language is named in its own script.
                labelOf: (code) => code == 'ar' ? l.languageToggleArabic : l.languageToggleEnglish,
                onChanged: (code) => setState(() => _language = code),
                height: 34,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SmallButton(
                    label: l.tenancyCopy,
                    onPressed: () => _copy(text),
                    background: AppColors.primary,
                    foreground: Colors.white,
                  ),
                  SmallButton(
                    label: l.commonShare,
                    onPressed: () => _share(text),
                    background: p.chip,
                    foreground: p.textPrimary,
                  ),
                ],
              ),
              for (final (i, page) in tenancyPages(words, terms).indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SurfaceCard(
                    key: ValueKey('tenancy-page-$i'),
                    shadow: false,
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: Directionality(
                        textDirection: language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                        child: Text(page, style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
