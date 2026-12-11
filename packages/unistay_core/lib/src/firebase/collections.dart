import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore layout:
///
/// ```
/// users/{uid}                        UserProfile
/// users/{uid}/notifications/{id}     AppNotification (written by Cloud Functions only)
/// users/{uid}/devices/{token}        push token of one device
/// users/{uid}/blocked/{otherUid}     BlockedUser
/// roles/{uid}                        role, written once with the profile
/// studentCards/{uid}                 StudentCard, what a contacted landlord sees (written by Cloud Functions only)
/// properties/{id}                    Property
/// properties/{id}/private/contact    the owner's phone number
/// properties/{id}/favoritedBy/{uid}  marker: this student favorited the listing
/// properties/{id}/viewedBy/{uid}     marker: this user's view was counted
/// properties/{id}/reviewers/{key}    marker: this email address has reviewed the listing
/// properties/{id}/dailyStats/{day}   DailyStats of a Cairo day, yyyyMMdd (written by Cloud Functions only)
/// propertyIds/{id}                   listing id registry (landlordId), never reused
/// reviews/{id}                       Review (propertyId)
/// stays/{propertyId}__{studentId}    accepted visit or stay, from a day (written by Cloud Functions only)
/// bookings/{id}                      Booking (studentId, landlordId)
/// messages/{id}                      ChatMessage (threadId, participants[])
/// contacts/{landlordId}__{studentId} ChatContact (written by Cloud Functions only)
/// reports/{propertyId}__{uid}        Report (admin moderation)
/// messageReports/{messageId}__{uid} MessageReport (admin moderation)
/// reviewReports/{reviewId}__{uid}    ReviewReport (admin moderation; removed with its review)
/// bookingReports/{bookingId}__{uid}  BookingReport (admin moderation)
/// replyTimes/{landlordId}            ReplyTime of a landlord (written by Cloud Functions only), with
///                                    samples/{id}, the waits behind it (no client access)
/// admins/{uid}                       presence = admin (created by hand)
/// verifications/{uid}                Verification (admin decision on an account)
/// suspensions/{uid}                  presence = suspended (admin only)
/// rateLimits/{uid}                   counters and blockedUntil (written by Cloud Functions, owner read)
/// listingRequesters/{propertyId__uid} a student counted in a listing's requestsCount (Cloud Functions only)
/// emailCodes/{uid}                   hashed email verification code (Cloud Functions only)
/// emailCodeLimits/{key}              when codes were sent: per account, address and project (Cloud Functions only)
/// identityKeys/{key}                 fingerprint of a phone number or document, and who has it (Cloud Functions only)
/// verificationFlags/{uid}            VerificationFlags: reused phone or document (written by Cloud Functions, admin read)
/// adminLog/{id}                      AdminLogEntry (write-once)
/// config/verification                {enforced}: approval needed to publish, book, message, review
/// ```
///
/// Verification documents are in Storage, at `verification_docs/{uid}/{file}`.
abstract final class Col {
  static const users = 'users';
  static const notifications = 'notifications';
  static const devices = 'devices';
  static const blocked = 'blocked';
  static const roles = 'roles';
  static const studentCards = 'studentCards';
  static const viewedBy = 'viewedBy';
  static const reviewers = 'reviewers';
  static const dailyStats = 'dailyStats';
  static const properties = 'properties';
  static const private = 'private';
  static const contactDoc = 'contact';
  static const contacts = 'contacts';
  static const favoritedBy = 'favoritedBy';
  static const propertyIds = 'propertyIds';
  static const reviews = 'reviews';
  static const stays = 'stays';
  static const bookings = 'bookings';
  static const messages = 'messages';
  static const conversations = 'conversations';
  static const reports = 'reports';
  static const messageReports = 'messageReports';
  static const reviewReports = 'reviewReports';
  static const bookingReports = 'bookingReports';
  static const replyTimes = 'replyTimes';
  static const admins = 'admins';
  static const verifications = 'verifications';
  static const suspensions = 'suspensions';
  static const rateLimits = 'rateLimits';
  static const identityKeys = 'identityKeys';
  static const listingRequesters = 'listingRequesters';
  static const emailCodes = 'emailCodes';
  static const emailCodeLimits = 'emailCodeLimits';
  static const verificationFlags = 'verificationFlags';
  static const adminLog = 'adminLog';
  static const config = 'config';
  static const verificationDoc = 'verification';
}

extension FirestoreX on FirebaseFirestore {
  CollectionReference<Map<String, dynamic>> get users => collection(Col.users);
  CollectionReference<Map<String, dynamic>> get properties => collection(Col.properties);
  CollectionReference<Map<String, dynamic>> get propertyIds => collection(Col.propertyIds);
  CollectionReference<Map<String, dynamic>> get reviews => collection(Col.reviews);
  CollectionReference<Map<String, dynamic>> get stays => collection(Col.stays);
  CollectionReference<Map<String, dynamic>> get bookings => collection(Col.bookings);
  CollectionReference<Map<String, dynamic>> get messages => collection(Col.messages);
  CollectionReference<Map<String, dynamic>> get contacts => collection(Col.contacts);
  CollectionReference<Map<String, dynamic>> get conversations => collection(Col.conversations);
  CollectionReference<Map<String, dynamic>> get reports => collection(Col.reports);
  CollectionReference<Map<String, dynamic>> get messageReports => collection(Col.messageReports);
  CollectionReference<Map<String, dynamic>> get reviewReports => collection(Col.reviewReports);
  CollectionReference<Map<String, dynamic>> get bookingReports => collection(Col.bookingReports);
  CollectionReference<Map<String, dynamic>> get replyTimes => collection(Col.replyTimes);
  CollectionReference<Map<String, dynamic>> get admins => collection(Col.admins);
  CollectionReference<Map<String, dynamic>> get verifications => collection(Col.verifications);
  CollectionReference<Map<String, dynamic>> get suspensions => collection(Col.suspensions);
  CollectionReference<Map<String, dynamic>> get rateLimits => collection(Col.rateLimits);
  CollectionReference<Map<String, dynamic>> get verificationFlags => collection(Col.verificationFlags);
  CollectionReference<Map<String, dynamic>> get adminLog => collection(Col.adminLog);
  CollectionReference<Map<String, dynamic>> get roles => collection(Col.roles);
  CollectionReference<Map<String, dynamic>> get studentCards => collection(Col.studentCards);
  DocumentReference<Map<String, dynamic>> get verificationConfig =>
      collection(Col.config).doc(Col.verificationDoc);
  CollectionReference<Map<String, dynamic>> notificationsOf(String uid) =>
      users.doc(uid).collection(Col.notifications);
  CollectionReference<Map<String, dynamic>> devicesOf(String uid) =>
      users.doc(uid).collection(Col.devices);
  CollectionReference<Map<String, dynamic>> blockedOf(String uid) =>
      users.doc(uid).collection(Col.blocked);
  DocumentReference<Map<String, dynamic>> privateContactOf(String propertyId) =>
      properties.doc(propertyId).collection(Col.private).doc(Col.contactDoc);
  CollectionReference<Map<String, dynamic>> reviewersOf(String propertyId) =>
      properties.doc(propertyId).collection(Col.reviewers);
  CollectionReference<Map<String, dynamic>> dailyStatsOf(String propertyId) =>
      properties.doc(propertyId).collection(Col.dailyStats);
}
