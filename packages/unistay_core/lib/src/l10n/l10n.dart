import 'package:flutter/widgets.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';
export 'l10n_labels.dart';

extension L10nX on BuildContext {
  /// The translated strings for the current locale (`en` or `ar`).
  AppLocalizations get l10n => AppLocalizations.of(this);
}

extension OtherLanguageName on AppLocalizations {
  /// The name, in its own script, of the language a toggle switches to.
  String get otherLanguageName => localeName == 'ar' ? languageToggleEnglish : languageToggleArabic;
}

/// The text to show for [f]: its translation when it has a known [AppFailure.code], else its English message
/// (system messages from Firebase have no code).
String failureText(AppLocalizations l, AppFailure f) => switch (f.code) {
      FailureCodes.listingChanged => l.adminListingChanged,
      FailureCodes.notSignedIn => l.failureNotSignedIn,
      FailureCodes.nameRequired => l.failureNameRequired,
      FailureCodes.googleCancelled => l.failureGoogleCancelled,
      FailureCodes.reauthRequired => l.failureReauthRequired,
      FailureCodes.studentAccountOnly => l.failureStudentAccountOnly,
      FailureCodes.landlordAccountOnly => l.failureLandlordAccountOnly,
      FailureCodes.invalidEmail => l.failureInvalidEmail,
      FailureCodes.userDisabled => l.failureUserDisabled,
      FailureCodes.invalidCredential => l.failureInvalidCredential,
      FailureCodes.emailInUse => l.failureEmailInUse,
      FailureCodes.weakPassword => l.failureWeakPassword,
      FailureCodes.networkFailed => l.failureNetworkFailed,
      FailureCodes.signUpDisabled => l.failureSignUpDisabled,
      FailureCodes.tooManyAttempts => l.failureTooManyAttempts,
      FailureCodes.authFailed => l.failureAuthFailed,
      FailureCodes.somethingWrong => l.failureSomethingWrong,
      FailureCodes.photoType => l.failurePhotoType,
      FailureCodes.photoTooLarge => l.failurePhotoTooLarge,
      FailureCodes.videoType => l.failureVideoType,
      FailureCodes.videoTooLarge => l.failureVideoTooLarge,
      FailureCodes.uploadFailed => l.failureUploadFailed,
      FailureCodes.alreadyReviewed => l.failureAlreadyReviewed,
      FailureCodes.listingUnavailable => l.failureListingUnavailable,
      FailureCodes.listingHidden => l.failureListingHidden,
      FailureCodes.alreadyReported => l.failureAlreadyReported,
      FailureCodes.reportNotSent => l.failureReportNotSent,
      FailureCodes.verifyEmailFirst => l.failureVerifyEmailFirst,
      FailureCodes.pastDate => l.failurePastDate,
      FailureCodes.fullyBooked => l.failureFullyBooked,
      FailureCodes.ownListing => l.failureOwnListing,
      FailureCodes.activeRequest => l.failureActiveRequest,
      FailureCodes.commentRequired => l.failureCommentRequired,
      FailureCodes.reasonRequired => l.failureReasonRequired,
      FailureCodes.notAccepted => l.failureNotAccepted,
      FailureCodes.replyNotAccepted => l.failureReplyNotAccepted,
      FailureCodes.messageAlreadyReported => l.failureMessageAlreadyReported,
      FailureCodes.reviewAlreadyReported => l.failureReviewAlreadyReported,
      FailureCodes.bookingAlreadyReported => l.failureBookingAlreadyReported,
      FailureCodes.assistantBusy => l.failureAssistantBusy,
      FailureCodes.assistantDailyLimit => l.failureAssistantDailyLimit,
      FailureCodes.assistantFailed => l.failureAssistantFailed,
      FailureCodes.verificationRequired => l.failureVerificationRequired,
      FailureCodes.verificationDocuments => l.failureVerificationDocuments,
      FailureCodes.verificationRefused => l.failureVerificationRefused,
      FailureCodes.accountSuspended => l.failureAccountSuspended,
      FailureCodes.rateLimited => l.failureRateLimited,
      _ => f.message,
    };
