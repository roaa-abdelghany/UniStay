// The text of a tenancy agreement draft, in either language. It is made on the device from the
// booking and its listing, and stored nowhere.
import 'dart:ui' show TextDirection;

import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// What stands where something is to be filled in by hand.
const tenancyBlank = '__________';

/// The three pages of the draft in the language of [l]: the agreement, the move-in condition
/// checklist and the deposit receipt. Each begins by saying that it is a draft to be checked by a
/// lawyer.
List<String> tenancyPages(AppLocalizations l, TenancyTerms terms) {
  // What people typed keeps its own direction inside the draft's sentences.
  final direction = l.localeName == 'ar' ? TextDirection.rtl : TextDirection.ltr;
  String written(String value) => isolateUserText(value.trim(), direction);
  String known(String value) => value.trim().isEmpty ? tenancyBlank : written(value);
  String date(String iso) => iso.isEmpty ? tenancyBlank : isoDateText(l, iso);

  final student = known(terms.studentName);
  final landlord = known(terms.landlordName);
  final title = known(terms.listingTitle);
  final rent = terms.monthlyRent > 0 ? formatEgp(terms.monthlyRent) : tenancyBlank;
  final deposit = terms.deposit == null ? tenancyBlank : formatEgp(terms.deposit!);
  final property = [
    l.tenancyListingLine(title),
    l.tenancyAddressLine(known(terms.address)),
  ];
  final parties = [
    l.tenancyLandlordLine(landlord),
    l.tenancyIdLine(tenancyBlank),
    l.tenancyStudentLine(student),
    l.tenancyIdLine(tenancyBlank),
  ];
  final signatures = [
    l.tenancyDateLine(tenancyBlank),
    l.tenancySignaturesLine(tenancyBlank),
  ];

  String page(String heading, List<List<String>> blocks) => [
        l.tenancyDraftNotice,
        heading,
        for (final block in blocks)
          if (block.isNotEmpty) block.join('\n'),
      ].join('\n\n');

  return [
    page(l.tenancyAgreementHeading, [
      parties,
      [
        ...property,
        if (terms.type != null) l.tenancyUnitLine(terms.type!.localized(l)),
      ],
      [
        l.tenancyRentLine(rent),
        l.tenancyDepositLine(deposit),
        if (terms.additionalCosts.trim().isNotEmpty) l.tenancyCostsLine(written(terms.additionalCosts)),
        l.tenancyTermLine(terms.months, date(terms.startDate), date(terms.endDate)),
      ],
      [
        l.tenancyClausePayment(tenancyBlank),
        l.tenancyClauseDeposit(tenancyBlank),
        l.tenancyClauseUse,
        l.tenancyClauseRepairs,
        l.tenancyClauseEnd(tenancyBlank),
      ],
      if (terms.rules.isNotEmpty) [l.tenancyRulesHeading, for (final rule in terms.rules) '- ${written(rule)}'],
      signatures,
    ]),
    page(l.tenancyChecklistHeading, [
      property,
      [l.tenancyChecklistNote],
      [
        for (final item in [
          l.tenancyCheckDoors,
          l.tenancyCheckWalls,
          l.tenancyCheckWindows,
          l.tenancyCheckElectricity,
          l.tenancyCheckWater,
          l.tenancyCheckGas,
          l.tenancyCheckAppliances,
          l.tenancyCheckFurniture,
          l.tenancyCheckInternet,
          l.tenancyCheckOther,
        ])
          l.tenancyCheckLine(item, tenancyBlank),
      ],
      signatures,
    ]),
    // What was received is filled in by hand: the app does not know that anything was paid.
    page(l.tenancyReceiptHeading, [
      [l.tenancyReceiptBody(landlord, student, tenancyBlank, title, deposit)],
      [
        l.tenancyReceiptMethodLine(tenancyBlank),
        l.tenancyDateLine(tenancyBlank),
        l.tenancyReceiptSignatureLine(tenancyBlank),
      ],
    ]),
  ];
}

/// The whole draft as one text, to copy or share.
String tenancyDocument(AppLocalizations l, TenancyTerms terms) =>
    tenancyPages(l, terms).join('\n\n------------------------------\n\n');
