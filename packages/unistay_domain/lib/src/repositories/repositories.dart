import 'dart:typed_data';

import '../enums.dart';
import '../models/admin.dart';
import '../models/app_notification.dart';
import '../models/assistant.dart';
import '../models/blocked_user.dart';
import '../models/booking.dart';
import '../models/chat_contact.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/daily_stats.dart';
import '../models/email_code.dart';
import '../models/filter_state.dart';
import '../models/inspection.dart';
import '../models/property.dart';
import '../models/property_query_page.dart';
import '../models/reply_time.dart';
import '../models/report.dart';
import '../models/review.dart';
import '../models/student_card.dart';
import '../models/user_profile.dart';
import '../page_sizes.dart';

/// Thrown by repositories with a user-facing message.
///
/// [message] is the English text. [code] names the failure (see [FailureCodes]) so the UI can show the
/// translation; without a code, or for a code the UI does not know, the message is shown.
class AppFailure implements Exception {
  const AppFailure(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Codes of the fixed [AppFailure] messages. The UI maps each one to a translated text.
abstract final class FailureCodes {
  static const notSignedIn = 'notSignedIn';
  static const nameRequired = 'nameRequired';
  static const googleCancelled = 'googleCancelled';
  static const reauthRequired = 'reauthRequired';
  static const studentAccountOnly = 'studentAccountOnly';
  static const landlordAccountOnly = 'landlordAccountOnly';
  static const invalidEmail = 'invalidEmail';
  static const userDisabled = 'userDisabled';
  static const invalidCredential = 'invalidCredential';
  static const emailInUse = 'emailInUse';
  static const weakPassword = 'weakPassword';
  static const networkFailed = 'networkFailed';
  static const signUpDisabled = 'signUpDisabled';
  static const tooManyAttempts = 'tooManyAttempts';
  static const authFailed = 'authFailed';
  static const somethingWrong = 'somethingWrong';
  static const photoType = 'photoType';
  static const photoTooLarge = 'photoTooLarge';
  static const videoType = 'videoType';
  static const videoTooLarge = 'videoTooLarge';
  static const uploadFailed = 'uploadFailed';
  static const alreadyReviewed = 'alreadyReviewed';
  static const listingUnavailable = 'listingUnavailable';
  static const listingHidden = 'listingHidden';
  static const alreadyReported = 'alreadyReported';
  static const reportNotSent = 'reportNotSent';
  static const verifyEmailFirst = 'verifyEmailFirst';
  static const pastDate = 'pastDate';
  static const fullyBooked = 'fullyBooked';
  static const ownListing = 'ownListing';
  static const activeRequest = 'activeRequest';
  static const commentRequired = 'commentRequired';
  static const reasonRequired = 'reasonRequired';
  static const notAccepted = 'notAccepted';
  static const messageAlreadyReported = 'messageAlreadyReported';
  static const reviewAlreadyReported = 'reviewAlreadyReported';
  static const bookingAlreadyReported = 'bookingAlreadyReported';
  static const replyNotAccepted = 'replyNotAccepted';
  static const assistantBusy = 'assistantBusy';
  static const assistantDailyLimit = 'assistantDailyLimit';
  static const assistantFailed = 'assistantFailed';
  static const verificationRequired = 'verificationRequired';
  static const verificationDocuments = 'verificationDocuments';
  static const verificationRefused = 'verificationRefused';
  static const listingChanged = 'listingChanged';
  static const accountSuspended = 'accountSuspended';
  static const rateLimited = 'rateLimited';
}

abstract interface class AuthRepository {
  /// Emits the signed-in user id, or `null` when signed out.
  Stream<String?> authStateChanges();

  String? get currentUserId;

  /// Email of the signed-in account, or `null`.
  String? get currentEmail;

  /// Whether changes made on this device have not reached the server and would be lost by signing
  /// out. Waits a few seconds for those on the way.
  Future<bool> hasUnsentChanges();

  /// Verified flag from the last loaded token; call [reloadEmailVerification] after the user clicks the link.
  bool get isEmailVerified;

  /// Sends the verification email to the signed-in account.
  Future<void> sendEmailVerification();

  /// Reloads the account and refreshes the ID token. Returns whether the email is now verified.
  Future<bool> reloadEmailVerification();

  /// [language] (`en` or `ar`) is saved on the new profile, and [budget], a student's monthly one
  /// ([UserProfile.noBudget] when none was given).
  Future<UserProfile> signUp({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    required String university,
    String language = 'en',
    int budget = UserProfile.noBudget,
  });

  /// Signs in. When [role] is given, an account of another role is rejected;
  /// when it is null (the combined app), any role is accepted.
  Future<UserProfile> signIn({
    required String email,
    required String password,
    UserRole? role,
  });

  /// Signs in with Google. [role], [university], [language] and [budget] are used when the
  /// account is new. [budget] is asked for after [confirmNewAccount]; without it, and when it
  /// answers null, a new account has none. With [enforceRole], an existing account of another role is
  /// rejected.
  ///
  /// [confirmNewAccount] asks the user to agree to a new account (and its terms)
  /// before its profile is written. It is given the role the account will have: the
  /// stored one, or [role] with [enforceRole]; null when the user is to choose it,
  /// and the answer then replaces [role]. When it answers null, the user is signed
  /// out and nothing is created ([FailureCodes.googleCancelled]). It is not asked
  /// for an account that has a profile, nor for one whose role is refused. Callers
  /// leave it out only when the terms were accepted already (sign up).
  Future<UserProfile> signInWithGoogle({
    required UserRole role,
    required String university,
    bool enforceRole = true,
    String language = 'en',
    Future<UserRole?> Function(UserRole? role)? confirmNewAccount,
    int? Function()? budget,
  });

  Future<void> changePassword(String newPassword);

  /// Sends a reset email. Does not reveal whether the account exists.
  Future<void> sendPasswordReset(String email);

  /// Admin sign-in. Unlike [signIn], it never creates a profile document.
  Future<void> signInWithoutProfile({
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<void> deleteAccount();
}

abstract interface class UserRepository {
  Stream<UserProfile?> watchProfile(String uid);
  Future<void> saveProfile(UserProfile profile);

  /// Adds or removes [propertyId] from the user's favorites and keeps the listing's count in step.
  Future<void> setFavorite(String uid, String propertyId, bool favorite);

  /// Writes only the history lists that are provided.
  Future<void> saveHistory(
    String uid, {
    List<String>? recentlyViewed,
    List<String>? recentSearches,
  });

  /// Writes only the `language` field of the profile.
  Future<void> saveLanguage(String uid, String code);

  /// Re-saves each of [favorites] that has no favorite marker for [uid] (saved before the email was
  /// verified), so the listing's count includes it. Best-effort per listing.
  Future<void> repairFavorites(String uid, List<String> favorites);

  /// The card of a student, or null when there is none or the caller may not see it. The student,
  /// administrators and a landlord the student has contacted may, unless one of the two has blocked
  /// the other.
  Future<StudentCard?> studentCard(String studentId);

  /// The account's suspension, or null while it has none. The account itself and administrators
  /// may read it.
  Stream<Suspension?> watchSuspension(String uid);

  /// How long a landlord typically takes to reply, as the server worked it out; null while there is
  /// too little to say. Every signed-in account may read it.
  Future<ReplyTime?> replyTime(String landlordId);

  /// What currently keeps the signed-in account [uid] from writing, or null when nothing does that
  /// it can see. Read from the server; only the account itself may ask. A block by another person is
  /// not a restriction and is never told.
  Future<AccountRestriction?> restriction(String uid);
}

/// A part of the wider set recommendations are drawn from (see `PropertyRepository.candidates`).
enum CandidateSlice {
  /// Listed for the university, within the budget, dearest first.
  nearBudget,

  /// Listed for the university, within the budget, cheapest first.
  cheaper,

  /// Within the budget, listed for any university, dearest first.
  elsewhere,
}

/// Why the server refuses an account's own writes.
enum AccountRestriction {
  /// An administrator suspended the account.
  suspended,

  /// The account made too many writes in a short time and waits.
  rateLimited,
}

abstract interface class PropertyRepository {
  /// Listings of one landlord (at most 100).
  Stream<List<Property>> watchByLandlord(String landlordId);

  /// Every listing of one landlord, however many, for figures that must be exact. Read from the
  /// server: it throws rather than answer with a part of them.
  Future<List<Property>> allByLandlord(String landlordId);

  /// The daily figures of one listing from [fromDay] (`yyyyMMdd`) on, oldest first; days on which
  /// nothing was recorded are missing. Only the listing's owner ([landlordId]) and administrators
  /// may read them. Read from the server: it throws rather than answer with a part of them.
  Future<List<DailyStats>> dailyStats(
    String propertyId, {
    required String landlordId,
    required String fromDay,
  });

  /// Fetches one listing, or `null` when it no longer exists.
  Future<Property?> getById(String id);

  /// Live updates of one listing; emits `null` once it is deleted.
  Stream<Property?> watchById(String id);

  /// One page of search results. Server query from `planQuery`, then `queryProperties` on the client.
  /// A search measured from a chosen campus (`planAround`) reads the listings around it instead.
  /// Pass the previous page's [PropertyPage.cursor] to continue.
  Future<PropertyPage> search(
    FilterState filters,
    String text, {
    Object? cursor,
    int limit = 20,
  });

  /// Admin moderation: one page of every listing, featured first, then newest. Unlike [search] it
  /// filters nothing out, so what an owner writes into a listing cannot hide it from moderators.
  /// Pass the previous page's [PropertyPage.cursor] to continue.
  Future<PropertyPage> moderationPage({Object? cursor, int limit = 20});

  /// Featured listings, newest first.
  Future<List<Property>> featured({int limit = 10});

  /// Listings nearest to [university]'s campus, measured from it whichever university they are
  /// listed for. When null, those nearest to their own campuses.
  Future<List<Property>> nearest({String? university, int limit = 10});

  /// More listings to recommend from than the pages a student loads, one [slice] at a time. Bounded,
  /// 30 at most. Without a [budget] only [CandidateSlice.nearBudget] has any: the newest listed for
  /// [university].
  Future<List<Property>> candidates({
    required String university,
    required int budget,
    CandidateSlice slice = CandidateSlice.nearBudget,
  });

  /// Listings to compare [listing]'s rent with: others of its type in its area and, only when those
  /// are too few for a guide, for its university. Bounded, and remembered while the app runs;
  /// [PriceGuide.of] picks which count.
  Future<List<Property>> comparable(Property listing);

  /// Listings for the given ids, in the same order. Missing ones are skipped; reads in chunks of 30.
  Future<List<Property>> byIds(List<String> ids);

  /// Creates or replaces a listing. Returns its id. With [keepBeds], an existing listing keeps its
  /// stored free beds and availability, which the server changes when a move-in is accepted.
  /// [Property.landlordPhone] is stored privately, in the same write (see [saveContactPhone]).
  Future<String> save(Property property, {bool keepBeds = false});

  /// Deletes the listing and, best-effort, its uploaded photos. Its owner is refused once it has
  /// reviews (see [Property.ownerMayDelete]).
  Future<void> delete(Property property);

  /// Pauses the listing (students no longer see it) or resumes it: the owner's pause
  /// ([Property.pausedByOwner]), never the server's pause for being over the plan.
  Future<void> setPaused(String propertyId, bool paused);

  /// Marks the listing's availability; [availableBeds], when given, replaces its count of free beds.
  /// [availableFrom], when given, sets the day beds are free from (its result null clears it).
  Future<void> setAvailability(
    String propertyId,
    AvailabilityStatus status, {
    int? availableBeds,
    String? Function()? availableFrom,
  });

  /// Counts one view by [uid] (at most once per listing and user).
  Future<void> incrementViews(String propertyId, String uid);

  /// Copies the landlord's name and avatar onto all of their listings, and stores their phone
  /// number privately for each. Every listing is tried; the titles of those that could not be
  /// updated are returned (empty when all were). Throws when the listings cannot be read.
  Future<List<String>> updateLandlordContact(UserProfile landlord);

  /// The phone number of a listing's owner: '' when none is stored, and null when the caller may
  /// not read it. The owner and administrators may, and a student with an accepted visit or stay at
  /// the listing.
  Future<String?> contactPhone(String propertyId);

  /// [contactPhone] for a student, following their stays at the listing: null until they have one.
  Stream<String?> watchContactPhone(String propertyId, String studentId);

  /// Stores the phone number of the caller's listing.
  Future<void> saveContactPhone(String propertyId, String phone);

  /// Admin moderation: pins or unpins a listing.
  Future<void> setFeatured(String propertyId, bool featured);

  /// Uploads a cover photo and returns its download URL.
  Future<String> uploadPhoto({
    required String landlordId,
    required List<int> bytes,
    required String fileName,
  });

  /// Writes the sample listings from the prototype, owned by [owner].
  Future<void> seedSampleListings(UserProfile owner);
}

abstract interface class ReviewRepository {
  /// The newest [limit] reviews of a listing, newest first.
  Stream<List<Review>> watchForProperty(
    String propertyId, {
    required int limit,
  });

  /// How many reviews of a listing give each number of stars, 1 to 5, counted by the server.
  Future<Map<int, int>> starCounts(String propertyId);

  /// Every review of the listings in [propertyIds], however many. Read from the server: it throws
  /// rather than answer with a part of them.
  Future<List<Review>> allForProperties(List<String> propertyIds);

  /// Latest reviews across all listings (admin moderation).
  Stream<List<Review>> watchRecent({int limit = 100});

  /// The review stored under [reviewId], or null when there is none.
  Future<Review?> find(String reviewId);

  /// Whether [userId] has an accepted visit or stay at the listing that has begun, which the
  /// security rules ask for before a review.
  Future<bool> canReview(String propertyId, String userId);

  /// Adds the review and updates the property's average rating atomically.
  Future<void> add(Review review);

  /// Removes the review and recomputes the property's average rating. Returns `false` when the
  /// review was already removed, or replaced by a newer one under the same id (nothing changed).
  Future<bool> delete(Review review);
}

abstract interface class BookingRepository {
  /// The student's newest [limit] requests, newest first.
  Stream<List<Booking>> watchForStudent(String studentId, {required int limit});

  /// The newest [limit] requests for the landlord's listings, newest first.
  Stream<List<Booking>> watchForLandlord(
    String landlordId, {
    required int limit,
  });

  /// The newest [limit] requests still waiting for the landlord's answer, newest first.
  Stream<List<Booking>> watchPendingForLandlord(
    String landlordId, {
    required int limit,
  });

  /// The landlord's accepted requests dated [fromDay] (`yyyy-MM-dd`) or later, soonest first, at
  /// most [limit]: what is coming up, however long ago it was asked for.
  Stream<List<Booking>> watchAcceptedAheadForLandlord(
    String landlordId, {
    required String fromDay,
    required int limit,
  });

  /// Every request for the landlord's listings (for one of them with [propertyId]), however many,
  /// in no particular order. Read from the server: it throws rather than answer with a part of them.
  Future<List<Booking>> allForLandlord(String landlordId, {String? propertyId});

  /// Creates the booking and returns its new id.
  Future<String> create(Booking booking);

  /// Live updates of one request of the signed-in student or landlord; emits `null` when there is
  /// none under [bookingId] that the caller may read.
  Stream<Booking?> watchById(String bookingId);

  /// Requests between one student and one landlord that are still pending.
  Future<List<Booking>> pendingBetween(String studentId, String landlordId);

  /// [updatedBy] is the uid of the user making the change.
  Future<void> updateStatus(
    String bookingId,
    BookingStatus status, {
    required String updatedBy,
    String? date,
    String? timeSlot,
    String? rejectReason,
    String? rejectNote,
  });
}

abstract interface class ChatRepository {
  /// The user's newest [limit] conversations, the one last written in first. The server keeps them
  /// from the messages, so a change shows a little after the message does.
  Stream<List<Conversation>> watchConversations(
    String uid, {
    required int limit,
  });

  /// The newest [limit] messages of one of the user's conversations, oldest first. A message the
  /// server has not confirmed yet is marked [ChatMessage.pending], and the stream delivers again
  /// when that changes.
  Stream<List<ChatMessage>> watchThread(
    String uid,
    String threadId, {
    required int limit,
  });

  /// Up to [limit] messages to the user that are still unread.
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit});

  /// The record that the student has made contact with the landlord, or null when there is none.
  /// The caller must be one of the two.
  Future<ChatContact?> contact({
    required String landlordId,
    required String studentId,
  });

  /// Stores [message] under its id, or under a new one when the id is empty. Completes when the
  /// server has accepted it, which offline is not until the connection is back.
  Future<void> send(ChatMessage message);
  Future<void> markThreadRead(String threadId, String uid);

  /// Admin moderation: removes a message.
  Future<void> deleteMessage(String messageId);

  /// The people the user blocked.
  Stream<List<BlockedUser>> watchBlocked(String uid);
  Future<void> block(String uid, BlockedUser other);
  Future<void> unblock(String uid, String otherId);
}

abstract interface class NotificationRepository {
  /// The newest [limit] inbox entries, newest first. Entries are written by Cloud Functions only,
  /// and the server removes one 90 days after it was written.
  Stream<List<AppNotification>> watch(String uid, {required int limit});
  Future<void> markRead(String uid, String notificationId);
  Future<void> markAllRead(String uid);

  /// Removes one entry.
  Future<void> delete(String uid, String notificationId);

  /// Removes every entry created before [millis] (exclusive), however many there are. Newer entries stay.
  Future<void> deleteAllBefore(String uid, int millis);
}

/// Push tokens of a user's devices (`users/{uid}/devices/{token}`).
abstract interface class DeviceRepository {
  Future<void> register(String uid, String token, String platform);
  Future<void> unregister(String uid, String token);
}

/// Reports of four kinds: on listings, chat messages, reviews and booking requests. The open ones of a kind are read
/// apart from the others, newest first: asking for a higher [limit] reaches every one of them. Of
/// the closed ones only the newest are read.
abstract interface class ReportRepository {
  Future<void> submit(Report report);

  /// Open listing reports (at most [limit]), newest first.
  Stream<List<Report>> watchOpen({int limit = PageSizes.reports});

  /// The newest [limit] resolved listing reports.
  Stream<List<Report>> watchResolved({int limit = PageSizes.resolvedReports});
  Future<void> resolve(String reportId);

  /// Files a report about one received chat message.
  Future<void> submitMessage(MessageReport report);

  /// Open message reports (at most [limit]), newest first.
  Stream<List<MessageReport>> watchOpenMessages({
    int limit = PageSizes.reports,
  });

  /// The newest [limit] message reports that were resolved or dismissed.
  Stream<List<MessageReport>> watchClosedMessages({
    int limit = PageSizes.resolvedReports,
  });

  /// Marks a message report resolved (the admin deleted the message).
  Future<void> resolveMessage(String reportId);

  /// Marks a message report dismissed (the admin kept the message).
  Future<void> dismissMessage(String reportId);

  /// Files a report about a review.
  Future<void> submitReview(ReviewReport report);

  /// Open review reports (at most [limit]), newest first.
  Stream<List<ReviewReport>> watchOpenReviews({int limit = PageSizes.reports});

  /// The newest [limit] resolved review reports.
  Stream<List<ReviewReport>> watchResolvedReviews({
    int limit = PageSizes.resolvedReports,
  });

  /// Marks a review report resolved, whether the review was deleted or kept. One that the server has
  /// already removed with its review needs nothing.
  Future<void> resolveReview(String reportId);

  /// Files a report about a booking or visit request.
  Future<void> submitBooking(BookingReport report);

  /// Open request reports (at most [limit]), newest first.
  Stream<List<BookingReport>> watchOpenBookings({
    int limit = PageSizes.reports,
  });

  /// The newest [limit] request reports that were resolved or dismissed.
  Stream<List<BookingReport>> watchClosedBookings({
    int limit = PageSizes.resolvedReports,
  });

  /// Marks a request report resolved (the admin removed the request, or it is gone).
  Future<void> resolveBooking(String reportId);

  /// Marks a request report dismissed (the admin kept the request).
  Future<void> dismissBooking(String reportId);
}

/// Account verification: the account's record and documents, and the switch that makes approval
/// necessary.
abstract interface class VerificationRepository {
  /// The account's record, or null while it has none.
  Stream<Verification?> watch(String userId);

  /// [watch], once.
  Future<Verification?> find(String userId);

  /// Whether an administrator has switched enforcement on: publishing a listing, booking,
  /// messaging and reviewing then need an approved record.
  Stream<bool> watchEnforced();

  /// [watchEnforced], once.
  Future<bool> isEnforced();

  /// Stores one image in the caller's private folder and returns its path. [fileName] must be new:
  /// a document is never replaced.
  Future<String> uploadDocument({
    required String userId,
    required String fileName,
    required List<int> bytes,
  });

  /// Creates or replaces the caller's pending record (see [VerificationStatus.canSubmit]).
  Future<void> submit(Verification verification);

  /// The bytes of one document, for administrators. Null when there is no such file.
  Future<Uint8List?> documentBytes(String path);
}

/// Dashboard numbers for the admin app.
class AdminCounts {
  const AdminCounts({
    required this.users,
    required this.properties,
    required this.bookings,
    required this.reviews,
    required this.openReports,
  });

  final int users;
  final int properties;
  final int bookings;
  final int reviews;
  final int openReports;
}

/// The six-digit code that verifies the signed-in account's email address, made and checked by the
/// UniStay server. A server that cannot be reached throws an [AppFailure] coded
/// [FailureCodes.networkFailed]; any other failure one coded [FailureCodes.somethingWrong].
abstract interface class EmailCodeRepository {
  /// Asks for a code by email in [language] (`en` or `ar`). Without [fresh], a code that still
  /// works is kept and nothing is sent.
  Future<EmailCodeSend> send({required String language, bool fresh = false});

  /// Checks [code], six digits 0 to 9.
  Future<EmailCodeCheck> confirm(String code);
}

/// The in-app assistant, answered by the UniStay server.
abstract interface class AssistantRepository {
  /// Sends one message. [language] is `en` or `ar`.
  Future<AssistantReply> ask(String message, {required String language});
}

abstract interface class AdminRepository {
  Future<bool> isAdmin(String uid);
  Future<AdminOverviewStats> overviewStats();
  Future<AdminCounts> counts();
  Future<AdminBreakdown> breakdown();

  /// Up to [limit] accounts with their verification and suspension records, by name.
  Future<List<AdminUser>> users({int limit = 500, String query = ''});

  /// The names of the accounts in [ids], by id; an account without a profile has none.
  Future<Map<String, String>> names(Iterable<String> ids);

  /// What one account owns and what has been reported about it.
  Future<UserActivity> activityFor(AdminUser user);

  /// One account with its verification and suspension records; null when it has no profile.
  Future<AdminUser?> user(String userId);

  /// The first [limit] verification records of one [status], or of every status when it is null.
  /// Pending ones come oldest submission first (the order the queue is worked in), the others newest
  /// first. Asking for a higher [limit] reaches every record.
  Stream<List<Verification>> watchVerifications({
    VerificationStatus? status,
    int limit = PageSizes.verifications,
  });

  /// The exact number of verification records of each status.
  Future<Map<VerificationStatus, int>> verificationCounts();

  /// The accounts sharing [userId]'s phone number or a submitted document, or null when none does.
  Stream<VerificationFlags?> watchVerificationFlags(String userId);

  /// Records the decision and logs it, in one write. A note is expected for decisions that take
  /// something away (see [VerificationStatus.needsNote]).
  Future<void> setVerification(
    Verification verification, {
    required String adminId,
  });

  /// Switches the verification requirement on or off for everyone, logged.
  Future<void> setVerificationEnforced(
    bool enforced, {
    required String adminId,
  });

  /// Suspends an account (it can no longer publish, book, review, message or report), logged.
  Future<void> suspend(
    String userId, {
    required String reason,
    required String adminId,
    String summary = '',
  });

  /// Lifts a suspension, logged.
  Future<void> restore(
    String userId, {
    required String adminId,
    String summary = '',
  });

  /// The newest [limit] booking and visit requests.
  Future<List<Booking>> bookings({int limit = 200});

  /// Marks [listing] inspected, or removes its mark when [inspection] is null, logged in the same
  /// write. A mark is refused (an [AppFailure] with [FailureCodes.listingChanged]) when the stored
  /// title or place is no longer the one in [listing], and either is refused with
  /// [FailureCodes.listingUnavailable] when the listing is gone. Removing a mark that is not there
  /// does nothing.
  Future<void> setInspection(
    Property listing,
    Inspection? inspection, {
    required String adminId,
  });

  /// Removes an abusive request, logged.
  Future<void> deleteBooking(Booking booking, {required String adminId});

  /// The newest [limit] log entries.
  Stream<List<AdminLogEntry>> watchLog({int limit = 100});

  /// Adds a log entry for an action made through another repository.
  Future<void> log(AdminLogEntry entry);
}
