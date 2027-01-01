import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../api/api_account.dart';
import '../api/api_admin_repository.dart';
import '../api/api_billing_repository.dart';
import '../api/api_booking_repository.dart';
import '../api/api_chat_repository.dart';
import '../api/api_report_repository.dart';
import '../api/api_support_repository.dart';
import '../api/api_user_repository.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_property_repository.dart';
import '../api/api_review_repository.dart';
import '../firebase/firebase_auth_repository.dart';
import '../firebase/firebase_billing_repository.dart';
import '../firebase/firestore_repositories.dart';
import '../firebase/firestore_support_repository.dart';
import '../firebase/functions_assistant_repository.dart';
import '../firebase/functions_contact_repository.dart';
import '../firebase/functions_home_repository.dart';
import '../firebase/functions_route_repository.dart';
import '../firebase/media_upload.dart';
import '../utils/format.dart';
import 'local_store.dart';
import 'push_service.dart';
import 'resend_cooldown.dart';
import 'session_cache.dart';

/// Holds every repository. Provided once at the app root with
/// `RepositoryProvider.value(value: services)` and read with
/// `context.read<UniStayServices>()`.
class UniStayServices {
  UniStayServices({
    required this.auth,
    required this.users,
    required this.properties,
    required this.reviews,
    required this.bookings,
    required this.chat,
    required this.notifications,
    required this.reports,
    required this.admin,
    required this.devices,
    required this.push,
    this.assistant,
    this.verifications,
    this.emailCodes,
    this.routes,
    this.landlordContact,
    this.support,
    this.home,
    this.media,
    this.billing,
    LocalStore? local,
    ResendCooldown? verificationEmail,
    ResendCooldown? emailCodeWait,
  })  : local = local ?? LocalStore(),
        verificationEmail = verificationEmail ?? ResendCooldown(),
        emailCodeWait = emailCodeWait ?? ResendCooldown();

