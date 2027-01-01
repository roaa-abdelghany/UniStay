// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get welcomeTagline => 'Find Your Next Student Home.';

  @override
  String get welcomeGetStarted => 'Get Started';

  @override
  String get welcomeHaveAccount => 'I already have an account';

  @override
  String get roleStudent => 'Student';

  @override
  String get roleLandlord => 'Landlord';

  @override
  String get navHome => 'Home';

  @override
  String get navSearch => 'Search';

  @override
  String get navSaved => 'Saved';

  @override
  String get navRoom => 'My Room';

  @override
  String get roomTitle => 'My Room';

  @override
  String get roomPicture =>
      'Your home seen from above, with your roommates in it. Tap the floor to walk there, or the fridge or the task board to open it.';

  @override
  String get roomStatusHeading => 'What are you doing?';

  @override
  String get roomStatusHome => 'At home';

  @override
  String get roomStatusStudying => 'Studying';

  @override
  String get roomStatusSleeping => 'Sleeping';

  @override
  String get roomStatusCooking => 'Cooking';

  @override
  String get roomStatusCleaning => 'Cleaning';

  @override
  String get roomStatusAway => 'Away';

  @override
  String get roomStatusFailed => 'Your status was not saved. Try again.';

  @override
  String get roomRoommates => 'Roommates';

  @override
  String roomYou(String name) {
    return '$name (you)';
  }

  @override
  String get roomAlone => 'No roommates have joined this home yet.';

  @override
  String get fridgeTitle => 'Shared fridge';

  @override
  String fridgeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'Empty',
    );
    return '$_temp0';
  }

  @override
  String get fridgeAddHint => 'What did you put in?';

  @override
  String get fridgeForEveryone => 'For everyone';

  @override
  String get fridgeAdd => 'Put in the fridge';

  @override
  String get fridgeYours => 'Yours';

  @override
  String get fridgeTheirs => 'Roommates\' own';

  @override
  String fridgeFrom(String name) {
    return 'From $name';
  }

  @override
  String get fridgeFromYou => 'From you';

  @override
  String get fridgeYou => 'You';

  @override
  String fridgeOwnedBy(String name) {
    return '$name\'s own, ask first';
  }

  @override
  String get fridgeShare => 'Share with everyone';

  @override
  String get fridgeKeep => 'Keep as mine';

  @override
  String get fridgeTakeOut => 'Take out';

  @override
  String get fridgeUsedUp => 'Used up';

  @override
  String fridgeUsedUpTitle(String item) {
    return '$item used up?';
  }

  @override
  String get fridgeUsedUpBody => 'It leaves the fridge for everyone.';

  @override
  String get fridgeEmpty => 'Nothing in the fridge yet.';

  @override
  String get fridgeFull =>
      'You have 20 items in the fridge. Take one out first.';

  @override
  String get fridgeFailed => 'The fridge was not updated. Try again.';

  @override
  String get notifFridgeAlarmTitle => 'Food alarm!';

  @override
  String notifFridgeAlarmBody(String item, String name) {
    return '$name says someone took their $item. Open My Room to find the imposter.';
  }

  @override
  String get notifFridgeVerdictTitle => 'Case closed';

  @override
  String notifFridgeVerdictBody(String item) {
    return 'The case of the missing $item is closed. Open My Room to see the result.';
  }

  @override
  String get alarmButton => 'Someone took my food!';

  @override
  String get alarmButtonHint => 'Sounds an alarm for your roommates';

  @override
  String get alarmAlone => 'The alarm needs a roommate at home.';

  @override
  String get alarmWhatMissing => 'What went missing?';

  @override
  String get alarmItemHint => 'Name the food';

  @override
  String get alarmRaise => 'Sound the alarm';

  @override
  String get alarmTooSoon =>
      'You raised an alarm a short while ago. Try again in an hour.';

  @override
  String get alarmFailed => 'That did not go through. Try again.';

  @override
  String get alarmShout => 'ALARM!';

  @override
  String alarmSays(String name, String item) {
    return '$name says someone took the $item';
  }

  @override
  String alarmSaysMine(String item) {
    return 'You say someone took your $item';
  }

  @override
  String get alarmFind => 'Find the imposter';

  @override
  String get alarmLater => 'Later';

  @override
  String alarmCaseTitle(String item) {
    return 'Who took the $item?';
  }

  @override
  String get alarmPickSuspect => 'Pick your suspect. Your vote stays secret.';

  @override
  String get alarmVote => 'Vote';

  @override
  String get alarmNoIdea => 'I don\'t know';

  @override
  String get alarmConfess => 'It was me';

  @override
  String get alarmConfessTitle => 'Own up?';

  @override
  String alarmConfessBody(String item) {
    return 'Everyone in the game will see that you took the $item. This ends the case.';
  }

  @override
  String get alarmWaiting => 'Waiting for the others';

  @override
  String alarmAnswered(int done, int all) {
    return '$done of $all have answered';
  }

  @override
  String get alarmCallOff => 'Found it, call it off';

  @override
  String get alarmImposter => 'IMPOSTER';

  @override
  String alarmConfessed(String name) {
    return '$name owned up';
  }

  @override
  String get alarmYouConfessed => 'You owned up';

  @override
  String alarmSuspect(String name) {
    return 'The house suspects $name';
  }

  @override
  String get alarmSuspectYou => 'The house suspects you';

  @override
  String alarmVotes(int count, int all) {
    return '$count of $all votes';
  }

  @override
  String get alarmGuess => 'A vote is a guess, not proof.';

  @override
  String get alarmUnsolved => 'No imposter found';

  @override
  String get alarmUnsolvedBody => 'The votes did not agree on anyone.';

  @override
  String get alarmSeeResult => 'See the result';

  @override
  String get alarmSomeone => 'A roommate';

  @override
  String get tasksTitle => 'Task board';

  @override
  String tasksSummary(int open, int check) {
    return '$open to do · $check to check';
  }

  @override
  String tasksPoints(int points) {
    return '$points pts';
  }

  @override
  String get tasksNew => 'Pin a new task';

  @override
  String get tasksNameHint => 'What needs doing?';

  @override
  String get tasksEasy => 'Light';

  @override
  String get tasksMedium => 'Medium';

  @override
  String get tasksHard => 'Heavy';

  @override
  String get tasksPin => 'Pin it';

  @override
  String get tasksDishes => 'Wash the dishes';

  @override
  String get tasksTrash => 'Take out the trash';

  @override
  String get tasksBathroom => 'Clean the bathroom';

  @override
  String get tasksFloor => 'Sweep the floor';

  @override
  String get tasksWater => 'Buy water';

  @override
  String get tasksEmpty => 'Nothing on the board. Pin the first task.';

  @override
  String get tasksTake => 'I\'ll do it';

  @override
  String get tasksDone => 'It\'s done';

  @override
  String get tasksDrop => 'Give it up';

  @override
  String get tasksRemove => 'Remove';

  @override
  String get tasksYes => 'Yes, it is done';

  @override
  String get tasksNo => 'No, not yet';

  @override
  String get tasksYours => 'Yours to do';

  @override
  String tasksTakenBy(String name) {
    return '$name is on it';
  }

  @override
  String tasksCheck(String name) {
    return 'Did $name do it?';
  }

  @override
  String get tasksChecking => 'Your roommates are checking';

  @override
  String get tasksVoted => 'You answered. Waiting for the others.';

  @override
  String tasksCount(int yes, int need) {
    return '$yes of $need yes votes';
  }

  @override
  String get tasksRefused => 'Not accepted yet. Finish it and try again.';

  @override
  String get tasksLately => 'Done lately';

  @override
  String tasksDoneBy(String task, String name, int points) {
    return '$task: $name, $points pts';
  }

  @override
  String get tasksLimit => 'A person earns at most 40 points a day.';

  @override
  String get tasksFailed => 'The board was not updated. Try again.';

  @override
  String get notifChoreCheckTitle => 'Check a task';

  @override
  String notifChoreCheckBody(String task) {
    return '“$task” is marked as done. Open My Room to say whether it was.';
  }

  @override
  String get notifChoreDoneTitle => 'Task confirmed';

  @override
  String notifChoreDoneBody(String task, String points) {
    return 'Your roommates confirmed “$task”. Points earned: $points.';
  }

  @override
  String get notifChoreRefusedTitle => 'Task not accepted';

  @override
  String notifChoreRefusedBody(String task) {
    return 'Your roommates did not accept “$task” yet. It is still yours.';
  }

  @override
  String get navMessages => 'Messages';

  @override
  String get navProfile => 'Profile';

  @override
  String get navDashboard => 'Dashboard';

  @override
  String get navMyProperties => 'Properties';

  @override
  String get navRequests => 'Requests';

  @override
  String get searchPlaceholder =>
      'Search by area, apartment name or keyword...';

  @override
  String get filtersTitle => 'Filters';

  @override
  String get homeFeatured => 'Featured Properties';

  @override
  String get homeNearest => 'Nearest to Campus';

  @override
  String get homeAiRecommended => 'Smart Recommendations';

  @override
  String get homeAiSubtitle => 'Learns from what you view, save and search';

  @override
  String get commonSeeAll => 'See all';

  @override
  String get availabilityAvailable => 'Available';

  @override
  String get availabilityFewLeft => 'Few spaces left';

  @override
  String get availabilityFullyBooked => 'Fully Booked';

  @override
  String get commonPerMonth => '/ month';

  @override
  String get propertyBookVisit => 'Book / Visit';

  @override
  String get propertyMessage => 'Message';

  @override
  String get propertyAbout => 'About this property';

  @override
  String get reviewWrite => 'Write a Review';

  @override
  String get savedTitle => 'Saved Properties';

  @override
  String get commonReviews => 'Reviews';

  @override
  String get commonCompare => 'Compare';

  @override
  String get messagesTitle => 'Messages';

  @override
  String get profileEdit => 'Edit Profile';

  @override
  String get profileMyBookings => 'My Bookings & Visits';

  @override
  String get profileRecentlyViewed => 'Recently Viewed';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get profileLanguage => 'Language (العربية)';

  @override
  String get profileDarkMode => 'Dark Mode';

  @override
  String get profileHelpSupport => 'Help Center & Support';

  @override
  String get profileTermsPrivacy => 'Terms & Privacy Policy';

  @override
  String get profileLogout => 'Logout';

  @override
  String get profileDeleteAccount => 'Delete Account';

  @override
  String get landlordAddProperty => 'Add New Property';

  @override
  String get filtersShowResults => 'Show Results';

  @override
  String get commonReset => 'Reset';

  @override
  String get searchNoResults => 'No properties match your criteria.';

  @override
  String get shellLoading => 'Loading UniStay...';

  @override
  String get languageToggleArabic => 'العربية';

  @override
  String get languageToggleEnglish => 'English';

  @override
  String get themeToggleLight => 'Light';

  @override
  String get themeToggleDark => 'Dark';

  @override
  String get commonSend => 'Send';

  @override
  String get commonClearSearch => 'Clear search';

  @override
  String get commonNew => 'New';

  @override
  String get commonAny => 'Any';

  @override
  String get commonOn => 'ON';

  @override
  String get commonOff => 'OFF';

  @override
  String get timeAm => 'AM';

  @override
  String get timePm => 'PM';

  @override
  String get propertyTypeApartment => 'Apartment';

  @override
  String get propertyTypePrivateRoom => 'Private Room';

  @override
  String get propertyTypeSharedRoom => 'Shared Room';

  @override
  String get propertyTypeBed => 'Bed';

  @override
  String get genderMale => 'Male';

  @override
  String get genderFemale => 'Female';

  @override
  String get furnishedFurnished => 'Furnished';

  @override
  String get furnishedUnfurnished => 'Unfurnished';

  @override
  String get bookingStatusPending => 'Pending';

  @override
  String get bookingStatusAccepted => 'Accepted';

  @override
  String get bookingStatusRejected => 'Rejected';

  @override
  String get bookingStatusCancelled => 'Cancelled';

  @override
  String get bookingStatusExpired => 'Expired';

  @override
  String get sortRecommended => 'Sort: Recommended';

  @override
  String get sortPriceAsc => 'Price: Low to High';

  @override
  String get sortPriceDesc => 'Price: High to Low';

  @override
  String get sortDistance => 'Distance: Nearest';

  @override
  String get sortRating => 'Rating: Highest';

  @override
  String get sortNewest => 'Newest First';

  @override
  String get amenityWifi => 'Wi-Fi';

  @override
  String get amenityAirConditioning => 'Air Conditioning';

  @override
  String get amenityWashingMachine => 'Washing Machine';

  @override
  String get amenityPrivateBathroom => 'Private Bathroom';

  @override
  String get amenityConstantElectricity => 'Constant Electricity';

  @override
  String get amenitySecurity => 'Security';

  @override
  String get amenityParking => 'Parking';

  @override
  String get amenityFurnished => 'Furnished';

  @override
  String get amenityShortAc => 'A/C';

  @override
  String get amenityShortWasher => 'Washer';

  @override
  String get amenityShortPrivateBath => 'Private Bath';

  @override
  String get amenityShortPower => '24/7 Power';

  @override
  String get universityAll => 'All Universities';

  @override
  String get universityCairo => 'Cairo University, Giza';

  @override
  String get universityOctober6 => '6th of October University';

  @override
  String get universityMsa => 'MSA University, October';

  @override
  String get universityAinShams => 'Ain Shams University';

  @override
  String get timeSlotMoveIn => 'Move-in';

  @override
  String get stayDurationSemester => '1 Semester (4 Months)';

  @override
  String get stayDurationAcademicYear => 'Academic Year (9 Months)';

  @override
  String get stayDurationFullYear => 'Full Year (12 Months)';

  @override
  String get reportReasonMisleading => 'Misleading photos or details';

  @override
  String get reportReasonFakeListing => 'Fake or scam listing';

  @override
  String get reportReasonUnresponsive => 'Unresponsive or rude landlord';

  @override
  String get reportReasonIncorrectPrice => 'Incorrect price or availability';

  @override
  String get reviewCategorySecurity => 'Security';

  @override
  String get reviewCategoryCleanliness => 'Cleanliness';

  @override
  String get reviewCategoryElectricity => 'Electricity';

  @override
  String get reviewCategoryWater => 'Water';

  @override
  String get reviewCategoryLandlord => 'Landlord';

  @override
  String get reviewCategoryValue => 'Value';

  @override
  String get failureNotSignedIn => 'You are not signed in.';

  @override
  String get failureNameRequired => 'Please enter your name.';

  @override
  String get failureGoogleCancelled => 'Google sign-in was cancelled.';

  @override
  String get failureReauthRequired =>
      'For security, please log out and sign in again, then retry.';

  @override
  String get failureStudentAccountOnly =>
      'This account is registered as a student. Please use the UniStay Student app.';

  @override
  String get failureLandlordAccountOnly =>
      'This account is registered as a landlord. Please use the UniStay Landlord app.';

  @override
  String get failureInvalidEmail => 'Please enter a valid email address.';

  @override
  String get failureUserDisabled => 'This account has been disabled.';

  @override
  String get failureInvalidCredential => 'Incorrect email or password.';

  @override
  String get failureEmailInUse =>
      'An account already exists with this email. Try signing in.';

  @override
  String get failureWeakPassword => 'Password must be at least 6 characters.';

  @override
  String get failureNetworkFailed =>
      'No internet connection. Please try again.';

  @override
  String get failureSignUpDisabled =>
      'Sign-up is not enabled for this app yet. In the Firebase console, open Authentication and enable the Email/Password and Google providers.';

  @override
  String get failureTooManyAttempts =>
      'Too many attempts. Please wait a moment and try again.';

  @override
  String get failureAuthFailed => 'Authentication failed. Please try again.';

  @override
  String get failureSomethingWrong => 'Something went wrong. Please try again.';

  @override
  String get failurePhotoType => 'Please choose a JPG, PNG, WebP or GIF image.';

  @override
  String get failurePhotoTooLarge => 'Photos must be smaller than 8 MB.';

  @override
  String get failureVideoType => 'Please choose an MP4, MOV or WebM video.';

  @override
  String get failureVideoTooLarge => 'Videos must be smaller than 50 MB.';

  @override
  String get failureUploadFailed => 'The upload failed. Please try again.';

  @override
  String get failureAlreadyReviewed =>
      'You have already reviewed this property.';

  @override
  String get failureListingUnavailable =>
      'This listing is no longer available.';

  @override
  String get failureListingHidden => 'This listing is not available right now.';

  @override
  String get failureAlreadyReported =>
      'You have already reported this listing.';

  @override
  String get failureReportNotSent =>
      'Could not send your report. Please try again.';

  @override
  String get failureVerifyEmailFirst => 'Please verify your email first.';

  @override
  String get failurePastDate => 'Please choose a date from today onwards.';

  @override
  String get failureFullyBooked => 'This property is fully booked.';

  @override
  String get failureOwnListing => 'You cannot book your own listing.';

  @override
  String get failureActiveRequest =>
      'You already have an active request for this property.';

  @override
  String get failureCommentRequired => 'Please write a short comment.';

  @override
  String get failureReasonRequired => 'Please choose a reason.';

  @override
  String authWelcomeSignup(String name) {
    return 'Welcome to UniStay, $name! Check your inbox to verify your email.';
  }

  @override
  String authWelcomeBack(String name) {
    return 'Welcome back, $name!';
  }

  @override
  String get authResetSent =>
      'If an account exists for that email, a reset link has been sent.';

  @override
  String get authNameShort => 'Please enter your full name.';

  @override
  String get authSubtitleAny => 'Join UniStay as a Student or Landlord';

  @override
  String authSubtitleRole(String role) {
    return 'Join UniStay as a $role';
  }

  @override
  String get authSignInSubtitle => 'Sign in to continue to UniStay';

  @override
  String authRoleAccount(String role) {
    return '$role account';
  }

  @override
  String get authCreateAccount => 'Create Account';

  @override
  String get authWelcomeBackTitle => 'Welcome Back';

  @override
  String get authFullName => 'Full Name';

  @override
  String get authNameHintStudent => 'Seun Daniel';

  @override
  String get authNameHintLandlord => 'Eng. Karim Mansour';

  @override
  String get authEmailAddress => 'Email Address';

  @override
  String get authEmailHint => 'name@university.edu';

  @override
  String get authEmailHintLandlord => 'name@example.com';

  @override
  String get authUniversity => 'University';

  @override
  String get authPassword => 'Password';

  @override
  String get authConfirmPassword => 'Confirm password';

  @override
  String get authPasswordMismatch => 'The passwords do not match.';

  @override
  String get authAgreePrefix => 'I agree to the';

  @override
  String get authTermsRequired =>
      'Please accept the Terms & Privacy Policy to create an account.';

  @override
  String get authShowPassword => 'Show';

  @override
  String get authHidePassword => 'Hide';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authSignIn => 'Sign In';

  @override
  String get authOrContinueWith => 'or continue with';

  @override
  String authContinueGoogle(String role) {
    return 'Continue with Google ($role)';
  }

  @override
  String get authContinueGooglePlain => 'Continue with Google';

  @override
  String get authChooseRoleTitle => 'How will you use UniStay?';

  @override
  String get authChooseRoleBody =>
      'Choose the type of your new account. It cannot be changed later.';

  @override
  String get authChooseRoleStudentHint =>
      'Find, visit and book student housing';

  @override
  String get authChooseRoleLandlordHint =>
      'List your properties and answer requests';

  @override
  String get authNewAccountTitle => 'Create your account';

  @override
  String authNewAccountBody(String role) {
    return 'This Google account is new to UniStay. A new account will be created for you: $role.';
  }

  @override
  String get authHaveAccountQuestion => 'Already have an account? ';

  @override
  String get authNoAccountQuestion => 'Don\'t have an account? ';

  @override
  String get authSignUp => 'Sign Up';

  @override
  String get messagesEmptyTitle => 'No conversations yet';

  @override
  String get messagesEmptySubtitle =>
      'Tap \"Message\" on any property to start chatting directly.';

  @override
  String get chatViewProperty => 'View';

  @override
  String get chatSendFailed => 'Message not sent. Check your connection.';

  @override
  String get chatLoadFailed =>
      'Could not load this conversation. Check your connection and try again.';

  @override
  String chatStartPrompt(String property) {
    return 'Start your conversation about $property.';
  }

  @override
  String get chatInputHint => 'Type a message...';

  @override
  String get chatSending => 'Sending';

  @override
  String get chatSentTick => 'Sent';

  @override
  String get chatReadTick => 'Read';

  @override
  String get chatMessageOptions => 'Message options';

  @override
  String get chatCopy => 'Copy';

  @override
  String get chatCopied => 'Message copied';

  @override
  String chatYouPreview(String text) {
    return 'You: $text';
  }

  @override
  String get chatMoneyWarning =>
      'Take care: do not hand over cash or a deposit before you have seen the place and agreed the terms in writing.';

  @override
  String get profileVerifiedStudent => 'Verified Student';

  @override
  String get profileVerified => 'Verified';

  @override
  String get profilePushNotifications => 'Push Notifications';

  @override
  String get profilePushEnabled => 'Push notifications enabled';

  @override
  String get profilePushMuted => 'Push notifications muted';

  @override
  String get profileLoggedOut => 'Logged out successfully';

  @override
  String get profileAccountDeleted => 'Account deleted';

  @override
  String get profileDeleteConfirm =>
      'Are you sure you want to permanently delete your UniStay account? Your listings will be removed and your active bookings cancelled. This cannot be undone.';

  @override
  String get profileDeleteFailed =>
      'Could not delete your account. Please try again.';

  @override
  String get profileNameInvalid =>
      'Please enter your full name (2 to 80 characters).';

  @override
  String get profileBudgetInvalid =>
      'Monthly budget must be between EGP 1,000 and EGP 25,000.';

  @override
  String get profileUpdatedWithPassword => 'Profile & password updated!';

  @override
  String get profileUpdated => 'Profile updated successfully!';

  @override
  String get profileSaveFailed => 'Could not save changes. Please try again.';

  @override
  String get profilePhone => 'Phone Number';

  @override
  String get profileUniversity => 'Selected University';

  @override
  String get profileBudget =>
      'Monthly Budget (EGP) — Used for Smart Recommendations';

  @override
  String get profileRoommateGender => 'Preferred Roommate Gender';

  @override
  String get profilePropertyType => 'Preferred Property Type';

  @override
  String get profileNewPassword => 'New Password (optional)';

  @override
  String get profileNewPasswordHint => 'Leave blank to keep current password';

  @override
  String get profileSaveChanges => 'Save Changes';

  @override
  String get notificationsMarkAllRead => 'Mark all read';

  @override
  String get notificationsMarkFailed => 'Could not mark notifications as read.';

  @override
  String get notificationsEmpty => 'No notifications yet';

  @override
  String get notificationsClearAll => 'Clear all';

  @override
  String get notificationsClearTitle => 'Clear all notifications?';

  @override
  String get notificationsClearMessage =>
      'All your notifications will be deleted. You can undo this for a few seconds.';

  @override
  String get notificationsDeleted => 'Notification deleted';

  @override
  String get notificationsCleared => 'Notifications cleared';

  @override
  String get notificationsDeleteFailed => 'Could not delete notifications.';

  @override
  String get notificationsEarlier => 'Earlier';

  @override
  String get commonToday => 'Today';

  @override
  String get commonYesterday => 'Yesterday';

  @override
  String get commonUndo => 'Undo';

  @override
  String get notifWelcomeTitle => 'Welcome to UniStay';

  @override
  String notifWelcomeBody(String name, String role) {
    return 'Hi $name, your $role account is ready.';
  }

  @override
  String get chatLoadOlder => 'Load older messages';

  @override
  String chatListingRemovedLabel(String property) {
    return '$property · listing removed';
  }

  @override
  String get chatListingRemovedNote =>
      'This listing was removed, so new messages cannot be sent here.';

  @override
  String get blockAction => 'Block';

  @override
  String blockConfirmTitle(String name) {
    return 'Block $name?';
  }

  @override
  String get blockConfirmBody =>
      'They can no longer send you messages or booking requests, and what they sent is hidden. Pending requests between you are cancelled or rejected, and unblocking does not restore them. You can unblock them later.';

  @override
  String blockedBanner(String name) {
    return 'You blocked $name.';
  }

  @override
  String get unblockAction => 'Unblock';

  @override
  String blockedPeople(int count) {
    return 'Blocked people ($count)';
  }

  @override
  String blockedDone(String name) {
    return '$name is blocked.';
  }

  @override
  String unblockedDone(String name) {
    return '$name is unblocked.';
  }

  @override
  String get blockFailed => 'Could not update your block list.';

  @override
  String get blockedPeopleTitle => 'Blocked people';

  @override
  String get blockedPeopleEmpty => 'You have not blocked anyone';

  @override
  String get blockedPeopleLoadFailed => 'Could not load your block list.';

  @override
  String get detailBlockLandlord => 'Block landlord';

  @override
  String get detailLandlordBlocked => 'You blocked this landlord';

  @override
  String get notifUnnamedListing => 'a listing';

  @override
  String get notifUnnamedStudent => 'A student';

  @override
  String get notifVisitScheduledTitle => 'Visit scheduled';

  @override
  String notifVisitScheduledBody(String date, String property) {
    return 'Your visit to $property is set for $date.';
  }

  @override
  String get notifBookingSentTitle => 'Request sent';

  @override
  String notifBookingSentBody(String date, String property) {
    return 'Your request for $property on $date was sent.';
  }

  @override
  String get notifNewVisitTitle => 'New visit request';

  @override
  String notifNewVisitBody(
      String date, String property, String student, String time) {
    return '$student wants to visit $property on $date at $time.';
  }

  @override
  String get notifNewBookingTitle => 'New booking request';

  @override
  String notifNewBookingBody(String date, String property, String student) {
    return '$student requested $property from $date.';
  }

  @override
  String get notifBookingStatusTitle => 'Booking update';

  @override
  String notifBookingStatusBody(
      String date, String property, String status, String time) {
    return '$property on $date at $time: $status.';
  }

  @override
  String get notifBookingInvalidTitle => 'Booking cancelled';

  @override
  String notifBookingInvalidBody(String property, String reason) {
    return '$property: $reason.';
  }

  @override
  String get notifListingPublishedTitle => 'Listing published';

  @override
  String notifListingPublishedBody(String property) {
    return '$property is now live.';
  }

  @override
  String get notifListingLimitTitle => 'Listing limit reached';

  @override
  String notifListingLimitBody(String property) {
    return '$property was removed because you reached the listing limit.';
  }

  @override
  String get notifVerificationExpiredTitle => 'Verification expired';

  @override
  String get notifVerificationExpiredBody =>
      'Your approval has expired. Open Profile, then Verification, to send new documents.';

  @override
  String get notifReasonPast => 'the date has passed';

  @override
  String get notifReasonFull => 'the listing is fully booked';

  @override
  String get notifReasonDuplicate => 'you already have an active request';

  @override
  String get notifReasonSlot => 'that visit time is already taken';

  @override
  String get notifReasonRemoved => 'the listing was removed';

  @override
  String get notifReasonUnavailable => 'the listing is not available right now';

  @override
  String get helpTitle => 'Help Center & FAQs';

  @override
  String get helpFaq1Question => 'How do I schedule an apartment visit?';

  @override
  String get helpFaq1Answer =>
      'Open any property page, tap \"Book / Visit\", choose a date and time slot, and submit. The landlord will confirm directly.';

  @override
  String get helpFaq2Question => 'How do Smart Recommendations work?';

  @override
  String get helpFaq2Answer =>
      'UniStay analyzes your monthly budget, selected university, distance, recent searches, and favorites to highlight the best matches on your Home screen. On your device it also learns from what you do with listings; under \"Why these?\" you can switch that off or reset it.';

  @override
  String get helpFaq3Question => 'How do I report a misleading listing?';

  @override
  String get helpFaq3Answer =>
      'Tap the flag icon at the top right of any Property Details screen to notify our safety team.';

  @override
  String get helpContactSupport => 'Contact Support';

  @override
  String helpEmailUs(String email) {
    return 'Email us at $email';
  }

  @override
  String get helpMailSubject => 'UniStay Support Request';

  @override
  String get legalTermsTab => 'Terms & Conditions';

  @override
  String get legalPrivacyTab => 'Privacy Policy';

  @override
  String get legalTerms1 =>
      'UniStay helps university students find off-campus housing. Landlords list rooms and apartments, the listings are shown on a map, and students can request a visit or a stay and message the landlord. UniStay does not take payments, hold deposits or sign rental agreements. Any agreement between a student and a landlord is made offline, directly between them.';

  @override
  String get legalTerms2 =>
      'Use UniStay honestly. Landlords must publish only listings they have the right to offer, with accurate prices, photos and availability. Reviews must describe your own experience. Do not harass anyone, send spam or scams, impersonate another person, or post content that is unlawful or offensive. Visit a property and read its terms before agreeing to anything offline.';

  @override
  String get legalPrivacy1 =>
      'Account: your name, email address, role (student or landlord) and university. Firebase Authentication handles your password, and UniStay does not store it. Profile: optional phone number and photo, your language and your notification setting. Preferences: saved listings, recently viewed listings, recent searches and your monthly budget.';

  @override
  String get legalPrivacy2 =>
      'Listings you publish: title, address, rent, description, photos and the map position. Activity: bookings and visit requests, messages, reviews and reports. A report on a message, a review or a visit or move-in request keeps a copy of what was reported (for a request, its notes, its listing and the two accounts), which only UniStay administrators read. For landlords, we measure how long students waited for an answer to a message or a request, to work out a typical reply time. Each listing counts the students who have sent it a request, and notes who has been counted. Devices: push notification tokens for the devices where you turn notifications on. On Android, crash reports are sent to Firebase Crashlytics. A review keeps a hashed form (SHA-256) of your email address, so the same address cannot review the same listing twice. Verification: if you ask to be verified, photos of your documents (proof of enrolment or a student ID; for landlords a national ID and proof of the right to rent), which only UniStay administrators open. These photos are deleted 30 days after an administrator decides on them; photos that no request waiting for a decision includes, such as ones never sent, are deleted 30 days after they were uploaded. So that administrators can notice a phone number or a document used by more than one account, we also keep a fingerprint (a one-way hash) of your phone number if you have a verification record, and of each document you send. A fingerprint contains no number or picture. The fingerprints of documents are kept after the photos are deleted, until you delete your account. A student\'s approval ends on a 1 October, and new documents are then needed to be verified again. Notifications in the app\'s inbox are deleted 90 days after they were sent. If you have moved in somewhere through UniStay, the students living at the same listing see your first name, the status you choose in My Room and what you put in its shared fridge. If someone raises the fridge alarm, its players see who raised it, what went missing, who has answered and the result; votes are not shown to anyone and are deleted when the case closes. The result is shown for a day and kept until the next alarm there. On the task board they see the tasks you pin or take, what you answer when checking one (counted, not named), your points and your lately finished tasks, until you remove them, delete your account or the board changes after you move out. An item stays until it is taken out or you delete your account; after you move out it is no longer shown, and it is removed at the next change to that fridge.';

  @override
  String verifyBanner(String email) {
    return 'Verify your email ($email) to book, message, review and save listings.';
  }

  @override
  String get verifyResend => 'Resend email';

  @override
  String get verifyIHaveVerified => 'I have verified';

  @override
  String verifySentTo(String email) {
    return 'Verification email sent to $email.';
  }

  @override
  String get verifySendFailed => 'Could not send the email. Please try again.';

  @override
  String get verifyDone => 'Email verified. Thank you!';

  @override
  String get verifyNotYet =>
      'Not verified yet. Open the link in your email first.';

  @override
  String get verifyCheckFailed =>
      'Could not check verification. Please try again.';

  @override
  String get commonTryAgain => 'Try again';

  @override
  String get commonResetFilters => 'Reset Filters';

  @override
  String get commonMapView => 'Map View';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonBack => 'Back';

  @override
  String get commonShare => 'Share';

  @override
  String get commonSave => 'Save';

  @override
  String get commonRemoveFromSaved => 'Remove from saved';

  @override
  String get commonLoadMore => 'Load more';

  @override
  String get commonLoadingDots => 'Loading...';

  @override
  String get commonViewDetails => 'View Details';

  @override
  String get commonGender => 'Gender';

  @override
  String get commonType => 'Type';

  @override
  String get commonPerMonthShort => '/mo';

  @override
  String commonDistanceKm(String km) {
    return '$km km';
  }

  @override
  String priceMonthly(String price) {
    return '$price / month';
  }

  @override
  String priceMonthShort(String price) {
    return '$price / mo';
  }

  @override
  String get homeLoadFailed => 'Could not load listings.';

  @override
  String get homeNoListings => 'No listings yet';

  @override
  String get homeNoListingsSubtitle =>
      'Properties published by landlords on UniStay will appear here.';

  @override
  String homeMatchScore(int score) {
    return '$score% Match';
  }

  @override
  String get badgeFeatured => 'Featured';

  @override
  String badgeInspected(String date) {
    return 'Inspected $date';
  }

  @override
  String detailInspectionNote(String note) {
    return 'Inspection note: $note';
  }

  @override
  String get recReasonNew => 'New on UniStay';

  @override
  String get recReasonBudget => 'Fits your monthly budget';

  @override
  String get recReasonMatchesAllFilters => 'Matches all your filters';

  @override
  String recReasonMatchesSomeFilters(int met, int total) {
    return 'Matches $met of $total of your filters';
  }

  @override
  String recReasonNearUniversity(String university) {
    return 'Near $university';
  }

  @override
  String recReasonNearCampus(String km) {
    return '$km km from campus';
  }

  @override
  String get recReasonRecentSearch => 'Matches your recent search';

  @override
  String recReasonTopRated(String rating) {
    return 'Top rated ($rating★) student housing';
  }

  @override
  String get recReasonAvailable => 'Available student housing';

  @override
  String get recWhy => 'Why these?';

  @override
  String get recWhyIntro => 'These picks are worked out from:';

  @override
  String get recWhyViews => 'Listings you viewed';

  @override
  String get recWhySaves => 'Listings you saved';

  @override
  String get recWhyRequests => 'Your booking and visit requests';

  @override
  String get recWhySearches => 'Your recent searches';

  @override
  String get recWhyBudget => 'Your monthly budget';

  @override
  String get recWhyCampus => 'Your campus';

  @override
  String get recWhyNote =>
      'Your preferred room type and gender, and each listing\'s rating and popularity, count too. The match score shows how well a listing fits you.';

  @override
  String get searchRecent => 'Recent:';

  @override
  String get searchLoadFailed => 'Could not load results.';

  @override
  String searchFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count properties found',
    );
    return '$_temp0';
  }

  @override
  String searchFoundPlus(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count+ properties found',
    );
    return '$_temp0';
  }

  @override
  String get mapSearchHint => 'Search this area';

  @override
  String get mapListView => 'List View';

  @override
  String get mapClosest => 'Closest to Campus';

  @override
  String get mapNoMatches => 'No listings match your search.';

  @override
  String get mapNoLocation => 'None of these listings has a map location yet.';

  @override
  String mapCentered(String property) {
    return 'Centered on $property';
  }

  @override
  String mapUnmapped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count listings have no map location',
    );
    return '$_temp0';
  }

  @override
  String get filtersRentRange => 'Monthly Rent Range';

  @override
  String get filtersAnyPrice => 'Any price';

  @override
  String filtersUpTo(String price) {
    return 'Up to $price';
  }

  @override
  String get filtersPropertyType => 'Room / Property Type';

  @override
  String get filtersFurnishing => 'Furnishing';

  @override
  String get filtersMinRooms => 'Min Rooms';

  @override
  String filtersMinRoomsValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count+ Rooms',
      one: '1+ Room',
    );
    return '$_temp0';
  }

  @override
  String get filtersMaxDistance => 'Max Distance from Campus';

  @override
  String get filtersAnyDistance => 'Any distance';

  @override
  String get filtersFacilities => 'Facilities';

  @override
  String get filtersSelectAll => 'Select all that apply';

  @override
  String get detailTitle => 'Property';

  @override
  String get detailVideo => 'Video';

  @override
  String get detailVideoFailed => 'Could not open the video tour.';

  @override
  String get detailNoPhone => 'The landlord has not added a phone number yet.';

  @override
  String get detailPhoneAfterVisit =>
      'Phone and email appear after an accepted visit';

  @override
  String get contactChat => 'Chat';

  @override
  String get contactEmail => 'Email';

  @override
  String get contactCall => 'Call';

  @override
  String contactChatLandlord(String name) {
    return 'Chat with $name';
  }

  @override
  String contactEmailLandlord(String name) {
    return 'Email $name';
  }

  @override
  String get contactLocked =>
      'You can email, call or message on WhatsApp after the landlord accepts your visit or booking.';

  @override
  String get contactNoEmail => 'The landlord has no email address.';

  @override
  String get contactEmailFailed =>
      'The email address could not be loaded. Try again.';

  @override
  String contactEmailCopied(String email) {
    return 'Address copied: $email';
  }

  @override
  String detailCallNumber(String phone) {
    return 'Call $phone';
  }

  @override
  String get detailShareCopied => 'Property details copied!';

  @override
  String detailShareText(String title, String price, String address) {
    return '$title — $price / month, $address. Found on UniStay.';
  }

  @override
  String get detailPrevPhoto => 'Previous photo';

  @override
  String get detailNextPhoto => 'Next photo';

  @override
  String get reportTooltip => 'Report Listing';

  @override
  String detailLocationLine(String address, String km, String university) {
    return '$address • $km km from $university';
  }

  @override
  String get detailAvailableBeds => 'Beds free now';

  @override
  String detailBedsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Beds',
      one: '1 Bed',
    );
    return '$_temp0';
  }

  @override
  String get detailRooms => 'Rooms in the home';

  @override
  String detailRoomsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Rooms',
      one: '1 Room',
    );
    return '$_temp0';
  }

  @override
  String get detailNearby => 'Nearby Services';

  @override
  String get detailRules => 'Property Rules';

  @override
  String get detailLocation => 'Location on Map';

  @override
  String get detailOpenMap => 'Open Full Map';

  @override
  String get detailPropertyLandlord => 'Property Landlord';

  @override
  String get detailDeposit => 'Deposit: ';

  @override
  String detailRatingLine(String rating, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reviews',
    );
    return '$rating Rating ($_temp0)';
  }

  @override
  String get detailNewNoReviews => 'New · no reviews yet';

  @override
  String get detailReadFeedback => 'Read student feedback or write a review';

  @override
  String cardTypeGender(String type, String gender) {
    return '$type • $gender';
  }

  @override
  String get reviewAlreadyReviewed => 'You reviewed this property';

  @override
  String get reviewNeedsStay =>
      'You can review after an accepted visit or stay';

  @override
  String get reviewsLoadFailed =>
      'Could not load reviews. Please try again later.';

  @override
  String get reviewsEmpty =>
      'No reviews yet. Be the first student to review this property!';

  @override
  String reviewsFromNewest(int count) {
    return 'Averages of the newest $count reviews';
  }

  @override
  String get listingNoLongerAvailable => 'This listing is no longer available.';

  @override
  String get listingNotAvailableNow => 'Not available right now';

  @override
  String get listingNotAvailableNote =>
      'It cannot be booked or contacted from here. Your conversations and accepted requests stay.';

  @override
  String get listingHiddenFromStudents => 'Hidden from students';

  @override
  String get listingHiddenSuspended => 'Because your account is suspended.';

  @override
  String get listingHiddenRevoked => 'Because your approval was withdrawn.';

  @override
  String get listingHiddenExpired => 'Because your approval expired.';

  @override
  String reviewRateTitle(String property) {
    return 'Rate $property';
  }

  @override
  String get reviewHint =>
      'Share your experience with cleanliness, Wi-Fi, and the landlord...';

  @override
  String get reviewPublish => 'Publish Review';

  @override
  String get reviewCommentRequired => 'Please write a short comment.';

  @override
  String get reviewThanks => 'Thank you for your review!';

  @override
  String get reviewPublishFailed => 'Could not publish your review.';

  @override
  String reviewStars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stars',
      one: '1 star',
    );
    return '$_temp0';
  }

  @override
  String reviewCountText(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reviews',
    );
    return '($_temp0)';
  }

  @override
  String get savedEmpty => 'No saved properties yet';

  @override
  String get savedExplore => 'Explore Housing';

  @override
  String savedCompareCount(int count) {
    return 'Compare ($count)';
  }

  @override
  String get compareLimit => 'You can compare up to 3 properties.';

  @override
  String get compareSelected => 'Selected';

  @override
  String get compareAdd => '+ Compare';

  @override
  String get compareTitle => 'Compare Properties';

  @override
  String get compareFeature => 'Feature';

  @override
  String get compareRowRent => 'Monthly Rent';

  @override
  String get compareRowDeposit => 'Deposit';

  @override
  String get compareRowDistance => 'Distance';

  @override
  String get compareRowRating => 'Rating';

  @override
  String get compareRowAmenities => 'Amenities';

  @override
  String compareIncluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count included',
    );
    return '$_temp0';
  }

  @override
  String get compareNeedTwo =>
      'Select at least two saved properties to compare.';

  @override
  String get recentEmpty => 'No recently viewed properties yet';

  @override
  String get recentRemove => 'Remove from recently viewed';

  @override
  String get recentClearAll => 'Clear all';

  @override
  String get recentClearTitle => 'Clear recently viewed?';

  @override
  String get recentClearMessage =>
      'Your viewing history is removed, and recommendations stop learning from it.';

  @override
  String get recentLoadFailed =>
      'Could not load your recently viewed properties.';

  @override
  String get recentUpdateFailed =>
      'Could not update your history. Please try again.';

  @override
  String get homeContinueLooking => 'Continue looking';

  @override
  String get favSaved => 'Saved to your favorites';

  @override
  String get favRemoved => 'Removed from saved properties';

  @override
  String get favFailed => 'Could not update favorites.';

  @override
  String get reportTitle => 'Report Listing or Landlord';

  @override
  String get reportSubmit => 'Submit Report';

  @override
  String get reportChooseReason => 'Please choose a reason for your report.';

  @override
  String get reportSubmitted =>
      'Report submitted. Thank you for keeping UniStay safe.';

  @override
  String get reportSubmitFailed =>
      'Could not submit your report. Please try again.';

  @override
  String get bookingTitle => 'Booking & Visit Scheduling';

  @override
  String get bookingVisitScheduled => 'Visit scheduled successfully!';

  @override
  String get bookingRequestSent => 'Booking request sent to landlord!';

  @override
  String get bookingSendFailed =>
      'Could not send your request. Please try again.';

  @override
  String get bookingKindVisit => 'Schedule Visit';

  @override
  String get bookingKindBooking => 'Send Booking Request';

  @override
  String get bookingPreferredDate => 'Preferred Visit Date';

  @override
  String get bookingMoveInDate => 'Expected Move-in Date';

  @override
  String get bookingSelectSlot => 'Select Time Slot';

  @override
  String get bookingStayDuration => 'Stay Duration (Months)';

  @override
  String get bookingNotesLabel => 'Message to Landlord (Optional)';

  @override
  String get bookingNotesHint => 'Mention any questions or preferences...';

  @override
  String get bookingConfirmVisit => 'Confirm Visit Appointment';

  @override
  String get bookingSubmit => 'Submit Booking Request';

  @override
  String get bookingFullyBooked => 'This property is fully booked';

  @override
  String get rescheduleNewDate => 'New Date';

  @override
  String get rescheduleNewSlot => 'New Time Slot';

  @override
  String get rescheduleSave => 'Save Schedule';

  @override
  String get rescheduleTitleVisit => 'Reschedule Visit';

  @override
  String get rescheduleTitleBooking => 'Reschedule Booking';

  @override
  String bookingUpdatedTo(String status) {
    return 'Updated to $status';
  }

  @override
  String get bookingUpdateFailed => 'Could not update this booking.';

  @override
  String get bookingsUpcoming => 'Upcoming';

  @override
  String get bookingsHistory => 'History';

  @override
  String get bookingsEmptyUpcoming => 'No upcoming requests';

  @override
  String get bookingsEmptyHistory => 'No past requests';

  @override
  String get requestKindBookings => 'Booking requests';

  @override
  String get requestKindVisits => 'Visit requests';

  @override
  String requestsWaiting(String count) {
    return '$count waiting';
  }

  @override
  String requestsTotal(String count) {
    return '$count total';
  }

  @override
  String get requestsNeedsAnswer => 'Needs answer';

  @override
  String get requestsNoneLoadedYet => 'None among the requests loaded so far';

  @override
  String get requestsLoadFailed =>
      'Could not load requests. Check your connection and try again.';

  @override
  String get bookingTypeVisit => 'Visit Request';

  @override
  String get bookingTypeRequest => 'Booking Request';

  @override
  String bookingWhen(String date, String time) {
    return '$date • $time';
  }

  @override
  String bookingWhenMonths(String date, String time, int months) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: '$months mos',
    );
    return '$date • $time • $_temp0';
  }

  @override
  String get bookingReschedule => 'Reschedule';

  @override
  String get bookingCancelTitleVisit => 'Cancel Visit';

  @override
  String get bookingCancelTitleBooking => 'Cancel Booking';

  @override
  String bookingCancelMessage(String kind, String property, String date) {
    return 'Cancel your $kind for $property on $date?';
  }

  @override
  String get bookingKindVisitLower => 'visit';

  @override
  String get bookingKindBookingLower => 'booking';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonAccept => 'Accept';

  @override
  String get commonReject => 'Reject';

  @override
  String get commonChat => 'Chat';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonSignOut => 'Sign out';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get commonAll => 'All';

  @override
  String get landlordDashboardTitle => 'Landlord Dashboard';

  @override
  String landlordWelcomeBack(String name) {
    return 'Welcome back, $name';
  }

  @override
  String get landlordStatTotalListings => 'Total Listings';

  @override
  String get landlordStatPropertyViews => 'Property Views';

  @override
  String get landlordStatTotalFavorites => 'Total Favorites';

  @override
  String get landlordStatPendingRequests => 'Pending Requests';

  @override
  String get landlordListingPerformance => 'Listing Performance';

  @override
  String get landlordManageAll => 'Manage All';

  @override
  String get landlordNoListingsHint =>
      'No listings yet. Add your first property, or load the sample listings to try UniStay.';

  @override
  String get landlordLoadSampleListings => 'Load sample listings';

  @override
  String get landlordSamplesPublished => 'Sample listings published!';

  @override
  String get landlordSamplesFailed => 'Could not load sample listings.';

  @override
  String landlordViewsFavorites(String views, String favorites) {
    return '$views views • $favorites ♥';
  }

  @override
  String get landlordPropertyUpdated => 'Property updated!';

  @override
  String get landlordUpdateListingFailed => 'Could not update the listing.';

  @override
  String get landlordDeleteListingTitle => 'Delete Listing';

  @override
  String landlordDeleteListingMessage(String title) {
    return 'Remove \"$title\" permanently?';
  }

  @override
  String get landlordListingDeleted => 'Listing deleted';

  @override
  String get landlordDeleteListingFailed => 'Could not delete the listing.';

  @override
  String get landlordDeleteReviewedTitle => 'This listing has reviews';

  @override
  String landlordDeleteReviewedMessage(String title) {
    return '\"$title\" cannot be deleted while it has reviews. Mark it full instead to stop new requests.';
  }

  @override
  String get landlordDeleteReviewedFull =>
      'This listing has reviews, so it cannot be deleted. It is already marked full.';

  @override
  String landlordMyPropertiesTitle(String count) {
    return 'My Properties ($count)';
  }

  @override
  String get landlordNoPropertiesTitle => 'No properties yet';

  @override
  String get landlordNoPropertiesSubtitle =>
      'Publish your first listing to start receiving requests.';

  @override
  String get landlordMarkAvailable => 'Mark Available';

  @override
  String get landlordMarkFull => 'Mark Full';

  @override
  String get landlordMyProperties => 'My Properties';

  @override
  String get landlordBookingRequests => 'Booking Requests';

  @override
  String get landlordNoRequestsInView => 'No requests in this view';

  @override
  String get landlordRequestUpdateFailed => 'Could not update this request.';

  @override
  String get landlordRequestsTitle => 'Booking & Visit Requests';

  @override
  String get landlordVisitRequest => 'Visit Request';

  @override
  String get landlordBookingRequest => 'Booking Request';

  @override
  String get landlordStudentPrefix => 'Student: ';

  @override
  String get landlordEditProperty => 'Edit Property';

  @override
  String get landlordListingGone => 'This listing no longer exists.';

  @override
  String get landlordFormMissingFields => 'Please fill in title and address.';

  @override
  String get landlordFormRentInvalid =>
      'Monthly rent must be a whole number from 1 to 1,000,000.';

  @override
  String get landlordFormDepositInvalid =>
      'Deposit must be a whole number from 0 to 1,000,000.';

  @override
  String get landlordFormPlacePin => 'Please place the listing on the map.';

  @override
  String get landlordFormVideoLink =>
      'The tour video link must start with http:// or https://.';

  @override
  String get landlordFormPhotoLink =>
      'Photo links must start with http:// or https://';

  @override
  String landlordFormPhotoLimit(int count) {
    return 'You can add up to $count photos.';
  }

  @override
  String landlordFormPhotosAdded(String added, String limit) {
    return 'Added $added photos. The limit is $limit.';
  }

  @override
  String get landlordFormPhotosUploaded => 'Photos uploaded';

  @override
  String get landlordFormPhotoUploadFailed =>
      'Photo upload failed. Check Firebase Storage setup.';

  @override
  String get landlordFormSaveFailed =>
      'Could not save the listing. Please try again.';

  @override
  String get landlordNewPropertyPublished => 'New property published!';

  @override
  String get landlordFormTitleHint =>
      'Property Title (e.g., Nile View Student Flat)';

  @override
  String get landlordFormAddressHint => 'Full Address / Area';

  @override
  String get landlordFormRentLabel => 'Monthly Rent (EGP)';

  @override
  String get landlordFormDepositLabel => 'Deposit (EGP)';

  @override
  String get landlordFormExampleAmount => 'e.g. 3500';

  @override
  String get landlordGenderAny => 'Gender: Any';

  @override
  String landlordGenderOnly(String gender) {
    return '$gender Only';
  }

  @override
  String get landlordFormRooms => 'Rooms';

  @override
  String get landlordFormAvailableBeds => 'Available Beds';

  @override
  String get landlordFormPhotosHint =>
      'Photos (up to 10). The first one is the cover.';

  @override
  String get landlordFormRemovePhoto => 'Remove photo';

  @override
  String get landlordFormUploading => 'Uploading...';

  @override
  String get landlordFormUploadPhotos => 'Upload photos';

  @override
  String get landlordFormAddUrl => 'Add URL';

  @override
  String get landlordFormPhotoLinkHint => 'https://... photo link';

  @override
  String get landlordFormVideoLabel => 'Property Tour Video URL (Optional)';

  @override
  String get landlordFormCostsLabel =>
      'Additional Costs & Rules (comma separated)';

  @override
  String get landlordFormCostsHint => 'Wi-Fi included; electricity metered';

  @override
  String get landlordFormRulesHint => 'No smoking, Quiet hours after 11 PM';

  @override
  String get landlordFormLocationLabel =>
      'Listing location (tap the map to place the pin)';

  @override
  String get landlordFormPlacePinHint =>
      'Place the pin to calculate the distance from campus.';

  @override
  String landlordFormDistance(String km) {
    return 'Distance from campus: $km km';
  }

  @override
  String get landlordFormAmenities => 'Amenities';

  @override
  String get landlordFormDescriptionHint =>
      'Describe the property, environment, and nearby facilities...';

  @override
  String get landlordFormSaveChanges => 'Save Property Changes';

  @override
  String get landlordFormPublish => 'Publish Property';

  @override
  String get adminSignInCheckFailed =>
      'Could not check your sign-in state. Please reload.';

  @override
  String get adminAccessCheckFailed => 'Could not verify your admin access.';

  @override
  String get adminNotAdministrator => 'This account is not an administrator.';

  @override
  String get adminVerificationSent => 'Verification email sent.';

  @override
  String get adminVerifyTitle =>
      'Verify your email to use the admin dashboard.';

  @override
  String get adminSendVerification => 'Send verification email';

  @override
  String get adminSignOutFailed => 'Could not sign out. Please try again.';

  @override
  String get adminNavOverview => 'Overview';

  @override
  String get adminComingSoon => 'Coming soon';

  @override
  String get adminNavReports => 'Reports';

  @override
  String get adminNavListings => 'Listings';

  @override
  String get adminNavReviews => 'Reviews';

  @override
  String get adminLoginSubtitle => 'Sign in with an administrator account.';

  @override
  String get adminSplashTagline => 'Administration';

  @override
  String get adminEmailLabel => 'Email';

  @override
  String get adminEnterValidEmail => 'Enter a valid email address.';

  @override
  String get adminEnterPassword => 'Enter your password.';

  @override
  String get adminSignInFailed => 'Sign-in failed. Please try again.';

  @override
  String get adminSignIn => 'Sign in';

  @override
  String get adminTotalsFailed => 'Could not load the totals.';

  @override
  String get adminPlatformTotals => 'Platform totals';

  @override
  String get adminStatUsers => 'Users';

  @override
  String get adminStatListings => 'Listings';

  @override
  String get adminStatBookings => 'Bookings';

  @override
  String get adminStatReviews => 'Reviews';

  @override
  String get adminStatOpenReports => 'Open reports';

  @override
  String get adminOpenSupportTickets => 'Open support tickets';

  @override
  String get adminAnsweredSupportTickets => 'Answered support tickets';

  @override
  String get adminDeleteReviewTitle => 'Delete this review?';

  @override
  String adminDeleteReviewMessage(String name) {
    return 'The review by $name will be removed and the listing rating updated. This cannot be undone.';
  }

  @override
  String get adminReviewDeleted => 'Review deleted.';

  @override
  String get adminReviewDeleteFailed =>
      'Could not delete the review. Please try again.';

  @override
  String get adminReviewsLoadFailed => 'Could not load reviews.';

  @override
  String get adminNoReviews => 'No reviews yet.';

  @override
  String adminListingId(String id) {
    return 'Listing ID: $id';
  }

  @override
  String get adminListingsLoadFailed => 'Could not load listings.';

  @override
  String get adminListingFeatured => 'Listing featured.';

  @override
  String get adminListingUnfeatured => 'Listing unfeatured.';

  @override
  String get adminListingUpdateFailed =>
      'Could not update the listing. Please try again.';

  @override
  String get adminDeleteListingTitle => 'Delete this listing?';

  @override
  String adminDeleteListingMessage(String title) {
    return '\"$title\" and its photos will be deleted. This cannot be undone.';
  }

  @override
  String get adminListingDeleted => 'Listing deleted.';

  @override
  String get adminListingDeleteFailed =>
      'Could not delete the listing. Please try again.';

  @override
  String get adminNoListings => 'No listings yet.';

  @override
  String adminListingPrice(String address, String price) {
    return '$address · $price/month';
  }

  @override
  String adminListingMeta(
      String landlord, String rating, String reviews, String views) {
    return 'Landlord: $landlord · $rating rating ($reviews reviews) · $views views';
  }

  @override
  String get adminFeature => 'Feature';

  @override
  String get adminUnfeature => 'Unfeature';

  @override
  String get adminMarkInspected => 'Mark inspected';

  @override
  String get adminRemoveInspection => 'Remove inspection';

  @override
  String get adminInspectTitle => 'Mark as inspected';

  @override
  String get adminInspectMessage =>
      'Every user can see the date and the note on the listing. The mark is removed if the owner changes the title, address, university or map pin.';

  @override
  String get adminInspectionDate => 'Date of inspection';

  @override
  String get adminInspectionNote => 'Short note';

  @override
  String get adminInspectionNoteRequired => 'Write a short note first.';

  @override
  String get adminRemoveInspectionTitle => 'Remove the inspection mark?';

  @override
  String adminRemoveInspectionMessage(String title) {
    return '\"$title\" will no longer show as inspected.';
  }

  @override
  String get adminListingInspected => 'Listing marked inspected.';

  @override
  String get adminInspectionRemoved => 'Inspection mark removed.';

  @override
  String get adminListingChanged =>
      'This listing changed since it was loaded. Check it again before marking it.';

  @override
  String get adminReportResolved => 'Report resolved.';

  @override
  String get adminReportResolveFailed =>
      'Could not resolve the report. Please try again.';

  @override
  String get adminListingAlreadyRemoved =>
      'This listing was already removed. Report resolved.';

  @override
  String get adminRemoveListingTitle => 'Remove this listing?';

  @override
  String adminRemoveListingMessage(
      String title, String address, String landlord) {
    return '\"$title\"\n$address\nLandlord: $landlord\nThe listing and its photos will be deleted and this report resolved. This cannot be undone.';
  }

  @override
  String adminRemoveListingMessageRetitled(
      String title, String address, String landlord, String reportTitle) {
    return '\"$title\"\n$address\nLandlord: $landlord\nThe report was filed under the title \"$reportTitle\". The listing and its photos will be deleted and this report resolved. This cannot be undone.';
  }

  @override
  String get adminListingRemovedAndResolved =>
      'Listing removed and report resolved.';

  @override
  String get adminRemoveListingFailed =>
      'Could not remove the listing. Please try again.';

  @override
  String get adminRemoveListingButton => 'Remove listing';

  @override
  String get adminResolve => 'Resolve';

  @override
  String get adminStatusOpen => 'Open';

  @override
  String get adminStatusResolved => 'Resolved';

  @override
  String adminReportedOn(String date) {
    return 'Reported $date';
  }

  @override
  String get adminNoReports => 'No reports yet.';

  @override
  String get adminReportsLoadFailed => 'Could not load reports.';

  @override
  String get deletedUser => 'Deleted user';

  @override
  String get chatPeerDeleted =>
      'This person deleted their account, so new messages cannot be sent.';

  @override
  String get failureNotAccepted =>
      'Not sent. This person may not be accepting your messages, or your account is temporarily limited.';

  @override
  String get failureReplyNotAccepted =>
      'Not sent. If this student has only just written to you or sent a request, try again in a few seconds. Otherwise they may not be accepting your messages, or your account is temporarily limited.';

  @override
  String get failureMessageAlreadyReported =>
      'This message was already reported, or it cannot be reported now.';

  @override
  String get failureReviewAlreadyReported =>
      'This review was already reported, or it cannot be reported now.';

  @override
  String get landlordCancelRequestTitle => 'Cancel this request?';

  @override
  String get landlordCancelRequestBody =>
      'The student will see that the request was cancelled. This cannot be undone.';

  @override
  String get landlordCancelRequestAction => 'Cancel request';

  @override
  String get landlordRejectRequestTitle => 'Reject this request?';

  @override
  String get landlordRejectRequestBody =>
      'The student will see that the request was rejected. This cannot be undone.';

  @override
  String get landlordRequestCancelled => 'Request cancelled.';

  @override
  String get chatReportMessage => 'Report message';

  @override
  String get messageReasonAbusive => 'Abusive or offensive message';

  @override
  String get messageReasonSpam => 'Spam or scam';

  @override
  String get messageReasonHarassment => 'Harassment or threats';

  @override
  String get messageReportSubmitted =>
      'Message reported. Thank you for keeping UniStay safe.';

  @override
  String get reviewReport => 'Report';

  @override
  String get reviewReportTitle => 'Report review';

  @override
  String get reviewReasonAbusive => 'Abusive or offensive review';

  @override
  String get reviewReasonFalse => 'False or misleading review';

  @override
  String get reviewReportSubmitted =>
      'Review reported. Thank you for keeping UniStay safe.';

  @override
  String get adminMessageReports => 'Message reports';

  @override
  String adminMessageReportMeta(String date, String reason) {
    return 'Reported $date · Reason: $reason';
  }

  @override
  String get adminMessageDelete => 'Delete message';

  @override
  String get adminMessageDeleteMessage =>
      'The message will be deleted for both people and the report marked resolved. This cannot be undone.';

  @override
  String get adminMessageDeleted => 'Message deleted and report resolved.';

  @override
  String get adminMessageDeleteFailed =>
      'Could not delete the message. Please try again.';

  @override
  String get adminReportDismiss => 'Dismiss';

  @override
  String get adminReportDismissed => 'Report dismissed.';

  @override
  String get adminReportDismissFailed =>
      'Could not dismiss the report. Please try again.';

  @override
  String get adminNoMessageReports => 'No message reports.';

  @override
  String get adminStatusDismissed => 'Dismissed';

  @override
  String get adminReviewReports => 'Review reports';

  @override
  String adminReviewReportMeta(String date, String reason) {
    return 'Reported $date · Reason: $reason';
  }

  @override
  String adminReportedBy(String name) {
    return 'Reported by $name';
  }

  @override
  String get adminNoReviewReports => 'No review reports.';

  @override
  String get adminReviewReportDelete => 'Delete review';

  @override
  String get adminReviewReportDeleteMessage =>
      'The review will be deleted, the listing\'s rating updated and this report closed. This cannot be undone.';

  @override
  String get adminReviewReportDeleted => 'Review deleted and report resolved.';

  @override
  String get adminReviewReportGone =>
      'This review was already removed or replaced. Report resolved.';

  @override
  String get adminReviewAlreadyRemoved =>
      'This review was already removed or replaced, so nothing was deleted.';

  @override
  String get pushBlocked =>
      'Notifications are turned off for UniStay on this device. Allow them in your phone\'s settings, then turn this on again.';

  @override
  String get pushUnavailable =>
      'Push notifications are not available on this device.';

  @override
  String get profilePushVerifyFirst =>
      'Push notifications are saved. Verify your email to start receiving them on this device.';

  @override
  String get mapZoomIn => 'Zoom in';

  @override
  String get mapZoomOut => 'Zoom out';

  @override
  String get adminListingReports => 'Listing reports';

  @override
  String get legalTermsHeading1 => 'What UniStay is';

  @override
  String get legalTermsHeading2 => 'Acceptable use';

  @override
  String get legalTermsHeading3 => 'Reports, moderation and blocking';

  @override
  String get legalTermsHeading4 => 'Account deletion';

  @override
  String get legalTermsHeading5 => 'Information in listings';

  @override
  String get legalTerms3 =>
      'Any signed-in user can report a listing, a review or a message. Our team reviews reports and may remove a listing, a message or a review, and may limit an account that breaks these terms. You can block someone: they can no longer message you or send you booking requests, and pending requests between you are closed.';

  @override
  String get legalTerms4 =>
      'You can delete your account from your profile. Your listings are removed and your active bookings are cancelled. Your name, photo, phone number and notes are removed from your reviews, bookings and messages. Ratings, review text, booking history and the messages you sent remain, so the other person keeps their record.';

  @override
  String get legalTerms5 =>
      'Listing details come from landlords. UniStay shows them as entered and does not verify every detail against the property.';

  @override
  String get legalPrivacyHeading1 => 'What we collect';

  @override
  String get legalPrivacyHeading2 => 'Listings, activity and devices';

  @override
  String get legalPrivacyHeading3 => 'Third parties';

  @override
  String get legalPrivacyHeading4 => 'What others see';

  @override
  String get legalPrivacyHeading5 => 'Deleting your account';

  @override
  String get legalPrivacyHeading6 => 'Your choices';

  @override
  String get legalPrivacy3 =>
      'UniStay uses Google Firebase for sign-in, the database, file storage, notifications, crash reports and app checks. Maps are shown with OpenStreetMap tiles. Walking routes come from an OpenStreetMap routing service, which is sent only the positions of the university and the listing. To verify your email address, UniStay may email you a code through Google\'s Gmail; only a scrambled copy of the code is kept, for a short time. These services receive the data they need to do their job.';

  @override
  String get legalPrivacy4 =>
      'Other users see your name and photo, the details of your requests and messages, and your reviews. Landlords see the requests and messages for their listings. A landlord you have messaged or sent a request to also sees your university, when you joined and whether your account is verified. Once a landlord has answered often enough, their typical reply time is shown to signed-in users. After a landlord accepts a student\'s visit or move-in request, that student can see the phone number given for the listing and the landlord\'s email address. What you write to support is read by UniStay\'s administrators and deleted with your account.';

  @override
  String get legalPrivacy5 =>
      'Deleting your account removes your listings, cancels your active bookings, and deletes your notifications, devices and blocked list. Your name, photo, phone number and notes are removed from your reviews, bookings and messages; ratings, review text, booking history and sent messages remain. Reports about messages, reviews and requests are kept with their copy of the reported text, a request\'s notes included, so that administrators can still act on them. A landlord\'s reply times are deleted, as is the note that a listing counted your requests (the count itself stays). Your verification record, its documents and the fingerprints of your phone number and documents are deleted.';

  @override
  String get actionTitle => 'UniStay account';

  @override
  String get actionInvalidCode =>
      'This link has expired or was already used. Open UniStay and request a new email.';

  @override
  String get actionFailed => 'Something went wrong. Please try again.';

  @override
  String get actionVerifyTitle => 'Verify your email';

  @override
  String actionAccountFor(String email) {
    return 'Account: $email';
  }

  @override
  String get actionVerifyExplain =>
      'Only the person who created this account should verify it. Enter its password to confirm.';

  @override
  String get actionPasswordLabel => 'Password';

  @override
  String get actionVerifyButton => 'Verify email';

  @override
  String get actionWrongPassword =>
      'Incorrect password. The email has not been verified.';

  @override
  String get actionNotYourAccount =>
      'If you did not create this account, do not verify it. Use \'Forgot password\' to take it over.';

  @override
  String get actionSendReset => 'Send password reset email';

  @override
  String actionResetSentTo(String email) {
    return 'A password reset email was sent to $email.';
  }

  @override
  String get actionVerifiedBody =>
      'Your email is verified. Go back to UniStay to continue.';

  @override
  String get actionResetTitle => 'Choose a new password';

  @override
  String get actionNewPassword => 'New password';

  @override
  String get actionConfirmPassword => 'Confirm new password';

  @override
  String get actionSetPassword => 'Set new password';

  @override
  String get actionPasswordMismatch => 'The passwords do not match.';

  @override
  String get actionResetDone =>
      'Your password was changed. Sign in with the new password.';

  @override
  String get actionRecoverTitle => 'Restore your email';

  @override
  String actionRecoverBody(String email) {
    return 'Your account email will be restored to $email. If you did not make this change, restore your email.';
  }

  @override
  String get actionRestoreButton => 'Restore email';

  @override
  String get actionRestoredBody =>
      'Your email was restored. Sign in with it from now on.';

  @override
  String actionRestoredHint(String email) {
    return 'Someone else may know this account\'s password. Send a password reset to $email to change it.';
  }

  @override
  String get actionUnsupported =>
      'This link is not supported. Nothing was changed.';

  @override
  String actionSignedInAs(String email) {
    return 'This browser is now signed in as $email.';
  }

  @override
  String get actionOtherMethodsTitle =>
      'This account also has these other sign-in methods:';

  @override
  String get actionOtherMethodsHint => 'If you did not add these, remove them.';

  @override
  String get actionRemoveOtherMethods => 'Remove other sign-in methods';

  @override
  String get actionOtherMethodsRemoved =>
      'The other sign-in methods were removed.';

  @override
  String get actionBackToApp => 'Back to UniStay';

  @override
  String get firebaseSetupTitle => 'Firebase is not set up for this platform';

  @override
  String firebaseSetupBody(String folder) {
    return 'Run `flutterfire configure` in the $folder folder, then start the app again.';
  }

  @override
  String get legalPrivacy6 =>
      'You can edit your profile, change the language and notification settings, block people, and delete your account at any time from the Profile screen.';

  @override
  String get adminNavVerifications => 'Verifications';

  @override
  String get adminNavUsers => 'Users';

  @override
  String get adminNavBookings => 'Bookings';

  @override
  String get adminNavActivity => 'Activity log';

  @override
  String get adminNavBilling => 'Money';

  @override
  String get adminToggleTheme => 'Toggle dark mode';

  @override
  String get adminClose => 'Close';

  @override
  String get adminOverviewSubtitle =>
      'What is on the platform and what needs you.';

  @override
  String get adminAttention => 'Needs attention';

  @override
  String get adminAllClear => 'Nothing is waiting for you.';

  @override
  String get adminPendingVerifications => 'Pending verifications';

  @override
  String get adminOpenListingReports => 'Open listing reports';

  @override
  String get adminOpenMessageReports => 'Open message reports';

  @override
  String get adminOpenReviewReports => 'Open review reports';

  @override
  String get adminSuspendedAccounts => 'Suspended accounts';

  @override
  String get adminChartBookings => 'Requests by status';

  @override
  String get adminChartAvailability => 'Listings by availability';

  @override
  String get adminChartRoles => 'Accounts by role';

  @override
  String get adminChartListingModeration => 'Listing moderation';

  @override
  String get adminChartUniversities => 'Listings by university';

  @override
  String get adminHiddenListings => 'Hidden listings';

  @override
  String get adminPausedListings => 'Paused listings';

  @override
  String get adminFeaturedListings => 'Featured listings';

  @override
  String adminFeaturedCount(String count) {
    return 'Featured listings: $count';
  }

  @override
  String get adminBreakdownFailed => 'Could not load the charts.';

  @override
  String get adminRecentActivity => 'Recent activity';

  @override
  String get adminNoActivity => 'No admin actions yet.';

  @override
  String get adminActivityLoadFailed => 'Could not load the activity log.';

  @override
  String get adminActivitySubtitle => 'Actions taken through this dashboard.';

  @override
  String get adminUsersSubtitle =>
      'Search accounts, check their activity and act on them.';

  @override
  String get adminSearchUsers => 'Search by name, email or phone';

  @override
  String get adminFilterStudents => 'Students';

  @override
  String get adminFilterLandlords => 'Landlords';

  @override
  String get adminFilterAdministrators => 'Administrators';

  @override
  String get adminFilterPending => 'Awaiting review';

  @override
  String get adminFilterSuspended => 'Suspended';

  @override
  String get adminUsersLoadFailed => 'Could not load accounts.';

  @override
  String get adminNoUsers => 'No accounts match.';

  @override
  String get adminSuspended => 'Suspended';

  @override
  String get adminSuspend => 'Suspend account';

  @override
  String get adminRestore => 'Restore account';

  @override
  String get adminSuspendTitle => 'Suspend this account?';

  @override
  String get adminSuspendEffect =>
      'A suspended account cannot publish or edit listings, book, review, message or report. A landlord\'s listings are hidden from students until the account is restored. Existing conversations, accepted bookings and other content stay.';

  @override
  String get adminUserSuspended => 'Account suspended.';

  @override
  String get adminUserRestored => 'Account restored.';

  @override
  String get adminActionFailed => 'That did not work. Please try again.';

  @override
  String get adminCannotSuspendSelf => 'You cannot suspend your own account.';

  @override
  String get adminReasonLabel => 'Reason';

  @override
  String get adminReasonRequired => 'Write a reason first.';

  @override
  String get adminNoteLabel => 'Note to the account holder';

  @override
  String get adminUserPhone => 'Phone';

  @override
  String get adminUserUniversity => 'University';

  @override
  String get adminUserBudget => 'Monthly budget';

  @override
  String get adminUserLanguage => 'Language';

  @override
  String get adminNotProvided => 'Not provided';

  @override
  String get adminSectionVerification => 'Verification';

  @override
  String get adminSectionListings => 'Listings';

  @override
  String get adminSectionBookings => 'Requests';

  @override
  String get adminSectionReviews => 'Reviews written';

  @override
  String get adminSectionReports => 'Reports about their listings';

  @override
  String get adminNothingHere => 'Nothing here.';

  @override
  String get adminUserActivityFailed =>
      'Could not load this account\'s activity.';

  @override
  String get adminVerificationNone => 'Not submitted';

  @override
  String get adminVerificationPending => 'Pending review';

  @override
  String get adminVerificationApproved => 'Approved';

  @override
  String get adminVerificationResubmit => 'Needs resubmission';

  @override
  String get adminVerificationRejected => 'Rejected';

  @override
  String get adminVerificationRevoked => 'Revoked';

  @override
  String get adminVerificationExpired => 'Expired';

  @override
  String get adminApprove => 'Approve';

  @override
  String get adminAskResubmit => 'Ask to resubmit';

  @override
  String get adminReject => 'Reject';

  @override
  String get adminRevoke => 'Revoke';

  @override
  String get adminDecisionSaved => 'Decision saved.';

  @override
  String get adminVerificationsSubtitle =>
      'Approve or turn down accounts that asked to be verified.';

  @override
  String get adminVerificationNotice =>
      'Students and landlords send documents from the apps. Only administrators can open them.';

  @override
  String get adminVerificationsLoadFailed => 'Could not load verifications.';

  @override
  String get adminNoVerifications => 'No records in this state.';

  @override
  String adminSubmittedOn(String date) {
    return 'Submitted $date';
  }

  @override
  String adminReviewedOn(String date) {
    return 'Decided $date';
  }

  @override
  String adminApprovalEnds(String date) {
    return 'Approval ends $date';
  }

  @override
  String adminApprovalEnded(String date) {
    return 'Approval ended $date';
  }

  @override
  String adminDocuments(String names) {
    return 'Documents: $names';
  }

  @override
  String get adminNoDocuments => 'No documents listed';

  @override
  String get adminDocumentsDeleted =>
      'Documents were deleted 30 days after the decision.';

  @override
  String get adminSamePhone => 'Same phone as another account';

  @override
  String get adminSameDocument => 'Same document as another account';

  @override
  String get adminReuseNotice =>
      'A warning for you to check, which blocks nothing. There can be a good reason, for example two relatives.';

  @override
  String get adminReuseMore => 'More accounts share this than are listed here.';

  @override
  String get adminReuseNoProfile => 'This account has no profile';

  @override
  String get adminReuseCheckFailed =>
      'Could not check for a reused phone number or document.';

  @override
  String adminNoteShown(String note) {
    return 'Note: $note';
  }

  @override
  String get adminBookingsSubtitle =>
      'Every booking and visit request, newest first.';

  @override
  String get adminBookingsLoadFailed => 'Could not load requests.';

  @override
  String get adminNoBookings => 'No requests match.';

  @override
  String get adminKindVisit => 'Visit';

  @override
  String get adminKindBooking => 'Booking';

  @override
  String adminBookingParties(String student, String landlord) {
    return 'Student: $student · Landlord: $landlord';
  }

  @override
  String adminBookingWhen(String date, String time) {
    return '$date · $time';
  }

  @override
  String get adminDeleteBookingTitle => 'Delete this request?';

  @override
  String get adminDeleteBookingMessage =>
      'It is removed for both the student and the landlord. This cannot be undone.';

  @override
  String get adminBookingDeleted => 'Request deleted.';

  @override
  String get adminSearchBookings => 'Search by listing, student or landlord';

  @override
  String get adminSearchListings => 'Search by title, area or landlord';

  @override
  String get adminNoListingsMatch => 'No listing matches in the loaded pages.';

  @override
  String get adminShowDetails => 'Details';

  @override
  String get adminHideDetails => 'Hide details';

  @override
  String get adminListingType => 'Type';

  @override
  String get adminListingAvailability => 'Availability';

  @override
  String get adminListingDeposit => 'Deposit';

  @override
  String get adminListingPhotosUnavailable =>
      'Photo review is not available through the API yet.';

  @override
  String get adminSearchReviews => 'Search by student, listing or comment';

  @override
  String get adminNoReviewsMatch => 'No review matches.';

  @override
  String get adminViewListing => 'View listing';

  @override
  String get adminListingGone => 'That listing no longer exists.';

  @override
  String get adminLogVerificationApproved => 'Approved verification';

  @override
  String get adminLogVerificationResubmit => 'Asked to resubmit';

  @override
  String get adminLogVerificationRejected => 'Rejected verification';

  @override
  String get adminLogVerificationRevoked => 'Revoked verification';

  @override
  String get adminLogUserSuspended => 'Suspended account';

  @override
  String get adminLogUserRestored => 'Restored account';

  @override
  String get adminLogListingFeatured => 'Featured listing';

  @override
  String get adminLogListingUnfeatured => 'Unfeatured listing';

  @override
  String get adminLogListingDeleted => 'Deleted listing';

  @override
  String get adminLogListingInspected => 'Marked listing inspected';

  @override
  String get adminLogListingInspectionRemoved => 'Removed inspection mark';

  @override
  String get adminLogBookingDeleted => 'Deleted request';

  @override
  String get adminLogReviewDeleted => 'Deleted review';

  @override
  String get adminLogReportResolved => 'Resolved report';

  @override
  String get adminLogMessageDeleted => 'Deleted message';

  @override
  String get adminLogMessageReportDismissed => 'Dismissed message report';

  @override
  String get adminLogReviewReportDismissed => 'Dismissed review report';

  @override
  String get adminLogUnknown => 'Other action';

  @override
  String get recReasonSimilarSaved => 'Like places you saved';

  @override
  String get recReasonSimilarViewed => 'Like places you viewed';

  @override
  String get recReasonPreferredType => 'Your preferred type';

  @override
  String get assistantTitle => 'UniStay Assistant';

  @override
  String get assistantSubtitle => 'Do not share personal details here.';

  @override
  String get assistantGreeting =>
      'Hi! Tell me your budget, university or the kind of room you want, or ask how the app works.';

  @override
  String get assistantInputHint => 'Ask about housing or the app';

  @override
  String get assistantSend => 'Send';

  @override
  String get assistantOpen => 'Ask the assistant';

  @override
  String get assistantTyping => 'The assistant is answering';

  @override
  String assistantDistance(String km) {
    return '$km km from campus';
  }

  @override
  String get assistantSuggestBudget => 'Rooms under 3000 near Cairo University';

  @override
  String get assistantSuggestGirls => 'Apartment for girls with Wi-Fi';

  @override
  String get assistantSuggestVisit => 'How do I book a visit?';

  @override
  String get assistantSuggestSafety => 'Is it safe to pay a deposit?';

  @override
  String get failureAssistantBusy =>
      'Too many messages. Try again in a few minutes.';

  @override
  String get failureAssistantDailyLimit =>
      'You have reached today\'s limit of assistant messages. Try again tomorrow.';

  @override
  String get failureAssistantFailed =>
      'The assistant is not available right now. Please try again.';

  @override
  String get failureVerificationRequired =>
      'This needs an approved verification. Open Profile, then Verification.';

  @override
  String get failureVerificationDocuments =>
      'Please add the documents that are asked for.';

  @override
  String get failureVerificationRefused =>
      'Your documents could not be submitted. Check your verification status and try again.';

  @override
  String get documentEnrolment => 'Proof of enrolment';

  @override
  String get documentStudentId => 'Student ID';

  @override
  String get documentNationalId => 'National ID';

  @override
  String get documentRightToRent => 'Proof of right to rent';

  @override
  String get verificationTitle => 'Verification';

  @override
  String get verificationBannerStudent =>
      'Verification is required to book, message and review.';

  @override
  String get verificationBannerLandlord =>
      'Verification is required to publish listings and send messages.';

  @override
  String get verificationBannerOpen => 'Open Verification';

  @override
  String get verificationStatusNone => 'You have not sent your documents yet.';

  @override
  String get verificationStatusPending =>
      'An administrator will check your documents. The result appears here.';

  @override
  String get verificationStatusApproved => 'Your account is verified.';

  @override
  String get verificationStatusResubmit =>
      'New documents are needed. Read the note and send them again.';

  @override
  String get verificationStatusRejected =>
      'Your request was turned down. You can send new documents.';

  @override
  String get verificationStatusRevoked =>
      'Your verification was withdrawn. Contact support if you think this is wrong.';

  @override
  String get verificationStatusExpired =>
      'Your approval has expired. Send new documents to be verified again.';

  @override
  String get verificationStatusLapsed =>
      'Your approval has expired. You can send new documents within a day.';

  @override
  String verificationValidUntil(String date) {
    return 'Your approval ends on $date.';
  }

  @override
  String verificationExpiredOn(String date) {
    return 'Your approval expired on $date.';
  }

  @override
  String get verificationDocumentsDeleted =>
      'Your documents were deleted 30 days after the decision.';

  @override
  String verificationAdminNote(String note) {
    return 'Note from the administrator: $note';
  }

  @override
  String get verificationPrivacyTitle => 'Who sees these files';

  @override
  String get verificationPrivacyBody =>
      'Only UniStay administrators can open them, to check who you are and, for landlords, that you may rent the property out. Students and landlords never see them. They are deleted 30 days after an administrator decides on them, or sooner if you delete your account. A fingerprint of each file, which contains no picture, and one of your phone number let administrators notice if another account uses the same. The fingerprints of files stay after the files are deleted, until you delete your account.';

  @override
  String get verificationAskStudent =>
      'Add a photo of your proof of enrolment or of your student ID.';

  @override
  String get verificationAskLandlord =>
      'Add photos of your national ID and of your proof of right to rent the property, such as a title deed or a lease that allows subletting.';

  @override
  String get verificationAddPhoto => 'Add photo';

  @override
  String get verificationRemovePhoto => 'Remove photo';

  @override
  String verificationPhotoCount(int count, int max) {
    return '$count of $max photos. JPG, PNG, WebP or GIF, under 8 MB each.';
  }

  @override
  String get verificationSubmit => 'Send for review';

  @override
  String get verificationSubmitted =>
      'Documents sent. An administrator will check them.';

  @override
  String get verificationSubmitFailed =>
      'Could not send your documents. Please try again.';

  @override
  String get verificationPickFailed => 'Could not open that photo.';

  @override
  String get verificationLoadFailed =>
      'Could not load your verification status.';

  @override
  String get adminEnforceTitle => 'Require verification';

  @override
  String get adminEnforceOnBody =>
      'On: publishing a listing, booking, messaging and reviewing need an approved account.';

  @override
  String get adminEnforceOffBody => 'Off: accounts work without approval.';

  @override
  String get adminEnforceOnTitle => 'Require verification?';

  @override
  String get adminEnforceOnWarning =>
      'Every account without an approval will at once be unable to publish a listing, book, message or review. Existing listings and requests stay.';

  @override
  String get adminEnforceOnConfirm => 'Require it';

  @override
  String get adminEnforceOffTitle => 'Stop requiring verification?';

  @override
  String get adminEnforceOffWarning =>
      'Accounts without an approval will be able to publish, book, message and review again.';

  @override
  String get adminEnforceOffConfirm => 'Stop requiring it';

  @override
  String get adminEnforceLoadFailed =>
      'Could not load the verification setting.';

  @override
  String adminOpenDocument(String name) {
    return 'Open $name';
  }

  @override
  String get adminDocumentFailed => 'Could not open this document.';

  @override
  String get adminDocumentMissing => 'This file does not exist.';

  @override
  String get adminLogVerificationEnforced => 'Started requiring verification';

  @override
  String get adminLogVerificationNotEnforced =>
      'Stopped requiring verification';

  @override
  String get studentProfileTitle => 'Student profile';

  @override
  String get studentProfileOpen => 'View student profile';

  @override
  String get studentProfileVerified => 'Verified account';

  @override
  String get studentProfileMemberSince => 'Member since';

  @override
  String get studentProfilePrivacy =>
      'This is all that landlords see of a student\'s profile.';

  @override
  String get studentProfileUnavailable => 'This profile is not available';

  @override
  String get studentProfileUnavailableHint =>
      'A student\'s profile opens after they have sent you a message or a request. A new one can take a few seconds to appear.';

  @override
  String get studentProfileLoadFailed =>
      'Could not load this profile. Check your connection and try again.';

  @override
  String get analyticsTitle => 'Analytics';

  @override
  String get analyticsViewAll => 'View all analytics';

  @override
  String get analyticsOpen => 'View analytics';

  @override
  String get analyticsAllProperties => 'All properties';

  @override
  String get analyticsLifetimeNote =>
      'Views and saves are lifetime totals, not figures for a period. Each account\'s view of a listing counts once, and a save that is removed no longer counts.';

  @override
  String get analyticsViews => 'Views';

  @override
  String get analyticsSaves => 'Saves';

  @override
  String get analyticsRequests => 'Requests';

  @override
  String get analyticsFunnelTitle => 'From views to accepted requests';

  @override
  String get analyticsRequestsTitle => 'Requests by kind and status';

  @override
  String get analyticsBookings => 'Bookings';

  @override
  String get analyticsVisits => 'Visits';

  @override
  String get analyticsTotal => 'Total';

  @override
  String get analyticsAcceptanceRate => 'Acceptance rate';

  @override
  String get analyticsCancellationRate => 'Cancellation rate';

  @override
  String get analyticsRatesNote =>
      'Shares of all requests received, by their status now.';

  @override
  String analyticsPercent(int value) {
    return '$value%';
  }

  @override
  String get analyticsRatingTitle => 'Rating and category scores';

  @override
  String get analyticsRating => 'Rating';

  @override
  String get analyticsNoReviews => 'No reviews yet';

  @override
  String get analyticsByProperty => 'By property';

  @override
  String get analyticsSortBy => 'Sort by';

  @override
  String analyticsStatusRequests(String status) {
    return 'Requests: $status';
  }

  @override
  String analyticsCategoryScore(String category) {
    return 'Score: $category';
  }

  @override
  String analyticsPropertySummary(
      String views, String saves, String requests, String accepted) {
    return 'Views: $views • Saves: $saves • Requests: $requests • Accepted: $accepted';
  }

  @override
  String get analyticsRequestsFailed =>
      'Could not load all requests, so no request figures are shown.';

  @override
  String get analyticsReviewsFailed =>
      'Could not load all reviews, so no category scores are shown.';

  @override
  String get analyticsLoadFailed =>
      'Could not load analytics. Check your connection and try again.';

  @override
  String get analyticsDailyTitle => 'Day by day';

  @override
  String get analyticsDailyNote =>
      'Daily figures are collected from the release of this feature on; nothing earlier is shown. Days follow Cairo time. An account\'s first view of a listing counts, a student\'s save counts once a day even if removed later, and a request counts once it passes the checks.';

  @override
  String analyticsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String get analyticsDailyTotal => 'Total in these days';

  @override
  String get analyticsDailyPeak => 'Most in one day';

  @override
  String analyticsDayValue(String date, String value) {
    return '$date: $value';
  }

  @override
  String get analyticsDailyEmpty => 'Nothing was recorded in these days.';

  @override
  String get analyticsDailyFailed =>
      'Could not load all daily figures, so no chart is shown.';

  @override
  String searchRemoveFilter(String name) {
    return 'Remove filter: $name';
  }

  @override
  String searchPriceFrom(String price) {
    return 'From $price';
  }

  @override
  String searchPriceBetween(String min, String max) {
    return '$min to $max';
  }

  @override
  String get filtersNear => 'Near';

  @override
  String get filtersNearHint => 'Listings whose landlord named one nearby';

  @override
  String get nearbyTransport => 'Transport';

  @override
  String get nearbySupermarket => 'Supermarket';

  @override
  String get nearbyPharmacy => 'Pharmacy';

  @override
  String landlordFormNearbyLabel(int max) {
    return 'Nearby services (up to $max)';
  }

  @override
  String get landlordFormNearbyAdd => 'Add a nearby place';

  @override
  String get landlordFormNearbyName => 'Name, e.g. Metro station';

  @override
  String get landlordFormNearbyDistance => 'Distance, e.g. 200 m';

  @override
  String get landlordFormNearbyRemove => 'Remove nearby place';

  @override
  String get landlordFormNearbyIncomplete =>
      'Give each nearby place a name and a distance, or remove it.';

  @override
  String get landlordFormNearbyTooLong =>
      'A nearby place is too long. Shorten its name or distance.';

  @override
  String get failureAccountSuspended =>
      'Your account is suspended, so this cannot be done. Open Profile, then Help & Support.';

  @override
  String get failureRateLimited =>
      'Too many actions in a short time. Please try again in an hour.';

  @override
  String get firebaseEmulatorTitle => 'This test build cannot start';

  @override
  String firebaseEmulatorBody(String project) {
    return 'An emulator build runs only against the project $project, but this device is configured for another one. Run it on the web or as an Android debug build of the UniStay app, or give the app a native configuration for $project.';
  }

  @override
  String verifyResendIn(int seconds) {
    return 'Resend in $seconds s';
  }

  @override
  String get emailCodeTitle => 'Check your email';

  @override
  String emailCodeSendingTo(String email) {
    return 'Sending a 6-digit code to $email…';
  }

  @override
  String emailCodeSentTo(String email) {
    return 'Enter the 6-digit code we sent to $email.';
  }

  @override
  String emailCodeEnterFor(String email) {
    return 'Enter the 6-digit code for $email.';
  }

  @override
  String emailCodeBoxesLabel(int filled) {
    return 'Verification code, $filled of 6 digits entered';
  }

  @override
  String get emailCodeBoxesHint => 'Type or paste the 6 digits';

  @override
  String get emailCodePaste => 'Paste code';

  @override
  String get emailCodeClipboardFailed =>
      'Could not read the clipboard. Paste with your keyboard instead.';

  @override
  String get emailCodePasteNothing => 'There are no digits in what you copied.';

  @override
  String get emailCodePasteSeveral =>
      'That text holds more than one code. Copy only the newest one.';

  @override
  String get emailCodeChecking => 'Checking the code…';

  @override
  String emailCodeWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'That code is not right. $count tries left.',
      one: 'That code is not right. 1 try left.',
    );
    return '$_temp0';
  }

  @override
  String get emailCodeExpired =>
      'This code no longer works. Ask for a new one.';

  @override
  String get emailCodeTooMany => 'Too many wrong tries. Ask for a new code.';

  @override
  String get emailCodeOffline =>
      'Could not reach UniStay. Check your connection and try again.';

  @override
  String get emailCodeFailed => 'Something went wrong. Please try again.';

  @override
  String get emailCodeLimit =>
      'You have asked for too many codes. Wait before asking for another, or verify with a link.';

  @override
  String get emailCodeResend => 'Resend code';

  @override
  String emailCodeResendIn(int seconds) {
    return 'Resend code in $seconds s';
  }

  @override
  String emailCodeResendInMinutes(int minutes) {
    return 'Resend code in $minutes min';
  }

  @override
  String emailCodeResendInHours(int hours) {
    return 'Resend code in $hours h';
  }

  @override
  String get emailCodeResent =>
      'A new code is on its way. Only the newest one works.';

  @override
  String get emailCodeSpamHint => 'Can’t find it? Look in your spam folder.';

  @override
  String get emailCodeLinkInstead => 'Send me a link instead';

  @override
  String get emailCodeLater => 'Do this later';

  @override
  String get emailCodeDone => 'Email verified';

  @override
  String get emailCodeDoneBody => 'You’re all set.';

  @override
  String get emailCodeEnter => 'Enter a code';

  @override
  String get emailCodeLinkTitle => 'Verify with a link';

  @override
  String emailCodeLinkSending(String email) {
    return 'Sending a verification link to $email…';
  }

  @override
  String emailCodeLinkSent(String email) {
    return 'We sent a link to $email. Open it, then come back here.';
  }

  @override
  String emailCodeLinkNotSent(String email) {
    return 'The link to $email could not be sent. Try again.';
  }

  @override
  String get emailCodeUnavailable =>
      'Codes can’t be sent right now, so use the link instead.';

  @override
  String get emailCodeUseCode => 'Enter a code instead';

  @override
  String get emailCodeTestTitle => 'TEST MODE ONLY';

  @override
  String get emailCodeTestBody => 'No email was sent. Your code is:';

  @override
  String get emailCodeTestCopy => 'Copy test code';

  @override
  String get emailCodeTestCopied => 'Test code copied';

  @override
  String get profileContactNotUpdatedTitle => 'Some listings were not updated';

  @override
  String profileContactNotUpdated(String listings) {
    return 'Your profile is saved, but these listings still show your old contact details: $listings. Save your profile again to retry.';
  }

  @override
  String get profileContactNotUpdatedAll =>
      'Your profile is saved, but your listings could not be updated and may show your old contact details. Save your profile again to retry.';

  @override
  String get logoutUnsentTitle => 'Changes not sent yet';

  @override
  String get logoutUnsentBody =>
      'Some changes made on this device have not reached the server, perhaps because you are offline. Logging out deletes them.';

  @override
  String get logoutUnsentConfirm => 'Log out anyway';

  @override
  String get pushOtherAccount => 'That notification is for another account.';

  @override
  String get notifMessageRefusedTitle => 'Message not sent';

  @override
  String notifMessageRefusedBody(String property) {
    return '$property is not available right now, so a new conversation cannot be started.';
  }

  @override
  String walkAbout(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'about $minutes min walk',
    );
    return '$_temp0';
  }

  @override
  String distanceFromCampus(String km, String campus) {
    return '$km km from $campus';
  }

  @override
  String routeFrom(String campus) {
    return 'From $campus';
  }

  @override
  String routeAboutKm(String km) {
    return 'about $km km';
  }

  @override
  String get routeTooFar => 'Too far to walk';

  @override
  String get routeDirectNote =>
      'A direct line, not a street route. Distance and time are estimates.';

  @override
  String get routeNoPin =>
      'This listing has no map location, so no line is drawn.';

  @override
  String routeNoCampus(String campus) {
    return '$campus has no map position, so no line is drawn.';
  }

  @override
  String routeSemantics(
      String campus, String property, String km, String walk) {
    return 'From $campus to $property: about $km km in a direct line. $walk. Not a street route.';
  }

  @override
  String get routeShow => 'Show the walking route';

  @override
  String get routeFinding => 'Finding the walking route…';

  @override
  String get routeStreetNote =>
      'Walking route along streets. The time is an estimate.';

  @override
  String get routeFixMap => 'Report a map error';

  @override
  String routeStreetSemantics(
      String campus, String property, String km, String walk) {
    return 'From $campus to $property: about $km km along streets. $walk.';
  }

  @override
  String get routeClose => 'Close this listing';

  @override
  String searchDistancesFrom(String campus) {
    return 'Distances from $campus';
  }

  @override
  String chipWithinKm(String km) {
    return 'Within $km km of its university';
  }

  @override
  String chipWithinKmOf(String km, String campus) {
    return 'Within $km km of $campus';
  }

  @override
  String chipWalk(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'About $minutes min walk to its university',
    );
    return '$_temp0';
  }

  @override
  String chipWalkFrom(int minutes, String campus) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'About $minutes min walk from $campus',
    );
    return '$_temp0';
  }

  @override
  String chipNear(String place) {
    return 'Near: $place';
  }

  @override
  String get filtersMeasuredFrom => 'Measure distance from';

  @override
  String get filtersOwnCampus => 'Each listing\'s own university';

  @override
  String get filtersMeasuredFromNote =>
      'Choosing a university also shows listings of other universities that are close to it.';

  @override
  String get authBudget => 'Monthly budget in EGP (optional)';

  @override
  String get authBudgetHint => 'e.g. 3500';

  @override
  String get authBudgetNote =>
      'Used for recommendations. You can skip this and add it later in your profile.';

  @override
  String get profileBudgetHint => 'Optional';

  @override
  String get commonNotSet => 'Not set';

  @override
  String get recNotInterested => 'Not interested';

  @override
  String get recRedo => 'Redo';

  @override
  String recPosition(int position, int total) {
    return '$position of $total';
  }

  @override
  String recPositionLabel(int position, int total) {
    return 'Recommendation $position of $total';
  }

  @override
  String get recEndTitle => 'That\'s all for now';

  @override
  String homeNoneForUniversity(String university) {
    return 'No places for $university yet';
  }

  @override
  String get homeNoneForUniversitySubtitle =>
      'See what is listed near the other universities.';

  @override
  String get homeShowAllUniversities => 'Show all universities';

  @override
  String recHiddenCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places are left out because you were not interested.',
      one: '1 place is left out because you were not interested.',
    );
    return '$_temp0';
  }

  @override
  String get recShowAgain => 'Show them again';

  @override
  String get recLearnTitle => 'Learn from what I do';

  @override
  String get recLearnBody =>
      'After a few places you open, save, request or mark as not interested, what counts most in your picks adjusts to them. Places you keep passing over count too, and new listings keep a place. Switched off, the standard rules are used.';

  @override
  String get recLearnDevice =>
      'What is learned stays on this device, for your account only. Signing out erases it and turns this switch back on.';

  @override
  String get recLearnReset => 'Reset what was learned';

  @override
  String get profileGroupActivity => 'Activity';

  @override
  String get profileGroupPreferences => 'Preferences';

  @override
  String get profileGroupSupport => 'Support';

  @override
  String get messagesLoadFailed =>
      'Could not load your messages. Check your connection and try again.';

  @override
  String get notificationsLoadFailed =>
      'Could not load your notifications. Check your connection and try again.';

  @override
  String get savedLoadFailed =>
      'Could not load your saved properties. Check your connection and try again.';

  @override
  String get compareLoadFailed =>
      'Could not load the properties to compare. Check your connection and try again.';

  @override
  String get listingLoadFailed =>
      'Could not load this property. Check your connection and try again.';

  @override
  String get landlordPropertiesLoadFailed =>
      'Could not load your properties. Check your connection and try again.';

  @override
  String landlordCardViews(String count) {
    return 'Views: $count';
  }

  @override
  String landlordCardRequests(String count) {
    return 'Requests: $count';
  }

  @override
  String landlordMoreActions(String title) {
    return 'More actions for $title';
  }

  @override
  String get detailLandlordHeading => 'Landlord';

  @override
  String detailCallLandlord(String name) {
    return 'Call $name';
  }

  @override
  String get badgeVerifiedLandlord => 'Verified landlord';

  @override
  String get requestReport => 'Report request';

  @override
  String get requestReportTitle => 'Report this request';

  @override
  String get requestReportSubmitted =>
      'Report sent. An administrator will review it.';

  @override
  String get bookingReasonAbusive => 'Abusive or offensive behaviour';

  @override
  String get bookingReasonNoShow => 'Did not show up';

  @override
  String get failureBookingAlreadyReported =>
      'This request was already reported, or it cannot be reported now.';

  @override
  String get adminBookingReports => 'Request reports';

  @override
  String get adminNoBookingReports => 'No request reports.';

  @override
  String get adminOpenBookingReports => 'Open request reports';

  @override
  String adminReportedAccount(String name) {
    return 'Reported account: $name';
  }

  @override
  String get adminBookingReportNoNotes => 'The request has no notes.';

  @override
  String get adminBookingReportDelete => 'Remove request';

  @override
  String get adminBookingReportDeleteMessage =>
      'The request is removed for both people, and this report is closed.';

  @override
  String get adminBookingReportDeleted =>
      'Request removed and report resolved.';

  @override
  String get adminBookingReportGone =>
      'This request was already removed. Report resolved.';

  @override
  String get adminBookingDeleteFailed =>
      'Could not remove the request. Please try again.';

  @override
  String get adminLogBookingReportDismissed => 'Request report dismissed';

  @override
  String get replyWithinHour => 'Usually replies within an hour';

  @override
  String replyWithinHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Usually replies within about $hours hours',
      one: 'Usually replies within about 1 hour',
    );
    return '$_temp0';
  }

  @override
  String replyWithinDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Usually replies within about $days days',
      one: 'Usually replies within about 1 day',
    );
    return '$_temp0';
  }

  @override
  String get analyticsReplyTitle => 'Typical reply time';

  @override
  String analyticsReplyNote(int count) {
    return 'The middle value of your $count latest answers to students’ messages and requests. Students see it on your listings.';
  }

  @override
  String analyticsReplyTooFew(int count) {
    return 'Shown once you have answered at least $count messages or requests.';
  }

  @override
  String get analyticsReplyFailed => 'Could not load your reply time.';

  @override
  String get priceGuideTitle => 'Price guide';

  @override
  String priceGuideBelow(int percent, String rent) {
    return '$percent% below the typical rent of $rent';
  }

  @override
  String priceGuideAbove(int percent, String rent) {
    return '$percent% above the typical rent of $rent';
  }

  @override
  String priceGuideTypical(String rent) {
    return 'About the typical rent of $rent';
  }

  @override
  String priceGuideArea(int count, String area) {
    return 'Compared with $count other listings of the same type in $area. Typical means the middle rent.';
  }

  @override
  String priceGuideUniversity(int count, String university) {
    return 'Compared with $count other listings of the same type for $university. Typical means the middle rent.';
  }

  @override
  String get tenancyOpen => 'Agreement draft';

  @override
  String get tenancyTitle => 'Tenancy agreement draft';

  @override
  String get tenancyLoadFailed => 'Could not load the details for the draft.';

  @override
  String get tenancyIntro =>
      'Filled in from your accepted booking. Nothing is saved or signed in the app: copy or share the text, check it with a lawyer, and fill in the blanks.';

  @override
  String get tenancyCopy => 'Copy text';

  @override
  String get tenancyCopied => 'The draft was copied.';

  @override
  String get tenancyDraftNotice =>
      'DRAFT - not a signed contract. Have it checked by a lawyer before you rely on it.';

  @override
  String get tenancyAgreementHeading => 'Student tenancy agreement';

  @override
  String tenancyLandlordLine(String name) {
    return 'Landlord (first party): $name';
  }

  @override
  String tenancyStudentLine(String name) {
    return 'Student tenant (second party): $name';
  }

  @override
  String tenancyIdLine(String blank) {
    return 'National ID or passport number: $blank';
  }

  @override
  String tenancyListingLine(String title) {
    return 'Property: $title';
  }

  @override
  String tenancyAddressLine(String address) {
    return 'Address: $address';
  }

  @override
  String tenancyUnitLine(String type) {
    return 'Let as: $type';
  }

  @override
  String tenancyRentLine(String amount) {
    return 'Monthly rent: $amount';
  }

  @override
  String tenancyDepositLine(String amount) {
    return 'Security deposit: $amount';
  }

  @override
  String tenancyCostsLine(String costs) {
    return 'Other costs: $costs';
  }

  @override
  String tenancyTermLine(int months, String start, String end) {
    return 'Term in months: $months, from $start to $end';
  }

  @override
  String tenancyClausePayment(String blank) {
    return '1. The student pays the monthly rent in advance, on or before day $blank of each month, and keeps proof of each payment.';
  }

  @override
  String tenancyClauseDeposit(String blank) {
    return '2. The landlord holds the deposit and returns it within $blank days after the student leaves, less unpaid amounts and damage beyond normal wear, each listed in writing.';
  }

  @override
  String get tenancyClauseUse =>
      '3. The property is used as a home only, is kept in good order, and is not sublet without the landlord’s written consent.';

  @override
  String get tenancyClauseRepairs =>
      '4. The landlord carries out repairs that are not caused by the student, and gives notice before visiting.';

  @override
  String tenancyClauseEnd(String blank) {
    return '5. Either party may end the agreement early by written notice of $blank days, on the terms agreed here: $blank';
  }

  @override
  String get tenancyRulesHeading => 'House rules of the listing:';

  @override
  String tenancyDateLine(String blank) {
    return 'Date: $blank';
  }

  @override
  String tenancySignaturesLine(String blank) {
    return 'Signatures, on paper only: landlord $blank  student $blank';
  }

  @override
  String get tenancyChecklistHeading => 'Move-in condition checklist';

  @override
  String get tenancyChecklistNote =>
      'Note the condition of each item together on the day of moving in, with photos.';

  @override
  String tenancyCheckLine(String item, String blank) {
    return '[ ] $item: condition $blank';
  }

  @override
  String get tenancyCheckDoors => 'Doors, locks and keys (number of keys)';

  @override
  String get tenancyCheckWalls => 'Walls, floors and ceilings';

  @override
  String get tenancyCheckWindows => 'Windows, shutters and screens';

  @override
  String get tenancyCheckElectricity =>
      'Lights, sockets and electricity meter reading';

  @override
  String get tenancyCheckWater =>
      'Taps, drains, water heater and water meter reading';

  @override
  String get tenancyCheckGas => 'Cooker and gas connection';

  @override
  String get tenancyCheckAppliances =>
      'Appliances (refrigerator, washing machine, air conditioner)';

  @override
  String get tenancyCheckFurniture => 'Furniture and mattresses';

  @override
  String get tenancyCheckInternet => 'Internet connection';

  @override
  String get tenancyCheckOther => 'Anything else';

  @override
  String get tenancyReceiptHeading => 'Deposit receipt';

  @override
  String tenancyReceiptBody(String landlord, String student, String received,
      String title, String amount) {
    return 'The landlord, $landlord, states that they received from the student, $student, the amount of $received as a security deposit for $title (agreed deposit: $amount).';
  }

  @override
  String tenancyReceiptMethodLine(String blank) {
    return 'Paid by (cash, transfer or other): $blank';
  }

  @override
  String tenancyReceiptSignatureLine(String blank) {
    return 'Landlord’s signature, on paper only: $blank';
  }

  @override
  String get adminNavSupport => 'Support';

  @override
  String get supportHeading => 'How can we help?';

  @override
  String get supportSubheading =>
      'Chat with us, open a ticket or send an email.';

  @override
  String get supportChat => 'Chat with support';

  @override
  String get supportChatDetail => 'Write to us and see the answer here.';

  @override
  String get supportChatSubject => 'Chat with support';

  @override
  String get supportChatEmpty =>
      'Write your first message. Our team answers here.';

  @override
  String get supportNewTicket => 'New ticket';

  @override
  String get supportNewTicketDetail =>
      'Report a problem and follow its progress.';

  @override
  String get supportEmail => 'Email us';

  @override
  String get supportMyTickets => 'My tickets';

  @override
  String get supportNoTickets => 'You have no tickets yet.';

  @override
  String get supportQuestions => 'Common questions';

  @override
  String get supportAbout => 'What is it about?';

  @override
  String get supportCategoryChat => 'Chat';

  @override
  String get supportCategoryAccount => 'Account';

  @override
  String get supportCategoryBooking => 'Visit or booking';

  @override
  String get supportCategoryListing => 'Listing';

  @override
  String get supportCategoryOther => 'Something else';

  @override
  String get supportSubject => 'Subject';

  @override
  String get supportMessage => 'Describe the problem';

  @override
  String get supportSubmit => 'Send';

  @override
  String get supportFillBoth => 'Add a subject and a message.';

  @override
  String get supportSent => 'Your ticket was sent.';

  @override
  String get supportSendFailed =>
      'Not sent. Check your connection and try again.';

  @override
  String get supportLoadFailed => 'Support could not be loaded.';

  @override
  String get supportStatusOpen => 'Open';

  @override
  String get supportStatusAnswered => 'Answered';

  @override
  String get supportStatusClosed => 'Closed';

  @override
  String get supportAll => 'All';

  @override
  String get supportUnread => 'New answer';

  @override
  String get supportTeam => 'UniStay support';

  @override
  String get supportWriteHint => 'Write a message';

  @override
  String get supportReplyHint => 'Write a reply';

  @override
  String get supportClose => 'Close ticket';

  @override
  String get supportReopen => 'Reopen';

  @override
  String get supportClosedNote =>
      'This ticket is closed. A new message reopens it.';

  @override
  String get supportInboxEmpty => 'No tickets here.';

  @override
  String get availableFromLabel => 'Free from (optional)';

  @override
  String get availableFromNotSet => 'Not set';

  @override
  String get moveInLabel => 'Move-in date';

  @override
  String get moveInAnyDate => 'Any date';

  @override
  String get dayClear => 'Clear date';

  @override
  String get detailAvailableFrom => 'Beds free from';

  @override
  String badgeAvailableFrom(String date) {
    return 'From $date';
  }

  @override
  String chipMoveIn(String date) {
    return 'Move in $date';
  }

  @override
  String get contactWhatsApp => 'WhatsApp';

  @override
  String contactWhatsAppLandlord(String name) {
    return 'Message $name on WhatsApp';
  }

  @override
  String contactWhatsAppMessage(String title) {
    return 'Hello, I am interested in \"$title\" on UniStay.';
  }

  @override
  String get contactWhatsAppFailed => 'Could not open WhatsApp.';

  @override
  String get landlordAvailabilityTitle => 'Beds free';

  @override
  String get landlordAvailabilityBeds => 'Beds free now';

  @override
  String get landlordAvailabilityFrom => 'Free from (optional)';

  @override
  String get landlordAvailabilityFromHint =>
      'Set when no bed is free now but one will be.';

  @override
  String get landlordAvailabilitySave => 'Save';

  @override
  String get landlordAvailabilityEdit => 'Beds & dates';

  @override
  String get landlordAvailabilityMinus => 'One bed fewer';

  @override
  String get landlordAvailabilityPlus => 'One bed more';

  @override
  String landlordStudentWhatsAppMessage(String title) {
    return 'Hello, about your request for \"$title\" on UniStay.';
  }

  @override
  String get rejectReasonTitle => 'Why are you rejecting this?';

  @override
  String get rejectReasonFull => 'No bed is free';

  @override
  String get rejectReasonDate => 'That date does not work';

  @override
  String get rejectReasonOther => 'Another reason';

  @override
  String get rejectNoteLabel => 'Message to the student (optional)';

  @override
  String rejectReasonShown(String reason) {
    return 'Reason: $reason';
  }

  @override
  String get rejectFromLandlord => 'From the landlord';

  @override
  String get agendaTitle => 'Today and the next 7 days';

  @override
  String get agendaEmpty =>
      'No visits or move-ins coming up in the next 7 days.';

  @override
  String get agendaTomorrow => 'Tomorrow';

  @override
  String agendaWaiting(String count) {
    return 'Waiting for your answer: $count';
  }

  @override
  String get agendaReview => 'Review';

  @override
  String agendaMore(String count) {
    return 'See $count more';
  }

  @override
  String agendaItem(String who, String what) {
    return '$who · $what';
  }

  @override
  String get agendaMoveIn => 'Move-in';

  @override
  String get agendaVisit => 'Visit';

  @override
  String get landlordPause => 'Pause listing';

  @override
  String get landlordResume => 'Resume listing';

  @override
  String get landlordPauseTitle => 'Pause this listing?';

  @override
  String landlordPauseMessage(String title) {
    return 'Students will not see \"$title\" or send new requests while it is paused. Requests already made go on, and you can resume at any time.';
  }

  @override
  String get landlordPausedBadge => 'Paused: hidden from students';

  @override
  String get landlordPausedToast => 'Listing paused';

  @override
  String get landlordResumedToast => 'Listing is live again';
}
