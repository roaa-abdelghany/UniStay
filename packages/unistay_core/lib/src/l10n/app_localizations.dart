import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en')
  ];

  /// No description provided for @welcomeTagline.
  ///
  /// In en, this message translates to:
  /// **'Find Your Next Student Home.'**
  String get welcomeTagline;

  /// No description provided for @welcomeGetStarted.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get welcomeGetStarted;

  /// No description provided for @welcomeHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get welcomeHaveAccount;

  /// No description provided for @roleStudent.
  ///
  /// In en, this message translates to:
  /// **'Student'**
  String get roleStudent;

  /// No description provided for @roleLandlord.
  ///
  /// In en, this message translates to:
  /// **'Landlord'**
  String get roleLandlord;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearch;

  /// No description provided for @navSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get navSaved;

  /// No description provided for @navRoom.
  ///
  /// In en, this message translates to:
  /// **'My Room'**
  String get navRoom;

  /// No description provided for @roomTitle.
  ///
  /// In en, this message translates to:
  /// **'My Room'**
  String get roomTitle;

  /// No description provided for @roomPicture.
  ///
  /// In en, this message translates to:
  /// **'Your home seen from above, with your roommates in it. Tap the floor to walk there, or the fridge or the task board to open it.'**
  String get roomPicture;

  /// No description provided for @roomStatusHeading.
  ///
  /// In en, this message translates to:
  /// **'What are you doing?'**
  String get roomStatusHeading;

  /// No description provided for @roomStatusHome.
  ///
  /// In en, this message translates to:
  /// **'At home'**
  String get roomStatusHome;

  /// No description provided for @roomStatusStudying.
  ///
  /// In en, this message translates to:
  /// **'Studying'**
  String get roomStatusStudying;

  /// No description provided for @roomStatusSleeping.
  ///
  /// In en, this message translates to:
  /// **'Sleeping'**
  String get roomStatusSleeping;

  /// No description provided for @roomStatusCooking.
  ///
  /// In en, this message translates to:
  /// **'Cooking'**
  String get roomStatusCooking;

  /// No description provided for @roomStatusCleaning.
  ///
  /// In en, this message translates to:
  /// **'Cleaning'**
  String get roomStatusCleaning;

  /// No description provided for @roomStatusAway.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get roomStatusAway;

  /// No description provided for @roomStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Your status was not saved. Try again.'**
  String get roomStatusFailed;

  /// No description provided for @roomRoommates.
  ///
  /// In en, this message translates to:
  /// **'Roommates'**
  String get roomRoommates;

  /// No description provided for @roomYou.
  ///
  /// In en, this message translates to:
  /// **'{name} (you)'**
  String roomYou(String name);

  /// No description provided for @roomAlone.
  ///
  /// In en, this message translates to:
  /// **'No roommates have joined this home yet.'**
  String get roomAlone;

  /// No description provided for @fridgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Shared fridge'**
  String get fridgeTitle;

  /// No description provided for @fridgeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Empty} =1{1 item} other{{count} items}}'**
  String fridgeCount(int count);

  /// No description provided for @fridgeAddHint.
  ///
  /// In en, this message translates to:
  /// **'What did you put in?'**
  String get fridgeAddHint;

  /// No description provided for @fridgeForEveryone.
  ///
  /// In en, this message translates to:
  /// **'For everyone'**
  String get fridgeForEveryone;

  /// No description provided for @fridgeAdd.
  ///
  /// In en, this message translates to:
  /// **'Put in the fridge'**
  String get fridgeAdd;

  /// No description provided for @fridgeYours.
  ///
  /// In en, this message translates to:
  /// **'Yours'**
  String get fridgeYours;

  /// No description provided for @fridgeTheirs.
  ///
  /// In en, this message translates to:
  /// **'Roommates\' own'**
  String get fridgeTheirs;

  /// No description provided for @fridgeFrom.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String fridgeFrom(String name);

  /// No description provided for @fridgeFromYou.
  ///
  /// In en, this message translates to:
  /// **'From you'**
  String get fridgeFromYou;

  /// No description provided for @fridgeYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get fridgeYou;

  /// No description provided for @fridgeOwnedBy.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s own, ask first'**
  String fridgeOwnedBy(String name);

  /// No description provided for @fridgeShare.
  ///
  /// In en, this message translates to:
  /// **'Share with everyone'**
  String get fridgeShare;

  /// No description provided for @fridgeKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep as mine'**
  String get fridgeKeep;

  /// No description provided for @fridgeTakeOut.
  ///
  /// In en, this message translates to:
  /// **'Take out'**
  String get fridgeTakeOut;

  /// No description provided for @fridgeUsedUp.
  ///
  /// In en, this message translates to:
  /// **'Used up'**
  String get fridgeUsedUp;

  /// No description provided for @fridgeUsedUpTitle.
  ///
  /// In en, this message translates to:
  /// **'{item} used up?'**
  String fridgeUsedUpTitle(String item);

  /// No description provided for @fridgeUsedUpBody.
  ///
  /// In en, this message translates to:
  /// **'It leaves the fridge for everyone.'**
  String get fridgeUsedUpBody;

  /// No description provided for @fridgeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in the fridge yet.'**
  String get fridgeEmpty;

  /// No description provided for @fridgeFull.
  ///
  /// In en, this message translates to:
  /// **'You have 20 items in the fridge. Take one out first.'**
  String get fridgeFull;

  /// No description provided for @fridgeFailed.
  ///
  /// In en, this message translates to:
  /// **'The fridge was not updated. Try again.'**
  String get fridgeFailed;

  /// No description provided for @notifFridgeAlarmTitle.
  ///
  /// In en, this message translates to:
  /// **'Food alarm!'**
  String get notifFridgeAlarmTitle;

  /// No description provided for @notifFridgeAlarmBody.
  ///
  /// In en, this message translates to:
  /// **'{name} says someone took their {item}. Open My Room to find the imposter.'**
  String notifFridgeAlarmBody(String item, String name);

  /// No description provided for @notifFridgeVerdictTitle.
  ///
  /// In en, this message translates to:
  /// **'Case closed'**
  String get notifFridgeVerdictTitle;

  /// No description provided for @notifFridgeVerdictBody.
  ///
  /// In en, this message translates to:
  /// **'The case of the missing {item} is closed. Open My Room to see the result.'**
  String notifFridgeVerdictBody(String item);

  /// No description provided for @alarmButton.
  ///
  /// In en, this message translates to:
  /// **'Someone took my food!'**
  String get alarmButton;

  /// No description provided for @alarmButtonHint.
  ///
  /// In en, this message translates to:
  /// **'Sounds an alarm for your roommates'**
  String get alarmButtonHint;

  /// No description provided for @alarmAlone.
  ///
  /// In en, this message translates to:
  /// **'The alarm needs a roommate at home.'**
  String get alarmAlone;

  /// No description provided for @alarmWhatMissing.
  ///
  /// In en, this message translates to:
  /// **'What went missing?'**
  String get alarmWhatMissing;

  /// No description provided for @alarmItemHint.
  ///
  /// In en, this message translates to:
  /// **'Name the food'**
  String get alarmItemHint;

  /// No description provided for @alarmRaise.
  ///
  /// In en, this message translates to:
  /// **'Sound the alarm'**
  String get alarmRaise;

  /// No description provided for @alarmTooSoon.
  ///
  /// In en, this message translates to:
  /// **'You raised an alarm a short while ago. Try again in an hour.'**
  String get alarmTooSoon;

  /// No description provided for @alarmFailed.
  ///
  /// In en, this message translates to:
  /// **'That did not go through. Try again.'**
  String get alarmFailed;

  /// No description provided for @alarmShout.
  ///
  /// In en, this message translates to:
  /// **'ALARM!'**
  String get alarmShout;

  /// No description provided for @alarmSays.
  ///
  /// In en, this message translates to:
  /// **'{name} says someone took the {item}'**
  String alarmSays(String name, String item);

  /// No description provided for @alarmSaysMine.
  ///
  /// In en, this message translates to:
  /// **'You say someone took your {item}'**
  String alarmSaysMine(String item);

  /// No description provided for @alarmFind.
  ///
  /// In en, this message translates to:
  /// **'Find the imposter'**
  String get alarmFind;

  /// No description provided for @alarmLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get alarmLater;

  /// No description provided for @alarmCaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Who took the {item}?'**
  String alarmCaseTitle(String item);

  /// No description provided for @alarmPickSuspect.
  ///
  /// In en, this message translates to:
  /// **'Pick your suspect. Your vote stays secret.'**
  String get alarmPickSuspect;

  /// No description provided for @alarmVote.
  ///
  /// In en, this message translates to:
  /// **'Vote'**
  String get alarmVote;

  /// No description provided for @alarmNoIdea.
  ///
  /// In en, this message translates to:
  /// **'I don\'t know'**
  String get alarmNoIdea;

  /// No description provided for @alarmConfess.
  ///
  /// In en, this message translates to:
  /// **'It was me'**
  String get alarmConfess;

  /// No description provided for @alarmConfessTitle.
  ///
  /// In en, this message translates to:
  /// **'Own up?'**
  String get alarmConfessTitle;

  /// No description provided for @alarmConfessBody.
  ///
  /// In en, this message translates to:
  /// **'Everyone in the game will see that you took the {item}. This ends the case.'**
  String alarmConfessBody(String item);

  /// No description provided for @alarmWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the others'**
  String get alarmWaiting;

  /// No description provided for @alarmAnswered.
  ///
  /// In en, this message translates to:
  /// **'{done} of {all} have answered'**
  String alarmAnswered(int done, int all);

  /// No description provided for @alarmCallOff.
  ///
  /// In en, this message translates to:
  /// **'Found it, call it off'**
  String get alarmCallOff;

  /// No description provided for @alarmImposter.
  ///
  /// In en, this message translates to:
  /// **'IMPOSTER'**
  String get alarmImposter;

  /// No description provided for @alarmConfessed.
  ///
  /// In en, this message translates to:
  /// **'{name} owned up'**
  String alarmConfessed(String name);

  /// No description provided for @alarmYouConfessed.
  ///
  /// In en, this message translates to:
  /// **'You owned up'**
  String get alarmYouConfessed;

  /// No description provided for @alarmSuspect.
  ///
  /// In en, this message translates to:
  /// **'The house suspects {name}'**
  String alarmSuspect(String name);

  /// No description provided for @alarmSuspectYou.
  ///
  /// In en, this message translates to:
  /// **'The house suspects you'**
  String get alarmSuspectYou;

  /// No description provided for @alarmVotes.
  ///
  /// In en, this message translates to:
  /// **'{count} of {all} votes'**
  String alarmVotes(int count, int all);

  /// No description provided for @alarmGuess.
  ///
  /// In en, this message translates to:
  /// **'A vote is a guess, not proof.'**
  String get alarmGuess;

  /// No description provided for @alarmUnsolved.
  ///
  /// In en, this message translates to:
  /// **'No imposter found'**
  String get alarmUnsolved;

  /// No description provided for @alarmUnsolvedBody.
  ///
  /// In en, this message translates to:
  /// **'The votes did not agree on anyone.'**
  String get alarmUnsolvedBody;

  /// No description provided for @alarmSeeResult.
  ///
  /// In en, this message translates to:
  /// **'See the result'**
  String get alarmSeeResult;

  /// No description provided for @alarmSomeone.
  ///
  /// In en, this message translates to:
  /// **'A roommate'**
  String get alarmSomeone;

  /// No description provided for @tasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Task board'**
  String get tasksTitle;

  /// No description provided for @tasksSummary.
  ///
  /// In en, this message translates to:
  /// **'{open} to do · {check} to check'**
  String tasksSummary(int open, int check);

  /// No description provided for @tasksPoints.
  ///
  /// In en, this message translates to:
  /// **'{points} pts'**
  String tasksPoints(int points);

  /// No description provided for @tasksNew.
  ///
  /// In en, this message translates to:
  /// **'Pin a new task'**
  String get tasksNew;

  /// No description provided for @tasksNameHint.
  ///
  /// In en, this message translates to:
  /// **'What needs doing?'**
  String get tasksNameHint;

  /// No description provided for @tasksEasy.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get tasksEasy;

  /// No description provided for @tasksMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get tasksMedium;

  /// No description provided for @tasksHard.
  ///
  /// In en, this message translates to:
  /// **'Heavy'**
  String get tasksHard;

  /// No description provided for @tasksPin.
  ///
  /// In en, this message translates to:
  /// **'Pin it'**
  String get tasksPin;

  /// No description provided for @tasksDishes.
  ///
  /// In en, this message translates to:
  /// **'Wash the dishes'**
  String get tasksDishes;

  /// No description provided for @tasksTrash.
  ///
  /// In en, this message translates to:
  /// **'Take out the trash'**
  String get tasksTrash;

  /// No description provided for @tasksBathroom.
  ///
  /// In en, this message translates to:
  /// **'Clean the bathroom'**
  String get tasksBathroom;

  /// No description provided for @tasksFloor.
  ///
  /// In en, this message translates to:
  /// **'Sweep the floor'**
  String get tasksFloor;

  /// No description provided for @tasksWater.
  ///
  /// In en, this message translates to:
  /// **'Buy water'**
  String get tasksWater;

  /// No description provided for @tasksEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing on the board. Pin the first task.'**
  String get tasksEmpty;

  /// No description provided for @tasksTake.
  ///
  /// In en, this message translates to:
  /// **'I\'ll do it'**
  String get tasksTake;

  /// No description provided for @tasksDone.
  ///
  /// In en, this message translates to:
  /// **'It\'s done'**
  String get tasksDone;

  /// No description provided for @tasksDrop.
  ///
  /// In en, this message translates to:
  /// **'Give it up'**
  String get tasksDrop;

  /// No description provided for @tasksRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get tasksRemove;

  /// No description provided for @tasksYes.
  ///
  /// In en, this message translates to:
  /// **'Yes, it is done'**
  String get tasksYes;

  /// No description provided for @tasksNo.
  ///
  /// In en, this message translates to:
  /// **'No, not yet'**
  String get tasksNo;

  /// No description provided for @tasksYours.
  ///
  /// In en, this message translates to:
  /// **'Yours to do'**
  String get tasksYours;

  /// No description provided for @tasksTakenBy.
  ///
  /// In en, this message translates to:
  /// **'{name} is on it'**
  String tasksTakenBy(String name);

  /// No description provided for @tasksCheck.
  ///
  /// In en, this message translates to:
  /// **'Did {name} do it?'**
  String tasksCheck(String name);

  /// No description provided for @tasksChecking.
  ///
  /// In en, this message translates to:
  /// **'Your roommates are checking'**
  String get tasksChecking;

  /// No description provided for @tasksVoted.
  ///
  /// In en, this message translates to:
  /// **'You answered. Waiting for the others.'**
  String get tasksVoted;

  /// No description provided for @tasksCount.
  ///
  /// In en, this message translates to:
  /// **'{yes} of {need} yes votes'**
  String tasksCount(int yes, int need);

  /// No description provided for @tasksRefused.
  ///
  /// In en, this message translates to:
  /// **'Not accepted yet. Finish it and try again.'**
  String get tasksRefused;

  /// No description provided for @tasksLately.
  ///
  /// In en, this message translates to:
  /// **'Done lately'**
  String get tasksLately;

  /// No description provided for @tasksDoneBy.
  ///
  /// In en, this message translates to:
  /// **'{task}: {name}, {points} pts'**
  String tasksDoneBy(String task, String name, int points);

  /// No description provided for @tasksLimit.
  ///
  /// In en, this message translates to:
  /// **'A person earns at most 40 points a day.'**
  String get tasksLimit;

  /// No description provided for @tasksFailed.
  ///
  /// In en, this message translates to:
  /// **'The board was not updated. Try again.'**
  String get tasksFailed;

  /// No description provided for @notifChoreCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'Check a task'**
  String get notifChoreCheckTitle;

  /// No description provided for @notifChoreCheckBody.
  ///
  /// In en, this message translates to:
  /// **'“{task}” is marked as done. Open My Room to say whether it was.'**
  String notifChoreCheckBody(String task);

  /// No description provided for @notifChoreDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Task confirmed'**
  String get notifChoreDoneTitle;

  /// No description provided for @notifChoreDoneBody.
  ///
  /// In en, this message translates to:
  /// **'Your roommates confirmed “{task}”. Points earned: {points}.'**
  String notifChoreDoneBody(String task, String points);

  /// No description provided for @notifChoreRefusedTitle.
  ///
  /// In en, this message translates to:
  /// **'Task not accepted'**
  String get notifChoreRefusedTitle;

  /// No description provided for @notifChoreRefusedBody.
  ///
  /// In en, this message translates to:
  /// **'Your roommates did not accept “{task}” yet. It is still yours.'**
  String notifChoreRefusedBody(String task);

  /// No description provided for @navMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get navMessages;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @navDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get navDashboard;

  /// No description provided for @navMyProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get navMyProperties;

  /// No description provided for @navRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get navRequests;

  /// No description provided for @searchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search by area, apartment name or keyword...'**
  String get searchPlaceholder;

  /// No description provided for @filtersTitle.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filtersTitle;

  /// No description provided for @homeFeatured.
  ///
  /// In en, this message translates to:
  /// **'Featured Properties'**
  String get homeFeatured;

  /// No description provided for @homeNearest.
  ///
  /// In en, this message translates to:
  /// **'Nearest to Campus'**
  String get homeNearest;

  /// No description provided for @homeAiRecommended.
  ///
  /// In en, this message translates to:
  /// **'Smart Recommendations'**
  String get homeAiRecommended;

  /// No description provided for @homeAiSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Learns from what you view, save and search'**
  String get homeAiSubtitle;

  /// No description provided for @commonSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get commonSeeAll;

  /// No description provided for @availabilityAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get availabilityAvailable;

  /// No description provided for @availabilityFewLeft.
  ///
  /// In en, this message translates to:
  /// **'Few spaces left'**
  String get availabilityFewLeft;

  /// No description provided for @availabilityFullyBooked.
  ///
  /// In en, this message translates to:
  /// **'Fully Booked'**
  String get availabilityFullyBooked;

  /// No description provided for @commonPerMonth.
  ///
  /// In en, this message translates to:
  /// **'/ month'**
  String get commonPerMonth;

  /// No description provided for @propertyBookVisit.
  ///
  /// In en, this message translates to:
  /// **'Book / Visit'**
  String get propertyBookVisit;

  /// No description provided for @propertyMessage.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get propertyMessage;

  /// No description provided for @propertyAbout.
  ///
  /// In en, this message translates to:
  /// **'About this property'**
  String get propertyAbout;

  /// No description provided for @reviewWrite.
  ///
  /// In en, this message translates to:
  /// **'Write a Review'**
  String get reviewWrite;

  /// No description provided for @savedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved Properties'**
  String get savedTitle;

  /// No description provided for @commonReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get commonReviews;

  /// No description provided for @commonCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare'**
  String get commonCompare;

  /// No description provided for @messagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get messagesTitle;

  /// No description provided for @profileEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit Profile'**
  String get profileEdit;

  /// No description provided for @profileMyBookings.
  ///
  /// In en, this message translates to:
  /// **'My Bookings & Visits'**
  String get profileMyBookings;

  /// No description provided for @profileRecentlyViewed.
  ///
  /// In en, this message translates to:
  /// **'Recently Viewed'**
  String get profileRecentlyViewed;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @profileLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language (العربية)'**
  String get profileLanguage;

  /// No description provided for @profileDarkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get profileDarkMode;

  /// No description provided for @profileHelpSupport.
  ///
  /// In en, this message translates to:
  /// **'Help Center & Support'**
  String get profileHelpSupport;

  /// No description provided for @profileTermsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Terms & Privacy Policy'**
  String get profileTermsPrivacy;

  /// No description provided for @profileLogout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get profileLogout;

  /// No description provided for @profileDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete Account'**
  String get profileDeleteAccount;

  /// No description provided for @landlordAddProperty.
  ///
  /// In en, this message translates to:
  /// **'Add New Property'**
  String get landlordAddProperty;

  /// No description provided for @filtersShowResults.
  ///
  /// In en, this message translates to:
  /// **'Show Results'**
  String get filtersShowResults;

  /// No description provided for @commonReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get commonReset;

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No properties match your criteria.'**
  String get searchNoResults;

  /// No description provided for @shellLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading UniStay...'**
  String get shellLoading;

  /// No description provided for @languageToggleArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get languageToggleArabic;

  /// No description provided for @languageToggleEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageToggleEnglish;

  /// No description provided for @themeToggleLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeToggleLight;

  /// No description provided for @themeToggleDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeToggleDark;

  /// No description provided for @commonSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get commonSend;

  /// No description provided for @commonClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get commonClearSearch;

  /// No description provided for @commonNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get commonNew;

  /// No description provided for @commonAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get commonAny;

  /// No description provided for @commonOn.
  ///
  /// In en, this message translates to:
  /// **'ON'**
  String get commonOn;

  /// No description provided for @commonOff.
  ///
  /// In en, this message translates to:
  /// **'OFF'**
  String get commonOff;

  /// No description provided for @timeAm.
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get timeAm;

  /// No description provided for @timePm.
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get timePm;

  /// No description provided for @propertyTypeApartment.
  ///
  /// In en, this message translates to:
  /// **'Apartment'**
  String get propertyTypeApartment;

  /// No description provided for @propertyTypePrivateRoom.
  ///
  /// In en, this message translates to:
  /// **'Private Room'**
  String get propertyTypePrivateRoom;

  /// No description provided for @propertyTypeSharedRoom.
  ///
  /// In en, this message translates to:
  /// **'Shared Room'**
  String get propertyTypeSharedRoom;

  /// No description provided for @propertyTypeBed.
  ///
  /// In en, this message translates to:
  /// **'Bed'**
  String get propertyTypeBed;

  /// No description provided for @genderMale.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get genderMale;

  /// No description provided for @genderFemale.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get genderFemale;

  /// No description provided for @furnishedFurnished.
  ///
  /// In en, this message translates to:
  /// **'Furnished'**
  String get furnishedFurnished;

  /// No description provided for @furnishedUnfurnished.
  ///
  /// In en, this message translates to:
  /// **'Unfurnished'**
  String get furnishedUnfurnished;

  /// No description provided for @bookingStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get bookingStatusPending;

  /// No description provided for @bookingStatusAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get bookingStatusAccepted;

  /// No description provided for @bookingStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get bookingStatusRejected;

  /// No description provided for @bookingStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get bookingStatusCancelled;

  /// No description provided for @bookingStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get bookingStatusExpired;

  /// No description provided for @sortRecommended.
  ///
  /// In en, this message translates to:
  /// **'Sort: Recommended'**
  String get sortRecommended;

  /// No description provided for @sortPriceAsc.
  ///
  /// In en, this message translates to:
  /// **'Price: Low to High'**
  String get sortPriceAsc;

  /// No description provided for @sortPriceDesc.
  ///
  /// In en, this message translates to:
  /// **'Price: High to Low'**
  String get sortPriceDesc;

  /// No description provided for @sortDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance: Nearest'**
  String get sortDistance;

  /// No description provided for @sortRating.
  ///
  /// In en, this message translates to:
  /// **'Rating: Highest'**
  String get sortRating;

  /// No description provided for @sortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest First'**
  String get sortNewest;

  /// No description provided for @amenityWifi.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi'**
  String get amenityWifi;

  /// No description provided for @amenityAirConditioning.
  ///
  /// In en, this message translates to:
  /// **'Air Conditioning'**
  String get amenityAirConditioning;

  /// No description provided for @amenityWashingMachine.
  ///
  /// In en, this message translates to:
  /// **'Washing Machine'**
  String get amenityWashingMachine;

  /// No description provided for @amenityPrivateBathroom.
  ///
  /// In en, this message translates to:
  /// **'Private Bathroom'**
  String get amenityPrivateBathroom;

  /// No description provided for @amenityConstantElectricity.
  ///
  /// In en, this message translates to:
  /// **'Constant Electricity'**
  String get amenityConstantElectricity;

  /// No description provided for @amenitySecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get amenitySecurity;

  /// No description provided for @amenityParking.
  ///
  /// In en, this message translates to:
  /// **'Parking'**
  String get amenityParking;

  /// No description provided for @amenityFurnished.
  ///
  /// In en, this message translates to:
  /// **'Furnished'**
  String get amenityFurnished;

  /// No description provided for @amenityShortAc.
  ///
  /// In en, this message translates to:
  /// **'A/C'**
  String get amenityShortAc;

  /// No description provided for @amenityShortWasher.
  ///
  /// In en, this message translates to:
  /// **'Washer'**
  String get amenityShortWasher;

  /// No description provided for @amenityShortPrivateBath.
  ///
  /// In en, this message translates to:
  /// **'Private Bath'**
  String get amenityShortPrivateBath;

  /// No description provided for @amenityShortPower.
  ///
  /// In en, this message translates to:
  /// **'24/7 Power'**
  String get amenityShortPower;

  /// No description provided for @universityAll.
  ///
  /// In en, this message translates to:
  /// **'All Universities'**
  String get universityAll;

  /// No description provided for @universityCairo.
  ///
  /// In en, this message translates to:
  /// **'Cairo University, Giza'**
  String get universityCairo;

  /// No description provided for @universityOctober6.
  ///
  /// In en, this message translates to:
  /// **'6th of October University'**
  String get universityOctober6;

  /// No description provided for @universityMsa.
  ///
  /// In en, this message translates to:
  /// **'MSA University, October'**
  String get universityMsa;

  /// No description provided for @universityAinShams.
  ///
  /// In en, this message translates to:
  /// **'Ain Shams University'**
  String get universityAinShams;

  /// No description provided for @timeSlotMoveIn.
  ///
  /// In en, this message translates to:
  /// **'Move-in'**
  String get timeSlotMoveIn;

  /// No description provided for @stayDurationSemester.
  ///
  /// In en, this message translates to:
  /// **'1 Semester (4 Months)'**
  String get stayDurationSemester;

  /// No description provided for @stayDurationAcademicYear.
  ///
  /// In en, this message translates to:
  /// **'Academic Year (9 Months)'**
  String get stayDurationAcademicYear;

  /// No description provided for @stayDurationFullYear.
  ///
  /// In en, this message translates to:
  /// **'Full Year (12 Months)'**
  String get stayDurationFullYear;

  /// No description provided for @reportReasonMisleading.
  ///
  /// In en, this message translates to:
  /// **'Misleading photos or details'**
  String get reportReasonMisleading;

  /// No description provided for @reportReasonFakeListing.
  ///
  /// In en, this message translates to:
  /// **'Fake or scam listing'**
  String get reportReasonFakeListing;

  /// No description provided for @reportReasonUnresponsive.
  ///
  /// In en, this message translates to:
  /// **'Unresponsive or rude landlord'**
  String get reportReasonUnresponsive;

  /// No description provided for @reportReasonIncorrectPrice.
  ///
  /// In en, this message translates to:
  /// **'Incorrect price or availability'**
  String get reportReasonIncorrectPrice;

  /// No description provided for @reviewCategorySecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get reviewCategorySecurity;

  /// No description provided for @reviewCategoryCleanliness.
  ///
  /// In en, this message translates to:
  /// **'Cleanliness'**
  String get reviewCategoryCleanliness;

  /// No description provided for @reviewCategoryElectricity.
  ///
  /// In en, this message translates to:
  /// **'Electricity'**
  String get reviewCategoryElectricity;

  /// No description provided for @reviewCategoryWater.
  ///
  /// In en, this message translates to:
  /// **'Water'**
  String get reviewCategoryWater;

  /// No description provided for @reviewCategoryLandlord.
  ///
  /// In en, this message translates to:
  /// **'Landlord'**
  String get reviewCategoryLandlord;

  /// No description provided for @reviewCategoryValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get reviewCategoryValue;

  /// No description provided for @failureNotSignedIn.
  ///
  /// In en, this message translates to:
  /// **'You are not signed in.'**
  String get failureNotSignedIn;

  /// No description provided for @failureNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your name.'**
  String get failureNameRequired;

  /// No description provided for @failureGoogleCancelled.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in was cancelled.'**
  String get failureGoogleCancelled;

  /// No description provided for @failureReauthRequired.
  ///
  /// In en, this message translates to:
  /// **'For security, please log out and sign in again, then retry.'**
  String get failureReauthRequired;

  /// No description provided for @failureStudentAccountOnly.
  ///
  /// In en, this message translates to:
  /// **'This account is registered as a student. Please use the UniStay Student app.'**
  String get failureStudentAccountOnly;

  /// No description provided for @failureLandlordAccountOnly.
  ///
  /// In en, this message translates to:
  /// **'This account is registered as a landlord. Please use the UniStay Landlord app.'**
  String get failureLandlordAccountOnly;

  /// No description provided for @failureInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email address.'**
  String get failureInvalidEmail;

  /// No description provided for @failureUserDisabled.
  ///
  /// In en, this message translates to:
  /// **'This account has been disabled.'**
  String get failureUserDisabled;

  /// No description provided for @failureInvalidCredential.
  ///
  /// In en, this message translates to:
  /// **'Incorrect email or password.'**
  String get failureInvalidCredential;

  /// No description provided for @failureEmailInUse.
  ///
  /// In en, this message translates to:
  /// **'An account already exists with this email. Try signing in.'**
  String get failureEmailInUse;

  /// No description provided for @failureWeakPassword.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters.'**
  String get failureWeakPassword;

  /// No description provided for @failureNetworkFailed.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Please try again.'**
  String get failureNetworkFailed;

  /// No description provided for @failureSignUpDisabled.
  ///
  /// In en, this message translates to:
  /// **'Sign-up is not enabled for this app yet. In the Firebase console, open Authentication and enable the Email/Password and Google providers.'**
  String get failureSignUpDisabled;

  /// No description provided for @failureTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please wait a moment and try again.'**
  String get failureTooManyAttempts;

  /// No description provided for @failureAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Please try again.'**
  String get failureAuthFailed;

  /// No description provided for @failureSomethingWrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get failureSomethingWrong;

  /// No description provided for @failurePhotoType.
  ///
  /// In en, this message translates to:
  /// **'Please choose a JPG, PNG, WebP or GIF image.'**
  String get failurePhotoType;

  /// No description provided for @failurePhotoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Photos must be smaller than 8 MB.'**
  String get failurePhotoTooLarge;

  /// No description provided for @failureVideoType.
  ///
  /// In en, this message translates to:
  /// **'Please choose an MP4, MOV or WebM video.'**
  String get failureVideoType;

  /// No description provided for @failureVideoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Videos must be smaller than 50 MB.'**
  String get failureVideoTooLarge;

  /// No description provided for @failureUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'The upload failed. Please try again.'**
  String get failureUploadFailed;

  /// No description provided for @failureAlreadyReviewed.
  ///
  /// In en, this message translates to:
  /// **'You have already reviewed this property.'**
  String get failureAlreadyReviewed;

  /// No description provided for @failureListingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This listing is no longer available.'**
  String get failureListingUnavailable;

  /// No description provided for @failureListingHidden.
  ///
  /// In en, this message translates to:
  /// **'This listing is not available right now.'**
  String get failureListingHidden;

  /// No description provided for @failureAlreadyReported.
  ///
  /// In en, this message translates to:
  /// **'You have already reported this listing.'**
  String get failureAlreadyReported;

  /// No description provided for @failureReportNotSent.
  ///
  /// In en, this message translates to:
  /// **'Could not send your report. Please try again.'**
  String get failureReportNotSent;

  /// No description provided for @failureVerifyEmailFirst.
  ///
  /// In en, this message translates to:
  /// **'Please verify your email first.'**
  String get failureVerifyEmailFirst;

  /// No description provided for @failurePastDate.
  ///
  /// In en, this message translates to:
  /// **'Please choose a date from today onwards.'**
  String get failurePastDate;

  /// No description provided for @failureFullyBooked.
  ///
  /// In en, this message translates to:
  /// **'This property is fully booked.'**
  String get failureFullyBooked;

  /// No description provided for @failureOwnListing.
  ///
  /// In en, this message translates to:
  /// **'You cannot book your own listing.'**
  String get failureOwnListing;

  /// No description provided for @failureActiveRequest.
  ///
  /// In en, this message translates to:
  /// **'You already have an active request for this property.'**
  String get failureActiveRequest;

  /// No description provided for @failureCommentRequired.
  ///
  /// In en, this message translates to:
  /// **'Please write a short comment.'**
  String get failureCommentRequired;

  /// No description provided for @failureReasonRequired.
  ///
  /// In en, this message translates to:
  /// **'Please choose a reason.'**
  String get failureReasonRequired;

  /// No description provided for @authWelcomeSignup.
  ///
  /// In en, this message translates to:
  /// **'Welcome to UniStay, {name}! Check your inbox to verify your email.'**
  String authWelcomeSignup(String name);

  /// No description provided for @authWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back, {name}!'**
  String authWelcomeBack(String name);

  /// No description provided for @authResetSent.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for that email, a reset link has been sent.'**
  String get authResetSent;

  /// No description provided for @authNameShort.
  ///
  /// In en, this message translates to:
  /// **'Please enter your full name.'**
  String get authNameShort;

  /// No description provided for @authSubtitleAny.
  ///
  /// In en, this message translates to:
  /// **'Join UniStay as a Student or Landlord'**
  String get authSubtitleAny;

  /// No description provided for @authSubtitleRole.
  ///
  /// In en, this message translates to:
  /// **'Join UniStay as a {role}'**
  String authSubtitleRole(String role);

  /// No description provided for @authSignInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue to UniStay'**
  String get authSignInSubtitle;

  /// No description provided for @authRoleAccount.
  ///
  /// In en, this message translates to:
  /// **'{role} account'**
  String authRoleAccount(String role);

  /// No description provided for @authCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get authCreateAccount;

  /// No description provided for @authWelcomeBackTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get authWelcomeBackTitle;

  /// No description provided for @authFullName.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get authFullName;

  /// No description provided for @authNameHintStudent.
  ///
  /// In en, this message translates to:
  /// **'Seun Daniel'**
  String get authNameHintStudent;

  /// No description provided for @authNameHintLandlord.
  ///
  /// In en, this message translates to:
  /// **'Eng. Karim Mansour'**
  String get authNameHintLandlord;

  /// No description provided for @authEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get authEmailAddress;

  /// No description provided for @authEmailHint.
  ///
  /// In en, this message translates to:
  /// **'name@university.edu'**
  String get authEmailHint;

  /// No description provided for @authEmailHintLandlord.
  ///
  /// In en, this message translates to:
  /// **'name@example.com'**
  String get authEmailHintLandlord;

  /// No description provided for @authUniversity.
  ///
  /// In en, this message translates to:
  /// **'University'**
  String get authUniversity;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get authConfirmPassword;

  /// No description provided for @authPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match.'**
  String get authPasswordMismatch;

  /// No description provided for @authAgreePrefix.
  ///
  /// In en, this message translates to:
  /// **'I agree to the'**
  String get authAgreePrefix;

  /// No description provided for @authTermsRequired.
  ///
  /// In en, this message translates to:
  /// **'Please accept the Terms & Privacy Policy to create an account.'**
  String get authTermsRequired;

  /// No description provided for @authShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get authShowPassword;

  /// No description provided for @authHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get authHidePassword;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgotPassword;

  /// No description provided for @authSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get authSignIn;

  /// No description provided for @authOrContinueWith.
  ///
  /// In en, this message translates to:
  /// **'or continue with'**
  String get authOrContinueWith;

  /// No description provided for @authContinueGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google ({role})'**
  String authContinueGoogle(String role);

  /// No description provided for @authContinueGooglePlain.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get authContinueGooglePlain;

  /// No description provided for @authChooseRoleTitle.
  ///
  /// In en, this message translates to:
  /// **'How will you use UniStay?'**
  String get authChooseRoleTitle;

  /// No description provided for @authChooseRoleBody.
  ///
  /// In en, this message translates to:
  /// **'Choose the type of your new account. It cannot be changed later.'**
  String get authChooseRoleBody;

  /// No description provided for @authChooseRoleStudentHint.
  ///
  /// In en, this message translates to:
  /// **'Find, visit and book student housing'**
  String get authChooseRoleStudentHint;

  /// No description provided for @authChooseRoleLandlordHint.
  ///
  /// In en, this message translates to:
  /// **'List your properties and answer requests'**
  String get authChooseRoleLandlordHint;

  /// No description provided for @authNewAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get authNewAccountTitle;

  /// No description provided for @authNewAccountBody.
  ///
  /// In en, this message translates to:
  /// **'This Google account is new to UniStay. A new account will be created for you: {role}.'**
  String authNewAccountBody(String role);

  /// No description provided for @authHaveAccountQuestion.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? '**
  String get authHaveAccountQuestion;

  /// No description provided for @authNoAccountQuestion.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? '**
  String get authNoAccountQuestion;

  /// No description provided for @authSignUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get authSignUp;

  /// No description provided for @messagesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get messagesEmptyTitle;

  /// No description provided for @messagesEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tap \"Message\" on any property to start chatting directly.'**
  String get messagesEmptySubtitle;

  /// No description provided for @chatViewProperty.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get chatViewProperty;

  /// No description provided for @chatSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Message not sent. Check your connection.'**
  String get chatSendFailed;

  /// No description provided for @chatLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this conversation. Check your connection and try again.'**
  String get chatLoadFailed;

  /// No description provided for @chatStartPrompt.
  ///
  /// In en, this message translates to:
  /// **'Start your conversation about {property}.'**
  String chatStartPrompt(String property);

  /// No description provided for @chatInputHint.
  ///
  /// In en, this message translates to:
  /// **'Type a message...'**
  String get chatInputHint;

  /// No description provided for @chatSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get chatSending;

  /// No description provided for @chatSentTick.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get chatSentTick;

  /// No description provided for @chatReadTick.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get chatReadTick;

  /// No description provided for @chatMessageOptions.
  ///
  /// In en, this message translates to:
  /// **'Message options'**
  String get chatMessageOptions;

  /// No description provided for @chatCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get chatCopy;

  /// No description provided for @chatCopied.
  ///
  /// In en, this message translates to:
  /// **'Message copied'**
  String get chatCopied;

  /// No description provided for @chatYouPreview.
  ///
  /// In en, this message translates to:
  /// **'You: {text}'**
  String chatYouPreview(String text);

  /// No description provided for @chatMoneyWarning.
  ///
  /// In en, this message translates to:
  /// **'Take care: do not hand over cash or a deposit before you have seen the place and agreed the terms in writing.'**
  String get chatMoneyWarning;

  /// No description provided for @profileVerifiedStudent.
  ///
  /// In en, this message translates to:
  /// **'Verified Student'**
  String get profileVerifiedStudent;

  /// No description provided for @profileVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get profileVerified;

  /// No description provided for @profilePushNotifications.
  ///
  /// In en, this message translates to:
  /// **'Push Notifications'**
  String get profilePushNotifications;

  /// No description provided for @profilePushEnabled.
  ///
  /// In en, this message translates to:
  /// **'Push notifications enabled'**
  String get profilePushEnabled;

  /// No description provided for @profilePushMuted.
  ///
  /// In en, this message translates to:
  /// **'Push notifications muted'**
  String get profilePushMuted;

  /// No description provided for @profileLoggedOut.
  ///
  /// In en, this message translates to:
  /// **'Logged out successfully'**
  String get profileLoggedOut;

  /// No description provided for @profileAccountDeleted.
  ///
  /// In en, this message translates to:
  /// **'Account deleted'**
  String get profileAccountDeleted;

  /// No description provided for @profileDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to permanently delete your UniStay account? Your listings will be removed and your active bookings cancelled. This cannot be undone.'**
  String get profileDeleteConfirm;

  /// No description provided for @profileDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete your account. Please try again.'**
  String get profileDeleteFailed;

  /// No description provided for @profileNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Please enter your full name (2 to 80 characters).'**
  String get profileNameInvalid;

  /// No description provided for @profileBudgetInvalid.
  ///
  /// In en, this message translates to:
  /// **'Monthly budget must be between EGP 1,000 and EGP 25,000.'**
  String get profileBudgetInvalid;

  /// No description provided for @profileUpdatedWithPassword.
  ///
  /// In en, this message translates to:
  /// **'Profile & password updated!'**
  String get profileUpdatedWithPassword;

  /// No description provided for @profileUpdated.
  ///
  /// In en, this message translates to:
  /// **'Profile updated successfully!'**
  String get profileUpdated;

  /// No description provided for @profileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save changes. Please try again.'**
  String get profileSaveFailed;

  /// No description provided for @profilePhone.
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get profilePhone;

  /// No description provided for @profileUniversity.
  ///
  /// In en, this message translates to:
  /// **'Selected University'**
  String get profileUniversity;

  /// No description provided for @profileBudget.
  ///
  /// In en, this message translates to:
  /// **'Monthly Budget (EGP) — Used for Smart Recommendations'**
  String get profileBudget;

  /// No description provided for @profileRoommateGender.
  ///
  /// In en, this message translates to:
  /// **'Preferred Roommate Gender'**
  String get profileRoommateGender;

  /// No description provided for @profilePropertyType.
  ///
  /// In en, this message translates to:
  /// **'Preferred Property Type'**
  String get profilePropertyType;

  /// No description provided for @profileNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password (optional)'**
  String get profileNewPassword;

  /// No description provided for @profileNewPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to keep current password'**
  String get profileNewPasswordHint;

  /// No description provided for @profileSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get profileSaveChanges;

  /// No description provided for @notificationsMarkAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get notificationsMarkAllRead;

  /// No description provided for @notificationsMarkFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not mark notifications as read.'**
  String get notificationsMarkFailed;

  /// No description provided for @notificationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get notificationsEmpty;

  /// No description provided for @notificationsClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get notificationsClearAll;

  /// No description provided for @notificationsClearTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear all notifications?'**
  String get notificationsClearTitle;

  /// No description provided for @notificationsClearMessage.
  ///
  /// In en, this message translates to:
  /// **'All your notifications will be deleted. You can undo this for a few seconds.'**
  String get notificationsClearMessage;

  /// No description provided for @notificationsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Notification deleted'**
  String get notificationsDeleted;

  /// No description provided for @notificationsCleared.
  ///
  /// In en, this message translates to:
  /// **'Notifications cleared'**
  String get notificationsCleared;

  /// No description provided for @notificationsDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete notifications.'**
  String get notificationsDeleteFailed;

  /// No description provided for @notificationsEarlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get notificationsEarlier;

  /// No description provided for @commonToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get commonToday;

  /// No description provided for @commonYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get commonYesterday;

  /// No description provided for @commonUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get commonUndo;

  /// No description provided for @notifWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to UniStay'**
  String get notifWelcomeTitle;

  /// No description provided for @notifWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Hi {name}, your {role} account is ready.'**
  String notifWelcomeBody(String name, String role);

  /// No description provided for @chatLoadOlder.
  ///
  /// In en, this message translates to:
  /// **'Load older messages'**
  String get chatLoadOlder;

  /// No description provided for @chatListingRemovedLabel.
  ///
  /// In en, this message translates to:
  /// **'{property} · listing removed'**
  String chatListingRemovedLabel(String property);

  /// No description provided for @chatListingRemovedNote.
  ///
  /// In en, this message translates to:
  /// **'This listing was removed, so new messages cannot be sent here.'**
  String get chatListingRemovedNote;

  /// No description provided for @blockAction.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get blockAction;

  /// No description provided for @blockConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Block {name}?'**
  String blockConfirmTitle(String name);

  /// No description provided for @blockConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'They can no longer send you messages or booking requests, and what they sent is hidden. Pending requests between you are cancelled or rejected, and unblocking does not restore them. You can unblock them later.'**
  String get blockConfirmBody;

  /// No description provided for @blockedBanner.
  ///
  /// In en, this message translates to:
  /// **'You blocked {name}.'**
  String blockedBanner(String name);

  /// No description provided for @unblockAction.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get unblockAction;

  /// No description provided for @blockedPeople.
  ///
  /// In en, this message translates to:
  /// **'Blocked people ({count})'**
  String blockedPeople(int count);

  /// No description provided for @blockedDone.
  ///
  /// In en, this message translates to:
  /// **'{name} is blocked.'**
  String blockedDone(String name);

  /// No description provided for @unblockedDone.
  ///
  /// In en, this message translates to:
  /// **'{name} is unblocked.'**
  String unblockedDone(String name);

  /// No description provided for @blockFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update your block list.'**
  String get blockFailed;

  /// No description provided for @blockedPeopleTitle.
  ///
  /// In en, this message translates to:
  /// **'Blocked people'**
  String get blockedPeopleTitle;

  /// No description provided for @blockedPeopleEmpty.
  ///
  /// In en, this message translates to:
  /// **'You have not blocked anyone'**
  String get blockedPeopleEmpty;

  /// No description provided for @blockedPeopleLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your block list.'**
  String get blockedPeopleLoadFailed;

  /// No description provided for @detailBlockLandlord.
  ///
  /// In en, this message translates to:
  /// **'Block landlord'**
  String get detailBlockLandlord;

  /// No description provided for @detailLandlordBlocked.
  ///
  /// In en, this message translates to:
  /// **'You blocked this landlord'**
  String get detailLandlordBlocked;

  /// No description provided for @notifUnnamedListing.
  ///
  /// In en, this message translates to:
  /// **'a listing'**
  String get notifUnnamedListing;

  /// No description provided for @notifUnnamedStudent.
  ///
  /// In en, this message translates to:
  /// **'A student'**
  String get notifUnnamedStudent;

  /// No description provided for @notifVisitScheduledTitle.
  ///
  /// In en, this message translates to:
  /// **'Visit scheduled'**
  String get notifVisitScheduledTitle;

  /// No description provided for @notifVisitScheduledBody.
  ///
  /// In en, this message translates to:
  /// **'Your visit to {property} is set for {date}.'**
  String notifVisitScheduledBody(String date, String property);

  /// No description provided for @notifBookingSentTitle.
  ///
  /// In en, this message translates to:
  /// **'Request sent'**
  String get notifBookingSentTitle;

  /// No description provided for @notifBookingSentBody.
  ///
  /// In en, this message translates to:
  /// **'Your request for {property} on {date} was sent.'**
  String notifBookingSentBody(String date, String property);

  /// No description provided for @notifNewVisitTitle.
  ///
  /// In en, this message translates to:
  /// **'New visit request'**
  String get notifNewVisitTitle;

  /// No description provided for @notifNewVisitBody.
  ///
  /// In en, this message translates to:
  /// **'{student} wants to visit {property} on {date} at {time}.'**
  String notifNewVisitBody(
      String date, String property, String student, String time);

  /// No description provided for @notifNewBookingTitle.
  ///
  /// In en, this message translates to:
  /// **'New booking request'**
  String get notifNewBookingTitle;

  /// No description provided for @notifNewBookingBody.
  ///
  /// In en, this message translates to:
  /// **'{student} requested {property} from {date}.'**
  String notifNewBookingBody(String date, String property, String student);

  /// No description provided for @notifBookingStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Booking update'**
  String get notifBookingStatusTitle;

  /// No description provided for @notifBookingStatusBody.
  ///
  /// In en, this message translates to:
  /// **'{property} on {date} at {time}: {status}.'**
  String notifBookingStatusBody(
      String date, String property, String status, String time);

  /// No description provided for @notifBookingInvalidTitle.
  ///
  /// In en, this message translates to:
  /// **'Booking cancelled'**
  String get notifBookingInvalidTitle;

  /// No description provided for @notifBookingInvalidBody.
  ///
  /// In en, this message translates to:
  /// **'{property}: {reason}.'**
  String notifBookingInvalidBody(String property, String reason);

  /// No description provided for @notifListingPublishedTitle.
  ///
  /// In en, this message translates to:
  /// **'Listing published'**
  String get notifListingPublishedTitle;

  /// No description provided for @notifListingPublishedBody.
  ///
  /// In en, this message translates to:
  /// **'{property} is now live.'**
  String notifListingPublishedBody(String property);

  /// No description provided for @notifListingLimitTitle.
  ///
  /// In en, this message translates to:
  /// **'Listing limit reached'**
  String get notifListingLimitTitle;

  /// No description provided for @notifListingLimitBody.
  ///
  /// In en, this message translates to:
  /// **'{property} was removed because you reached the listing limit.'**
  String notifListingLimitBody(String property);

  /// No description provided for @notifVerificationExpiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification expired'**
  String get notifVerificationExpiredTitle;

  /// No description provided for @notifVerificationExpiredBody.
  ///
  /// In en, this message translates to:
  /// **'Your approval has expired. Open Profile, then Verification, to send new documents.'**
  String get notifVerificationExpiredBody;

  /// No description provided for @notifReasonPast.
  ///
  /// In en, this message translates to:
  /// **'the date has passed'**
  String get notifReasonPast;

  /// No description provided for @notifReasonFull.
  ///
  /// In en, this message translates to:
  /// **'the listing is fully booked'**
  String get notifReasonFull;

  /// No description provided for @notifReasonDuplicate.
  ///
  /// In en, this message translates to:
  /// **'you already have an active request'**
  String get notifReasonDuplicate;

  /// No description provided for @notifReasonSlot.
  ///
  /// In en, this message translates to:
  /// **'that visit time is already taken'**
  String get notifReasonSlot;

  /// No description provided for @notifReasonRemoved.
  ///
  /// In en, this message translates to:
  /// **'the listing was removed'**
  String get notifReasonRemoved;

  /// No description provided for @notifReasonUnavailable.
  ///
  /// In en, this message translates to:
  /// **'the listing is not available right now'**
  String get notifReasonUnavailable;

  /// No description provided for @helpTitle.
  ///
  /// In en, this message translates to:
  /// **'Help Center & FAQs'**
  String get helpTitle;

  /// No description provided for @helpFaq1Question.
  ///
  /// In en, this message translates to:
  /// **'How do I schedule an apartment visit?'**
  String get helpFaq1Question;

  /// No description provided for @helpFaq1Answer.
  ///
  /// In en, this message translates to:
  /// **'Open any property page, tap \"Book / Visit\", choose a date and time slot, and submit. The landlord will confirm directly.'**
  String get helpFaq1Answer;

  /// No description provided for @helpFaq2Question.
  ///
  /// In en, this message translates to:
  /// **'How do Smart Recommendations work?'**
  String get helpFaq2Question;

  /// No description provided for @helpFaq2Answer.
  ///
  /// In en, this message translates to:
  /// **'UniStay analyzes your monthly budget, selected university, distance, recent searches, and favorites to highlight the best matches on your Home screen. On your device it also learns from what you do with listings; under \"Why these?\" you can switch that off or reset it.'**
  String get helpFaq2Answer;

  /// No description provided for @helpFaq3Question.
  ///
  /// In en, this message translates to:
  /// **'How do I report a misleading listing?'**
  String get helpFaq3Question;

  /// No description provided for @helpFaq3Answer.
  ///
  /// In en, this message translates to:
  /// **'Tap the flag icon at the top right of any Property Details screen to notify our safety team.'**
  String get helpFaq3Answer;

  /// No description provided for @helpContactSupport.
  ///
  /// In en, this message translates to:
  /// **'Contact Support'**
  String get helpContactSupport;

  /// No description provided for @helpEmailUs.
  ///
  /// In en, this message translates to:
  /// **'Email us at {email}'**
  String helpEmailUs(String email);

  /// No description provided for @helpMailSubject.
  ///
  /// In en, this message translates to:
  /// **'UniStay Support Request'**
  String get helpMailSubject;

  /// No description provided for @legalTermsTab.
  ///
  /// In en, this message translates to:
  /// **'Terms & Conditions'**
  String get legalTermsTab;

  /// No description provided for @legalPrivacyTab.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get legalPrivacyTab;

  /// No description provided for @legalTerms1.
  ///
  /// In en, this message translates to:
  /// **'UniStay helps university students find off-campus housing. Landlords list rooms and apartments, the listings are shown on a map, and students can request a visit or a stay and message the landlord. UniStay does not take payments, hold deposits or sign rental agreements. Any agreement between a student and a landlord is made offline, directly between them.'**
  String get legalTerms1;

  /// No description provided for @legalTerms2.
  ///
  /// In en, this message translates to:
  /// **'Use UniStay honestly. Landlords must publish only listings they have the right to offer, with accurate prices, photos and availability. Reviews must describe your own experience. Do not harass anyone, send spam or scams, impersonate another person, or post content that is unlawful or offensive. Visit a property and read its terms before agreeing to anything offline.'**
  String get legalTerms2;

  /// No description provided for @legalPrivacy1.
  ///
  /// In en, this message translates to:
  /// **'Account: your name, email address, role (student or landlord) and university. Firebase Authentication handles your password, and UniStay does not store it. Profile: optional phone number and photo, your language and your notification setting. Preferences: saved listings, recently viewed listings, recent searches and your monthly budget.'**
  String get legalPrivacy1;

  /// No description provided for @legalPrivacy2.
  ///
  /// In en, this message translates to:
  /// **'Listings you publish: title, address, rent, description, photos and the map position. Activity: bookings and visit requests, messages, reviews and reports. A report on a message, a review or a visit or move-in request keeps a copy of what was reported (for a request, its notes, its listing and the two accounts), which only UniStay administrators read. For landlords, we measure how long students waited for an answer to a message or a request, to work out a typical reply time. Each listing counts the students who have sent it a request, and notes who has been counted. Devices: push notification tokens for the devices where you turn notifications on. On Android, crash reports are sent to Firebase Crashlytics. A review keeps a hashed form (SHA-256) of your email address, so the same address cannot review the same listing twice. Verification: if you ask to be verified, photos of your documents (proof of enrolment or a student ID; for landlords a national ID and proof of the right to rent), which only UniStay administrators open. These photos are deleted 30 days after an administrator decides on them; photos that no request waiting for a decision includes, such as ones never sent, are deleted 30 days after they were uploaded. So that administrators can notice a phone number or a document used by more than one account, we also keep a fingerprint (a one-way hash) of your phone number if you have a verification record, and of each document you send. A fingerprint contains no number or picture. The fingerprints of documents are kept after the photos are deleted, until you delete your account. A student\'s approval ends on a 1 October, and new documents are then needed to be verified again. Notifications in the app\'s inbox are deleted 90 days after they were sent. If you have moved in somewhere through UniStay, the students living at the same listing see your first name, the status you choose in My Room and what you put in its shared fridge. If someone raises the fridge alarm, its players see who raised it, what went missing, who has answered and the result; votes are not shown to anyone and are deleted when the case closes. The result is shown for a day and kept until the next alarm there. On the task board they see the tasks you pin or take, what you answer when checking one (counted, not named), your points and your lately finished tasks, until you remove them, delete your account or the board changes after you move out. An item stays until it is taken out or you delete your account; after you move out it is no longer shown, and it is removed at the next change to that fridge.'**
  String get legalPrivacy2;

  /// No description provided for @verifyBanner.
  ///
  /// In en, this message translates to:
  /// **'Verify your email ({email}) to book, message, review and save listings.'**
  String verifyBanner(String email);

  /// No description provided for @verifyResend.
  ///
  /// In en, this message translates to:
  /// **'Resend email'**
  String get verifyResend;

  /// No description provided for @verifyIHaveVerified.
  ///
  /// In en, this message translates to:
  /// **'I have verified'**
  String get verifyIHaveVerified;

  /// No description provided for @verifySentTo.
  ///
  /// In en, this message translates to:
  /// **'Verification email sent to {email}.'**
  String verifySentTo(String email);

  /// No description provided for @verifySendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the email. Please try again.'**
  String get verifySendFailed;

  /// No description provided for @verifyDone.
  ///
  /// In en, this message translates to:
  /// **'Email verified. Thank you!'**
  String get verifyDone;

  /// No description provided for @verifyNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not verified yet. Open the link in your email first.'**
  String get verifyNotYet;

  /// No description provided for @verifyCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check verification. Please try again.'**
  String get verifyCheckFailed;

  /// No description provided for @commonTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get commonTryAgain;

  /// No description provided for @commonResetFilters.
  ///
  /// In en, this message translates to:
  /// **'Reset Filters'**
  String get commonResetFilters;

  /// No description provided for @commonMapView.
  ///
  /// In en, this message translates to:
  /// **'Map View'**
  String get commonMapView;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get commonShare;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonRemoveFromSaved.
  ///
  /// In en, this message translates to:
  /// **'Remove from saved'**
  String get commonRemoveFromSaved;

  /// No description provided for @commonLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get commonLoadMore;

  /// No description provided for @commonLoadingDots.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get commonLoadingDots;

  /// No description provided for @commonViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View Details'**
  String get commonViewDetails;

  /// No description provided for @commonGender.
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get commonGender;

  /// No description provided for @commonType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get commonType;

  /// No description provided for @commonPerMonthShort.
  ///
  /// In en, this message translates to:
  /// **'/mo'**
  String get commonPerMonthShort;

  /// No description provided for @commonDistanceKm.
  ///
  /// In en, this message translates to:
  /// **'{km} km'**
  String commonDistanceKm(String km);

  /// No description provided for @priceMonthly.
  ///
  /// In en, this message translates to:
  /// **'{price} / month'**
  String priceMonthly(String price);

  /// No description provided for @priceMonthShort.
  ///
  /// In en, this message translates to:
  /// **'{price} / mo'**
  String priceMonthShort(String price);

  /// No description provided for @homeLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load listings.'**
  String get homeLoadFailed;

  /// No description provided for @homeNoListings.
  ///
  /// In en, this message translates to:
  /// **'No listings yet'**
  String get homeNoListings;

  /// No description provided for @homeNoListingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Properties published by landlords on UniStay will appear here.'**
  String get homeNoListingsSubtitle;

  /// No description provided for @homeMatchScore.
  ///
  /// In en, this message translates to:
  /// **'{score}% Match'**
  String homeMatchScore(int score);

  /// No description provided for @badgeFeatured.
  ///
  /// In en, this message translates to:
  /// **'Featured'**
  String get badgeFeatured;

  /// No description provided for @badgeInspected.
  ///
  /// In en, this message translates to:
  /// **'Inspected {date}'**
  String badgeInspected(String date);

  /// No description provided for @detailInspectionNote.
  ///
  /// In en, this message translates to:
  /// **'Inspection note: {note}'**
  String detailInspectionNote(String note);

  /// No description provided for @recReasonNew.
  ///
  /// In en, this message translates to:
  /// **'New on UniStay'**
  String get recReasonNew;

  /// No description provided for @recReasonBudget.
  ///
  /// In en, this message translates to:
  /// **'Fits your monthly budget'**
  String get recReasonBudget;

  /// No description provided for @recReasonMatchesAllFilters.
  ///
  /// In en, this message translates to:
  /// **'Matches all your filters'**
  String get recReasonMatchesAllFilters;

  /// No description provided for @recReasonMatchesSomeFilters.
  ///
  /// In en, this message translates to:
  /// **'Matches {met} of {total} of your filters'**
  String recReasonMatchesSomeFilters(int met, int total);

  /// No description provided for @recReasonNearUniversity.
  ///
  /// In en, this message translates to:
  /// **'Near {university}'**
  String recReasonNearUniversity(String university);

  /// No description provided for @recReasonNearCampus.
  ///
  /// In en, this message translates to:
  /// **'{km} km from campus'**
  String recReasonNearCampus(String km);

  /// No description provided for @recReasonRecentSearch.
  ///
  /// In en, this message translates to:
  /// **'Matches your recent search'**
  String get recReasonRecentSearch;

  /// No description provided for @recReasonTopRated.
  ///
  /// In en, this message translates to:
  /// **'Top rated ({rating}★) student housing'**
  String recReasonTopRated(String rating);

  /// No description provided for @recReasonAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available student housing'**
  String get recReasonAvailable;

  /// No description provided for @recWhy.
  ///
  /// In en, this message translates to:
  /// **'Why these?'**
  String get recWhy;

  /// No description provided for @recWhyIntro.
  ///
  /// In en, this message translates to:
  /// **'These picks are worked out from:'**
  String get recWhyIntro;

  /// No description provided for @recWhyViews.
  ///
  /// In en, this message translates to:
  /// **'Listings you viewed'**
  String get recWhyViews;

  /// No description provided for @recWhySaves.
  ///
  /// In en, this message translates to:
  /// **'Listings you saved'**
  String get recWhySaves;

  /// No description provided for @recWhyRequests.
  ///
  /// In en, this message translates to:
  /// **'Your booking and visit requests'**
  String get recWhyRequests;

  /// No description provided for @recWhySearches.
  ///
  /// In en, this message translates to:
  /// **'Your recent searches'**
  String get recWhySearches;

  /// No description provided for @recWhyBudget.
  ///
  /// In en, this message translates to:
  /// **'Your monthly budget'**
  String get recWhyBudget;

  /// No description provided for @recWhyCampus.
  ///
  /// In en, this message translates to:
  /// **'Your campus'**
  String get recWhyCampus;

  /// No description provided for @recWhyNote.
  ///
  /// In en, this message translates to:
  /// **'Your preferred room type and gender, and each listing\'s rating and popularity, count too. The match score shows how well a listing fits you.'**
  String get recWhyNote;

  /// No description provided for @searchRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent:'**
  String get searchRecent;

  /// No description provided for @searchLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load results.'**
  String get searchLoadFailed;

  /// No description provided for @searchFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} properties found}}'**
  String searchFound(int count);

  /// No description provided for @searchFoundPlus.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count}+ properties found}}'**
  String searchFoundPlus(int count);

  /// No description provided for @mapSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search this area'**
  String get mapSearchHint;

  /// No description provided for @mapListView.
  ///
  /// In en, this message translates to:
  /// **'List View'**
  String get mapListView;

  /// No description provided for @mapClosest.
  ///
  /// In en, this message translates to:
  /// **'Closest to Campus'**
  String get mapClosest;

  /// No description provided for @mapNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No listings match your search.'**
  String get mapNoMatches;

  /// No description provided for @mapNoLocation.
  ///
  /// In en, this message translates to:
  /// **'None of these listings has a map location yet.'**
  String get mapNoLocation;

  /// No description provided for @mapCentered.
  ///
  /// In en, this message translates to:
  /// **'Centered on {property}'**
  String mapCentered(String property);

  /// No description provided for @mapUnmapped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} listings have no map location}}'**
  String mapUnmapped(int count);

  /// No description provided for @filtersRentRange.
  ///
  /// In en, this message translates to:
  /// **'Monthly Rent Range'**
  String get filtersRentRange;

  /// No description provided for @filtersAnyPrice.
  ///
  /// In en, this message translates to:
  /// **'Any price'**
  String get filtersAnyPrice;

  /// No description provided for @filtersUpTo.
  ///
  /// In en, this message translates to:
  /// **'Up to {price}'**
  String filtersUpTo(String price);

  /// No description provided for @filtersPropertyType.
  ///
  /// In en, this message translates to:
  /// **'Room / Property Type'**
  String get filtersPropertyType;

  /// No description provided for @filtersFurnishing.
  ///
  /// In en, this message translates to:
  /// **'Furnishing'**
  String get filtersFurnishing;

  /// No description provided for @filtersMinRooms.
  ///
  /// In en, this message translates to:
  /// **'Min Rooms'**
  String get filtersMinRooms;

  /// No description provided for @filtersMinRoomsValue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1+ Room} other{{count}+ Rooms}}'**
  String filtersMinRoomsValue(int count);

  /// No description provided for @filtersMaxDistance.
  ///
  /// In en, this message translates to:
  /// **'Max Distance from Campus'**
  String get filtersMaxDistance;

  /// No description provided for @filtersAnyDistance.
  ///
  /// In en, this message translates to:
  /// **'Any distance'**
  String get filtersAnyDistance;

  /// No description provided for @filtersFacilities.
  ///
  /// In en, this message translates to:
  /// **'Facilities'**
  String get filtersFacilities;

  /// No description provided for @filtersSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all that apply'**
  String get filtersSelectAll;

  /// No description provided for @detailTitle.
  ///
  /// In en, this message translates to:
  /// **'Property'**
  String get detailTitle;

  /// No description provided for @detailVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get detailVideo;

  /// No description provided for @detailVideoFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the video tour.'**
  String get detailVideoFailed;

  /// No description provided for @detailNoPhone.
  ///
  /// In en, this message translates to:
  /// **'The landlord has not added a phone number yet.'**
  String get detailNoPhone;

  /// No description provided for @detailPhoneAfterVisit.
  ///
  /// In en, this message translates to:
  /// **'Phone and email appear after an accepted visit'**
  String get detailPhoneAfterVisit;

  /// No description provided for @contactChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get contactChat;

  /// No description provided for @contactEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get contactEmail;

  /// No description provided for @contactCall.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get contactCall;

  /// No description provided for @contactChatLandlord.
  ///
  /// In en, this message translates to:
  /// **'Chat with {name}'**
  String contactChatLandlord(String name);

  /// No description provided for @contactEmailLandlord.
  ///
  /// In en, this message translates to:
  /// **'Email {name}'**
  String contactEmailLandlord(String name);

  /// No description provided for @contactLocked.
  ///
  /// In en, this message translates to:
  /// **'You can email, call or message on WhatsApp after the landlord accepts your visit or booking.'**
  String get contactLocked;

  /// No description provided for @contactNoEmail.
  ///
  /// In en, this message translates to:
  /// **'The landlord has no email address.'**
  String get contactNoEmail;

  /// No description provided for @contactEmailFailed.
  ///
  /// In en, this message translates to:
  /// **'The email address could not be loaded. Try again.'**
  String get contactEmailFailed;

  /// No description provided for @contactEmailCopied.
  ///
  /// In en, this message translates to:
  /// **'Address copied: {email}'**
  String contactEmailCopied(String email);

  /// No description provided for @detailCallNumber.
  ///
  /// In en, this message translates to:
  /// **'Call {phone}'**
  String detailCallNumber(String phone);

  /// No description provided for @detailShareCopied.
  ///
  /// In en, this message translates to:
  /// **'Property details copied!'**
  String get detailShareCopied;

  /// No description provided for @detailShareText.
  ///
  /// In en, this message translates to:
  /// **'{title} — {price} / month, {address}. Found on UniStay.'**
  String detailShareText(String title, String price, String address);

  /// No description provided for @detailPrevPhoto.
  ///
  /// In en, this message translates to:
  /// **'Previous photo'**
  String get detailPrevPhoto;

  /// No description provided for @detailNextPhoto.
  ///
  /// In en, this message translates to:
  /// **'Next photo'**
  String get detailNextPhoto;

  /// No description provided for @reportTooltip.
  ///
  /// In en, this message translates to:
  /// **'Report Listing'**
  String get reportTooltip;

  /// No description provided for @detailLocationLine.
  ///
  /// In en, this message translates to:
  /// **'{address} • {km} km from {university}'**
  String detailLocationLine(String address, String km, String university);

  /// No description provided for @detailAvailableBeds.
  ///
  /// In en, this message translates to:
  /// **'Beds free now'**
  String get detailAvailableBeds;

  /// No description provided for @detailBedsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Bed} other{{count} Beds}}'**
  String detailBedsCount(int count);

  /// No description provided for @detailRooms.
  ///
  /// In en, this message translates to:
  /// **'Rooms in the home'**
  String get detailRooms;

  /// No description provided for @detailRoomsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Room} other{{count} Rooms}}'**
  String detailRoomsCount(int count);

  /// No description provided for @detailNearby.
  ///
  /// In en, this message translates to:
  /// **'Nearby Services'**
  String get detailNearby;

  /// No description provided for @detailRules.
  ///
  /// In en, this message translates to:
  /// **'Property Rules'**
  String get detailRules;

  /// No description provided for @detailLocation.
  ///
  /// In en, this message translates to:
  /// **'Location on Map'**
  String get detailLocation;

  /// No description provided for @detailOpenMap.
  ///
  /// In en, this message translates to:
  /// **'Open Full Map'**
  String get detailOpenMap;

  /// No description provided for @detailPropertyLandlord.
  ///
  /// In en, this message translates to:
  /// **'Property Landlord'**
  String get detailPropertyLandlord;

  /// No description provided for @detailDeposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit: '**
  String get detailDeposit;

  /// No description provided for @detailRatingLine.
  ///
  /// In en, this message translates to:
  /// **'{rating} Rating ({count, plural, other{{count} reviews}})'**
  String detailRatingLine(String rating, int count);

  /// No description provided for @detailNewNoReviews.
  ///
  /// In en, this message translates to:
  /// **'New · no reviews yet'**
  String get detailNewNoReviews;

  /// No description provided for @detailReadFeedback.
  ///
  /// In en, this message translates to:
  /// **'Read student feedback or write a review'**
  String get detailReadFeedback;

  /// No description provided for @cardTypeGender.
  ///
  /// In en, this message translates to:
  /// **'{type} • {gender}'**
  String cardTypeGender(String type, String gender);

  /// No description provided for @reviewAlreadyReviewed.
  ///
  /// In en, this message translates to:
  /// **'You reviewed this property'**
  String get reviewAlreadyReviewed;

  /// No description provided for @reviewNeedsStay.
  ///
  /// In en, this message translates to:
  /// **'You can review after an accepted visit or stay'**
  String get reviewNeedsStay;

  /// No description provided for @reviewsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load reviews. Please try again later.'**
  String get reviewsLoadFailed;

  /// No description provided for @reviewsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet. Be the first student to review this property!'**
  String get reviewsEmpty;

  /// No description provided for @reviewsFromNewest.
  ///
  /// In en, this message translates to:
  /// **'Averages of the newest {count} reviews'**
  String reviewsFromNewest(int count);

  /// No description provided for @listingNoLongerAvailable.
  ///
  /// In en, this message translates to:
  /// **'This listing is no longer available.'**
  String get listingNoLongerAvailable;

  /// No description provided for @listingNotAvailableNow.
  ///
  /// In en, this message translates to:
  /// **'Not available right now'**
  String get listingNotAvailableNow;

  /// No description provided for @listingNotAvailableNote.
  ///
  /// In en, this message translates to:
  /// **'It cannot be booked or contacted from here. Your conversations and accepted requests stay.'**
  String get listingNotAvailableNote;

  /// No description provided for @listingHiddenFromStudents.
  ///
  /// In en, this message translates to:
  /// **'Hidden from students'**
  String get listingHiddenFromStudents;

  /// No description provided for @listingHiddenSuspended.
  ///
  /// In en, this message translates to:
  /// **'Because your account is suspended.'**
  String get listingHiddenSuspended;

  /// No description provided for @listingHiddenRevoked.
  ///
  /// In en, this message translates to:
  /// **'Because your approval was withdrawn.'**
  String get listingHiddenRevoked;

  /// No description provided for @listingHiddenExpired.
  ///
  /// In en, this message translates to:
  /// **'Because your approval expired.'**
  String get listingHiddenExpired;

  /// No description provided for @reviewRateTitle.
  ///
  /// In en, this message translates to:
  /// **'Rate {property}'**
  String reviewRateTitle(String property);

  /// No description provided for @reviewHint.
  ///
  /// In en, this message translates to:
  /// **'Share your experience with cleanliness, Wi-Fi, and the landlord...'**
  String get reviewHint;

  /// No description provided for @reviewPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish Review'**
  String get reviewPublish;

  /// No description provided for @reviewCommentRequired.
  ///
  /// In en, this message translates to:
  /// **'Please write a short comment.'**
  String get reviewCommentRequired;

  /// No description provided for @reviewThanks.
  ///
  /// In en, this message translates to:
  /// **'Thank you for your review!'**
  String get reviewThanks;

  /// No description provided for @reviewPublishFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not publish your review.'**
  String get reviewPublishFailed;

  /// No description provided for @reviewStars.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 star} other{{count} stars}}'**
  String reviewStars(int count);

  /// No description provided for @reviewCountText.
  ///
  /// In en, this message translates to:
  /// **'({count, plural, other{{count} reviews}})'**
  String reviewCountText(int count);

  /// No description provided for @savedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved properties yet'**
  String get savedEmpty;

  /// No description provided for @savedExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore Housing'**
  String get savedExplore;

  /// No description provided for @savedCompareCount.
  ///
  /// In en, this message translates to:
  /// **'Compare ({count})'**
  String savedCompareCount(int count);

  /// No description provided for @compareLimit.
  ///
  /// In en, this message translates to:
  /// **'You can compare up to 3 properties.'**
  String get compareLimit;

  /// No description provided for @compareSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get compareSelected;

  /// No description provided for @compareAdd.
  ///
  /// In en, this message translates to:
  /// **'+ Compare'**
  String get compareAdd;

  /// No description provided for @compareTitle.
  ///
  /// In en, this message translates to:
  /// **'Compare Properties'**
  String get compareTitle;

  /// No description provided for @compareFeature.
  ///
  /// In en, this message translates to:
  /// **'Feature'**
  String get compareFeature;

  /// No description provided for @compareRowRent.
  ///
  /// In en, this message translates to:
  /// **'Monthly Rent'**
  String get compareRowRent;

  /// No description provided for @compareRowDeposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get compareRowDeposit;

  /// No description provided for @compareRowDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get compareRowDistance;

  /// No description provided for @compareRowRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get compareRowRating;

  /// No description provided for @compareRowAmenities.
  ///
  /// In en, this message translates to:
  /// **'Amenities'**
  String get compareRowAmenities;

  /// No description provided for @compareIncluded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} included}}'**
  String compareIncluded(int count);

  /// No description provided for @compareNeedTwo.
  ///
  /// In en, this message translates to:
  /// **'Select at least two saved properties to compare.'**
  String get compareNeedTwo;

  /// No description provided for @recentEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recently viewed properties yet'**
  String get recentEmpty;

  /// No description provided for @recentRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from recently viewed'**
  String get recentRemove;

  /// No description provided for @recentClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get recentClearAll;

  /// No description provided for @recentClearTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear recently viewed?'**
  String get recentClearTitle;

  /// No description provided for @recentClearMessage.
  ///
  /// In en, this message translates to:
  /// **'Your viewing history is removed, and recommendations stop learning from it.'**
  String get recentClearMessage;

  /// No description provided for @recentLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your recently viewed properties.'**
  String get recentLoadFailed;

  /// No description provided for @recentUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update your history. Please try again.'**
  String get recentUpdateFailed;

  /// No description provided for @homeContinueLooking.
  ///
  /// In en, this message translates to:
  /// **'Continue looking'**
  String get homeContinueLooking;

  /// No description provided for @favSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to your favorites'**
  String get favSaved;

  /// No description provided for @favRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from saved properties'**
  String get favRemoved;

  /// No description provided for @favFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update favorites.'**
  String get favFailed;

  /// No description provided for @reportTitle.
  ///
  /// In en, this message translates to:
  /// **'Report Listing or Landlord'**
  String get reportTitle;

  /// No description provided for @reportSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit Report'**
  String get reportSubmit;

  /// No description provided for @reportChooseReason.
  ///
  /// In en, this message translates to:
  /// **'Please choose a reason for your report.'**
  String get reportChooseReason;

  /// No description provided for @reportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Report submitted. Thank you for keeping UniStay safe.'**
  String get reportSubmitted;

  /// No description provided for @reportSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not submit your report. Please try again.'**
  String get reportSubmitFailed;

  /// No description provided for @bookingTitle.
  ///
  /// In en, this message translates to:
  /// **'Booking & Visit Scheduling'**
  String get bookingTitle;

  /// No description provided for @bookingVisitScheduled.
  ///
  /// In en, this message translates to:
  /// **'Visit scheduled successfully!'**
  String get bookingVisitScheduled;

  /// No description provided for @bookingRequestSent.
  ///
  /// In en, this message translates to:
  /// **'Booking request sent to landlord!'**
  String get bookingRequestSent;

  /// No description provided for @bookingSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send your request. Please try again.'**
  String get bookingSendFailed;

  /// No description provided for @bookingKindVisit.
  ///
  /// In en, this message translates to:
  /// **'Schedule Visit'**
  String get bookingKindVisit;

  /// No description provided for @bookingKindBooking.
  ///
  /// In en, this message translates to:
  /// **'Send Booking Request'**
  String get bookingKindBooking;

  /// No description provided for @bookingPreferredDate.
  ///
  /// In en, this message translates to:
  /// **'Preferred Visit Date'**
  String get bookingPreferredDate;

  /// No description provided for @bookingMoveInDate.
  ///
  /// In en, this message translates to:
  /// **'Expected Move-in Date'**
  String get bookingMoveInDate;

  /// No description provided for @bookingSelectSlot.
  ///
  /// In en, this message translates to:
  /// **'Select Time Slot'**
  String get bookingSelectSlot;

  /// No description provided for @bookingStayDuration.
  ///
  /// In en, this message translates to:
  /// **'Stay Duration (Months)'**
  String get bookingStayDuration;

  /// No description provided for @bookingNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Message to Landlord (Optional)'**
  String get bookingNotesLabel;

  /// No description provided for @bookingNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Mention any questions or preferences...'**
  String get bookingNotesHint;

  /// No description provided for @bookingConfirmVisit.
  ///
  /// In en, this message translates to:
  /// **'Confirm Visit Appointment'**
  String get bookingConfirmVisit;

  /// No description provided for @bookingSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit Booking Request'**
  String get bookingSubmit;

  /// No description provided for @bookingFullyBooked.
  ///
  /// In en, this message translates to:
  /// **'This property is fully booked'**
  String get bookingFullyBooked;

  /// No description provided for @rescheduleNewDate.
  ///
  /// In en, this message translates to:
  /// **'New Date'**
  String get rescheduleNewDate;

  /// No description provided for @rescheduleNewSlot.
  ///
  /// In en, this message translates to:
  /// **'New Time Slot'**
  String get rescheduleNewSlot;

  /// No description provided for @rescheduleSave.
  ///
  /// In en, this message translates to:
  /// **'Save Schedule'**
  String get rescheduleSave;

  /// No description provided for @rescheduleTitleVisit.
  ///
  /// In en, this message translates to:
  /// **'Reschedule Visit'**
  String get rescheduleTitleVisit;

  /// No description provided for @rescheduleTitleBooking.
  ///
  /// In en, this message translates to:
  /// **'Reschedule Booking'**
  String get rescheduleTitleBooking;

  /// No description provided for @bookingUpdatedTo.
  ///
  /// In en, this message translates to:
  /// **'Updated to {status}'**
  String bookingUpdatedTo(String status);

  /// No description provided for @bookingUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update this booking.'**
  String get bookingUpdateFailed;

  /// No description provided for @bookingsUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get bookingsUpcoming;

  /// No description provided for @bookingsHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get bookingsHistory;

  /// No description provided for @bookingsEmptyUpcoming.
  ///
  /// In en, this message translates to:
  /// **'No upcoming requests'**
  String get bookingsEmptyUpcoming;

  /// No description provided for @bookingsEmptyHistory.
  ///
  /// In en, this message translates to:
  /// **'No past requests'**
  String get bookingsEmptyHistory;

  /// No description provided for @requestKindBookings.
  ///
  /// In en, this message translates to:
  /// **'Booking requests'**
  String get requestKindBookings;

  /// No description provided for @requestKindVisits.
  ///
  /// In en, this message translates to:
  /// **'Visit requests'**
  String get requestKindVisits;

  /// No description provided for @requestsWaiting.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting'**
  String requestsWaiting(String count);

  /// No description provided for @requestsTotal.
  ///
  /// In en, this message translates to:
  /// **'{count} total'**
  String requestsTotal(String count);

  /// No description provided for @requestsNeedsAnswer.
  ///
  /// In en, this message translates to:
  /// **'Needs answer'**
  String get requestsNeedsAnswer;

  /// No description provided for @requestsNoneLoadedYet.
  ///
  /// In en, this message translates to:
  /// **'None among the requests loaded so far'**
  String get requestsNoneLoadedYet;

  /// No description provided for @requestsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load requests. Check your connection and try again.'**
  String get requestsLoadFailed;

  /// No description provided for @bookingTypeVisit.
  ///
  /// In en, this message translates to:
  /// **'Visit Request'**
  String get bookingTypeVisit;

  /// No description provided for @bookingTypeRequest.
  ///
  /// In en, this message translates to:
  /// **'Booking Request'**
  String get bookingTypeRequest;

  /// No description provided for @bookingWhen.
  ///
  /// In en, this message translates to:
  /// **'{date} • {time}'**
  String bookingWhen(String date, String time);

  /// No description provided for @bookingWhenMonths.
  ///
  /// In en, this message translates to:
  /// **'{date} • {time} • {months, plural, other{{months} mos}}'**
  String bookingWhenMonths(String date, String time, int months);

  /// No description provided for @bookingReschedule.
  ///
  /// In en, this message translates to:
  /// **'Reschedule'**
  String get bookingReschedule;

  /// No description provided for @bookingCancelTitleVisit.
  ///
  /// In en, this message translates to:
  /// **'Cancel Visit'**
  String get bookingCancelTitleVisit;

  /// No description provided for @bookingCancelTitleBooking.
  ///
  /// In en, this message translates to:
  /// **'Cancel Booking'**
  String get bookingCancelTitleBooking;

  /// No description provided for @bookingCancelMessage.
  ///
  /// In en, this message translates to:
  /// **'Cancel your {kind} for {property} on {date}?'**
  String bookingCancelMessage(String kind, String property, String date);

  /// No description provided for @bookingKindVisitLower.
  ///
  /// In en, this message translates to:
  /// **'visit'**
  String get bookingKindVisitLower;

  /// No description provided for @bookingKindBookingLower.
  ///
  /// In en, this message translates to:
  /// **'booking'**
  String get bookingKindBookingLower;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEdit;

  /// No description provided for @commonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get commonAdd;

  /// No description provided for @commonAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get commonAccept;

  /// No description provided for @commonReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get commonReject;

  /// No description provided for @commonChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get commonChat;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get commonSignOut;

  /// No description provided for @commonRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commonRefresh;

  /// No description provided for @commonAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get commonAll;

  /// No description provided for @landlordDashboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Landlord Dashboard'**
  String get landlordDashboardTitle;

  /// No description provided for @landlordWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back, {name}'**
  String landlordWelcomeBack(String name);

  /// No description provided for @landlordStatTotalListings.
  ///
  /// In en, this message translates to:
  /// **'Total Listings'**
  String get landlordStatTotalListings;

  /// No description provided for @landlordStatPropertyViews.
  ///
  /// In en, this message translates to:
  /// **'Property Views'**
  String get landlordStatPropertyViews;

  /// No description provided for @landlordStatTotalFavorites.
  ///
  /// In en, this message translates to:
  /// **'Total Favorites'**
  String get landlordStatTotalFavorites;

  /// No description provided for @landlordStatPendingRequests.
  ///
  /// In en, this message translates to:
  /// **'Pending Requests'**
  String get landlordStatPendingRequests;

  /// No description provided for @landlordListingPerformance.
  ///
  /// In en, this message translates to:
  /// **'Listing Performance'**
  String get landlordListingPerformance;

  /// No description provided for @landlordManageAll.
  ///
  /// In en, this message translates to:
  /// **'Manage All'**
  String get landlordManageAll;

  /// No description provided for @landlordNoListingsHint.
  ///
  /// In en, this message translates to:
  /// **'No listings yet. Add your first property, or load the sample listings to try UniStay.'**
  String get landlordNoListingsHint;

  /// No description provided for @landlordLoadSampleListings.
  ///
  /// In en, this message translates to:
  /// **'Load sample listings'**
  String get landlordLoadSampleListings;

  /// No description provided for @landlordSamplesPublished.
  ///
  /// In en, this message translates to:
  /// **'Sample listings published!'**
  String get landlordSamplesPublished;

  /// No description provided for @landlordSamplesFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load sample listings.'**
  String get landlordSamplesFailed;

  /// No description provided for @landlordViewsFavorites.
  ///
  /// In en, this message translates to:
  /// **'{views} views • {favorites} ♥'**
  String landlordViewsFavorites(String views, String favorites);

  /// No description provided for @landlordPropertyUpdated.
  ///
  /// In en, this message translates to:
  /// **'Property updated!'**
  String get landlordPropertyUpdated;

  /// No description provided for @landlordUpdateListingFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the listing.'**
  String get landlordUpdateListingFailed;

  /// No description provided for @landlordDeleteListingTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Listing'**
  String get landlordDeleteListingTitle;

  /// No description provided for @landlordDeleteListingMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{title}\" permanently?'**
  String landlordDeleteListingMessage(String title);

  /// No description provided for @landlordListingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Listing deleted'**
  String get landlordListingDeleted;

  /// No description provided for @landlordDeleteListingFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the listing.'**
  String get landlordDeleteListingFailed;

  /// No description provided for @landlordDeleteReviewedTitle.
  ///
  /// In en, this message translates to:
  /// **'This listing has reviews'**
  String get landlordDeleteReviewedTitle;

  /// No description provided for @landlordDeleteReviewedMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" cannot be deleted while it has reviews. Mark it full instead to stop new requests.'**
  String landlordDeleteReviewedMessage(String title);

  /// No description provided for @landlordDeleteReviewedFull.
  ///
  /// In en, this message translates to:
  /// **'This listing has reviews, so it cannot be deleted. It is already marked full.'**
  String get landlordDeleteReviewedFull;

  /// No description provided for @landlordMyPropertiesTitle.
  ///
  /// In en, this message translates to:
  /// **'My Properties ({count})'**
  String landlordMyPropertiesTitle(String count);

  /// No description provided for @landlordNoPropertiesTitle.
  ///
  /// In en, this message translates to:
  /// **'No properties yet'**
  String get landlordNoPropertiesTitle;

  /// No description provided for @landlordNoPropertiesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Publish your first listing to start receiving requests.'**
  String get landlordNoPropertiesSubtitle;

  /// No description provided for @landlordMarkAvailable.
  ///
  /// In en, this message translates to:
  /// **'Mark Available'**
  String get landlordMarkAvailable;

  /// No description provided for @landlordMarkFull.
  ///
  /// In en, this message translates to:
  /// **'Mark Full'**
  String get landlordMarkFull;

  /// No description provided for @landlordMyProperties.
  ///
  /// In en, this message translates to:
  /// **'My Properties'**
  String get landlordMyProperties;

  /// No description provided for @landlordBookingRequests.
  ///
  /// In en, this message translates to:
  /// **'Booking Requests'**
  String get landlordBookingRequests;

  /// No description provided for @landlordNoRequestsInView.
  ///
  /// In en, this message translates to:
  /// **'No requests in this view'**
  String get landlordNoRequestsInView;

  /// No description provided for @landlordRequestUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update this request.'**
  String get landlordRequestUpdateFailed;

  /// No description provided for @landlordRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Booking & Visit Requests'**
  String get landlordRequestsTitle;

  /// No description provided for @landlordVisitRequest.
  ///
  /// In en, this message translates to:
  /// **'Visit Request'**
  String get landlordVisitRequest;

  /// No description provided for @landlordBookingRequest.
  ///
  /// In en, this message translates to:
  /// **'Booking Request'**
  String get landlordBookingRequest;

  /// No description provided for @landlordStudentPrefix.
  ///
  /// In en, this message translates to:
  /// **'Student: '**
  String get landlordStudentPrefix;

  /// No description provided for @landlordEditProperty.
  ///
  /// In en, this message translates to:
  /// **'Edit Property'**
  String get landlordEditProperty;

  /// No description provided for @landlordListingGone.
  ///
  /// In en, this message translates to:
  /// **'This listing no longer exists.'**
  String get landlordListingGone;

  /// No description provided for @landlordFormMissingFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in title and address.'**
  String get landlordFormMissingFields;

  /// No description provided for @landlordFormRentInvalid.
  ///
  /// In en, this message translates to:
  /// **'Monthly rent must be a whole number from 1 to 1,000,000.'**
  String get landlordFormRentInvalid;

  /// No description provided for @landlordFormDepositInvalid.
  ///
  /// In en, this message translates to:
  /// **'Deposit must be a whole number from 0 to 1,000,000.'**
  String get landlordFormDepositInvalid;

  /// No description provided for @landlordFormPlacePin.
  ///
  /// In en, this message translates to:
  /// **'Please place the listing on the map.'**
  String get landlordFormPlacePin;

  /// No description provided for @landlordFormVideoLink.
  ///
  /// In en, this message translates to:
  /// **'The tour video link must start with http:// or https://.'**
  String get landlordFormVideoLink;

  /// No description provided for @landlordFormPhotoLink.
  ///
  /// In en, this message translates to:
  /// **'Photo links must start with http:// or https://'**
  String get landlordFormPhotoLink;

  /// No description provided for @landlordFormPhotoLimit.
  ///
  /// In en, this message translates to:
  /// **'You can add up to {count} photos.'**
  String landlordFormPhotoLimit(int count);

  /// No description provided for @landlordFormPhotosAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {added} photos. The limit is {limit}.'**
  String landlordFormPhotosAdded(String added, String limit);

  /// No description provided for @landlordFormPhotosUploaded.
  ///
  /// In en, this message translates to:
  /// **'Photos uploaded'**
  String get landlordFormPhotosUploaded;

  /// No description provided for @landlordFormPhotoUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Photo upload failed. Check Firebase Storage setup.'**
  String get landlordFormPhotoUploadFailed;

  /// No description provided for @landlordFormSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the listing. Please try again.'**
  String get landlordFormSaveFailed;

  /// No description provided for @landlordNewPropertyPublished.
  ///
  /// In en, this message translates to:
  /// **'New property published!'**
  String get landlordNewPropertyPublished;

  /// No description provided for @landlordFormTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Property Title (e.g., Nile View Student Flat)'**
  String get landlordFormTitleHint;

  /// No description provided for @landlordFormAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Full Address / Area'**
  String get landlordFormAddressHint;

  /// No description provided for @landlordFormRentLabel.
  ///
  /// In en, this message translates to:
  /// **'Monthly Rent (EGP)'**
  String get landlordFormRentLabel;

  /// No description provided for @landlordFormDepositLabel.
  ///
  /// In en, this message translates to:
  /// **'Deposit (EGP)'**
  String get landlordFormDepositLabel;

  /// No description provided for @landlordFormExampleAmount.
  ///
  /// In en, this message translates to:
  /// **'e.g. 3500'**
  String get landlordFormExampleAmount;

  /// No description provided for @landlordGenderAny.
  ///
  /// In en, this message translates to:
  /// **'Gender: Any'**
  String get landlordGenderAny;

  /// No description provided for @landlordGenderOnly.
  ///
  /// In en, this message translates to:
  /// **'{gender} Only'**
  String landlordGenderOnly(String gender);

  /// No description provided for @landlordFormRooms.
  ///
  /// In en, this message translates to:
  /// **'Rooms'**
  String get landlordFormRooms;

  /// No description provided for @landlordFormAvailableBeds.
  ///
  /// In en, this message translates to:
  /// **'Available Beds'**
  String get landlordFormAvailableBeds;

  /// No description provided for @landlordFormPhotosHint.
  ///
  /// In en, this message translates to:
  /// **'Photos (up to 10). The first one is the cover.'**
  String get landlordFormPhotosHint;

  /// No description provided for @landlordFormRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get landlordFormRemovePhoto;

  /// No description provided for @landlordFormUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading...'**
  String get landlordFormUploading;

  /// No description provided for @landlordFormUploadPhotos.
  ///
  /// In en, this message translates to:
  /// **'Upload photos'**
  String get landlordFormUploadPhotos;

  /// No description provided for @landlordFormAddUrl.
  ///
  /// In en, this message translates to:
  /// **'Add URL'**
  String get landlordFormAddUrl;

  /// No description provided for @landlordFormPhotoLinkHint.
  ///
  /// In en, this message translates to:
  /// **'https://... photo link'**
  String get landlordFormPhotoLinkHint;

  /// No description provided for @landlordFormVideoLabel.
  ///
  /// In en, this message translates to:
  /// **'Property Tour Video URL (Optional)'**
  String get landlordFormVideoLabel;

  /// No description provided for @landlordFormCostsLabel.
  ///
  /// In en, this message translates to:
  /// **'Additional Costs & Rules (comma separated)'**
  String get landlordFormCostsLabel;

  /// No description provided for @landlordFormCostsHint.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi included; electricity metered'**
  String get landlordFormCostsHint;

  /// No description provided for @landlordFormRulesHint.
  ///
  /// In en, this message translates to:
  /// **'No smoking, Quiet hours after 11 PM'**
  String get landlordFormRulesHint;

  /// No description provided for @landlordFormLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Listing location (tap the map to place the pin)'**
  String get landlordFormLocationLabel;

  /// No description provided for @landlordFormPlacePinHint.
  ///
  /// In en, this message translates to:
  /// **'Place the pin to calculate the distance from campus.'**
  String get landlordFormPlacePinHint;

  /// No description provided for @landlordFormDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance from campus: {km} km'**
  String landlordFormDistance(String km);

  /// No description provided for @landlordFormAmenities.
  ///
  /// In en, this message translates to:
  /// **'Amenities'**
  String get landlordFormAmenities;

  /// No description provided for @landlordFormDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Describe the property, environment, and nearby facilities...'**
  String get landlordFormDescriptionHint;

  /// No description provided for @landlordFormSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Property Changes'**
  String get landlordFormSaveChanges;

  /// No description provided for @landlordFormPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish Property'**
  String get landlordFormPublish;

  /// No description provided for @adminSignInCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check your sign-in state. Please reload.'**
  String get adminSignInCheckFailed;

  /// No description provided for @adminAccessCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not verify your admin access.'**
  String get adminAccessCheckFailed;

  /// No description provided for @adminNotAdministrator.
  ///
  /// In en, this message translates to:
  /// **'This account is not an administrator.'**
  String get adminNotAdministrator;

  /// No description provided for @adminVerificationSent.
  ///
  /// In en, this message translates to:
  /// **'Verification email sent.'**
  String get adminVerificationSent;

  /// No description provided for @adminVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email to use the admin dashboard.'**
  String get adminVerifyTitle;

  /// No description provided for @adminSendVerification.
  ///
  /// In en, this message translates to:
  /// **'Send verification email'**
  String get adminSendVerification;

  /// No description provided for @adminSignOutFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not sign out. Please try again.'**
  String get adminSignOutFailed;

  /// No description provided for @adminNavOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get adminNavOverview;

  /// No description provided for @adminComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get adminComingSoon;

  /// No description provided for @adminNavReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get adminNavReports;

  /// No description provided for @adminNavListings.
  ///
  /// In en, this message translates to:
  /// **'Listings'**
  String get adminNavListings;

  /// No description provided for @adminNavReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get adminNavReviews;

  /// No description provided for @adminLoginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with an administrator account.'**
  String get adminLoginSubtitle;

  /// No description provided for @adminSplashTagline.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get adminSplashTagline;

  /// No description provided for @adminEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get adminEmailLabel;

  /// No description provided for @adminEnterValidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get adminEnterValidEmail;

  /// No description provided for @adminEnterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password.'**
  String get adminEnterPassword;

  /// No description provided for @adminSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Please try again.'**
  String get adminSignInFailed;

  /// No description provided for @adminSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get adminSignIn;

  /// No description provided for @adminTotalsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the totals.'**
  String get adminTotalsFailed;

  /// No description provided for @adminPlatformTotals.
  ///
  /// In en, this message translates to:
  /// **'Platform totals'**
  String get adminPlatformTotals;

  /// No description provided for @adminStatUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get adminStatUsers;

  /// No description provided for @adminStatListings.
  ///
  /// In en, this message translates to:
  /// **'Listings'**
  String get adminStatListings;

  /// No description provided for @adminStatBookings.
  ///
  /// In en, this message translates to:
  /// **'Bookings'**
  String get adminStatBookings;

  /// No description provided for @adminStatReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get adminStatReviews;

  /// No description provided for @adminStatOpenReports.
  ///
  /// In en, this message translates to:
  /// **'Open reports'**
  String get adminStatOpenReports;

  /// No description provided for @adminOpenSupportTickets.
  ///
  /// In en, this message translates to:
  /// **'Open support tickets'**
  String get adminOpenSupportTickets;

  /// No description provided for @adminAnsweredSupportTickets.
  ///
  /// In en, this message translates to:
  /// **'Answered support tickets'**
  String get adminAnsweredSupportTickets;

  /// No description provided for @adminDeleteReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this review?'**
  String get adminDeleteReviewTitle;

  /// No description provided for @adminDeleteReviewMessage.
  ///
  /// In en, this message translates to:
  /// **'The review by {name} will be removed and the listing rating updated. This cannot be undone.'**
  String adminDeleteReviewMessage(String name);

  /// No description provided for @adminReviewDeleted.
  ///
  /// In en, this message translates to:
  /// **'Review deleted.'**
  String get adminReviewDeleted;

  /// No description provided for @adminReviewDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the review. Please try again.'**
  String get adminReviewDeleteFailed;

  /// No description provided for @adminReviewsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load reviews.'**
  String get adminReviewsLoadFailed;

  /// No description provided for @adminNoReviews.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet.'**
  String get adminNoReviews;

  /// No description provided for @adminListingId.
  ///
  /// In en, this message translates to:
  /// **'Listing ID: {id}'**
  String adminListingId(String id);

  /// No description provided for @adminListingsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load listings.'**
  String get adminListingsLoadFailed;

  /// No description provided for @adminListingFeatured.
  ///
  /// In en, this message translates to:
  /// **'Listing featured.'**
  String get adminListingFeatured;

  /// No description provided for @adminListingUnfeatured.
  ///
  /// In en, this message translates to:
  /// **'Listing unfeatured.'**
  String get adminListingUnfeatured;

  /// No description provided for @adminListingUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the listing. Please try again.'**
  String get adminListingUpdateFailed;

  /// No description provided for @adminDeleteListingTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this listing?'**
  String get adminDeleteListingTitle;

  /// No description provided for @adminDeleteListingMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" and its photos will be deleted. This cannot be undone.'**
  String adminDeleteListingMessage(String title);

  /// No description provided for @adminListingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Listing deleted.'**
  String get adminListingDeleted;

  /// No description provided for @adminListingDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the listing. Please try again.'**
  String get adminListingDeleteFailed;

  /// No description provided for @adminNoListings.
  ///
  /// In en, this message translates to:
  /// **'No listings yet.'**
  String get adminNoListings;

  /// No description provided for @adminListingPrice.
  ///
  /// In en, this message translates to:
  /// **'{address} · {price}/month'**
  String adminListingPrice(String address, String price);

  /// No description provided for @adminListingMeta.
  ///
  /// In en, this message translates to:
  /// **'Landlord: {landlord} · {rating} rating ({reviews} reviews) · {views} views'**
  String adminListingMeta(
      String landlord, String rating, String reviews, String views);

  /// No description provided for @adminFeature.
  ///
  /// In en, this message translates to:
  /// **'Feature'**
  String get adminFeature;

  /// No description provided for @adminUnfeature.
  ///
  /// In en, this message translates to:
  /// **'Unfeature'**
  String get adminUnfeature;

  /// No description provided for @adminMarkInspected.
  ///
  /// In en, this message translates to:
  /// **'Mark inspected'**
  String get adminMarkInspected;

  /// No description provided for @adminRemoveInspection.
  ///
  /// In en, this message translates to:
  /// **'Remove inspection'**
  String get adminRemoveInspection;

  /// No description provided for @adminInspectTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark as inspected'**
  String get adminInspectTitle;

  /// No description provided for @adminInspectMessage.
  ///
  /// In en, this message translates to:
  /// **'Every user can see the date and the note on the listing. The mark is removed if the owner changes the title, address, university or map pin.'**
  String get adminInspectMessage;

  /// No description provided for @adminInspectionDate.
  ///
  /// In en, this message translates to:
  /// **'Date of inspection'**
  String get adminInspectionDate;

  /// No description provided for @adminInspectionNote.
  ///
  /// In en, this message translates to:
  /// **'Short note'**
  String get adminInspectionNote;

  /// No description provided for @adminInspectionNoteRequired.
  ///
  /// In en, this message translates to:
  /// **'Write a short note first.'**
  String get adminInspectionNoteRequired;

  /// No description provided for @adminRemoveInspectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the inspection mark?'**
  String get adminRemoveInspectionTitle;

  /// No description provided for @adminRemoveInspectionMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" will no longer show as inspected.'**
  String adminRemoveInspectionMessage(String title);

  /// No description provided for @adminListingInspected.
  ///
  /// In en, this message translates to:
  /// **'Listing marked inspected.'**
  String get adminListingInspected;

  /// No description provided for @adminInspectionRemoved.
  ///
  /// In en, this message translates to:
  /// **'Inspection mark removed.'**
  String get adminInspectionRemoved;

  /// No description provided for @adminListingChanged.
  ///
  /// In en, this message translates to:
  /// **'This listing changed since it was loaded. Check it again before marking it.'**
  String get adminListingChanged;

  /// No description provided for @adminReportResolved.
  ///
  /// In en, this message translates to:
  /// **'Report resolved.'**
  String get adminReportResolved;

  /// No description provided for @adminReportResolveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not resolve the report. Please try again.'**
  String get adminReportResolveFailed;

  /// No description provided for @adminListingAlreadyRemoved.
  ///
  /// In en, this message translates to:
  /// **'This listing was already removed. Report resolved.'**
  String get adminListingAlreadyRemoved;

  /// No description provided for @adminRemoveListingTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove this listing?'**
  String get adminRemoveListingTitle;

  /// No description provided for @adminRemoveListingMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\"\n{address}\nLandlord: {landlord}\nThe listing and its photos will be deleted and this report resolved. This cannot be undone.'**
  String adminRemoveListingMessage(
      String title, String address, String landlord);

  /// No description provided for @adminRemoveListingMessageRetitled.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\"\n{address}\nLandlord: {landlord}\nThe report was filed under the title \"{reportTitle}\". The listing and its photos will be deleted and this report resolved. This cannot be undone.'**
  String adminRemoveListingMessageRetitled(
      String title, String address, String landlord, String reportTitle);

  /// No description provided for @adminListingRemovedAndResolved.
  ///
  /// In en, this message translates to:
  /// **'Listing removed and report resolved.'**
  String get adminListingRemovedAndResolved;

  /// No description provided for @adminRemoveListingFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the listing. Please try again.'**
  String get adminRemoveListingFailed;

  /// No description provided for @adminRemoveListingButton.
  ///
  /// In en, this message translates to:
  /// **'Remove listing'**
  String get adminRemoveListingButton;

  /// No description provided for @adminResolve.
  ///
  /// In en, this message translates to:
  /// **'Resolve'**
  String get adminResolve;

  /// No description provided for @adminStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get adminStatusOpen;

  /// No description provided for @adminStatusResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get adminStatusResolved;

  /// No description provided for @adminReportedOn.
  ///
  /// In en, this message translates to:
  /// **'Reported {date}'**
  String adminReportedOn(String date);

  /// No description provided for @adminNoReports.
  ///
  /// In en, this message translates to:
  /// **'No reports yet.'**
  String get adminNoReports;

  /// No description provided for @adminReportsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load reports.'**
  String get adminReportsLoadFailed;

  /// No description provided for @deletedUser.
  ///
  /// In en, this message translates to:
  /// **'Deleted user'**
  String get deletedUser;

  /// No description provided for @chatPeerDeleted.
  ///
  /// In en, this message translates to:
  /// **'This person deleted their account, so new messages cannot be sent.'**
  String get chatPeerDeleted;

  /// No description provided for @failureNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'Not sent. This person may not be accepting your messages, or your account is temporarily limited.'**
  String get failureNotAccepted;

  /// No description provided for @failureReplyNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'Not sent. If this student has only just written to you or sent a request, try again in a few seconds. Otherwise they may not be accepting your messages, or your account is temporarily limited.'**
  String get failureReplyNotAccepted;

  /// No description provided for @failureMessageAlreadyReported.
  ///
  /// In en, this message translates to:
  /// **'This message was already reported, or it cannot be reported now.'**
  String get failureMessageAlreadyReported;

  /// No description provided for @failureReviewAlreadyReported.
  ///
  /// In en, this message translates to:
  /// **'This review was already reported, or it cannot be reported now.'**
  String get failureReviewAlreadyReported;

  /// No description provided for @landlordCancelRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel this request?'**
  String get landlordCancelRequestTitle;

  /// No description provided for @landlordCancelRequestBody.
  ///
  /// In en, this message translates to:
  /// **'The student will see that the request was cancelled. This cannot be undone.'**
  String get landlordCancelRequestBody;

  /// No description provided for @landlordCancelRequestAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get landlordCancelRequestAction;

  /// No description provided for @landlordRejectRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Reject this request?'**
  String get landlordRejectRequestTitle;

  /// No description provided for @landlordRejectRequestBody.
  ///
  /// In en, this message translates to:
  /// **'The student will see that the request was rejected. This cannot be undone.'**
  String get landlordRejectRequestBody;

  /// No description provided for @landlordRequestCancelled.
  ///
  /// In en, this message translates to:
  /// **'Request cancelled.'**
  String get landlordRequestCancelled;

  /// No description provided for @chatReportMessage.
  ///
  /// In en, this message translates to:
  /// **'Report message'**
  String get chatReportMessage;

  /// No description provided for @messageReasonAbusive.
  ///
  /// In en, this message translates to:
  /// **'Abusive or offensive message'**
  String get messageReasonAbusive;

  /// No description provided for @messageReasonSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam or scam'**
  String get messageReasonSpam;

  /// No description provided for @messageReasonHarassment.
  ///
  /// In en, this message translates to:
  /// **'Harassment or threats'**
  String get messageReasonHarassment;

  /// No description provided for @messageReportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Message reported. Thank you for keeping UniStay safe.'**
  String get messageReportSubmitted;

  /// No description provided for @reviewReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get reviewReport;

  /// No description provided for @reviewReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Report review'**
  String get reviewReportTitle;

  /// No description provided for @reviewReasonAbusive.
  ///
  /// In en, this message translates to:
  /// **'Abusive or offensive review'**
  String get reviewReasonAbusive;

  /// No description provided for @reviewReasonFalse.
  ///
  /// In en, this message translates to:
  /// **'False or misleading review'**
  String get reviewReasonFalse;

  /// No description provided for @reviewReportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Review reported. Thank you for keeping UniStay safe.'**
  String get reviewReportSubmitted;

  /// No description provided for @adminMessageReports.
  ///
  /// In en, this message translates to:
  /// **'Message reports'**
  String get adminMessageReports;

  /// No description provided for @adminMessageReportMeta.
  ///
  /// In en, this message translates to:
  /// **'Reported {date} · Reason: {reason}'**
  String adminMessageReportMeta(String date, String reason);

  /// No description provided for @adminMessageDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete message'**
  String get adminMessageDelete;

  /// No description provided for @adminMessageDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'The message will be deleted for both people and the report marked resolved. This cannot be undone.'**
  String get adminMessageDeleteMessage;

  /// No description provided for @adminMessageDeleted.
  ///
  /// In en, this message translates to:
  /// **'Message deleted and report resolved.'**
  String get adminMessageDeleted;

  /// No description provided for @adminMessageDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the message. Please try again.'**
  String get adminMessageDeleteFailed;

  /// No description provided for @adminReportDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get adminReportDismiss;

  /// No description provided for @adminReportDismissed.
  ///
  /// In en, this message translates to:
  /// **'Report dismissed.'**
  String get adminReportDismissed;

  /// No description provided for @adminReportDismissFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not dismiss the report. Please try again.'**
  String get adminReportDismissFailed;

  /// No description provided for @adminNoMessageReports.
  ///
  /// In en, this message translates to:
  /// **'No message reports.'**
  String get adminNoMessageReports;

  /// No description provided for @adminStatusDismissed.
  ///
  /// In en, this message translates to:
  /// **'Dismissed'**
  String get adminStatusDismissed;

  /// No description provided for @adminReviewReports.
  ///
  /// In en, this message translates to:
  /// **'Review reports'**
  String get adminReviewReports;

  /// No description provided for @adminReviewReportMeta.
  ///
  /// In en, this message translates to:
  /// **'Reported {date} · Reason: {reason}'**
  String adminReviewReportMeta(String date, String reason);

  /// No description provided for @adminReportedBy.
  ///
  /// In en, this message translates to:
  /// **'Reported by {name}'**
  String adminReportedBy(String name);

  /// No description provided for @adminNoReviewReports.
  ///
  /// In en, this message translates to:
  /// **'No review reports.'**
  String get adminNoReviewReports;

  /// No description provided for @adminReviewReportDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete review'**
  String get adminReviewReportDelete;

  /// No description provided for @adminReviewReportDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'The review will be deleted, the listing\'s rating updated and this report closed. This cannot be undone.'**
  String get adminReviewReportDeleteMessage;

  /// No description provided for @adminReviewReportDeleted.
  ///
  /// In en, this message translates to:
  /// **'Review deleted and report resolved.'**
  String get adminReviewReportDeleted;

  /// No description provided for @adminReviewReportGone.
  ///
  /// In en, this message translates to:
  /// **'This review was already removed or replaced. Report resolved.'**
  String get adminReviewReportGone;

  /// No description provided for @adminReviewAlreadyRemoved.
  ///
  /// In en, this message translates to:
  /// **'This review was already removed or replaced, so nothing was deleted.'**
  String get adminReviewAlreadyRemoved;

  /// No description provided for @pushBlocked.
  ///
  /// In en, this message translates to:
  /// **'Notifications are turned off for UniStay on this device. Allow them in your phone\'s settings, then turn this on again.'**
  String get pushBlocked;

  /// No description provided for @pushUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are not available on this device.'**
  String get pushUnavailable;

  /// No description provided for @profilePushVerifyFirst.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are saved. Verify your email to start receiving them on this device.'**
  String get profilePushVerifyFirst;

  /// No description provided for @mapZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get mapZoomIn;

  /// No description provided for @mapZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get mapZoomOut;

  /// No description provided for @adminListingReports.
  ///
  /// In en, this message translates to:
  /// **'Listing reports'**
  String get adminListingReports;

  /// No description provided for @legalTermsHeading1.
  ///
  /// In en, this message translates to:
  /// **'What UniStay is'**
  String get legalTermsHeading1;

  /// No description provided for @legalTermsHeading2.
  ///
  /// In en, this message translates to:
  /// **'Acceptable use'**
  String get legalTermsHeading2;

  /// No description provided for @legalTermsHeading3.
  ///
  /// In en, this message translates to:
  /// **'Reports, moderation and blocking'**
  String get legalTermsHeading3;

  /// No description provided for @legalTermsHeading4.
  ///
  /// In en, this message translates to:
  /// **'Account deletion'**
  String get legalTermsHeading4;

  /// No description provided for @legalTermsHeading5.
  ///
  /// In en, this message translates to:
  /// **'Information in listings'**
  String get legalTermsHeading5;

  /// No description provided for @legalTerms3.
  ///
  /// In en, this message translates to:
  /// **'Any signed-in user can report a listing, a review or a message. Our team reviews reports and may remove a listing, a message or a review, and may limit an account that breaks these terms. You can block someone: they can no longer message you or send you booking requests, and pending requests between you are closed.'**
  String get legalTerms3;

  /// No description provided for @legalTerms4.
  ///
  /// In en, this message translates to:
  /// **'You can delete your account from your profile. Your listings are removed and your active bookings are cancelled. Your name, photo, phone number and notes are removed from your reviews, bookings and messages. Ratings, review text, booking history and the messages you sent remain, so the other person keeps their record.'**
  String get legalTerms4;

  /// No description provided for @legalTerms5.
  ///
  /// In en, this message translates to:
  /// **'Listing details come from landlords. UniStay shows them as entered and does not verify every detail against the property.'**
  String get legalTerms5;

  /// No description provided for @legalPrivacyHeading1.
  ///
  /// In en, this message translates to:
  /// **'What we collect'**
  String get legalPrivacyHeading1;

  /// No description provided for @legalPrivacyHeading2.
  ///
  /// In en, this message translates to:
  /// **'Listings, activity and devices'**
  String get legalPrivacyHeading2;

  /// No description provided for @legalPrivacyHeading3.
  ///
  /// In en, this message translates to:
  /// **'Third parties'**
  String get legalPrivacyHeading3;

  /// No description provided for @legalPrivacyHeading4.
  ///
  /// In en, this message translates to:
  /// **'What others see'**
  String get legalPrivacyHeading4;

  /// No description provided for @legalPrivacyHeading5.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account'**
  String get legalPrivacyHeading5;

  /// No description provided for @legalPrivacyHeading6.
  ///
  /// In en, this message translates to:
  /// **'Your choices'**
  String get legalPrivacyHeading6;

  /// No description provided for @legalPrivacy3.
  ///
  /// In en, this message translates to:
  /// **'UniStay uses Google Firebase for sign-in, the database, file storage, notifications, crash reports and app checks. Maps are shown with OpenStreetMap tiles. Walking routes come from an OpenStreetMap routing service, which is sent only the positions of the university and the listing. To verify your email address, UniStay may email you a code through Google\'s Gmail; only a scrambled copy of the code is kept, for a short time. These services receive the data they need to do their job.'**
  String get legalPrivacy3;

  /// No description provided for @legalPrivacy4.
  ///
  /// In en, this message translates to:
  /// **'Other users see your name and photo, the details of your requests and messages, and your reviews. Landlords see the requests and messages for their listings. A landlord you have messaged or sent a request to also sees your university, when you joined and whether your account is verified. Once a landlord has answered often enough, their typical reply time is shown to signed-in users. After a landlord accepts a student\'s visit or move-in request, that student can see the phone number given for the listing and the landlord\'s email address. What you write to support is read by UniStay\'s administrators and deleted with your account.'**
  String get legalPrivacy4;

  /// No description provided for @legalPrivacy5.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account removes your listings, cancels your active bookings, and deletes your notifications, devices and blocked list. Your name, photo, phone number and notes are removed from your reviews, bookings and messages; ratings, review text, booking history and sent messages remain. Reports about messages, reviews and requests are kept with their copy of the reported text, a request\'s notes included, so that administrators can still act on them. A landlord\'s reply times are deleted, as is the note that a listing counted your requests (the count itself stays). Your verification record, its documents and the fingerprints of your phone number and documents are deleted.'**
  String get legalPrivacy5;

  /// No description provided for @actionTitle.
  ///
  /// In en, this message translates to:
  /// **'UniStay account'**
  String get actionTitle;

  /// No description provided for @actionInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or was already used. Open UniStay and request a new email.'**
  String get actionInvalidCode;

  /// No description provided for @actionFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get actionFailed;

  /// No description provided for @actionVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email'**
  String get actionVerifyTitle;

  /// No description provided for @actionAccountFor.
  ///
  /// In en, this message translates to:
  /// **'Account: {email}'**
  String actionAccountFor(String email);

  /// No description provided for @actionVerifyExplain.
  ///
  /// In en, this message translates to:
  /// **'Only the person who created this account should verify it. Enter its password to confirm.'**
  String get actionVerifyExplain;

  /// No description provided for @actionPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get actionPasswordLabel;

  /// No description provided for @actionVerifyButton.
  ///
  /// In en, this message translates to:
  /// **'Verify email'**
  String get actionVerifyButton;

  /// No description provided for @actionWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password. The email has not been verified.'**
  String get actionWrongPassword;

  /// No description provided for @actionNotYourAccount.
  ///
  /// In en, this message translates to:
  /// **'If you did not create this account, do not verify it. Use \'Forgot password\' to take it over.'**
  String get actionNotYourAccount;

  /// No description provided for @actionSendReset.
  ///
  /// In en, this message translates to:
  /// **'Send password reset email'**
  String get actionSendReset;

  /// No description provided for @actionResetSentTo.
  ///
  /// In en, this message translates to:
  /// **'A password reset email was sent to {email}.'**
  String actionResetSentTo(String email);

  /// No description provided for @actionVerifiedBody.
  ///
  /// In en, this message translates to:
  /// **'Your email is verified. Go back to UniStay to continue.'**
  String get actionVerifiedBody;

  /// No description provided for @actionResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get actionResetTitle;

  /// No description provided for @actionNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get actionNewPassword;

  /// No description provided for @actionConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get actionConfirmPassword;

  /// No description provided for @actionSetPassword.
  ///
  /// In en, this message translates to:
  /// **'Set new password'**
  String get actionSetPassword;

  /// No description provided for @actionPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match.'**
  String get actionPasswordMismatch;

  /// No description provided for @actionResetDone.
  ///
  /// In en, this message translates to:
  /// **'Your password was changed. Sign in with the new password.'**
  String get actionResetDone;

  /// No description provided for @actionRecoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore your email'**
  String get actionRecoverTitle;

  /// No description provided for @actionRecoverBody.
  ///
  /// In en, this message translates to:
  /// **'Your account email will be restored to {email}. If you did not make this change, restore your email.'**
  String actionRecoverBody(String email);

  /// No description provided for @actionRestoreButton.
  ///
  /// In en, this message translates to:
  /// **'Restore email'**
  String get actionRestoreButton;

  /// No description provided for @actionRestoredBody.
  ///
  /// In en, this message translates to:
  /// **'Your email was restored. Sign in with it from now on.'**
  String get actionRestoredBody;

  /// No description provided for @actionRestoredHint.
  ///
  /// In en, this message translates to:
  /// **'Someone else may know this account\'s password. Send a password reset to {email} to change it.'**
  String actionRestoredHint(String email);

  /// No description provided for @actionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This link is not supported. Nothing was changed.'**
  String get actionUnsupported;

  /// No description provided for @actionSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'This browser is now signed in as {email}.'**
  String actionSignedInAs(String email);

  /// No description provided for @actionOtherMethodsTitle.
  ///
  /// In en, this message translates to:
  /// **'This account also has these other sign-in methods:'**
  String get actionOtherMethodsTitle;

  /// No description provided for @actionOtherMethodsHint.
  ///
  /// In en, this message translates to:
  /// **'If you did not add these, remove them.'**
  String get actionOtherMethodsHint;

  /// No description provided for @actionRemoveOtherMethods.
  ///
  /// In en, this message translates to:
  /// **'Remove other sign-in methods'**
  String get actionRemoveOtherMethods;

  /// No description provided for @actionOtherMethodsRemoved.
  ///
  /// In en, this message translates to:
  /// **'The other sign-in methods were removed.'**
  String get actionOtherMethodsRemoved;

  /// No description provided for @actionBackToApp.
  ///
  /// In en, this message translates to:
  /// **'Back to UniStay'**
  String get actionBackToApp;

  /// No description provided for @firebaseSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Firebase is not set up for this platform'**
  String get firebaseSetupTitle;

  /// No description provided for @firebaseSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Run `flutterfire configure` in the {folder} folder, then start the app again.'**
  String firebaseSetupBody(String folder);

  /// No description provided for @legalPrivacy6.
  ///
  /// In en, this message translates to:
  /// **'You can edit your profile, change the language and notification settings, block people, and delete your account at any time from the Profile screen.'**
  String get legalPrivacy6;

  /// No description provided for @adminNavVerifications.
  ///
  /// In en, this message translates to:
  /// **'Verifications'**
  String get adminNavVerifications;

  /// No description provided for @adminNavUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get adminNavUsers;

  /// No description provided for @adminNavBookings.
  ///
  /// In en, this message translates to:
  /// **'Bookings'**
  String get adminNavBookings;

  /// No description provided for @adminNavActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity log'**
  String get adminNavActivity;

  /// No description provided for @adminNavBilling.
  ///
  /// In en, this message translates to:
  /// **'Money'**
  String get adminNavBilling;

  /// No description provided for @adminToggleTheme.
  ///
  /// In en, this message translates to:
  /// **'Toggle dark mode'**
  String get adminToggleTheme;

  /// No description provided for @adminClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get adminClose;

  /// No description provided for @adminOverviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What is on the platform and what needs you.'**
  String get adminOverviewSubtitle;

  /// No description provided for @adminAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get adminAttention;

  /// No description provided for @adminAllClear.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting for you.'**
  String get adminAllClear;

  /// No description provided for @adminPendingVerifications.
  ///
  /// In en, this message translates to:
  /// **'Pending verifications'**
  String get adminPendingVerifications;

  /// No description provided for @adminOpenListingReports.
  ///
  /// In en, this message translates to:
  /// **'Open listing reports'**
  String get adminOpenListingReports;

  /// No description provided for @adminOpenMessageReports.
  ///
  /// In en, this message translates to:
  /// **'Open message reports'**
  String get adminOpenMessageReports;

  /// No description provided for @adminOpenReviewReports.
  ///
  /// In en, this message translates to:
  /// **'Open review reports'**
  String get adminOpenReviewReports;

  /// No description provided for @adminSuspendedAccounts.
  ///
  /// In en, this message translates to:
  /// **'Suspended accounts'**
  String get adminSuspendedAccounts;

  /// No description provided for @adminChartBookings.
  ///
  /// In en, this message translates to:
  /// **'Requests by status'**
  String get adminChartBookings;

  /// No description provided for @adminChartAvailability.
  ///
  /// In en, this message translates to:
  /// **'Listings by availability'**
  String get adminChartAvailability;

  /// No description provided for @adminChartRoles.
  ///
  /// In en, this message translates to:
  /// **'Accounts by role'**
  String get adminChartRoles;

  /// No description provided for @adminChartListingModeration.
  ///
  /// In en, this message translates to:
  /// **'Listing moderation'**
  String get adminChartListingModeration;

  /// No description provided for @adminChartUniversities.
  ///
  /// In en, this message translates to:
  /// **'Listings by university'**
  String get adminChartUniversities;

  /// No description provided for @adminHiddenListings.
  ///
  /// In en, this message translates to:
  /// **'Hidden listings'**
  String get adminHiddenListings;

  /// No description provided for @adminPausedListings.
  ///
  /// In en, this message translates to:
  /// **'Paused listings'**
  String get adminPausedListings;

  /// No description provided for @adminFeaturedListings.
  ///
  /// In en, this message translates to:
  /// **'Featured listings'**
  String get adminFeaturedListings;

  /// No description provided for @adminFeaturedCount.
  ///
  /// In en, this message translates to:
  /// **'Featured listings: {count}'**
  String adminFeaturedCount(String count);

  /// No description provided for @adminBreakdownFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the charts.'**
  String get adminBreakdownFailed;

  /// No description provided for @adminRecentActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get adminRecentActivity;

  /// No description provided for @adminNoActivity.
  ///
  /// In en, this message translates to:
  /// **'No admin actions yet.'**
  String get adminNoActivity;

  /// No description provided for @adminActivityLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the activity log.'**
  String get adminActivityLoadFailed;

  /// No description provided for @adminActivitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Actions taken through this dashboard.'**
  String get adminActivitySubtitle;

  /// No description provided for @adminUsersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search accounts, check their activity and act on them.'**
  String get adminUsersSubtitle;

  /// No description provided for @adminSearchUsers.
  ///
  /// In en, this message translates to:
  /// **'Search by name, email or phone'**
  String get adminSearchUsers;

  /// No description provided for @adminFilterStudents.
  ///
  /// In en, this message translates to:
  /// **'Students'**
  String get adminFilterStudents;

  /// No description provided for @adminFilterLandlords.
  ///
  /// In en, this message translates to:
  /// **'Landlords'**
  String get adminFilterLandlords;

  /// No description provided for @adminFilterAdministrators.
  ///
  /// In en, this message translates to:
  /// **'Administrators'**
  String get adminFilterAdministrators;

  /// No description provided for @adminFilterPending.
  ///
  /// In en, this message translates to:
  /// **'Awaiting review'**
  String get adminFilterPending;

  /// No description provided for @adminFilterSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get adminFilterSuspended;

  /// No description provided for @adminUsersLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load accounts.'**
  String get adminUsersLoadFailed;

  /// No description provided for @adminNoUsers.
  ///
  /// In en, this message translates to:
  /// **'No accounts match.'**
  String get adminNoUsers;

  /// No description provided for @adminSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get adminSuspended;

  /// No description provided for @adminSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend account'**
  String get adminSuspend;

  /// No description provided for @adminRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore account'**
  String get adminRestore;

  /// No description provided for @adminSuspendTitle.
  ///
  /// In en, this message translates to:
  /// **'Suspend this account?'**
  String get adminSuspendTitle;

  /// No description provided for @adminSuspendEffect.
  ///
  /// In en, this message translates to:
  /// **'A suspended account cannot publish or edit listings, book, review, message or report. A landlord\'s listings are hidden from students until the account is restored. Existing conversations, accepted bookings and other content stay.'**
  String get adminSuspendEffect;

  /// No description provided for @adminUserSuspended.
  ///
  /// In en, this message translates to:
  /// **'Account suspended.'**
  String get adminUserSuspended;

  /// No description provided for @adminUserRestored.
  ///
  /// In en, this message translates to:
  /// **'Account restored.'**
  String get adminUserRestored;

  /// No description provided for @adminActionFailed.
  ///
  /// In en, this message translates to:
  /// **'That did not work. Please try again.'**
  String get adminActionFailed;

  /// No description provided for @adminCannotSuspendSelf.
  ///
  /// In en, this message translates to:
  /// **'You cannot suspend your own account.'**
  String get adminCannotSuspendSelf;

  /// No description provided for @adminReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get adminReasonLabel;

  /// No description provided for @adminReasonRequired.
  ///
  /// In en, this message translates to:
  /// **'Write a reason first.'**
  String get adminReasonRequired;

  /// No description provided for @adminNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note to the account holder'**
  String get adminNoteLabel;

  /// No description provided for @adminUserPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get adminUserPhone;

  /// No description provided for @adminUserUniversity.
  ///
  /// In en, this message translates to:
  /// **'University'**
  String get adminUserUniversity;

  /// No description provided for @adminUserBudget.
  ///
  /// In en, this message translates to:
  /// **'Monthly budget'**
  String get adminUserBudget;

  /// No description provided for @adminUserLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get adminUserLanguage;

  /// No description provided for @adminNotProvided.
  ///
  /// In en, this message translates to:
  /// **'Not provided'**
  String get adminNotProvided;

  /// No description provided for @adminSectionVerification.
  ///
  /// In en, this message translates to:
  /// **'Verification'**
  String get adminSectionVerification;

  /// No description provided for @adminSectionListings.
  ///
  /// In en, this message translates to:
  /// **'Listings'**
  String get adminSectionListings;

  /// No description provided for @adminSectionBookings.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get adminSectionBookings;

  /// No description provided for @adminSectionReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews written'**
  String get adminSectionReviews;

  /// No description provided for @adminSectionReports.
  ///
  /// In en, this message translates to:
  /// **'Reports about their listings'**
  String get adminSectionReports;

  /// No description provided for @adminNothingHere.
  ///
  /// In en, this message translates to:
  /// **'Nothing here.'**
  String get adminNothingHere;

  /// No description provided for @adminUserActivityFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this account\'s activity.'**
  String get adminUserActivityFailed;

  /// No description provided for @adminVerificationNone.
  ///
  /// In en, this message translates to:
  /// **'Not submitted'**
  String get adminVerificationNone;

  /// No description provided for @adminVerificationPending.
  ///
  /// In en, this message translates to:
  /// **'Pending review'**
  String get adminVerificationPending;

  /// No description provided for @adminVerificationApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get adminVerificationApproved;

  /// No description provided for @adminVerificationResubmit.
  ///
  /// In en, this message translates to:
  /// **'Needs resubmission'**
  String get adminVerificationResubmit;

  /// No description provided for @adminVerificationRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get adminVerificationRejected;

  /// No description provided for @adminVerificationRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get adminVerificationRevoked;

  /// No description provided for @adminVerificationExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get adminVerificationExpired;

  /// No description provided for @adminApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get adminApprove;

  /// No description provided for @adminAskResubmit.
  ///
  /// In en, this message translates to:
  /// **'Ask to resubmit'**
  String get adminAskResubmit;

  /// No description provided for @adminReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get adminReject;

  /// No description provided for @adminRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get adminRevoke;

  /// No description provided for @adminDecisionSaved.
  ///
  /// In en, this message translates to:
  /// **'Decision saved.'**
  String get adminDecisionSaved;

  /// No description provided for @adminVerificationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Approve or turn down accounts that asked to be verified.'**
  String get adminVerificationsSubtitle;

  /// No description provided for @adminVerificationNotice.
  ///
  /// In en, this message translates to:
  /// **'Students and landlords send documents from the apps. Only administrators can open them.'**
  String get adminVerificationNotice;

  /// No description provided for @adminVerificationsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load verifications.'**
  String get adminVerificationsLoadFailed;

  /// No description provided for @adminNoVerifications.
  ///
  /// In en, this message translates to:
  /// **'No records in this state.'**
  String get adminNoVerifications;

  /// No description provided for @adminSubmittedOn.
  ///
  /// In en, this message translates to:
  /// **'Submitted {date}'**
  String adminSubmittedOn(String date);

  /// No description provided for @adminReviewedOn.
  ///
  /// In en, this message translates to:
  /// **'Decided {date}'**
  String adminReviewedOn(String date);

  /// No description provided for @adminApprovalEnds.
  ///
  /// In en, this message translates to:
  /// **'Approval ends {date}'**
  String adminApprovalEnds(String date);

  /// No description provided for @adminApprovalEnded.
  ///
  /// In en, this message translates to:
  /// **'Approval ended {date}'**
  String adminApprovalEnded(String date);

  /// No description provided for @adminDocuments.
  ///
  /// In en, this message translates to:
  /// **'Documents: {names}'**
  String adminDocuments(String names);

  /// No description provided for @adminNoDocuments.
  ///
  /// In en, this message translates to:
  /// **'No documents listed'**
  String get adminNoDocuments;

  /// No description provided for @adminDocumentsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Documents were deleted 30 days after the decision.'**
  String get adminDocumentsDeleted;

  /// No description provided for @adminSamePhone.
  ///
  /// In en, this message translates to:
  /// **'Same phone as another account'**
  String get adminSamePhone;

  /// No description provided for @adminSameDocument.
  ///
  /// In en, this message translates to:
  /// **'Same document as another account'**
  String get adminSameDocument;

  /// No description provided for @adminReuseNotice.
  ///
  /// In en, this message translates to:
  /// **'A warning for you to check, which blocks nothing. There can be a good reason, for example two relatives.'**
  String get adminReuseNotice;

  /// No description provided for @adminReuseMore.
  ///
  /// In en, this message translates to:
  /// **'More accounts share this than are listed here.'**
  String get adminReuseMore;

  /// No description provided for @adminReuseNoProfile.
  ///
  /// In en, this message translates to:
  /// **'This account has no profile'**
  String get adminReuseNoProfile;

  /// No description provided for @adminReuseCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check for a reused phone number or document.'**
  String get adminReuseCheckFailed;

  /// No description provided for @adminNoteShown.
  ///
  /// In en, this message translates to:
  /// **'Note: {note}'**
  String adminNoteShown(String note);

  /// No description provided for @adminBookingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every booking and visit request, newest first.'**
  String get adminBookingsSubtitle;

  /// No description provided for @adminBookingsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load requests.'**
  String get adminBookingsLoadFailed;

  /// No description provided for @adminNoBookings.
  ///
  /// In en, this message translates to:
  /// **'No requests match.'**
  String get adminNoBookings;

  /// No description provided for @adminKindVisit.
  ///
  /// In en, this message translates to:
  /// **'Visit'**
  String get adminKindVisit;

  /// No description provided for @adminKindBooking.
  ///
  /// In en, this message translates to:
  /// **'Booking'**
  String get adminKindBooking;

  /// No description provided for @adminBookingParties.
  ///
  /// In en, this message translates to:
  /// **'Student: {student} · Landlord: {landlord}'**
  String adminBookingParties(String student, String landlord);

  /// No description provided for @adminBookingWhen.
  ///
  /// In en, this message translates to:
  /// **'{date} · {time}'**
  String adminBookingWhen(String date, String time);

  /// No description provided for @adminDeleteBookingTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this request?'**
  String get adminDeleteBookingTitle;

  /// No description provided for @adminDeleteBookingMessage.
  ///
  /// In en, this message translates to:
  /// **'It is removed for both the student and the landlord. This cannot be undone.'**
  String get adminDeleteBookingMessage;

  /// No description provided for @adminBookingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Request deleted.'**
  String get adminBookingDeleted;

  /// No description provided for @adminSearchBookings.
  ///
  /// In en, this message translates to:
  /// **'Search by listing, student or landlord'**
  String get adminSearchBookings;

  /// No description provided for @adminSearchListings.
  ///
  /// In en, this message translates to:
  /// **'Search by title, area or landlord'**
  String get adminSearchListings;

  /// No description provided for @adminNoListingsMatch.
  ///
  /// In en, this message translates to:
  /// **'No listing matches in the loaded pages.'**
  String get adminNoListingsMatch;

  /// No description provided for @adminShowDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get adminShowDetails;

  /// No description provided for @adminHideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get adminHideDetails;

  /// No description provided for @adminListingType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get adminListingType;

  /// No description provided for @adminListingAvailability.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get adminListingAvailability;

  /// No description provided for @adminListingDeposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get adminListingDeposit;

  /// No description provided for @adminListingPhotosUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Photo review is not available through the API yet.'**
  String get adminListingPhotosUnavailable;

  /// No description provided for @adminSearchReviews.
  ///
  /// In en, this message translates to:
  /// **'Search by student, listing or comment'**
  String get adminSearchReviews;

  /// No description provided for @adminNoReviewsMatch.
  ///
  /// In en, this message translates to:
  /// **'No review matches.'**
  String get adminNoReviewsMatch;

  /// No description provided for @adminViewListing.
  ///
  /// In en, this message translates to:
  /// **'View listing'**
  String get adminViewListing;

  /// No description provided for @adminListingGone.
  ///
  /// In en, this message translates to:
  /// **'That listing no longer exists.'**
  String get adminListingGone;

  /// No description provided for @adminLogVerificationApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved verification'**
  String get adminLogVerificationApproved;

  /// No description provided for @adminLogVerificationResubmit.
  ///
  /// In en, this message translates to:
  /// **'Asked to resubmit'**
  String get adminLogVerificationResubmit;

  /// No description provided for @adminLogVerificationRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected verification'**
  String get adminLogVerificationRejected;

  /// No description provided for @adminLogVerificationRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked verification'**
  String get adminLogVerificationRevoked;

  /// No description provided for @adminLogUserSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended account'**
  String get adminLogUserSuspended;

  /// No description provided for @adminLogUserRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored account'**
  String get adminLogUserRestored;

  /// No description provided for @adminLogListingFeatured.
  ///
  /// In en, this message translates to:
  /// **'Featured listing'**
  String get adminLogListingFeatured;

  /// No description provided for @adminLogListingUnfeatured.
  ///
  /// In en, this message translates to:
  /// **'Unfeatured listing'**
  String get adminLogListingUnfeatured;

  /// No description provided for @adminLogListingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted listing'**
  String get adminLogListingDeleted;

  /// No description provided for @adminLogListingInspected.
  ///
  /// In en, this message translates to:
  /// **'Marked listing inspected'**
  String get adminLogListingInspected;

  /// No description provided for @adminLogListingInspectionRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed inspection mark'**
  String get adminLogListingInspectionRemoved;

  /// No description provided for @adminLogBookingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted request'**
  String get adminLogBookingDeleted;

  /// No description provided for @adminLogReviewDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted review'**
  String get adminLogReviewDeleted;

  /// No description provided for @adminLogReportResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved report'**
  String get adminLogReportResolved;

  /// No description provided for @adminLogMessageDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted message'**
  String get adminLogMessageDeleted;

  /// No description provided for @adminLogMessageReportDismissed.
  ///
  /// In en, this message translates to:
  /// **'Dismissed message report'**
  String get adminLogMessageReportDismissed;

  /// No description provided for @adminLogReviewReportDismissed.
  ///
  /// In en, this message translates to:
  /// **'Dismissed review report'**
  String get adminLogReviewReportDismissed;

  /// No description provided for @adminLogUnknown.
  ///
  /// In en, this message translates to:
  /// **'Other action'**
  String get adminLogUnknown;

  /// No description provided for @recReasonSimilarSaved.
  ///
  /// In en, this message translates to:
  /// **'Like places you saved'**
  String get recReasonSimilarSaved;

  /// No description provided for @recReasonSimilarViewed.
  ///
  /// In en, this message translates to:
  /// **'Like places you viewed'**
  String get recReasonSimilarViewed;

  /// No description provided for @recReasonPreferredType.
  ///
  /// In en, this message translates to:
  /// **'Your preferred type'**
  String get recReasonPreferredType;

  /// No description provided for @assistantTitle.
  ///
  /// In en, this message translates to:
  /// **'UniStay Assistant'**
  String get assistantTitle;

  /// No description provided for @assistantSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Do not share personal details here.'**
  String get assistantSubtitle;

  /// No description provided for @assistantGreeting.
  ///
  /// In en, this message translates to:
  /// **'Hi! Tell me your budget, university or the kind of room you want, or ask how the app works.'**
  String get assistantGreeting;

  /// No description provided for @assistantInputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask about housing or the app'**
  String get assistantInputHint;

  /// No description provided for @assistantSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get assistantSend;

  /// No description provided for @assistantOpen.
  ///
  /// In en, this message translates to:
  /// **'Ask the assistant'**
  String get assistantOpen;

  /// No description provided for @assistantTyping.
  ///
  /// In en, this message translates to:
  /// **'The assistant is answering'**
  String get assistantTyping;

  /// No description provided for @assistantDistance.
  ///
  /// In en, this message translates to:
  /// **'{km} km from campus'**
  String assistantDistance(String km);

  /// No description provided for @assistantSuggestBudget.
  ///
  /// In en, this message translates to:
  /// **'Rooms under 3000 near Cairo University'**
  String get assistantSuggestBudget;

  /// No description provided for @assistantSuggestGirls.
  ///
  /// In en, this message translates to:
  /// **'Apartment for girls with Wi-Fi'**
  String get assistantSuggestGirls;

  /// No description provided for @assistantSuggestVisit.
  ///
  /// In en, this message translates to:
  /// **'How do I book a visit?'**
  String get assistantSuggestVisit;

  /// No description provided for @assistantSuggestSafety.
  ///
  /// In en, this message translates to:
  /// **'Is it safe to pay a deposit?'**
  String get assistantSuggestSafety;

  /// No description provided for @failureAssistantBusy.
  ///
  /// In en, this message translates to:
  /// **'Too many messages. Try again in a few minutes.'**
  String get failureAssistantBusy;

  /// No description provided for @failureAssistantDailyLimit.
  ///
  /// In en, this message translates to:
  /// **'You have reached today\'s limit of assistant messages. Try again tomorrow.'**
  String get failureAssistantDailyLimit;

  /// No description provided for @failureAssistantFailed.
  ///
  /// In en, this message translates to:
  /// **'The assistant is not available right now. Please try again.'**
  String get failureAssistantFailed;

  /// No description provided for @failureVerificationRequired.
  ///
  /// In en, this message translates to:
  /// **'This needs an approved verification. Open Profile, then Verification.'**
  String get failureVerificationRequired;

  /// No description provided for @failureVerificationDocuments.
  ///
  /// In en, this message translates to:
  /// **'Please add the documents that are asked for.'**
  String get failureVerificationDocuments;

  /// No description provided for @failureVerificationRefused.
  ///
  /// In en, this message translates to:
  /// **'Your documents could not be submitted. Check your verification status and try again.'**
  String get failureVerificationRefused;

  /// No description provided for @documentEnrolment.
  ///
  /// In en, this message translates to:
  /// **'Proof of enrolment'**
  String get documentEnrolment;

  /// No description provided for @documentStudentId.
  ///
  /// In en, this message translates to:
  /// **'Student ID'**
  String get documentStudentId;

  /// No description provided for @documentNationalId.
  ///
  /// In en, this message translates to:
  /// **'National ID'**
  String get documentNationalId;

  /// No description provided for @documentRightToRent.
  ///
  /// In en, this message translates to:
  /// **'Proof of right to rent'**
  String get documentRightToRent;

  /// No description provided for @verificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification'**
  String get verificationTitle;

  /// No description provided for @verificationBannerStudent.
  ///
  /// In en, this message translates to:
  /// **'Verification is required to book, message and review.'**
  String get verificationBannerStudent;

  /// No description provided for @verificationBannerLandlord.
  ///
  /// In en, this message translates to:
  /// **'Verification is required to publish listings and send messages.'**
  String get verificationBannerLandlord;

  /// No description provided for @verificationBannerOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Verification'**
  String get verificationBannerOpen;

  /// No description provided for @verificationStatusNone.
  ///
  /// In en, this message translates to:
  /// **'You have not sent your documents yet.'**
  String get verificationStatusNone;

  /// No description provided for @verificationStatusPending.
  ///
  /// In en, this message translates to:
  /// **'An administrator will check your documents. The result appears here.'**
  String get verificationStatusPending;

  /// No description provided for @verificationStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Your account is verified.'**
  String get verificationStatusApproved;

  /// No description provided for @verificationStatusResubmit.
  ///
  /// In en, this message translates to:
  /// **'New documents are needed. Read the note and send them again.'**
  String get verificationStatusResubmit;

  /// No description provided for @verificationStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Your request was turned down. You can send new documents.'**
  String get verificationStatusRejected;

  /// No description provided for @verificationStatusRevoked.
  ///
  /// In en, this message translates to:
  /// **'Your verification was withdrawn. Contact support if you think this is wrong.'**
  String get verificationStatusRevoked;

  /// No description provided for @verificationStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'Your approval has expired. Send new documents to be verified again.'**
  String get verificationStatusExpired;

  /// No description provided for @verificationStatusLapsed.
  ///
  /// In en, this message translates to:
  /// **'Your approval has expired. You can send new documents within a day.'**
  String get verificationStatusLapsed;

  /// No description provided for @verificationValidUntil.
  ///
  /// In en, this message translates to:
  /// **'Your approval ends on {date}.'**
  String verificationValidUntil(String date);

  /// No description provided for @verificationExpiredOn.
  ///
  /// In en, this message translates to:
  /// **'Your approval expired on {date}.'**
  String verificationExpiredOn(String date);

  /// No description provided for @verificationDocumentsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Your documents were deleted 30 days after the decision.'**
  String get verificationDocumentsDeleted;

  /// No description provided for @verificationAdminNote.
  ///
  /// In en, this message translates to:
  /// **'Note from the administrator: {note}'**
  String verificationAdminNote(String note);

  /// No description provided for @verificationPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Who sees these files'**
  String get verificationPrivacyTitle;

  /// No description provided for @verificationPrivacyBody.
  ///
  /// In en, this message translates to:
  /// **'Only UniStay administrators can open them, to check who you are and, for landlords, that you may rent the property out. Students and landlords never see them. They are deleted 30 days after an administrator decides on them, or sooner if you delete your account. A fingerprint of each file, which contains no picture, and one of your phone number let administrators notice if another account uses the same. The fingerprints of files stay after the files are deleted, until you delete your account.'**
  String get verificationPrivacyBody;

  /// No description provided for @verificationAskStudent.
  ///
  /// In en, this message translates to:
  /// **'Add a photo of your proof of enrolment or of your student ID.'**
  String get verificationAskStudent;

  /// No description provided for @verificationAskLandlord.
  ///
  /// In en, this message translates to:
  /// **'Add photos of your national ID and of your proof of right to rent the property, such as a title deed or a lease that allows subletting.'**
  String get verificationAskLandlord;

  /// No description provided for @verificationAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get verificationAddPhoto;

  /// No description provided for @verificationRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get verificationRemovePhoto;

  /// No description provided for @verificationPhotoCount.
  ///
  /// In en, this message translates to:
  /// **'{count} of {max} photos. JPG, PNG, WebP or GIF, under 8 MB each.'**
  String verificationPhotoCount(int count, int max);

  /// No description provided for @verificationSubmit.
  ///
  /// In en, this message translates to:
  /// **'Send for review'**
  String get verificationSubmit;

  /// No description provided for @verificationSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Documents sent. An administrator will check them.'**
  String get verificationSubmitted;

  /// No description provided for @verificationSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send your documents. Please try again.'**
  String get verificationSubmitFailed;

  /// No description provided for @verificationPickFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open that photo.'**
  String get verificationPickFailed;

  /// No description provided for @verificationLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your verification status.'**
  String get verificationLoadFailed;

  /// No description provided for @adminEnforceTitle.
  ///
  /// In en, this message translates to:
  /// **'Require verification'**
  String get adminEnforceTitle;

  /// No description provided for @adminEnforceOnBody.
  ///
  /// In en, this message translates to:
  /// **'On: publishing a listing, booking, messaging and reviewing need an approved account.'**
  String get adminEnforceOnBody;

  /// No description provided for @adminEnforceOffBody.
  ///
  /// In en, this message translates to:
  /// **'Off: accounts work without approval.'**
  String get adminEnforceOffBody;

  /// No description provided for @adminEnforceOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Require verification?'**
  String get adminEnforceOnTitle;

  /// No description provided for @adminEnforceOnWarning.
  ///
  /// In en, this message translates to:
  /// **'Every account without an approval will at once be unable to publish a listing, book, message or review. Existing listings and requests stay.'**
  String get adminEnforceOnWarning;

  /// No description provided for @adminEnforceOnConfirm.
  ///
  /// In en, this message translates to:
  /// **'Require it'**
  String get adminEnforceOnConfirm;

  /// No description provided for @adminEnforceOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop requiring verification?'**
  String get adminEnforceOffTitle;

  /// No description provided for @adminEnforceOffWarning.
  ///
  /// In en, this message translates to:
  /// **'Accounts without an approval will be able to publish, book, message and review again.'**
  String get adminEnforceOffWarning;

  /// No description provided for @adminEnforceOffConfirm.
  ///
  /// In en, this message translates to:
  /// **'Stop requiring it'**
  String get adminEnforceOffConfirm;

  /// No description provided for @adminEnforceLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the verification setting.'**
  String get adminEnforceLoadFailed;

  /// No description provided for @adminOpenDocument.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String adminOpenDocument(String name);

  /// No description provided for @adminDocumentFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open this document.'**
  String get adminDocumentFailed;

  /// No description provided for @adminDocumentMissing.
  ///
  /// In en, this message translates to:
  /// **'This file does not exist.'**
  String get adminDocumentMissing;

  /// No description provided for @adminLogVerificationEnforced.
  ///
  /// In en, this message translates to:
  /// **'Started requiring verification'**
  String get adminLogVerificationEnforced;

  /// No description provided for @adminLogVerificationNotEnforced.
  ///
  /// In en, this message translates to:
  /// **'Stopped requiring verification'**
  String get adminLogVerificationNotEnforced;

  /// No description provided for @studentProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Student profile'**
  String get studentProfileTitle;

  /// No description provided for @studentProfileOpen.
  ///
  /// In en, this message translates to:
  /// **'View student profile'**
  String get studentProfileOpen;

  /// No description provided for @studentProfileVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified account'**
  String get studentProfileVerified;

  /// No description provided for @studentProfileMemberSince.
  ///
  /// In en, this message translates to:
  /// **'Member since'**
  String get studentProfileMemberSince;

  /// No description provided for @studentProfilePrivacy.
  ///
  /// In en, this message translates to:
  /// **'This is all that landlords see of a student\'s profile.'**
  String get studentProfilePrivacy;

  /// No description provided for @studentProfileUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This profile is not available'**
  String get studentProfileUnavailable;

  /// No description provided for @studentProfileUnavailableHint.
  ///
  /// In en, this message translates to:
  /// **'A student\'s profile opens after they have sent you a message or a request. A new one can take a few seconds to appear.'**
  String get studentProfileUnavailableHint;

  /// No description provided for @studentProfileLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this profile. Check your connection and try again.'**
  String get studentProfileLoadFailed;

  /// No description provided for @analyticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Analytics'**
  String get analyticsTitle;

  /// No description provided for @analyticsViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all analytics'**
  String get analyticsViewAll;

  /// No description provided for @analyticsOpen.
  ///
  /// In en, this message translates to:
  /// **'View analytics'**
  String get analyticsOpen;

  /// No description provided for @analyticsAllProperties.
  ///
  /// In en, this message translates to:
  /// **'All properties'**
  String get analyticsAllProperties;

  /// No description provided for @analyticsLifetimeNote.
  ///
  /// In en, this message translates to:
  /// **'Views and saves are lifetime totals, not figures for a period. Each account\'s view of a listing counts once, and a save that is removed no longer counts.'**
  String get analyticsLifetimeNote;

  /// No description provided for @analyticsViews.
  ///
  /// In en, this message translates to:
  /// **'Views'**
  String get analyticsViews;

  /// No description provided for @analyticsSaves.
  ///
  /// In en, this message translates to:
  /// **'Saves'**
  String get analyticsSaves;

  /// No description provided for @analyticsRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get analyticsRequests;

  /// No description provided for @analyticsFunnelTitle.
  ///
  /// In en, this message translates to:
  /// **'From views to accepted requests'**
  String get analyticsFunnelTitle;

  /// No description provided for @analyticsRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Requests by kind and status'**
  String get analyticsRequestsTitle;

  /// No description provided for @analyticsBookings.
  ///
  /// In en, this message translates to:
  /// **'Bookings'**
  String get analyticsBookings;

  /// No description provided for @analyticsVisits.
  ///
  /// In en, this message translates to:
  /// **'Visits'**
  String get analyticsVisits;

  /// No description provided for @analyticsTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get analyticsTotal;

  /// No description provided for @analyticsAcceptanceRate.
  ///
  /// In en, this message translates to:
  /// **'Acceptance rate'**
  String get analyticsAcceptanceRate;

  /// No description provided for @analyticsCancellationRate.
  ///
  /// In en, this message translates to:
  /// **'Cancellation rate'**
  String get analyticsCancellationRate;

  /// No description provided for @analyticsRatesNote.
  ///
  /// In en, this message translates to:
  /// **'Shares of all requests received, by their status now.'**
  String get analyticsRatesNote;

  /// No description provided for @analyticsPercent.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String analyticsPercent(int value);

  /// No description provided for @analyticsRatingTitle.
  ///
  /// In en, this message translates to:
  /// **'Rating and category scores'**
  String get analyticsRatingTitle;

  /// No description provided for @analyticsRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get analyticsRating;

  /// No description provided for @analyticsNoReviews.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet'**
  String get analyticsNoReviews;

  /// No description provided for @analyticsByProperty.
  ///
  /// In en, this message translates to:
  /// **'By property'**
  String get analyticsByProperty;

  /// No description provided for @analyticsSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get analyticsSortBy;

  /// No description provided for @analyticsStatusRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests: {status}'**
  String analyticsStatusRequests(String status);

  /// No description provided for @analyticsCategoryScore.
  ///
  /// In en, this message translates to:
  /// **'Score: {category}'**
  String analyticsCategoryScore(String category);

  /// No description provided for @analyticsPropertySummary.
  ///
  /// In en, this message translates to:
  /// **'Views: {views} • Saves: {saves} • Requests: {requests} • Accepted: {accepted}'**
  String analyticsPropertySummary(
      String views, String saves, String requests, String accepted);

  /// No description provided for @analyticsRequestsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load all requests, so no request figures are shown.'**
  String get analyticsRequestsFailed;

  /// No description provided for @analyticsReviewsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load all reviews, so no category scores are shown.'**
  String get analyticsReviewsFailed;

  /// No description provided for @analyticsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load analytics. Check your connection and try again.'**
  String get analyticsLoadFailed;

  /// No description provided for @analyticsDailyTitle.
  ///
  /// In en, this message translates to:
  /// **'Day by day'**
  String get analyticsDailyTitle;

  /// No description provided for @analyticsDailyNote.
  ///
  /// In en, this message translates to:
  /// **'Daily figures are collected from the release of this feature on; nothing earlier is shown. Days follow Cairo time. An account\'s first view of a listing counts, a student\'s save counts once a day even if removed later, and a request counts once it passes the checks.'**
  String get analyticsDailyNote;

  /// No description provided for @analyticsDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} day} other{{count} days}}'**
  String analyticsDays(int count);

  /// No description provided for @analyticsDailyTotal.
  ///
  /// In en, this message translates to:
  /// **'Total in these days'**
  String get analyticsDailyTotal;

  /// No description provided for @analyticsDailyPeak.
  ///
  /// In en, this message translates to:
  /// **'Most in one day'**
  String get analyticsDailyPeak;

  /// No description provided for @analyticsDayValue.
  ///
  /// In en, this message translates to:
  /// **'{date}: {value}'**
  String analyticsDayValue(String date, String value);

  /// No description provided for @analyticsDailyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing was recorded in these days.'**
  String get analyticsDailyEmpty;

  /// No description provided for @analyticsDailyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load all daily figures, so no chart is shown.'**
  String get analyticsDailyFailed;

  /// No description provided for @searchRemoveFilter.
  ///
  /// In en, this message translates to:
  /// **'Remove filter: {name}'**
  String searchRemoveFilter(String name);

  /// No description provided for @searchPriceFrom.
  ///
  /// In en, this message translates to:
  /// **'From {price}'**
  String searchPriceFrom(String price);

  /// No description provided for @searchPriceBetween.
  ///
  /// In en, this message translates to:
  /// **'{min} to {max}'**
  String searchPriceBetween(String min, String max);

  /// No description provided for @filtersNear.
  ///
  /// In en, this message translates to:
  /// **'Near'**
  String get filtersNear;

  /// No description provided for @filtersNearHint.
  ///
  /// In en, this message translates to:
  /// **'Listings whose landlord named one nearby'**
  String get filtersNearHint;

  /// No description provided for @nearbyTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get nearbyTransport;

  /// No description provided for @nearbySupermarket.
  ///
  /// In en, this message translates to:
  /// **'Supermarket'**
  String get nearbySupermarket;

  /// No description provided for @nearbyPharmacy.
  ///
  /// In en, this message translates to:
  /// **'Pharmacy'**
  String get nearbyPharmacy;

  /// No description provided for @landlordFormNearbyLabel.
  ///
  /// In en, this message translates to:
  /// **'Nearby services (up to {max})'**
  String landlordFormNearbyLabel(int max);

  /// No description provided for @landlordFormNearbyAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a nearby place'**
  String get landlordFormNearbyAdd;

  /// No description provided for @landlordFormNearbyName.
  ///
  /// In en, this message translates to:
  /// **'Name, e.g. Metro station'**
  String get landlordFormNearbyName;

  /// No description provided for @landlordFormNearbyDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance, e.g. 200 m'**
  String get landlordFormNearbyDistance;

  /// No description provided for @landlordFormNearbyRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove nearby place'**
  String get landlordFormNearbyRemove;

  /// No description provided for @landlordFormNearbyIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Give each nearby place a name and a distance, or remove it.'**
  String get landlordFormNearbyIncomplete;

  /// No description provided for @landlordFormNearbyTooLong.
  ///
  /// In en, this message translates to:
  /// **'A nearby place is too long. Shorten its name or distance.'**
  String get landlordFormNearbyTooLong;

  /// No description provided for @failureAccountSuspended.
  ///
  /// In en, this message translates to:
  /// **'Your account is suspended, so this cannot be done. Open Profile, then Help & Support.'**
  String get failureAccountSuspended;

  /// No description provided for @failureRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many actions in a short time. Please try again in an hour.'**
  String get failureRateLimited;

  /// No description provided for @firebaseEmulatorTitle.
  ///
  /// In en, this message translates to:
  /// **'This test build cannot start'**
  String get firebaseEmulatorTitle;

  /// No description provided for @firebaseEmulatorBody.
  ///
  /// In en, this message translates to:
  /// **'An emulator build runs only against the project {project}, but this device is configured for another one. Run it on the web or as an Android debug build of the UniStay app, or give the app a native configuration for {project}.'**
  String firebaseEmulatorBody(String project);

  /// No description provided for @verifyResendIn.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds} s'**
  String verifyResendIn(int seconds);

  /// No description provided for @emailCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get emailCodeTitle;

  /// No description provided for @emailCodeSendingTo.
  ///
  /// In en, this message translates to:
  /// **'Sending a 6-digit code to {email}…'**
  String emailCodeSendingTo(String email);

  /// No description provided for @emailCodeSentTo.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code we sent to {email}.'**
  String emailCodeSentTo(String email);

  /// No description provided for @emailCodeEnterFor.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code for {email}.'**
  String emailCodeEnterFor(String email);

  /// No description provided for @emailCodeBoxesLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code, {filled} of 6 digits entered'**
  String emailCodeBoxesLabel(int filled);

  /// No description provided for @emailCodeBoxesHint.
  ///
  /// In en, this message translates to:
  /// **'Type or paste the 6 digits'**
  String get emailCodeBoxesHint;

  /// No description provided for @emailCodePaste.
  ///
  /// In en, this message translates to:
  /// **'Paste code'**
  String get emailCodePaste;

  /// No description provided for @emailCodeClipboardFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the clipboard. Paste with your keyboard instead.'**
  String get emailCodeClipboardFailed;

  /// No description provided for @emailCodePasteNothing.
  ///
  /// In en, this message translates to:
  /// **'There are no digits in what you copied.'**
  String get emailCodePasteNothing;

  /// No description provided for @emailCodePasteSeveral.
  ///
  /// In en, this message translates to:
  /// **'That text holds more than one code. Copy only the newest one.'**
  String get emailCodePasteSeveral;

  /// No description provided for @emailCodeChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the code…'**
  String get emailCodeChecking;

  /// No description provided for @emailCodeWrong.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{That code is not right. 1 try left.} other{That code is not right. {count} tries left.}}'**
  String emailCodeWrong(int count);

  /// No description provided for @emailCodeExpired.
  ///
  /// In en, this message translates to:
  /// **'This code no longer works. Ask for a new one.'**
  String get emailCodeExpired;

  /// No description provided for @emailCodeTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong tries. Ask for a new code.'**
  String get emailCodeTooMany;

  /// No description provided for @emailCodeOffline.
  ///
  /// In en, this message translates to:
  /// **'Could not reach UniStay. Check your connection and try again.'**
  String get emailCodeOffline;

  /// No description provided for @emailCodeFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get emailCodeFailed;

  /// No description provided for @emailCodeLimit.
  ///
  /// In en, this message translates to:
  /// **'You have asked for too many codes. Wait before asking for another, or verify with a link.'**
  String get emailCodeLimit;

  /// No description provided for @emailCodeResend.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get emailCodeResend;

  /// No description provided for @emailCodeResendIn.
  ///
  /// In en, this message translates to:
  /// **'Resend code in {seconds} s'**
  String emailCodeResendIn(int seconds);

  /// No description provided for @emailCodeResendInMinutes.
  ///
  /// In en, this message translates to:
  /// **'Resend code in {minutes} min'**
  String emailCodeResendInMinutes(int minutes);

  /// No description provided for @emailCodeResendInHours.
  ///
  /// In en, this message translates to:
  /// **'Resend code in {hours} h'**
  String emailCodeResendInHours(int hours);

  /// No description provided for @emailCodeResent.
  ///
  /// In en, this message translates to:
  /// **'A new code is on its way. Only the newest one works.'**
  String get emailCodeResent;

  /// No description provided for @emailCodeSpamHint.
  ///
  /// In en, this message translates to:
  /// **'Can’t find it? Look in your spam folder.'**
  String get emailCodeSpamHint;

  /// No description provided for @emailCodeLinkInstead.
  ///
  /// In en, this message translates to:
  /// **'Send me a link instead'**
  String get emailCodeLinkInstead;

  /// No description provided for @emailCodeLater.
  ///
  /// In en, this message translates to:
  /// **'Do this later'**
  String get emailCodeLater;

  /// No description provided for @emailCodeDone.
  ///
  /// In en, this message translates to:
  /// **'Email verified'**
  String get emailCodeDone;

  /// No description provided for @emailCodeDoneBody.
  ///
  /// In en, this message translates to:
  /// **'You’re all set.'**
  String get emailCodeDoneBody;

  /// No description provided for @emailCodeEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter a code'**
  String get emailCodeEnter;

  /// No description provided for @emailCodeLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify with a link'**
  String get emailCodeLinkTitle;

  /// No description provided for @emailCodeLinkSending.
  ///
  /// In en, this message translates to:
  /// **'Sending a verification link to {email}…'**
  String emailCodeLinkSending(String email);

  /// No description provided for @emailCodeLinkSent.
  ///
  /// In en, this message translates to:
  /// **'We sent a link to {email}. Open it, then come back here.'**
  String emailCodeLinkSent(String email);

  /// No description provided for @emailCodeLinkNotSent.
  ///
  /// In en, this message translates to:
  /// **'The link to {email} could not be sent. Try again.'**
  String emailCodeLinkNotSent(String email);

  /// No description provided for @emailCodeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Codes can’t be sent right now, so use the link instead.'**
  String get emailCodeUnavailable;

  /// No description provided for @emailCodeUseCode.
  ///
  /// In en, this message translates to:
  /// **'Enter a code instead'**
  String get emailCodeUseCode;

  /// No description provided for @emailCodeTestTitle.
  ///
  /// In en, this message translates to:
  /// **'TEST MODE ONLY'**
  String get emailCodeTestTitle;

  /// No description provided for @emailCodeTestBody.
  ///
  /// In en, this message translates to:
  /// **'No email was sent. Your code is:'**
  String get emailCodeTestBody;

  /// No description provided for @emailCodeTestCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy test code'**
  String get emailCodeTestCopy;

  /// No description provided for @emailCodeTestCopied.
  ///
  /// In en, this message translates to:
  /// **'Test code copied'**
  String get emailCodeTestCopied;

  /// No description provided for @profileContactNotUpdatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Some listings were not updated'**
  String get profileContactNotUpdatedTitle;

  /// No description provided for @profileContactNotUpdated.
  ///
  /// In en, this message translates to:
  /// **'Your profile is saved, but these listings still show your old contact details: {listings}. Save your profile again to retry.'**
  String profileContactNotUpdated(String listings);

  /// No description provided for @profileContactNotUpdatedAll.
  ///
  /// In en, this message translates to:
  /// **'Your profile is saved, but your listings could not be updated and may show your old contact details. Save your profile again to retry.'**
  String get profileContactNotUpdatedAll;

  /// No description provided for @logoutUnsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Changes not sent yet'**
  String get logoutUnsentTitle;

  /// No description provided for @logoutUnsentBody.
  ///
  /// In en, this message translates to:
  /// **'Some changes made on this device have not reached the server, perhaps because you are offline. Logging out deletes them.'**
  String get logoutUnsentBody;

  /// No description provided for @logoutUnsentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Log out anyway'**
  String get logoutUnsentConfirm;

  /// No description provided for @pushOtherAccount.
  ///
  /// In en, this message translates to:
  /// **'That notification is for another account.'**
  String get pushOtherAccount;

  /// No description provided for @notifMessageRefusedTitle.
  ///
  /// In en, this message translates to:
  /// **'Message not sent'**
  String get notifMessageRefusedTitle;

  /// No description provided for @notifMessageRefusedBody.
  ///
  /// In en, this message translates to:
  /// **'{property} is not available right now, so a new conversation cannot be started.'**
  String notifMessageRefusedBody(String property);

  /// No description provided for @walkAbout.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, other{about {minutes} min walk}}'**
  String walkAbout(int minutes);

  /// No description provided for @distanceFromCampus.
  ///
  /// In en, this message translates to:
  /// **'{km} km from {campus}'**
  String distanceFromCampus(String km, String campus);

  /// No description provided for @routeFrom.
  ///
  /// In en, this message translates to:
  /// **'From {campus}'**
  String routeFrom(String campus);

  /// No description provided for @routeAboutKm.
  ///
  /// In en, this message translates to:
  /// **'about {km} km'**
  String routeAboutKm(String km);

  /// No description provided for @routeTooFar.
  ///
  /// In en, this message translates to:
  /// **'Too far to walk'**
  String get routeTooFar;

  /// No description provided for @routeDirectNote.
  ///
  /// In en, this message translates to:
  /// **'A direct line, not a street route. Distance and time are estimates.'**
  String get routeDirectNote;

  /// No description provided for @routeNoPin.
  ///
  /// In en, this message translates to:
  /// **'This listing has no map location, so no line is drawn.'**
  String get routeNoPin;

  /// No description provided for @routeNoCampus.
  ///
  /// In en, this message translates to:
  /// **'{campus} has no map position, so no line is drawn.'**
  String routeNoCampus(String campus);

  /// No description provided for @routeSemantics.
  ///
  /// In en, this message translates to:
  /// **'From {campus} to {property}: about {km} km in a direct line. {walk}. Not a street route.'**
  String routeSemantics(String campus, String property, String km, String walk);

  /// No description provided for @routeShow.
  ///
  /// In en, this message translates to:
  /// **'Show the walking route'**
  String get routeShow;

  /// No description provided for @routeFinding.
  ///
  /// In en, this message translates to:
  /// **'Finding the walking route…'**
  String get routeFinding;

  /// No description provided for @routeStreetNote.
  ///
  /// In en, this message translates to:
  /// **'Walking route along streets. The time is an estimate.'**
  String get routeStreetNote;

  /// No description provided for @routeFixMap.
  ///
  /// In en, this message translates to:
  /// **'Report a map error'**
  String get routeFixMap;

  /// No description provided for @routeStreetSemantics.
  ///
  /// In en, this message translates to:
  /// **'From {campus} to {property}: about {km} km along streets. {walk}.'**
  String routeStreetSemantics(
      String campus, String property, String km, String walk);

  /// No description provided for @routeClose.
  ///
  /// In en, this message translates to:
  /// **'Close this listing'**
  String get routeClose;

  /// No description provided for @searchDistancesFrom.
  ///
  /// In en, this message translates to:
  /// **'Distances from {campus}'**
  String searchDistancesFrom(String campus);

  /// No description provided for @chipWithinKm.
  ///
  /// In en, this message translates to:
  /// **'Within {km} km of its university'**
  String chipWithinKm(String km);

  /// No description provided for @chipWithinKmOf.
  ///
  /// In en, this message translates to:
  /// **'Within {km} km of {campus}'**
  String chipWithinKmOf(String km, String campus);

  /// No description provided for @chipWalk.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, other{About {minutes} min walk to its university}}'**
  String chipWalk(int minutes);

  /// No description provided for @chipWalkFrom.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, other{About {minutes} min walk from {campus}}}'**
  String chipWalkFrom(int minutes, String campus);

  /// No description provided for @chipNear.
  ///
  /// In en, this message translates to:
  /// **'Near: {place}'**
  String chipNear(String place);

  /// No description provided for @filtersMeasuredFrom.
  ///
  /// In en, this message translates to:
  /// **'Measure distance from'**
  String get filtersMeasuredFrom;

  /// No description provided for @filtersOwnCampus.
  ///
  /// In en, this message translates to:
  /// **'Each listing\'s own university'**
  String get filtersOwnCampus;

  /// No description provided for @filtersMeasuredFromNote.
  ///
  /// In en, this message translates to:
  /// **'Choosing a university also shows listings of other universities that are close to it.'**
  String get filtersMeasuredFromNote;

  /// No description provided for @authBudget.
  ///
  /// In en, this message translates to:
  /// **'Monthly budget in EGP (optional)'**
  String get authBudget;

  /// No description provided for @authBudgetHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 3500'**
  String get authBudgetHint;

  /// No description provided for @authBudgetNote.
  ///
  /// In en, this message translates to:
  /// **'Used for recommendations. You can skip this and add it later in your profile.'**
  String get authBudgetNote;

  /// No description provided for @profileBudgetHint.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get profileBudgetHint;

  /// No description provided for @commonNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get commonNotSet;

  /// No description provided for @recNotInterested.
  ///
  /// In en, this message translates to:
  /// **'Not interested'**
  String get recNotInterested;

  /// No description provided for @recRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get recRedo;

  /// No description provided for @recPosition.
  ///
  /// In en, this message translates to:
  /// **'{position} of {total}'**
  String recPosition(int position, int total);

  /// No description provided for @recPositionLabel.
  ///
  /// In en, this message translates to:
  /// **'Recommendation {position} of {total}'**
  String recPositionLabel(int position, int total);

  /// No description provided for @recEndTitle.
  ///
  /// In en, this message translates to:
  /// **'That\'s all for now'**
  String get recEndTitle;

  /// No description provided for @homeNoneForUniversity.
  ///
  /// In en, this message translates to:
  /// **'No places for {university} yet'**
  String homeNoneForUniversity(String university);

  /// No description provided for @homeNoneForUniversitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'See what is listed near the other universities.'**
  String get homeNoneForUniversitySubtitle;

  /// No description provided for @homeShowAllUniversities.
  ///
  /// In en, this message translates to:
  /// **'Show all universities'**
  String get homeShowAllUniversities;

  /// No description provided for @recHiddenCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 place is left out because you were not interested.} other{{count} places are left out because you were not interested.}}'**
  String recHiddenCount(int count);

  /// No description provided for @recShowAgain.
  ///
  /// In en, this message translates to:
  /// **'Show them again'**
  String get recShowAgain;

  /// No description provided for @recLearnTitle.
  ///
  /// In en, this message translates to:
  /// **'Learn from what I do'**
  String get recLearnTitle;

  /// No description provided for @recLearnBody.
  ///
  /// In en, this message translates to:
  /// **'After a few places you open, save, request or mark as not interested, what counts most in your picks adjusts to them. Places you keep passing over count too, and new listings keep a place. Switched off, the standard rules are used.'**
  String get recLearnBody;

  /// No description provided for @recLearnDevice.
  ///
  /// In en, this message translates to:
  /// **'What is learned stays on this device, for your account only. Signing out erases it and turns this switch back on.'**
  String get recLearnDevice;

  /// No description provided for @recLearnReset.
  ///
  /// In en, this message translates to:
  /// **'Reset what was learned'**
  String get recLearnReset;

  /// No description provided for @profileGroupActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get profileGroupActivity;

  /// No description provided for @profileGroupPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get profileGroupPreferences;

  /// No description provided for @profileGroupSupport.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get profileGroupSupport;

  /// No description provided for @messagesLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your messages. Check your connection and try again.'**
  String get messagesLoadFailed;

  /// No description provided for @notificationsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your notifications. Check your connection and try again.'**
  String get notificationsLoadFailed;

  /// No description provided for @savedLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your saved properties. Check your connection and try again.'**
  String get savedLoadFailed;

  /// No description provided for @compareLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the properties to compare. Check your connection and try again.'**
  String get compareLoadFailed;

  /// No description provided for @listingLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this property. Check your connection and try again.'**
  String get listingLoadFailed;

  /// No description provided for @landlordPropertiesLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your properties. Check your connection and try again.'**
  String get landlordPropertiesLoadFailed;

  /// No description provided for @landlordCardViews.
  ///
  /// In en, this message translates to:
  /// **'Views: {count}'**
  String landlordCardViews(String count);

  /// No description provided for @landlordCardRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests: {count}'**
  String landlordCardRequests(String count);

  /// No description provided for @landlordMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions for {title}'**
  String landlordMoreActions(String title);

  /// No description provided for @detailLandlordHeading.
  ///
  /// In en, this message translates to:
  /// **'Landlord'**
  String get detailLandlordHeading;

  /// No description provided for @detailCallLandlord.
  ///
  /// In en, this message translates to:
  /// **'Call {name}'**
  String detailCallLandlord(String name);

  /// No description provided for @badgeVerifiedLandlord.
  ///
  /// In en, this message translates to:
  /// **'Verified landlord'**
  String get badgeVerifiedLandlord;

  /// No description provided for @requestReport.
  ///
  /// In en, this message translates to:
  /// **'Report request'**
  String get requestReport;

  /// No description provided for @requestReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Report this request'**
  String get requestReportTitle;

  /// No description provided for @requestReportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Report sent. An administrator will review it.'**
  String get requestReportSubmitted;

  /// No description provided for @bookingReasonAbusive.
  ///
  /// In en, this message translates to:
  /// **'Abusive or offensive behaviour'**
  String get bookingReasonAbusive;

  /// No description provided for @bookingReasonNoShow.
  ///
  /// In en, this message translates to:
  /// **'Did not show up'**
  String get bookingReasonNoShow;

  /// No description provided for @failureBookingAlreadyReported.
  ///
  /// In en, this message translates to:
  /// **'This request was already reported, or it cannot be reported now.'**
  String get failureBookingAlreadyReported;

  /// No description provided for @adminBookingReports.
  ///
  /// In en, this message translates to:
  /// **'Request reports'**
  String get adminBookingReports;

  /// No description provided for @adminNoBookingReports.
  ///
  /// In en, this message translates to:
  /// **'No request reports.'**
  String get adminNoBookingReports;

  /// No description provided for @adminOpenBookingReports.
  ///
  /// In en, this message translates to:
  /// **'Open request reports'**
  String get adminOpenBookingReports;

  /// No description provided for @adminReportedAccount.
  ///
  /// In en, this message translates to:
  /// **'Reported account: {name}'**
  String adminReportedAccount(String name);

  /// No description provided for @adminBookingReportNoNotes.
  ///
  /// In en, this message translates to:
  /// **'The request has no notes.'**
  String get adminBookingReportNoNotes;

  /// No description provided for @adminBookingReportDelete.
  ///
  /// In en, this message translates to:
  /// **'Remove request'**
  String get adminBookingReportDelete;

  /// No description provided for @adminBookingReportDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'The request is removed for both people, and this report is closed.'**
  String get adminBookingReportDeleteMessage;

  /// No description provided for @adminBookingReportDeleted.
  ///
  /// In en, this message translates to:
  /// **'Request removed and report resolved.'**
  String get adminBookingReportDeleted;

  /// No description provided for @adminBookingReportGone.
  ///
  /// In en, this message translates to:
  /// **'This request was already removed. Report resolved.'**
  String get adminBookingReportGone;

  /// No description provided for @adminBookingDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the request. Please try again.'**
  String get adminBookingDeleteFailed;

  /// No description provided for @adminLogBookingReportDismissed.
  ///
  /// In en, this message translates to:
  /// **'Request report dismissed'**
  String get adminLogBookingReportDismissed;

  /// No description provided for @replyWithinHour.
  ///
  /// In en, this message translates to:
  /// **'Usually replies within an hour'**
  String get replyWithinHour;

  /// No description provided for @replyWithinHours.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{Usually replies within about 1 hour} other{Usually replies within about {hours} hours}}'**
  String replyWithinHours(int hours);

  /// No description provided for @replyWithinDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Usually replies within about 1 day} other{Usually replies within about {days} days}}'**
  String replyWithinDays(int days);

  /// No description provided for @analyticsReplyTitle.
  ///
  /// In en, this message translates to:
  /// **'Typical reply time'**
  String get analyticsReplyTitle;

  /// No description provided for @analyticsReplyNote.
  ///
  /// In en, this message translates to:
  /// **'The middle value of your {count} latest answers to students’ messages and requests. Students see it on your listings.'**
  String analyticsReplyNote(int count);

  /// No description provided for @analyticsReplyTooFew.
  ///
  /// In en, this message translates to:
  /// **'Shown once you have answered at least {count} messages or requests.'**
  String analyticsReplyTooFew(int count);

  /// No description provided for @analyticsReplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your reply time.'**
  String get analyticsReplyFailed;

  /// No description provided for @priceGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'Price guide'**
  String get priceGuideTitle;

  /// No description provided for @priceGuideBelow.
  ///
  /// In en, this message translates to:
  /// **'{percent}% below the typical rent of {rent}'**
  String priceGuideBelow(int percent, String rent);

  /// No description provided for @priceGuideAbove.
  ///
  /// In en, this message translates to:
  /// **'{percent}% above the typical rent of {rent}'**
  String priceGuideAbove(int percent, String rent);

  /// No description provided for @priceGuideTypical.
  ///
  /// In en, this message translates to:
  /// **'About the typical rent of {rent}'**
  String priceGuideTypical(String rent);

  /// No description provided for @priceGuideArea.
  ///
  /// In en, this message translates to:
  /// **'Compared with {count} other listings of the same type in {area}. Typical means the middle rent.'**
  String priceGuideArea(int count, String area);

  /// No description provided for @priceGuideUniversity.
  ///
  /// In en, this message translates to:
  /// **'Compared with {count} other listings of the same type for {university}. Typical means the middle rent.'**
  String priceGuideUniversity(int count, String university);

  /// No description provided for @tenancyOpen.
  ///
  /// In en, this message translates to:
  /// **'Agreement draft'**
  String get tenancyOpen;

  /// No description provided for @tenancyTitle.
  ///
  /// In en, this message translates to:
  /// **'Tenancy agreement draft'**
  String get tenancyTitle;

  /// No description provided for @tenancyLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the details for the draft.'**
  String get tenancyLoadFailed;

  /// No description provided for @tenancyIntro.
  ///
  /// In en, this message translates to:
  /// **'Filled in from your accepted booking. Nothing is saved or signed in the app: copy or share the text, check it with a lawyer, and fill in the blanks.'**
  String get tenancyIntro;

  /// No description provided for @tenancyCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get tenancyCopy;

  /// No description provided for @tenancyCopied.
  ///
  /// In en, this message translates to:
  /// **'The draft was copied.'**
  String get tenancyCopied;

  /// No description provided for @tenancyDraftNotice.
  ///
  /// In en, this message translates to:
  /// **'DRAFT - not a signed contract. Have it checked by a lawyer before you rely on it.'**
  String get tenancyDraftNotice;

  /// No description provided for @tenancyAgreementHeading.
  ///
  /// In en, this message translates to:
  /// **'Student tenancy agreement'**
  String get tenancyAgreementHeading;

  /// No description provided for @tenancyLandlordLine.
  ///
  /// In en, this message translates to:
  /// **'Landlord (first party): {name}'**
  String tenancyLandlordLine(String name);

  /// No description provided for @tenancyStudentLine.
  ///
  /// In en, this message translates to:
  /// **'Student tenant (second party): {name}'**
  String tenancyStudentLine(String name);

  /// No description provided for @tenancyIdLine.
  ///
  /// In en, this message translates to:
  /// **'National ID or passport number: {blank}'**
  String tenancyIdLine(String blank);

  /// No description provided for @tenancyListingLine.
  ///
  /// In en, this message translates to:
  /// **'Property: {title}'**
  String tenancyListingLine(String title);

  /// No description provided for @tenancyAddressLine.
  ///
  /// In en, this message translates to:
  /// **'Address: {address}'**
  String tenancyAddressLine(String address);

  /// No description provided for @tenancyUnitLine.
  ///
  /// In en, this message translates to:
  /// **'Let as: {type}'**
  String tenancyUnitLine(String type);

  /// No description provided for @tenancyRentLine.
  ///
  /// In en, this message translates to:
  /// **'Monthly rent: {amount}'**
  String tenancyRentLine(String amount);

  /// No description provided for @tenancyDepositLine.
  ///
  /// In en, this message translates to:
  /// **'Security deposit: {amount}'**
  String tenancyDepositLine(String amount);

  /// No description provided for @tenancyCostsLine.
  ///
  /// In en, this message translates to:
  /// **'Other costs: {costs}'**
  String tenancyCostsLine(String costs);

  /// No description provided for @tenancyTermLine.
  ///
  /// In en, this message translates to:
  /// **'Term in months: {months}, from {start} to {end}'**
  String tenancyTermLine(int months, String start, String end);

  /// No description provided for @tenancyClausePayment.
  ///
  /// In en, this message translates to:
  /// **'1. The student pays the monthly rent in advance, on or before day {blank} of each month, and keeps proof of each payment.'**
  String tenancyClausePayment(String blank);

  /// No description provided for @tenancyClauseDeposit.
  ///
  /// In en, this message translates to:
  /// **'2. The landlord holds the deposit and returns it within {blank} days after the student leaves, less unpaid amounts and damage beyond normal wear, each listed in writing.'**
  String tenancyClauseDeposit(String blank);

  /// No description provided for @tenancyClauseUse.
  ///
  /// In en, this message translates to:
  /// **'3. The property is used as a home only, is kept in good order, and is not sublet without the landlord’s written consent.'**
  String get tenancyClauseUse;

  /// No description provided for @tenancyClauseRepairs.
  ///
  /// In en, this message translates to:
  /// **'4. The landlord carries out repairs that are not caused by the student, and gives notice before visiting.'**
  String get tenancyClauseRepairs;

  /// No description provided for @tenancyClauseEnd.
  ///
  /// In en, this message translates to:
  /// **'5. Either party may end the agreement early by written notice of {blank} days, on the terms agreed here: {blank}'**
  String tenancyClauseEnd(String blank);

  /// No description provided for @tenancyRulesHeading.
  ///
  /// In en, this message translates to:
  /// **'House rules of the listing:'**
  String get tenancyRulesHeading;

  /// No description provided for @tenancyDateLine.
  ///
  /// In en, this message translates to:
  /// **'Date: {blank}'**
  String tenancyDateLine(String blank);

  /// No description provided for @tenancySignaturesLine.
  ///
  /// In en, this message translates to:
  /// **'Signatures, on paper only: landlord {blank}  student {blank}'**
  String tenancySignaturesLine(String blank);

  /// No description provided for @tenancyChecklistHeading.
  ///
  /// In en, this message translates to:
  /// **'Move-in condition checklist'**
  String get tenancyChecklistHeading;

  /// No description provided for @tenancyChecklistNote.
  ///
  /// In en, this message translates to:
  /// **'Note the condition of each item together on the day of moving in, with photos.'**
  String get tenancyChecklistNote;

  /// No description provided for @tenancyCheckLine.
  ///
  /// In en, this message translates to:
  /// **'[ ] {item}: condition {blank}'**
  String tenancyCheckLine(String item, String blank);

  /// No description provided for @tenancyCheckDoors.
  ///
  /// In en, this message translates to:
  /// **'Doors, locks and keys (number of keys)'**
  String get tenancyCheckDoors;

  /// No description provided for @tenancyCheckWalls.
  ///
  /// In en, this message translates to:
  /// **'Walls, floors and ceilings'**
  String get tenancyCheckWalls;

  /// No description provided for @tenancyCheckWindows.
  ///
  /// In en, this message translates to:
  /// **'Windows, shutters and screens'**
  String get tenancyCheckWindows;

  /// No description provided for @tenancyCheckElectricity.
  ///
  /// In en, this message translates to:
  /// **'Lights, sockets and electricity meter reading'**
  String get tenancyCheckElectricity;

  /// No description provided for @tenancyCheckWater.
  ///
  /// In en, this message translates to:
  /// **'Taps, drains, water heater and water meter reading'**
  String get tenancyCheckWater;

  /// No description provided for @tenancyCheckGas.
  ///
  /// In en, this message translates to:
  /// **'Cooker and gas connection'**
  String get tenancyCheckGas;

  /// No description provided for @tenancyCheckAppliances.
  ///
  /// In en, this message translates to:
  /// **'Appliances (refrigerator, washing machine, air conditioner)'**
  String get tenancyCheckAppliances;

  /// No description provided for @tenancyCheckFurniture.
  ///
  /// In en, this message translates to:
  /// **'Furniture and mattresses'**
  String get tenancyCheckFurniture;

  /// No description provided for @tenancyCheckInternet.
  ///
  /// In en, this message translates to:
  /// **'Internet connection'**
  String get tenancyCheckInternet;

  /// No description provided for @tenancyCheckOther.
  ///
  /// In en, this message translates to:
  /// **'Anything else'**
  String get tenancyCheckOther;

  /// No description provided for @tenancyReceiptHeading.
  ///
  /// In en, this message translates to:
  /// **'Deposit receipt'**
  String get tenancyReceiptHeading;

  /// No description provided for @tenancyReceiptBody.
  ///
  /// In en, this message translates to:
  /// **'The landlord, {landlord}, states that they received from the student, {student}, the amount of {received} as a security deposit for {title} (agreed deposit: {amount}).'**
  String tenancyReceiptBody(String landlord, String student, String received,
      String title, String amount);

  /// No description provided for @tenancyReceiptMethodLine.
  ///
  /// In en, this message translates to:
  /// **'Paid by (cash, transfer or other): {blank}'**
  String tenancyReceiptMethodLine(String blank);

  /// No description provided for @tenancyReceiptSignatureLine.
  ///
  /// In en, this message translates to:
  /// **'Landlord’s signature, on paper only: {blank}'**
  String tenancyReceiptSignatureLine(String blank);

  /// No description provided for @adminNavSupport.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get adminNavSupport;

  /// No description provided for @supportHeading.
  ///
  /// In en, this message translates to:
  /// **'How can we help?'**
  String get supportHeading;

  /// No description provided for @supportSubheading.
  ///
  /// In en, this message translates to:
  /// **'Chat with us, open a ticket or send an email.'**
  String get supportSubheading;

  /// No description provided for @supportChat.
  ///
  /// In en, this message translates to:
  /// **'Chat with support'**
  String get supportChat;

  /// No description provided for @supportChatDetail.
  ///
  /// In en, this message translates to:
  /// **'Write to us and see the answer here.'**
  String get supportChatDetail;

  /// No description provided for @supportChatSubject.
  ///
  /// In en, this message translates to:
  /// **'Chat with support'**
  String get supportChatSubject;

  /// No description provided for @supportChatEmpty.
  ///
  /// In en, this message translates to:
  /// **'Write your first message. Our team answers here.'**
  String get supportChatEmpty;

  /// No description provided for @supportNewTicket.
  ///
  /// In en, this message translates to:
  /// **'New ticket'**
  String get supportNewTicket;

  /// No description provided for @supportNewTicketDetail.
  ///
  /// In en, this message translates to:
  /// **'Report a problem and follow its progress.'**
  String get supportNewTicketDetail;

  /// No description provided for @supportEmail.
  ///
  /// In en, this message translates to:
  /// **'Email us'**
  String get supportEmail;

  /// No description provided for @supportMyTickets.
  ///
  /// In en, this message translates to:
  /// **'My tickets'**
  String get supportMyTickets;

  /// No description provided for @supportNoTickets.
  ///
  /// In en, this message translates to:
  /// **'You have no tickets yet.'**
  String get supportNoTickets;

  /// No description provided for @supportQuestions.
  ///
  /// In en, this message translates to:
  /// **'Common questions'**
  String get supportQuestions;

  /// No description provided for @supportAbout.
  ///
  /// In en, this message translates to:
  /// **'What is it about?'**
  String get supportAbout;

  /// No description provided for @supportCategoryChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get supportCategoryChat;

  /// No description provided for @supportCategoryAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get supportCategoryAccount;

  /// No description provided for @supportCategoryBooking.
  ///
  /// In en, this message translates to:
  /// **'Visit or booking'**
  String get supportCategoryBooking;

  /// No description provided for @supportCategoryListing.
  ///
  /// In en, this message translates to:
  /// **'Listing'**
  String get supportCategoryListing;

  /// No description provided for @supportCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get supportCategoryOther;

  /// No description provided for @supportSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get supportSubject;

  /// No description provided for @supportMessage.
  ///
  /// In en, this message translates to:
  /// **'Describe the problem'**
  String get supportMessage;

  /// No description provided for @supportSubmit.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get supportSubmit;

  /// No description provided for @supportFillBoth.
  ///
  /// In en, this message translates to:
  /// **'Add a subject and a message.'**
  String get supportFillBoth;

  /// No description provided for @supportSent.
  ///
  /// In en, this message translates to:
  /// **'Your ticket was sent.'**
  String get supportSent;

  /// No description provided for @supportSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Not sent. Check your connection and try again.'**
  String get supportSendFailed;

  /// No description provided for @supportLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Support could not be loaded.'**
  String get supportLoadFailed;

  /// No description provided for @supportStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get supportStatusOpen;

  /// No description provided for @supportStatusAnswered.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get supportStatusAnswered;

  /// No description provided for @supportStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get supportStatusClosed;

  /// No description provided for @supportAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get supportAll;

  /// No description provided for @supportUnread.
  ///
  /// In en, this message translates to:
  /// **'New answer'**
  String get supportUnread;

  /// No description provided for @supportTeam.
  ///
  /// In en, this message translates to:
  /// **'UniStay support'**
  String get supportTeam;

  /// No description provided for @supportWriteHint.
  ///
  /// In en, this message translates to:
  /// **'Write a message'**
  String get supportWriteHint;

  /// No description provided for @supportReplyHint.
  ///
  /// In en, this message translates to:
  /// **'Write a reply'**
  String get supportReplyHint;

  /// No description provided for @supportClose.
  ///
  /// In en, this message translates to:
  /// **'Close ticket'**
  String get supportClose;

  /// No description provided for @supportReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen'**
  String get supportReopen;

  /// No description provided for @supportClosedNote.
  ///
  /// In en, this message translates to:
  /// **'This ticket is closed. A new message reopens it.'**
  String get supportClosedNote;

  /// No description provided for @supportInboxEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tickets here.'**
  String get supportInboxEmpty;

  /// No description provided for @availableFromLabel.
  ///
  /// In en, this message translates to:
  /// **'Free from (optional)'**
  String get availableFromLabel;

  /// No description provided for @availableFromNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get availableFromNotSet;

  /// No description provided for @moveInLabel.
  ///
  /// In en, this message translates to:
  /// **'Move-in date'**
  String get moveInLabel;

  /// No description provided for @moveInAnyDate.
  ///
  /// In en, this message translates to:
  /// **'Any date'**
  String get moveInAnyDate;

  /// No description provided for @dayClear.
  ///
  /// In en, this message translates to:
  /// **'Clear date'**
  String get dayClear;

  /// No description provided for @detailAvailableFrom.
  ///
  /// In en, this message translates to:
  /// **'Beds free from'**
  String get detailAvailableFrom;

  /// No description provided for @badgeAvailableFrom.
  ///
  /// In en, this message translates to:
  /// **'From {date}'**
  String badgeAvailableFrom(String date);

  /// No description provided for @chipMoveIn.
  ///
  /// In en, this message translates to:
  /// **'Move in {date}'**
  String chipMoveIn(String date);

  /// No description provided for @contactWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get contactWhatsApp;

  /// No description provided for @contactWhatsAppLandlord.
  ///
  /// In en, this message translates to:
  /// **'Message {name} on WhatsApp'**
  String contactWhatsAppLandlord(String name);

  /// No description provided for @contactWhatsAppMessage.
  ///
  /// In en, this message translates to:
  /// **'Hello, I am interested in \"{title}\" on UniStay.'**
  String contactWhatsAppMessage(String title);

  /// No description provided for @contactWhatsAppFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open WhatsApp.'**
  String get contactWhatsAppFailed;

  /// No description provided for @landlordAvailabilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Beds free'**
  String get landlordAvailabilityTitle;

  /// No description provided for @landlordAvailabilityBeds.
  ///
  /// In en, this message translates to:
  /// **'Beds free now'**
  String get landlordAvailabilityBeds;

  /// No description provided for @landlordAvailabilityFrom.
  ///
  /// In en, this message translates to:
  /// **'Free from (optional)'**
  String get landlordAvailabilityFrom;

  /// No description provided for @landlordAvailabilityFromHint.
  ///
  /// In en, this message translates to:
  /// **'Set when no bed is free now but one will be.'**
  String get landlordAvailabilityFromHint;

  /// No description provided for @landlordAvailabilitySave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get landlordAvailabilitySave;

  /// No description provided for @landlordAvailabilityEdit.
  ///
  /// In en, this message translates to:
  /// **'Beds & dates'**
  String get landlordAvailabilityEdit;

  /// No description provided for @landlordAvailabilityMinus.
  ///
  /// In en, this message translates to:
  /// **'One bed fewer'**
  String get landlordAvailabilityMinus;

  /// No description provided for @landlordAvailabilityPlus.
  ///
  /// In en, this message translates to:
  /// **'One bed more'**
  String get landlordAvailabilityPlus;

  /// No description provided for @landlordStudentWhatsAppMessage.
  ///
  /// In en, this message translates to:
  /// **'Hello, about your request for \"{title}\" on UniStay.'**
  String landlordStudentWhatsAppMessage(String title);

  /// No description provided for @rejectReasonTitle.
  ///
  /// In en, this message translates to:
  /// **'Why are you rejecting this?'**
  String get rejectReasonTitle;

  /// No description provided for @rejectReasonFull.
  ///
  /// In en, this message translates to:
  /// **'No bed is free'**
  String get rejectReasonFull;

  /// No description provided for @rejectReasonDate.
  ///
  /// In en, this message translates to:
  /// **'That date does not work'**
  String get rejectReasonDate;

  /// No description provided for @rejectReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Another reason'**
  String get rejectReasonOther;

  /// No description provided for @rejectNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Message to the student (optional)'**
  String get rejectNoteLabel;

  /// No description provided for @rejectReasonShown.
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String rejectReasonShown(String reason);

  /// No description provided for @rejectFromLandlord.
  ///
  /// In en, this message translates to:
  /// **'From the landlord'**
  String get rejectFromLandlord;

  /// No description provided for @agendaTitle.
  ///
  /// In en, this message translates to:
  /// **'Today and the next 7 days'**
  String get agendaTitle;

  /// No description provided for @agendaEmpty.
  ///
  /// In en, this message translates to:
  /// **'No visits or move-ins coming up in the next 7 days.'**
  String get agendaEmpty;

  /// No description provided for @agendaTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get agendaTomorrow;

  /// No description provided for @agendaWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your answer: {count}'**
  String agendaWaiting(String count);

  /// No description provided for @agendaReview.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get agendaReview;

  /// No description provided for @agendaMore.
  ///
  /// In en, this message translates to:
  /// **'See {count} more'**
  String agendaMore(String count);

  /// No description provided for @agendaItem.
  ///
  /// In en, this message translates to:
  /// **'{who} · {what}'**
  String agendaItem(String who, String what);

  /// No description provided for @agendaMoveIn.
  ///
  /// In en, this message translates to:
  /// **'Move-in'**
  String get agendaMoveIn;

  /// No description provided for @agendaVisit.
  ///
  /// In en, this message translates to:
  /// **'Visit'**
  String get agendaVisit;

  /// No description provided for @landlordPause.
  ///
  /// In en, this message translates to:
  /// **'Pause listing'**
  String get landlordPause;

  /// No description provided for @landlordResume.
  ///
  /// In en, this message translates to:
  /// **'Resume listing'**
  String get landlordResume;

  /// No description provided for @landlordPauseTitle.
  ///
  /// In en, this message translates to:
  /// **'Pause this listing?'**
  String get landlordPauseTitle;

  /// No description provided for @landlordPauseMessage.
  ///
  /// In en, this message translates to:
  /// **'Students will not see \"{title}\" or send new requests while it is paused. Requests already made go on, and you can resume at any time.'**
  String landlordPauseMessage(String title);

  /// No description provided for @landlordPausedBadge.
  ///
  /// In en, this message translates to:
  /// **'Paused: hidden from students'**
  String get landlordPausedBadge;

  /// No description provided for @landlordPausedToast.
  ///
  /// In en, this message translates to:
  /// **'Listing paused'**
  String get landlordPausedToast;

  /// No description provided for @landlordResumedToast.
  ///
  /// In en, this message translates to:
  /// **'Listing is live again'**
  String get landlordResumedToast;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