  /// Production wiring backed by Firebase. Call after `Firebase.initializeApp`.
  ///
  /// [api] says which areas the UniStay API serves instead (default: the build's `--dart-define`s, which are off unless
  /// set). Authentication and admin-access checks always use the API configuration; without its URL those actions
  /// fail explicitly rather than using Firestore.
  factory UniStayServices.firebase({
    ApiConfig? api,
    bool syncApiAccount = true,
    bool allowReceiptImages = true,
  }) {
    final apiConfig = api ?? ApiConfig.fromEnvironment();
    final apiClient = apiConfig.baseUrl.isEmpty
        ? null
        : ApiClient(
            baseUrl: apiConfig.baseUrl,
            token: () async => FirebaseAuth.instance.currentUser?.getIdToken());
    final firestoreProperties = FirestorePropertyRepository();
    final firestoreReviews = FirestoreReviewRepository();
    final firestoreBookings = FirestoreBookingRepository();
    final firestoreUsers = FirestoreUserRepository();
    final firestoreReports = FirestoreReportRepository();
    final devices = FirestoreDeviceRepository();
    final firebaseBilling = FirebaseBillingRepository();
    final account = apiClient == null || !syncApiAccount
        ? null
        : ApiAccount(apiClient, () async {
            final uid = FirebaseAuth.instance.currentUser?.uid;
            if (uid == null) return null;
            final p = await firestoreUsers.watchProfile(uid).first;
            if (p == null) return null;
            return (
              uid: uid,
              name: p.name,
              role: p.role.value,
              phone: p.phone,
              avatarUrl: p.avatarUrl
            );
          });
    return UniStayServices(
      auth: FirebaseAuthRepository(
        linkOnSignUp: true,
        beforeDelete: account?.prepareErase,
        profileReader: (uid) async {
          if (apiClient == null) {
            throw const AppFailure(
                'UNISTAY_API_URL is required for account sign-in.',
                code: FailureCodes.networkFailed);
          }
          try {
            final result = await apiClient.get('/v1/me');
            if (result is! Map) {
              throw const AppFailure(
                  'The server returned an invalid account response.',
                  code: FailureCodes.somethingWrong);
            }
            final data = Map<String, dynamic>.from(result);
            if (data['id'] != uid) return null;
            return UserProfile.fromMap(uid, data);
          } on ApiException catch (e) {
            if (e.status == 401) return null;
            throw e.toFailure();
          }
        },
        profileWriter: (profile) async {
          final sync = account?.syncProfile;
          if (sync == null) {
            throw const AppFailure(
                'UNISTAY_API_URL is required to create an account.',
                code: FailureCodes.networkFailed);
          }
          await sync(profile);
        },
        cache: SessionCache(
            clear: () async {}, sendPending: () async {}, persistent: false),
      ),
      users: apiClient != null && account != null
          ? ApiUserRepository(apiClient, firestoreUsers,
              favourites: apiConfig.uses(ApiConfig.favourites),
              account: account)
          : firestoreUsers,
      properties: apiClient != null && apiConfig.uses(ApiConfig.listings)
          ? ApiPropertyRepository(apiClient, firestoreProperties)
          : firestoreProperties,
      reviews: apiClient != null && apiConfig.uses(ApiConfig.reviews)
          ? ApiReviewRepository(apiClient, firestoreReviews)
          : firestoreReviews,
      bookings: apiClient != null && apiConfig.uses(ApiConfig.bookings)
          ? ApiBookingRepository(apiClient, firestoreBookings)
          : firestoreBookings,
      chat: apiClient != null && apiConfig.uses(ApiConfig.chat)
          ? ApiChatRepository(apiClient)
          : FirestoreChatRepository(),
      notifications: FirestoreNotificationRepository(),
      reports: apiClient != null && account != null
          ? ApiReportRepository(apiClient, firestoreReports,
              messages: apiConfig.uses(ApiConfig.chat),
              reviews: apiConfig.uses(ApiConfig.reviews),
              bookings: apiConfig.uses(ApiConfig.bookings),
              listings: apiConfig.uses(ApiConfig.listings))
          : firestoreReports,
      admin: ApiAdminRepository(apiClient),
      devices: devices,
      push: PushService(_firebaseMessagingOrNull(), devices),
      assistant: FunctionsAssistantRepository(),
      routes: FunctionsRouteRepository(),
      landlordContact: FunctionsLandlordContactRepository(),
      support: apiClient != null && apiConfig.uses(ApiConfig.support)
          ? ApiSupportRepository(apiClient)
          : FirestoreSupportRepository(),
      home: FunctionsHomeRepository(),
      media: defaultMediaUploader(),
      billing: apiClient != null && apiConfig.uses(ApiConfig.billing)
          ? ApiBillingRepository(apiClient,
              upload: allowReceiptImages ? firebaseBilling.uploadReceipt : null,
              urlOf: allowReceiptImages ? firebaseBilling.receiptUrl : null)
          : firebaseBilling,
      verifications: FirestoreVerificationRepository(),
    );
  }

  static FirebaseMessaging? _firebaseMessagingOrNull() {
    // Emulator builds never use FCM.
    if (const bool.fromEnvironment('USE_EMULATORS')) return null;
    try {
      return FirebaseMessaging.instance;
    } catch (_) {
      return null;
    }
  }

  final AuthRepository auth;
  final UserRepository users;
  final PropertyRepository properties;
  final ReviewRepository reviews;
  final BookingRepository bookings;
  final ChatRepository chat;
  final NotificationRepository notifications;
  final ReportRepository reports;
  final AdminRepository admin;
  final DeviceRepository devices;
  final PushGateway push;

  /// The in-app assistant; null where it is not wired up (tests).
  final AssistantRepository? assistant;

  /// Walking routes along streets; null where they are not wired up (tests), and then maps draw the
  /// direct line.
  final RouteRepository? routes;

  /// How a student reaches a landlord beyond the app; null where it is not wired up (tests), and
  /// then email is not offered.
  final LandlordContactRepository? landlordContact;

  /// Support tickets; null where they are not wired up (tests), and then help offers email alone.
  final SupportRepository? support;

  /// The roommate home; null where it is not wired up (tests), and then the tab stays Saved.
  final HomeRepository? home;

  /// Stores profile pictures and listing videos; null where it is not wired up (tests).
  final MediaUploader? media;

  /// Plans, boosts and orders; null where it is not wired up (tests), and then the Grow area is not offered.
  final BillingRepository? billing;

  /// Account verification; null where it is not wired up (tests), and then nothing needs approval.
  final VerificationRepository? verifications;

  /// What this device remembers for the signed-in account.
  final LocalStore local;

  /// The wait between two verification emails.
  final ResendCooldown verificationEmail;

  /// The six-digit email verification code; null where it is not wired up (tests), and then
  /// addresses are verified with the emailed link alone.
  final EmailCodeRepository? emailCodes;

  /// The wait the server asks for between two verification codes.
  final ResendCooldown emailCodeWait;

  late final UniStayActions actions = UniStayActions(this);
}

/// One image chosen for a verification submission.
class VerificationAttachment {
  VerificationAttachment(
      {required this.kind, required this.fileName, required this.bytes});

  final VerificationDocumentKind kind;

  /// The picked file's name; only its extension is kept.
  final String fileName;
  final Uint8List bytes;

  /// Set once the file is stored, so that a retry does not upload it again.
  String? uploadedPath;
}

/// Truncates [s] to at most [max] characters without splitting a surrogate pair.
String _clip(String s, int max) {
  final runes = s.runes;
  return runes.length > max ? String.fromCharCodes(runes.take(max)) : s;
}

/// Multi-step use cases that touch several repositories (the prototype's
/// interactive handlers). Inbox notifications are written by Cloud Functions, never here.
class UniStayActions {
  UniStayActions(this._s, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final UniStayServices _s;
  final DateTime Function() _clock;

  int get _now => _clock().millisecondsSinceEpoch;

  /// How long a write waits to read the current copy of what it must repeat.
  static const lookupTimeout = Duration(seconds: 5);

  static const _hiddenListing = AppFailure(
      'This listing is not available right now.',
      code: FailureCodes.listingHidden);

  /// What [read] gives, or null when it fails or takes too long.
  Future<T?> _orNull<T>(Future<T?> Function() read) async {
    try {
      return await read().timeout(lookupTimeout);
    } catch (_) {
      return null;
    }
  }

  /// Throws unless the signed-in account has verified its email address.
  void requireVerified() {
    if (!_s.auth.isEmailVerified) {
      throw const AppFailure('Please verify your email first.',
          code: FailureCodes.verifyEmailFirst);
    }
  }

  /// A verified account on a listed university address (the rules' `isUniversityEmail()`).
  bool _isVerifiedStudent() =>
      _s.auth.isEmailVerified &&
      Catalog.isUniversityEmail(_s.auth.currentEmail ?? '');

  /// Throws when verification is enforced and [uid] has no approved record, with a message that
  /// says so. When that cannot be found out, the write goes ahead and the rules decide.
  Future<void> requireApproved(String uid) async {
    final repository = _s.verifications;
    if (repository == null) return;
    try {
      if (!await repository.isEnforced().timeout(lookupTimeout)) return;
      final record = await repository.find(uid).timeout(lookupTimeout);
      // An approval past its end counts as none, as in the rules.
      if (record?.statusAt(_now) == VerificationStatus.approved) return;
    } catch (_) {
      return;
    }
    throw const AppFailure(
      'This needs an approved verification. Open Profile, then Verification.',
      code: FailureCodes.verificationRequired,
    );
  }

  /// The refusals a write can come back with when the rules turn it down. They do not say why.
  static const _refusals = {
    FailureCodes.notAccepted,
    FailureCodes.replyNotAccepted,
    FailureCodes.alreadyReported,
    FailureCodes.messageAlreadyReported,
    FailureCodes.reviewAlreadyReported,
    FailureCodes.bookingAlreadyReported,
    FailureCodes.verificationRefused,
  };

  static bool _isRefusal(Object e) =>
      (e is AppFailure && _refusals.contains(e.code)) ||
      (e is FirebaseException &&
          (e.code == 'permission-denied' || e.code == 'unauthorized'));

  /// Runs [write] of the account [uid]. When the server refuses it for a reason the account can
  /// know about itself (it is suspended, it has to wait after too many writes, or, with
  /// [needsApproval], it needs an approved verification), the failure says so. Otherwise the
  /// refusal stays as it was: in particular nothing tells that someone blocked the account.
  Future<T> _explained<T>(String uid, Future<T> Function() write,
      {bool needsApproval = false}) async {
    try {
      return await write();
    } catch (e) {
      if (!_isRefusal(e)) rethrow;
      switch (await _orNull(() => _s.users.restriction(uid))) {
        case AccountRestriction.suspended:
          throw const AppFailure(
            'Your account is suspended, so this cannot be done. Open Profile, then Help & Support.',
            code: FailureCodes.accountSuspended,
          );
        case AccountRestriction.rateLimited:
          throw const AppFailure(
            'Too many actions in a short time. Please try again in an hour.',
            code: FailureCodes.rateLimited,
          );
        case null:
      }
      if (needsApproval) await requireApproved(uid);
      rethrow;
    }
  }

  /// Asks for the verification email again, at most once in [ResendCooldown.duration]. Returns
  /// false, having sent nothing, while that wait runs.
  Future<bool> resendVerificationEmail() async {
    final uid = _s.auth.currentUserId ?? '';
    final cooldown = _s.verificationEmail;
    if (cooldown.secondsLeft(uid) > 0) return false;
    // Started before the request, so that a second tap while it runs sends nothing.
    cooldown.start(uid);
    try {
      await _s.auth.sendEmailVerification();
    } on AppFailure catch (e) {
      // Refused as one too many: the wait stands. Any other failure sent nothing.
      if (e.code != FailureCodes.tooManyAttempts) cooldown.clear(uid);
      rethrow;
    } catch (_) {
      cooldown.clear(uid);
      rethrow;
    }
    return true;
  }

  /// Stores one listing photo of the landlord [uid] and returns its link.
  Future<String> uploadPhoto(String uid,
          {required List<int> bytes, required String fileName}) =>
      _explained(
          uid,
          () => _s.properties
              .uploadPhoto(landlordId: uid, bytes: bytes, fileName: fileName));

  /// Stores the profile picture of [uid] and returns its link.
  Future<String> uploadAvatar(String uid,
      {required List<int> bytes, required String fileName}) {
    final media = _s.media;
    if (media == null)
      throw const AppFailure('The upload failed. Please try again.',
          code: FailureCodes.uploadFailed);
    return _explained(
        uid,
        () => media.upload(MediaKind.avatar,
            ownerId: uid, fileName: fileName, bytes: bytes));
  }

  /// Stores a listing video of the landlord [uid] and returns its link. Give [path] on a device and [bytes] on the
  /// web.
  Future<String> uploadVideo(String uid,
      {required String fileName, String? path, List<int>? bytes}) {
    final media = _s.media;
    if (media == null)
      throw const AppFailure('The upload failed. Please try again.',
          code: FailureCodes.uploadFailed);
    return _explained(
        uid,
        () => media.upload(MediaKind.video,
            ownerId: uid, fileName: fileName, path: path, bytes: bytes));
  }

  /// Pauses a listing, so that students no longer see it, or brings it back.
  Future<void> setPaused(String uid, String propertyId, bool paused) =>
      _explained(uid, () => _s.properties.setPaused(propertyId, paused));

  /// Changes a listing's availability and, when given, its free beds.
  Future<void> setAvailability(
          String uid, String propertyId, AvailabilityStatus status,
          {int? availableBeds, String? Function()? availableFrom}) =>
      _explained(
          uid,
          () => _s.properties.setAvailability(propertyId, status,
              availableBeds: availableBeds, availableFrom: availableFrom));

  /// Whether signing out now would lose changes that never reached the server.
  Future<bool> hasUnsentChanges() async {
    try {
      return await _s.auth.hasUnsentChanges();
    } catch (_) {
      return false;
    }
  }

  /// Uploads the [attachments] and sends them for an administrator to check. The rules accept a
  /// submission only from an account that may send one (see [VerificationStatus.canSubmit]).
  Future<void> submitVerification(
      UserProfile me, List<VerificationAttachment> attachments) async {
    requireVerified();
    final repository = _s.verifications;
    if (repository == null ||
        attachments.length > Verification.maxDocuments ||
        !VerificationDocumentKind.complete(
            me.role, attachments.map((a) => a.kind))) {
      throw const AppFailure('Please add the documents that are asked for.',
          code: FailureCodes.verificationDocuments);
    }
    final stamp = _now;
    await _explained(me.id, () async {
      for (final (i, a) in attachments.indexed) {
        final extension =
            a.fileName.substring(a.fileName.lastIndexOf('.') + 1).toLowerCase();
        a.uploadedPath ??= await repository.uploadDocument(
          userId: me.id,
          fileName: '${a.kind.value}-$stamp-$i.$extension',
          bytes: a.bytes,
        );
      }
      await repository.submit(Verification(
        userId: me.id,
        role: me.role,
        status: VerificationStatus.pending,
        fullName: me.name,
        documents: [for (final a in attachments) a.uploadedPath!],
        submittedAt: _now,
      ));
    });
  }

  /// Returns `true` when the property is now saved.
  Future<bool> toggleFavorite(UserProfile me, String propertyId) async {
    final isFav = me.favorites.contains(propertyId);
    await _s.users.setFavorite(me.id, propertyId, !isFav);
    return !isFav;
  }

  /// Adds the listing to the user's recently viewed and counts the view.
  Future<void> recordView(UserProfile? me, String propertyId) async {
    // Views are counted per signed-in user, once per listing (the rules need the user's marker).
    if (me == null) return;
    final viewed = [
      propertyId,
      ...me.recentlyViewed.where((id) => id != propertyId)
    ].take(10).toList();
    // Offline, a write completes only once the server has it: the history goes first, and the
    // counter is not awaited, so neither holds the other back.
    final saved = _s.users.saveHistory(me.id, recentlyViewed: viewed);
    unawaited(_countView(propertyId, me.id));
    await saved;
  }

  /// Best-effort.
  Future<void> _countView(String propertyId, String uid) async {
    try {
      await _s.properties.incrementViews(propertyId, uid);
    } catch (_) {}
  }

  /// Takes one listing out of the recently viewed, which recommendations also learn from.
  Future<void> removeRecentlyViewed(UserProfile me, String propertyId) =>
      _s.users.saveHistory(
        me.id,
        recentlyViewed: [
          for (final id in me.recentlyViewed)
            if (id != propertyId) id,
        ],
      );

  Future<void> clearRecentlyViewed(UserProfile me) =>
      _s.users.saveHistory(me.id, recentlyViewed: const []);

  Future<void> saveRecentSearch(UserProfile me, String term) async {
    final clean = _clip(term.trim(), 60);
    if (clean.isEmpty) return;
    final next = [
      clean,
      ...me.recentSearches.where((s) => s.toLowerCase() != clean.toLowerCase()),
    ].take(6).toList();
    await _s.users.saveHistory(me.id, recentSearches: next);
  }

  Future<void> createBooking({
    required UserProfile me,
    required Property property,
    required BookingKind kind,
    required String date,
    required String timeSlot,
    int? durationMonths,
    required String notes,
    Iterable<Booking> existing = const [],
  }) async {
    requireVerified();
    final today = isoDate(_clock());
    if (date.compareTo(today) < 0) {
      throw const AppFailure('Please choose a date from today onwards.',
          code: FailureCodes.pastDate);
    }
    if (property.availability == AvailabilityStatus.fullyBooked) {
      throw const AppFailure('This property is fully booked.',
          code: FailureCodes.fullyBooked);
    }
    if (me.id == property.landlordId) {
      throw const AppFailure('You cannot book your own listing.',
          code: FailureCodes.ownListing);
    }
    if (hasActiveRequest(existing.where((b) => b.studentId == me.id),
        property.id, kind, today)) {
      throw const AppFailure(
          'You already have an active request for this property.',
          code: FailureCodes.activeRequest);
    }

    await requireApproved(me.id);

    final isVisit = kind == BookingKind.visit;
    // The rules want the listing's title, rent and first photo as stored now.
    final listing =
        await _orNull(() => _s.properties.getById(property.id)) ?? property;
    if (listing.hiddenFromStudents) throw _hiddenListing;
    final request = Booking(
      id: '',
      propertyId: property.id,
      propertyTitle: listing.title,
      propertyPhoto: listing.coverPhoto ?? '',
      propertyRent: listing.monthlyRent,
      studentId: me.id,
      studentName: me.name,
      studentPhone: me.phone,
      landlordId: property.landlordId,
      kind: kind,
      date: date,
      timeSlot: isVisit ? timeSlot : Booking.moveInSlot,
      durationMonths: durationMonths,
      roomOption: property.type.label,
      notes: _clip(notes.trim(), 1000),
      status: BookingStatus.pending,
      createdAt: _now,
      studentVerified: _isVerifiedStudent(),
      updatedBy: me.id,
    );
    await _explained(me.id, () => _s.bookings.create(request),
        needsApproval: true);
  }

  Future<void> updateBookingStatus({
    required UserProfile me,
    required Booking booking,
    required BookingStatus status,
    String? date,
    String? timeSlot,
    String? rejectReason,
    String? rejectNote,
  }) async {
    // The rules let an unverified account cancel, and nothing else.
    if (status != BookingStatus.cancelled) requireVerified();
    // Only a reschedule carries a date or time; cancel and reject change the status alone (the rules refuse more).
    final reschedules =
        status != BookingStatus.cancelled && status != BookingStatus.rejected;
    // A reschedule or an accept for a hidden listing is not sent: the server would undo it by
    // cancelling or rejecting the request. When this cannot be found out, the server decides.
    if (reschedules) {
      final listing =
          await _orNull(() => _s.properties.getById(booking.propertyId));
      if (listing?.hidden ?? false) throw _hiddenListing;
    }
    Future<void> write() => _s.bookings.updateStatus(
          booking.id,
          status,
          updatedBy: me.id,
          date: reschedules ? date : null,
          timeSlot: reschedules ? timeSlot : null,
          rejectReason: status == BookingStatus.rejected ? rejectReason : null,
          rejectNote: status == BookingStatus.rejected ? rejectNote : null,
        );
    // A plain cancel is refused for neither reason.
    if (status == BookingStatus.cancelled) return write();
    await _explained(me.id, write);
  }

  /// Sends a chat message. [propertyTitle] and [receiverName] are what the caller has on screen;
  /// the current ones are looked up, since the rules accept only those. A landlord's message the
  /// server refuses fails with [FailureCodes.replyNotAccepted]. A caller that may try the same
  /// message again passes the same [id] (see [ChatMessage.newId]), so it is stored once at most.
  Future<void> sendMessage({
    required UserProfile me,
    required String threadId,
    required String propertyId,
    required String propertyTitle,
    required String receiverId,
    required String receiverName,
    required String text,
    String id = '',
  }) async {
    requireVerified();
    final clean = text.trim();
    if (clean.isEmpty) return;
    // Taken before the lookups, so that messages keep the order they were sent in.
    final sentAt = _now;
    await requireApproved(me.id);
    final listing = await _orNull(() => _s.properties.getById(propertyId));
    final iOwnIt =
        listing == null ? me.isLandlord : listing.landlordId == me.id;
    final contact = await _orNull(() => _s.chat.contact(
          landlordId: iOwnIt ? me.id : receiverId,
          studentId: iOwnIt ? receiverId : me.id,
        ));
    // The contact has the profile names. A student who has none yet takes the landlord's name from
    // the listing.
    final recorded = iOwnIt ? contact?.studentName : contact?.landlordName;
    final listed =
        listing?.landlordId == receiverId ? listing?.landlordName : null;
    final current = [recorded, listed]
        .whereType<String>()
        .where((n) => n.isNotEmpty)
        .firstOrNull;
    final message = ChatMessage(
      id: id,
      threadId: threadId,
      propertyId: propertyId,
      propertyTitle: listing?.title ?? propertyTitle,
      senderId: me.id,
      senderName: me.name,
      receiverId: receiverId,
      receiverName: current ?? receiverName,
      text: clean,
      createdAt: sentAt,
      read: false,
    );
    try {
      await _explained(me.id, () => _s.chat.send(message), needsApproval: true);
    } on AppFailure catch (e) {
      // A landlord may write only once the server has recorded the student's first message or
      // request, which can take a few seconds after it appears.
      if (!me.isLandlord || e.code != FailureCodes.notAccepted) rethrow;
      throw const AppFailure(
        'Not sent. If this student has only just written to you or sent a request, try again in a few '
        'seconds. Otherwise they may not be accepting your messages, or your account is temporarily limited.',
        code: FailureCodes.replyNotAccepted,
      );
    }
  }

  /// Saves a listing. [isEdit] is kept for callers; the server announces new listings. [keepBeds]
  /// is for an edit that leaves the free beds alone (see [PropertyRepository.save]).
  Future<void> saveProperty(UserProfile me, Property property,
      {required bool isEdit, bool keepBeds = false}) async {
    requireVerified();
    // Only publishing needs approval: a listing that exists can still be edited.
    final publishing = property.id.isEmpty;
    if (publishing) await requireApproved(me.id);
    await _explained(
        me.id, () => _s.properties.save(property, keepBeds: keepBeds),
        needsApproval: publishing);
  }

  Future<void> addReview({
    required UserProfile me,
    required Property property,
    required int stars,
    required String comment,
    ReviewCategories? categories,
  }) async {
    requireVerified();
    final text = comment.trim();
    if (text.isEmpty)
      throw const AppFailure('Please write a short comment.',
          code: FailureCodes.commentRequired);
    final rating = stars.clamp(1, 5).toInt();
    await requireApproved(me.id);
    final review = Review(
      id: '',
      propertyId: property.id,
      userId: me.id,
      userName: me.name,
      userAvatarUrl: me.avatarUrl,
      rating: rating,
      categories: categories ?? ReviewCategories.uniform(rating.toDouble()),
      comment: _clip(text, Review.maxCommentLength),
      createdAt: _now,
      verifiedStudent: _isVerifiedStudent(),
    );
    await _explained(me.id, () => _s.reviews.add(review), needsApproval: true);
  }

  /// Files a report under the reporter's own id, so one report per student per listing.
  Future<void> reportListing(
      UserProfile me, Property property, String reason) async {
    requireVerified();
    final clean = reason.trim();
    if (clean.isEmpty)
      throw const AppFailure('Please choose a reason.',
          code: FailureCodes.reasonRequired);
    final report = Report(
      id: '',
      propertyId: property.id,
      propertyTitle: property.title,
      landlordId: property.landlordId,
      reporterId: me.id,
      reason: clean,
      status: 'open',
      createdAt: _now,
    );
    await _explained(me.id, () => _s.reports.submit(report));
  }

  /// Files a report about a message the user received. The stored text is kept as it is.
  Future<void> reportMessage(
      UserProfile me, ChatMessage message, String reason) async {
    requireVerified();
    final clean = reason.trim();
    if (clean.isEmpty)
      throw const AppFailure('Please choose a reason.',
          code: FailureCodes.reasonRequired);
    final report = MessageReport(
      id: MessageReport.idFor(message.id, me.id),
      messageId: message.id,
      reporterId: me.id,
      senderId: message.senderId,
      text: message.text,
      reason: clean,
      status: 'open',
      createdAt: _now,
    );
    await _explained(me.id, () => _s.reports.submitMessage(report));
  }

  /// Files a report about someone else's review. The stored comment is kept as it is.
  Future<void> reportReview(
      UserProfile me, Review review, String reason) async {
    requireVerified();
    final clean = reason.trim();
    if (clean.isEmpty)
      throw const AppFailure('Please choose a reason.',
          code: FailureCodes.reasonRequired);
    final report = ReviewReport(
      id: ReviewReport.idFor(review.id, me.id),
      reviewId: review.id,
      propertyId: review.propertyId,
      authorId: review.userId,
      reporterId: me.id,
      text: review.comment,
      reason: clean,
      status: 'open',
      createdAt: _now,
    );
    await _explained(me.id, () => _s.reports.submitReview(report));
  }

  /// Files a report about a request the user made or received. Its parties, listing and notes are
  /// copied as they are.
  Future<void> reportBooking(
      UserProfile me, Booking booking, String reason) async {
    requireVerified();
    final clean = reason.trim();
    if (clean.isEmpty)
      throw const AppFailure('Please choose a reason.',
          code: FailureCodes.reasonRequired);
    final report = BookingReport(
      id: BookingReport.idFor(booking.id, me.id),
      bookingId: booking.id,
      propertyId: booking.propertyId,
      propertyTitle: booking.propertyTitle,
      studentId: booking.studentId,
      landlordId: booking.landlordId,
      reporterId: me.id,
      text: booking.notes,
      reason: clean,
      status: 'open',
      createdAt: _now,
    );
    await _explained(me.id, () => _s.reports.submitBooking(report));
  }

  /// Changes the password, then registers this device for push again under the new sign-in.
  Future<void> changePassword(UserProfile me, String newPassword) async {
    await _s.auth.changePassword(newPassword);
    if (me.pushEnabled && _s.auth.isEmailVerified)
      unawaited(_s.push.enable(me.id));
  }

  /// Removes this device's push token for the signed-in user, then signs out.
  Future<void> signOut() async {
    final uid = _s.auth.currentUserId;
    if (uid != null) {
      try {
        await _s.push.disable(uid).timeout(pushCleanupTimeout);
      } catch (_) {}
    }
    await _s.auth.signOut();
  }

  /// Saves [code] (`en` or `ar`) as the profile's language when it differs from the one saved.
  /// Best-effort; writes only that field.
  Future<void> syncLanguage(UserProfile me, String code) async {
    if ((code != 'en' && code != 'ar') || me.language == code) return;
    try {
      await _s.users.saveLanguage(me.id, code);
    } catch (_) {}
  }

  /// Re-saves favorites made before the email was verified, so the listings' counts include them.
  /// Only for a verified account, and once per account on this device: it reads two documents for
  /// each favorite. Best-effort; one that fails is tried at the next start.
  Future<void> repairFavorites(UserProfile me) async {
    if (!_s.auth.isEmailVerified || me.favorites.isEmpty) return;
    if (await _s.local.favoritesRepaired(me.id)) return;
    try {
      await _s.users.repairFavorites(me.id, me.favorites);
      await _s.local.markFavoritesRepaired(me.id);
    } catch (_) {}
  }

  /// Blocks [otherId], then answers the requests still pending between the two: a landlord rejects
  /// a student's, a student cancels a landlord's. Those are best-effort: the block stands even when
  /// a request cannot change (an unverified landlord may not reject). The blocked person's unread
  /// messages are marked read, so they cannot fill the capped unread count.
  Future<void> blockUser(UserProfile me,
      {required String otherId, required String name}) async {
    await _s.chat
        .block(me.id, BlockedUser(id: otherId, name: name, createdAt: _now));
    try {
      final unread = await _s.chat.watchUnread(me.id, limit: 200).first;
      final threads = {
        for (final m in unread)
          if (m.senderId == otherId) m.threadId
      };
      for (final threadId in threads) {
        await _s.chat.markThreadRead(threadId, me.id);
      }
    } catch (_) {}
    try {
      final pending = me.isLandlord
          ? await _s.bookings.pendingBetween(otherId, me.id)
          : await _s.bookings.pendingBetween(me.id, otherId);
      for (final b in pending) {
        try {
          await _s.bookings.updateStatus(
            b.id,
            me.isLandlord ? BookingStatus.rejected : BookingStatus.cancelled,
            updatedBy: me.id,
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Keeps a landlord's name, photo and phone for their listings in step with their profile.
  /// Returns what could not be updated, for the landlord to be told: the titles of those listings,
  /// or null when the listings could not be read at all. Empty when everything is in step. Never
  /// throws.
  Future<List<String>?> syncListingContact(UserProfile me) async {
    if (!me.isLandlord) return const [];
    try {
      return await _s.properties.updateLandlordContact(me);
    } catch (_) {
      return null;
    }
  }
}
