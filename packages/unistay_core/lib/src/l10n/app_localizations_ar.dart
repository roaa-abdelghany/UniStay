// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get welcomeTagline => 'ابحث عن سكنك الطلابي القادم.';

  @override
  String get welcomeGetStarted => 'ابدأ الآن';

  @override
  String get welcomeHaveAccount => 'لدي حساب بالفعل';

  @override
  String get roleStudent => 'طالب';

  @override
  String get roleLandlord => 'مالك عقار';

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navSearch => 'بحث';

  @override
  String get navSaved => 'المحفوظات';

  @override
  String get navRoom => 'غرفتي';

  @override
  String get roomTitle => 'غرفتي';

  @override
  String get roomPicture =>
      'منزلك من الأعلى وفيه زملاء السكن. اضغط على الأرضية لتمشي إليها، أو على الثلاجة أو لوحة المهام لفتحها.';

  @override
  String get roomStatusHeading => 'ماذا تفعل الآن؟';

  @override
  String get roomStatusHome => 'في المنزل';

  @override
  String get roomStatusStudying => 'أذاكر';

  @override
  String get roomStatusSleeping => 'نائم';

  @override
  String get roomStatusCooking => 'أطبخ';

  @override
  String get roomStatusCleaning => 'أنظّف';

  @override
  String get roomStatusAway => 'بالخارج';

  @override
  String get roomStatusFailed => 'لم تُحفظ حالتك. حاول مرة أخرى.';

  @override
  String get roomRoommates => 'زملاء السكن';

  @override
  String roomYou(String name) {
    return '$name (أنت)';
  }

  @override
  String get roomAlone => 'لم ينضم زملاء سكن إلى هذا المنزل بعد.';

  @override
  String get fridgeTitle => 'الثلاجة المشتركة';

  @override
  String fridgeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صنف',
      many: '$count صنفًا',
      few: '$count أصناف',
      two: 'صنفان',
      one: 'صنف واحد',
      zero: 'فارغة',
    );
    return '$_temp0';
  }

  @override
  String get fridgeAddHint => 'ماذا وضعت في الثلاجة؟';

  @override
  String get fridgeForEveryone => 'للجميع';

  @override
  String get fridgeAdd => 'ضعه في الثلاجة';

  @override
  String get fridgeYours => 'أغراضك';

  @override
  String get fridgeTheirs => 'أغراض زملائك';

  @override
  String fridgeFrom(String name) {
    return 'من $name';
  }

  @override
  String get fridgeFromYou => 'منك';

  @override
  String get fridgeYou => 'أنت';

  @override
  String fridgeOwnedBy(String name) {
    return 'يخص $name، استأذن أولًا';
  }

  @override
  String get fridgeShare => 'شاركه مع الجميع';

  @override
  String get fridgeKeep => 'احتفظ به لنفسك';

  @override
  String get fridgeTakeOut => 'أخرجه';

  @override
  String get fridgeUsedUp => 'نفد';

  @override
  String fridgeUsedUpTitle(String item) {
    return 'هل نفد $item؟';
  }

  @override
  String get fridgeUsedUpBody => 'سيُزال من الثلاجة عند الجميع.';

  @override
  String get fridgeEmpty => 'لا يوجد شيء في الثلاجة بعد.';

  @override
  String get fridgeFull => 'لديك 20 صنفًا في الثلاجة. أخرج واحدًا أولًا.';

  @override
  String get fridgeFailed => 'لم تُحدَّث الثلاجة. حاول مرة أخرى.';

  @override
  String get notifFridgeAlarmTitle => 'إنذار الثلاجة!';

  @override
  String notifFridgeAlarmBody(String item, String name) {
    return 'بلاغ من $name: اختفى $item. افتح «غرفتي» لكشف الدخيل.';
  }

  @override
  String get notifFridgeVerdictTitle => 'أُغلقت القضية';

  @override
  String notifFridgeVerdictBody(String item) {
    return 'أُغلقت قضية اختفاء $item. افتح «غرفتي» لمعرفة النتيجة.';
  }

  @override
  String get alarmButton => 'أحدهم أخذ طعامي!';

  @override
  String get alarmButtonHint => 'يُطلق إنذارًا لزملاء السكن';

  @override
  String get alarmAlone => 'يحتاج الإنذار إلى زميل سكن.';

  @override
  String get alarmWhatMissing => 'ما الذي اختفى؟';

  @override
  String get alarmItemHint => 'اكتب اسم الطعام';

  @override
  String get alarmRaise => 'أطلق الإنذار';

  @override
  String get alarmTooSoon => 'أطلقت إنذارًا منذ قليل. حاول مرة أخرى بعد ساعة.';

  @override
  String get alarmFailed => 'لم يتم ذلك. حاول مرة أخرى.';

  @override
  String get alarmShout => 'إنذار!';

  @override
  String alarmSays(String name, String item) {
    return 'بلاغ من $name: اختفى $item';
  }

  @override
  String alarmSaysMine(String item) {
    return 'أبلغت عن اختفاء $item';
  }

  @override
  String get alarmFind => 'اكشف الدخيل';

  @override
  String get alarmLater => 'لاحقًا';

  @override
  String alarmCaseTitle(String item) {
    return 'من أخذ $item؟';
  }

  @override
  String get alarmPickSuspect => 'اختر المشتبه به. يبقى صوتك سريًا.';

  @override
  String get alarmVote => 'صوّت';

  @override
  String get alarmNoIdea => 'لا أعرف';

  @override
  String get alarmConfess => 'أنا من أخذه';

  @override
  String get alarmConfessTitle => 'هل تعترف؟';

  @override
  String alarmConfessBody(String item) {
    return 'سيرى كل المشاركين أنك أخذت $item، وتُغلق القضية.';
  }

  @override
  String get alarmWaiting => 'في انتظار البقية';

  @override
  String alarmAnswered(int done, int all) {
    return 'أجاب $done من $all';
  }

  @override
  String get alarmCallOff => 'وجدته، ألغِ الإنذار';

  @override
  String get alarmImposter => 'الدخيل';

  @override
  String alarmConfessed(String name) {
    return 'اعترف $name بأخذه';
  }

  @override
  String get alarmYouConfessed => 'اعترفت بأخذه';

  @override
  String alarmSuspect(String name) {
    return 'يشتبه السكن في $name';
  }

  @override
  String get alarmSuspectYou => 'يشتبه السكن فيك';

  @override
  String alarmVotes(int count, int all) {
    return '$count من $all أصوات';
  }

  @override
  String get alarmGuess => 'التصويت تخمين وليس دليلًا.';

  @override
  String get alarmUnsolved => 'لم يُكشف الدخيل';

  @override
  String get alarmUnsolvedBody => 'لم تتفق الأصوات على أحد.';

  @override
  String get alarmSeeResult => 'شاهد النتيجة';

  @override
  String get alarmSomeone => 'أحد زملاء السكن';

  @override
  String get tasksTitle => 'لوحة المهام';

  @override
  String tasksSummary(int open, int check) {
    return 'متاح: $open · للتحقق: $check';
  }

  @override
  String tasksPoints(int points) {
    return '$points نقطة';
  }

  @override
  String get tasksNew => 'علّق مهمة جديدة';

  @override
  String get tasksNameHint => 'ما المطلوب عمله؟';

  @override
  String get tasksEasy => 'خفيفة';

  @override
  String get tasksMedium => 'متوسطة';

  @override
  String get tasksHard => 'ثقيلة';

  @override
  String get tasksPin => 'علّقها';

  @override
  String get tasksDishes => 'غسل الأطباق';

  @override
  String get tasksTrash => 'إخراج القمامة';

  @override
  String get tasksBathroom => 'تنظيف الحمام';

  @override
  String get tasksFloor => 'كنس الأرضية';

  @override
  String get tasksWater => 'شراء المياه';

  @override
  String get tasksEmpty => 'اللوحة فارغة. علّق أول مهمة.';

  @override
  String get tasksTake => 'سأقوم بها';

  @override
  String get tasksDone => 'أنجزتها';

  @override
  String get tasksDrop => 'تراجع عنها';

  @override
  String get tasksRemove => 'أزلها';

  @override
  String get tasksYes => 'نعم، أُنجزت';

  @override
  String get tasksNo => 'لا، لم تُنجز بعد';

  @override
  String get tasksYours => 'مهمتك';

  @override
  String tasksTakenBy(String name) {
    return 'يقوم بها $name';
  }

  @override
  String tasksCheck(String name) {
    return 'هل أنجزها $name؟';
  }

  @override
  String get tasksChecking => 'زملاؤك يتحققون';

  @override
  String get tasksVoted => 'أجبت. في انتظار البقية.';

  @override
  String tasksCount(int yes, int need) {
    return 'الموافقات: $yes من $need';
  }

  @override
  String get tasksRefused => 'لم تُقبل بعد. أكملها ثم حاول مرة أخرى.';

  @override
  String get tasksLately => 'أُنجز مؤخرًا';

  @override
  String tasksDoneBy(String task, String name, int points) {
    return '$task: $name، $points نقطة';
  }

  @override
  String get tasksLimit => 'يكسب الشخص 40 نقطة في اليوم على الأكثر.';

  @override
  String get tasksFailed => 'لم تُحدَّث اللوحة. حاول مرة أخرى.';

  @override
  String get notifChoreCheckTitle => 'تحقق من مهمة';

  @override
  String notifChoreCheckBody(String task) {
    return 'عُلِّمت مهمة «$task» كمنجزة. افتح «غرفتي» لتؤكد ذلك أو ترفضه.';
  }

  @override
  String get notifChoreDoneTitle => 'تأكدت المهمة';

  @override
  String notifChoreDoneBody(String task, String points) {
    return 'أكد زملاؤك إنجاز «$task». النقاط المكتسبة: $points.';
  }

  @override
  String get notifChoreRefusedTitle => 'لم تُقبل المهمة';

  @override
  String notifChoreRefusedBody(String task) {
    return 'لم يقبل زملاؤك «$task» بعد. ما زالت مهمتك.';
  }

  @override
  String get navMessages => 'الرسائل';

  @override
  String get navProfile => 'حسابي';

  @override
  String get navDashboard => 'لوحة التحكم';

  @override
  String get navMyProperties => 'عقاراتي';

  @override
  String get navRequests => 'الطلبات';

  @override
  String get searchPlaceholder => 'ابحث بالمنطقة أو اسم السكن أو الجامعة...';

  @override
  String get filtersTitle => 'تصفية';

  @override
  String get homeFeatured => 'عقارات مميزة';

  @override
  String get homeNearest => 'الأقرب للجامعة';

  @override
  String get homeAiRecommended => 'التوصيات الذكية';

  @override
  String get homeAiSubtitle => 'تتعلّم مما تشاهده وتحفظه وتبحث عنه';

  @override
  String get commonSeeAll => 'عرض الكل';

  @override
  String get availabilityAvailable => 'متاح';

  @override
  String get availabilityFewLeft => 'أماكن محدودة';

  @override
  String get availabilityFullyBooked => 'محجوز بالكامل';

  @override
  String get commonPerMonth => '/ شهر';

  @override
  String get propertyBookVisit => 'حجز / زيارة';

  @override
  String get propertyMessage => 'مراسلة';

  @override
  String get propertyAbout => 'عن العقار';

  @override
  String get reviewWrite => 'أضف تقييماً';

  @override
  String get savedTitle => 'العقارات المحفوظة';

  @override
  String get commonReviews => 'التقييمات';

  @override
  String get commonCompare => 'مقارنة';

  @override
  String get messagesTitle => 'الرسائل';

  @override
  String get profileEdit => 'تعديل الملف الشخصي';

  @override
  String get profileMyBookings => 'حجوزاتي وزياراتي';

  @override
  String get profileRecentlyViewed => 'تمت مشاهدتها مؤخراً';

  @override
  String get notificationsTitle => 'الإشعارات';

  @override
  String get profileLanguage => 'اللغة (English)';

  @override
  String get profileDarkMode => 'الوضع الليلي';

  @override
  String get profileHelpSupport => 'مركز المساعدة والدعم';

  @override
  String get profileTermsPrivacy => 'الشروط وسياسة الخصوصية';

  @override
  String get profileLogout => 'تسجيل الخروج';

  @override
  String get profileDeleteAccount => 'حذف الحساب';

  @override
  String get landlordAddProperty => 'إضافة عقار جديد';

  @override
  String get filtersShowResults => 'عرض النتائج';

  @override
  String get commonReset => 'إعادة ضبط';

  @override
  String get searchNoResults => 'لا توجد عقارات مطابقة لبحثك.';

  @override
  String get shellLoading => 'جارٍ تحميل UniStay...';

  @override
  String get languageToggleArabic => 'العربية';

  @override
  String get languageToggleEnglish => 'English';

  @override
  String get themeToggleLight => 'فاتح';

  @override
  String get themeToggleDark => 'داكن';

  @override
  String get commonSend => 'إرسال';

  @override
  String get commonClearSearch => 'مسح البحث';

  @override
  String get commonNew => 'جديد';

  @override
  String get commonAny => 'الكل';

  @override
  String get commonOn => 'تشغيل';

  @override
  String get commonOff => 'إيقاف';

  @override
  String get timeAm => 'ص';

  @override
  String get timePm => 'م';

  @override
  String get propertyTypeApartment => 'شقة';

  @override
  String get propertyTypePrivateRoom => 'غرفة خاصة';

  @override
  String get propertyTypeSharedRoom => 'غرفة مشتركة';

  @override
  String get propertyTypeBed => 'سرير';

  @override
  String get genderMale => 'ذكر';

  @override
  String get genderFemale => 'أنثى';

  @override
  String get furnishedFurnished => 'مفروشة';

  @override
  String get furnishedUnfurnished => 'غير مفروشة';

  @override
  String get bookingStatusPending => 'قيد الانتظار';

  @override
  String get bookingStatusAccepted => 'مقبول';

  @override
  String get bookingStatusRejected => 'مرفوض';

  @override
  String get bookingStatusCancelled => 'ملغى';

  @override
  String get bookingStatusExpired => 'منتهي الصلاحية';

  @override
  String get sortRecommended => 'ترتيب: الموصى به';

  @override
  String get sortPriceAsc => 'السعر: من الأقل للأعلى';

  @override
  String get sortPriceDesc => 'السعر: من الأعلى للأقل';

  @override
  String get sortDistance => 'المسافة: الأقرب';

  @override
  String get sortRating => 'التقييم: الأعلى';

  @override
  String get sortNewest => 'الأحدث أولاً';

  @override
  String get amenityWifi => 'واي فاي';

  @override
  String get amenityAirConditioning => 'تكييف';

  @override
  String get amenityWashingMachine => 'غسالة';

  @override
  String get amenityPrivateBathroom => 'حمام خاص';

  @override
  String get amenityConstantElectricity => 'كهرباء مستمرة';

  @override
  String get amenitySecurity => 'أمن';

  @override
  String get amenityParking => 'موقف سيارات';

  @override
  String get amenityFurnished => 'مفروشة';

  @override
  String get amenityShortAc => 'تكييف';

  @override
  String get amenityShortWasher => 'غسالة';

  @override
  String get amenityShortPrivateBath => 'حمام خاص';

  @override
  String get amenityShortPower => 'كهرباء 24/7';

  @override
  String get universityAll => 'كل الجامعات';

  @override
  String get universityCairo => 'جامعة القاهرة، الجيزة';

  @override
  String get universityOctober6 => 'جامعة 6 أكتوبر';

  @override
  String get universityMsa => 'جامعة MSA، أكتوبر';

  @override
  String get universityAinShams => 'جامعة عين شمس';

  @override
  String get timeSlotMoveIn => 'تاريخ الانتقال';

  @override
  String get stayDurationSemester => 'فصل دراسي واحد (4 أشهر)';

  @override
  String get stayDurationAcademicYear => 'عام دراسي (9 أشهر)';

  @override
  String get stayDurationFullYear => 'سنة كاملة (12 شهراً)';

  @override
  String get reportReasonMisleading => 'صور أو تفاصيل مضللة';

  @override
  String get reportReasonFakeListing => 'إعلان وهمي أو احتيالي';

  @override
  String get reportReasonUnresponsive => 'مالك لا يرد أو غير مهذب';

  @override
  String get reportReasonIncorrectPrice => 'سعر أو توفر غير صحيح';

  @override
  String get reviewCategorySecurity => 'الأمن';

  @override
  String get reviewCategoryCleanliness => 'النظافة';

  @override
  String get reviewCategoryElectricity => 'الكهرباء';

  @override
  String get reviewCategoryWater => 'المياه';

  @override
  String get reviewCategoryLandlord => 'المالك';

  @override
  String get reviewCategoryValue => 'القيمة';

  @override
  String get failureNotSignedIn => 'لم تقم بتسجيل الدخول.';

  @override
  String get failureNameRequired => 'يرجى إدخال اسمك.';

  @override
  String get failureGoogleCancelled => 'تم إلغاء تسجيل الدخول بحساب Google.';

  @override
  String get failureReauthRequired =>
      'لأسباب أمنية، يرجى تسجيل الخروج ثم الدخول مرة أخرى وإعادة المحاولة.';

  @override
  String get failureStudentAccountOnly =>
      'هذا الحساب مسجل كطالب. يرجى استخدام تطبيق UniStay للطلاب.';

  @override
  String get failureLandlordAccountOnly =>
      'هذا الحساب مسجل كمالك عقار. يرجى استخدام تطبيق UniStay للملاك.';

  @override
  String get failureInvalidEmail => 'يرجى إدخال بريد إلكتروني صالح.';

  @override
  String get failureUserDisabled => 'تم تعطيل هذا الحساب.';

  @override
  String get failureInvalidCredential =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get failureEmailInUse =>
      'يوجد حساب بهذا البريد الإلكتروني بالفعل. جرّب تسجيل الدخول.';

  @override
  String get failureWeakPassword =>
      'يجب أن تتكون كلمة المرور من 6 أحرف على الأقل.';

  @override
  String get failureNetworkFailed =>
      'لا يوجد اتصال بالإنترنت. يرجى المحاولة مرة أخرى.';

  @override
  String get failureSignUpDisabled =>
      'التسجيل غير مفعّل لهذا التطبيق بعد. في وحدة تحكم Firebase، افتح Authentication ثم فعّل مزودي Email/Password وGoogle.';

  @override
  String get failureTooManyAttempts =>
      'محاولات كثيرة. يرجى الانتظار قليلاً ثم المحاولة مرة أخرى.';

  @override
  String get failureAuthFailed => 'فشل تسجيل الدخول. يرجى المحاولة مرة أخرى.';

  @override
  String get failureSomethingWrong => 'حدث خطأ ما. يرجى المحاولة مرة أخرى.';

  @override
  String get failurePhotoType =>
      'يرجى اختيار صورة بصيغة JPG أو PNG أو WebP أو GIF.';

  @override
  String get failurePhotoTooLarge => 'يجب ألا يتجاوز حجم الصورة 8 ميغابايت.';

  @override
  String get failureVideoType => 'يرجى اختيار فيديو بصيغة MP4 أو MOV أو WebM.';

  @override
  String get failureVideoTooLarge => 'يجب ألا يتجاوز حجم الفيديو 50 ميغابايت.';

  @override
  String get failureUploadFailed => 'فشل الرفع. حاول مرة أخرى.';

  @override
  String get failureAlreadyReviewed => 'لقد قيّمت هذا العقار من قبل.';

  @override
  String get failureListingUnavailable => 'لم يعد هذا الإعلان متاحاً.';

  @override
  String get failureListingHidden => 'هذا الإعلان غير متاح حالياً.';

  @override
  String get failureAlreadyReported => 'لقد أبلغت عن هذا الإعلان من قبل.';

  @override
  String get failureReportNotSent =>
      'تعذر إرسال البلاغ. يرجى المحاولة مرة أخرى.';

  @override
  String get failureVerifyEmailFirst => 'يرجى تأكيد بريدك الإلكتروني أولاً.';

  @override
  String get failurePastDate => 'يرجى اختيار تاريخ من اليوم فصاعداً.';

  @override
  String get failureFullyBooked => 'هذا العقار محجوز بالكامل.';

  @override
  String get failureOwnListing => 'لا يمكنك حجز إعلانك الخاص.';

  @override
  String get failureActiveRequest => 'لديك طلب نشط لهذا العقار بالفعل.';

  @override
  String get failureCommentRequired => 'يرجى كتابة تعليق قصير.';

  @override
  String get failureReasonRequired => 'يرجى اختيار سبب.';

  @override
  String authWelcomeSignup(String name) {
    return 'مرحباً بك في UniStay يا $name! تحقق من بريدك الوارد لتأكيد بريدك الإلكتروني.';
  }

  @override
  String authWelcomeBack(String name) {
    return 'مرحباً بعودتك يا $name!';
  }

  @override
  String get authResetSent =>
      'إذا كان هناك حساب بهذا البريد، فقد أُرسل رابط لإعادة التعيين.';

  @override
  String get authNameShort => 'يرجى إدخال اسمك الكامل.';

  @override
  String get authSubtitleAny => 'انضم إلى UniStay كطالب أو مالك عقار';

  @override
  String authSubtitleRole(String role) {
    return 'انضم إلى UniStay كـ$role';
  }

  @override
  String get authSignInSubtitle => 'سجّل الدخول للمتابعة إلى UniStay';

  @override
  String authRoleAccount(String role) {
    return 'حساب $role';
  }

  @override
  String get authCreateAccount => 'إنشاء حساب';

  @override
  String get authWelcomeBackTitle => 'مرحباً بعودتك';

  @override
  String get authFullName => 'الاسم الكامل';

  @override
  String get authNameHintStudent => 'سيون دانيال';

  @override
  String get authNameHintLandlord => 'م. كريم منصور';

  @override
  String get authEmailAddress => 'البريد الإلكتروني';

  @override
  String get authEmailHint => 'name@university.edu';

  @override
  String get authEmailHintLandlord => 'name@example.com';

  @override
  String get authUniversity => 'الجامعة';

  @override
  String get authPassword => 'كلمة المرور';

  @override
  String get authConfirmPassword => 'تأكيد كلمة المرور';

  @override
  String get authPasswordMismatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get authAgreePrefix => 'أوافق على';

  @override
  String get authTermsRequired =>
      'يرجى الموافقة على الشروط وسياسة الخصوصية لإنشاء حساب.';

  @override
  String get authShowPassword => 'إظهار';

  @override
  String get authHidePassword => 'إخفاء';

  @override
  String get authForgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get authSignIn => 'تسجيل الدخول';

  @override
  String get authOrContinueWith => 'أو تابع باستخدام';

  @override
  String authContinueGoogle(String role) {
    return 'المتابعة باستخدام Google ($role)';
  }

  @override
  String get authContinueGooglePlain => 'المتابعة باستخدام Google';

  @override
  String get authChooseRoleTitle => 'كيف ستستخدم UniStay؟';

  @override
  String get authChooseRoleBody =>
      'اختر نوع حسابك الجديد. لا يمكن تغييره لاحقاً.';

  @override
  String get authChooseRoleStudentHint => 'ابحث عن سكن طلابي وزُره واحجزه';

  @override
  String get authChooseRoleLandlordHint => 'اعرض عقاراتك ورُدّ على الطلبات';

  @override
  String get authNewAccountTitle => 'أنشئ حسابك';

  @override
  String authNewAccountBody(String role) {
    return 'حساب Google هذا جديد على UniStay. سيُنشأ لك حساب جديد من نوع: $role.';
  }

  @override
  String get authHaveAccountQuestion => 'لديك حساب بالفعل؟ ';

  @override
  String get authNoAccountQuestion => 'ليس لديك حساب؟ ';

  @override
  String get authSignUp => 'إنشاء حساب';

  @override
  String get messagesEmptyTitle => 'لا توجد محادثات بعد';

  @override
  String get messagesEmptySubtitle =>
      'اضغط \"مراسلة\" في أي عقار لبدء المحادثة مباشرة.';

  @override
  String get chatViewProperty => 'عرض';

  @override
  String get chatSendFailed => 'لم تُرسل الرسالة. تحقق من اتصالك.';

  @override
  String get chatLoadFailed =>
      'تعذر تحميل هذه المحادثة. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String chatStartPrompt(String property) {
    return 'ابدأ محادثتك حول $property.';
  }

  @override
  String get chatInputHint => 'اكتب رسالة...';

  @override
  String get chatSending => 'جارٍ الإرسال';

  @override
  String get chatSentTick => 'أُرسلت';

  @override
  String get chatReadTick => 'قُرئت';

  @override
  String get chatMessageOptions => 'خيارات الرسالة';

  @override
  String get chatCopy => 'نسخ';

  @override
  String get chatCopied => 'تم نسخ الرسالة';

  @override
  String chatYouPreview(String text) {
    return 'أنت: $text';
  }

  @override
  String get chatMoneyWarning =>
      'انتبه: لا تدفع نقوداً أو عربوناً قبل معاينة السكن والاتفاق على الشروط كتابةً.';

  @override
  String get profileVerifiedStudent => 'طالب موثّق';

  @override
  String get profileVerified => 'موثّق';

  @override
  String get profilePushNotifications => 'الإشعارات الفورية';

  @override
  String get profilePushEnabled => 'تم تفعيل الإشعارات الفورية';

  @override
  String get profilePushMuted => 'تم كتم الإشعارات الفورية';

  @override
  String get profileLoggedOut => 'تم تسجيل الخروج بنجاح';

  @override
  String get profileAccountDeleted => 'تم حذف الحساب';

  @override
  String get profileDeleteConfirm =>
      'هل أنت متأكد أنك تريد حذف حسابك في UniStay نهائياً؟ ستُحذف إعلاناتك وتُلغى حجوزاتك النشطة. لا يمكن التراجع عن ذلك.';

  @override
  String get profileDeleteFailed => 'تعذر حذف حسابك. يرجى المحاولة مرة أخرى.';

  @override
  String get profileNameInvalid =>
      'يرجى إدخال اسمك الكامل (من 2 إلى 80 حرفاً).';

  @override
  String get profileBudgetInvalid =>
      'يجب أن تتراوح الميزانية الشهرية بين 1,000 و25,000 جنيه مصري.';

  @override
  String get profileUpdatedWithPassword =>
      'تم تحديث الملف الشخصي وكلمة المرور!';

  @override
  String get profileUpdated => 'تم تحديث الملف الشخصي بنجاح!';

  @override
  String get profileSaveFailed => 'تعذر حفظ التغييرات. يرجى المحاولة مرة أخرى.';

  @override
  String get profilePhone => 'رقم الهاتف';

  @override
  String get profileUniversity => 'الجامعة المختارة';

  @override
  String get profileBudget =>
      'الميزانية الشهرية (جنيه مصري) — تُستخدم في التوصيات الذكية';

  @override
  String get profileRoommateGender => 'الجنس المفضل لشريك السكن';

  @override
  String get profilePropertyType => 'نوع العقار المفضل';

  @override
  String get profileNewPassword => 'كلمة مرور جديدة (اختياري)';

  @override
  String get profileNewPasswordHint =>
      'اتركها فارغة للإبقاء على كلمة المرور الحالية';

  @override
  String get profileSaveChanges => 'حفظ التغييرات';

  @override
  String get notificationsMarkAllRead => 'تحديد الكل كمقروء';

  @override
  String get notificationsMarkFailed => 'تعذر تحديد الإشعارات كمقروءة.';

  @override
  String get notificationsEmpty => 'لا توجد إشعارات بعد';

  @override
  String get notificationsClearAll => 'مسح الكل';

  @override
  String get notificationsClearTitle => 'مسح كل الإشعارات؟';

  @override
  String get notificationsClearMessage =>
      'سيتم حذف كل إشعاراتك. يمكنك التراجع خلال ثوانٍ قليلة.';

  @override
  String get notificationsDeleted => 'تم حذف الإشعار';

  @override
  String get notificationsCleared => 'تم مسح الإشعارات';

  @override
  String get notificationsDeleteFailed => 'تعذر حذف الإشعارات.';

  @override
  String get notificationsEarlier => 'في وقت سابق';

  @override
  String get commonToday => 'اليوم';

  @override
  String get commonYesterday => 'أمس';

  @override
  String get commonUndo => 'تراجع';

  @override
  String get notifWelcomeTitle => 'مرحباً بك في UniStay';

  @override
  String notifWelcomeBody(String name, String role) {
    return 'أهلاً $name، حسابك جاهز للاستخدام.';
  }

  @override
  String get chatLoadOlder => 'تحميل رسائل أقدم';

  @override
  String chatListingRemovedLabel(String property) {
    return '$property · تمت إزالة العقار';
  }

  @override
  String get chatListingRemovedNote =>
      'تمت إزالة هذا العقار، لذلك لا يمكن إرسال رسائل جديدة هنا.';

  @override
  String get blockAction => 'حظر';

  @override
  String blockConfirmTitle(String name) {
    return 'حظر $name؟';
  }

  @override
  String get blockConfirmBody =>
      'لن يتمكن من إرسال رسائل أو طلبات حجز إليك، وسيُخفى ما أرسله. تُلغى الطلبات المعلقة بينكما أو تُرفض، ولا يعيدها إلغاء الحظر. يمكنك إلغاء الحظر لاحقاً.';

  @override
  String blockedBanner(String name) {
    return 'لقد حظرت $name.';
  }

  @override
  String get unblockAction => 'إلغاء الحظر';

  @override
  String blockedPeople(int count) {
    return 'المحظورون ($count)';
  }

  @override
  String blockedDone(String name) {
    return 'تم حظر $name.';
  }

  @override
  String unblockedDone(String name) {
    return 'تم إلغاء حظر $name.';
  }

  @override
  String get blockFailed => 'تعذر تحديث قائمة الحظر.';

  @override
  String get blockedPeopleTitle => 'المحظورون';

  @override
  String get blockedPeopleEmpty => 'لم تحظر أحداً';

  @override
  String get blockedPeopleLoadFailed => 'تعذر تحميل قائمة الحظر.';

  @override
  String get detailBlockLandlord => 'حظر المالك';

  @override
  String get detailLandlordBlocked => 'لقد حظرت هذا المالك';

  @override
  String get notifUnnamedListing => 'أحد العقارات';

  @override
  String get notifUnnamedStudent => 'طالب';

  @override
  String get notifVisitScheduledTitle => 'تم تحديد الزيارة';

  @override
  String notifVisitScheduledBody(String date, String property) {
    return 'زيارتك لـ$property بتاريخ $date.';
  }

  @override
  String get notifBookingSentTitle => 'تم إرسال طلبك';

  @override
  String notifBookingSentBody(String date, String property) {
    return 'طلبك لـ$property بتاريخ $date قيد المراجعة.';
  }

  @override
  String get notifNewVisitTitle => 'طلب زيارة جديد';

  @override
  String notifNewVisitBody(
      String date, String property, String student, String time) {
    return '$student يطلب زيارة $property بتاريخ $date الساعة $time.';
  }

  @override
  String get notifNewBookingTitle => 'طلب حجز جديد';

  @override
  String notifNewBookingBody(String date, String property, String student) {
    return '$student طلب $property ابتداءً من $date.';
  }

  @override
  String get notifBookingStatusTitle => 'تحديث الحجز';

  @override
  String notifBookingStatusBody(
      String date, String property, String status, String time) {
    return '$property بتاريخ $date الساعة $time: $status.';
  }

  @override
  String get notifBookingInvalidTitle => 'تم إلغاء الحجز';

  @override
  String notifBookingInvalidBody(String property, String reason) {
    return '$property: $reason.';
  }

  @override
  String get notifListingPublishedTitle => 'تم نشر الإعلان';

  @override
  String notifListingPublishedBody(String property) {
    return '$property أصبح متاحاً الآن.';
  }

  @override
  String get notifListingLimitTitle => 'تم بلوغ حد الإعلانات';

  @override
  String notifListingLimitBody(String property) {
    return 'تمت إزالة $property لأنك وصلت إلى الحد الأقصى للإعلانات.';
  }

  @override
  String get notifVerificationExpiredTitle => 'انتهت صلاحية التوثيق';

  @override
  String get notifVerificationExpiredBody =>
      'انتهت صلاحية توثيق حسابك. افتح حسابي ثم التوثيق لإرسال مستندات جديدة.';

  @override
  String get notifReasonPast => 'التاريخ قد مضى';

  @override
  String get notifReasonFull => 'العقار محجوز بالكامل';

  @override
  String get notifReasonDuplicate => 'لديك طلب نشط بالفعل';

  @override
  String get notifReasonSlot => 'موعد الزيارة هذا محجوز بالفعل';

  @override
  String get notifReasonRemoved => 'تمت إزالة العقار';

  @override
  String get notifReasonUnavailable => 'العقار غير متاح حالياً';

  @override
  String get helpTitle => 'مركز المساعدة والأسئلة الشائعة';

  @override
  String get helpFaq1Question => 'كيف أحجز زيارة لشقة؟';

  @override
  String get helpFaq1Answer =>
      'افتح صفحة أي عقار، واضغط \"حجز / زيارة\"، ثم اختر التاريخ والوقت وأرسل الطلب. سيؤكد المالك الحجز مباشرة.';

  @override
  String get helpFaq2Question => 'كيف تعمل التوصيات الذكية؟';

  @override
  String get helpFaq2Answer =>
      'يحلل UniStay ميزانيتك الشهرية وجامعتك المختارة والمسافة وعمليات البحث الأخيرة والمفضلة، ليعرض أفضل الخيارات المناسبة لك في الشاشة الرئيسية. ويتعلّم أيضًا على جهازك مما تفعله مع الإعلانات، ويمكنك إيقاف ذلك أو مسح ما تعلّمه من «لماذا هذه الترشيحات؟».';

  @override
  String get helpFaq3Question => 'كيف أبلغ عن إعلان مضلل؟';

  @override
  String get helpFaq3Answer =>
      'اضغط على أيقونة العلم في أعلى يمين شاشة تفاصيل أي عقار لإبلاغ فريق السلامة لدينا.';

  @override
  String get helpContactSupport => 'تواصل مع الدعم';

  @override
  String helpEmailUs(String email) {
    return 'راسلنا على $email';
  }

  @override
  String get helpMailSubject => 'طلب دعم من UniStay';

  @override
  String get legalTermsTab => 'الشروط والأحكام';

  @override
  String get legalPrivacyTab => 'سياسة الخصوصية';

  @override
  String get legalTerms1 =>
      'يساعد UniStay طلاب الجامعات على العثور على سكن خارج الحرم الجامعي. يعرض المؤجرون الغرف والشقق، وتظهر الإعلانات على الخريطة، ويمكن للطلاب طلب زيارة أو إقامة ومراسلة المؤجر. لا يتولى UniStay المدفوعات ولا يحتفظ بالتأمينات ولا يوقّع عقود الإيجار. يتم أي اتفاق بين الطالب والمؤجر خارج التطبيق، مباشرة بينهما.';

  @override
  String get legalTerms2 =>
      'استخدم UniStay بأمانة. يجب على المؤجرين نشر إعلانات يحق لهم عرضها، مع أسعار وصور وتوافر دقيق. يجب أن تصف التقييمات تجربتك الشخصية. لا تُضايق أحدًا، ولا ترسل رسائل مزعجة أو احتيالية، ولا تنتحل شخصية غيرك، ولا تنشر محتوى غير قانوني أو مسيء. زر العقار واطّلع على شروطه قبل الموافقة على أي شيء خارج التطبيق.';

  @override
  String get legalPrivacy1 =>
      'الحساب: اسمك وبريدك الإلكتروني ودورك (طالب أو مؤجر) وجامعتك. تتولى Firebase Authentication كلمة المرور، ولا يخزنها UniStay. الملف الشخصي: رقم الهاتف والصورة (اختياريان) ولغتك وإعداد الإشعارات. التفضيلات: الإعلانات المحفوظة والمعروضة مؤخرًا وعمليات البحث الأخيرة والميزانية الشهرية.';

  @override
  String get legalPrivacy2 =>
      'الإعلانات التي تنشرها: العنوان والإيجار والوصف والصور وموقعها على الخريطة. النشاط: الحجوزات وطلبات الزيارة والرسائل والتقييمات والبلاغات. يحتفظ البلاغ عن رسالة أو تقييم أو طلب زيارة أو انتقال بنسخة مما أُبلغ عنه (وفي حالة الطلب: ملاحظاته وإعلانه والحسابان المعنيان)، ولا يقرؤها إلا مسؤولو UniStay. وبالنسبة للمؤجرين نقيس المدة التي انتظرها الطلاب للرد على رسالة أو طلب، لحساب وقت الرد المعتاد. ويَعُدّ كل إعلان الطلاب الذين أرسلوا إليه طلبًا، ويسجّل من تم عدّه. الأجهزة: رموز إشعارات الدفع للأجهزة التي تفعّل عليها الإشعارات. على أجهزة أندرويد تُرسل تقارير الأعطال إلى Firebase Crashlytics. يحتفظ التقييم بصيغة مُجزّأة (SHA-256) من بريدك الإلكتروني، حتى لا يتمكن العنوان نفسه من تقييم الإعلان نفسه مرتين. التوثيق: إذا طلبت توثيق حسابك، صور مستنداتك (إثبات القيد أو البطاقة الجامعية، وللمؤجرين بطاقة الرقم القومي وإثبات حق التأجير)، ولا يفتحها إلا مسؤولو UniStay. تُحذف هذه الصور بعد 30 يومًا من قرار المسؤول بشأنها، أما الصور التي لا يتضمنها طلب بانتظار قرار، مثل التي لم تُرسل قط، فتُحذف بعد 30 يومًا من رفعها. وحتى يتمكن المسؤولون من ملاحظة رقم هاتف أو مستند يستخدمه أكثر من حساب، نحتفظ أيضًا ببصمة (تجزئة أحادية الاتجاه) لرقم هاتفك إذا كان لحسابك سجل توثيق، ولكل مستند ترسله. لا تحتوي البصمة على رقم أو صورة. وتبقى بصمات المستندات بعد حذف الصور، إلى أن تحذف حسابك. وينتهي توثيق الطالب في الأول من أكتوبر، ويلزم عندها إرسال مستندات جديدة لتوثيق الحساب من جديد. وتُحذف الإشعارات في صندوق التطبيق بعد 90 يومًا من إرسالها. إذا انتقلت للسكن في مكان عبر UniStay، يرى الطلاب المقيمون في السكن نفسه اسمك الأول والحالة التي تختارها في «غرفتي» وما تضعه في ثلاجتها المشتركة. وإذا أطلق أحدهم إنذار الثلاجة، يرى المشاركون من أطلقه وما اختفى ومن أجاب والنتيجة، ولا تُعرض الأصوات على أحد وتُحذف عند إغلاق القضية. تظهر النتيجة لمدة يوم وتبقى محفوظة حتى الإنذار التالي في السكن. وفي لوحة المهام يرون المهام التي تعلّقها أو تأخذها، وإجاباتك عند التحقق (تُعدّ دون ذكر أصحابها)، ونقاطك ومهامك المنجزة مؤخرًا، إلى أن تزيلها أو تحذف حسابك أو تتغير اللوحة بعد انتقالك. يبقى كل صنف إلى أن يُخرَج أو تحذف حسابك، وبعد انتقالك من السكن لا يعود ظاهرًا ويُحذف عند أول تغيير تالٍ في تلك الثلاجة.';

  @override
  String verifyBanner(String email) {
    return 'يرجى تأكيد بريدك الإلكتروني ($email) لتتمكن من الحجز والمراسلة والتقييم وحفظ الإعلانات.';
  }

  @override
  String get verifyResend => 'إعادة إرسال الرسالة';

  @override
  String get verifyIHaveVerified => 'لقد تحققت';

  @override
  String verifySentTo(String email) {
    return 'تم إرسال رسالة التأكيد إلى $email.';
  }

  @override
  String get verifySendFailed => 'تعذر إرسال الرسالة. يرجى المحاولة مرة أخرى.';

  @override
  String get verifyDone => 'تم تأكيد بريدك الإلكتروني. شكراً لك!';

  @override
  String get verifyNotYet =>
      'لم يتم التأكيد بعد. افتح الرابط في بريدك الإلكتروني أولاً.';

  @override
  String get verifyCheckFailed =>
      'تعذر التحقق من التأكيد. يرجى المحاولة مرة أخرى.';

  @override
  String get commonTryAgain => 'حاول مرة أخرى';

  @override
  String get commonResetFilters => 'إعادة ضبط الفلاتر';

  @override
  String get commonMapView => 'عرض الخريطة';

  @override
  String get commonCancel => 'إلغاء';

  @override
  String get commonBack => 'رجوع';

  @override
  String get commonShare => 'مشاركة';

  @override
  String get commonSave => 'حفظ';

  @override
  String get commonRemoveFromSaved => 'إزالة من المحفوظات';

  @override
  String get commonLoadMore => 'تحميل المزيد';

  @override
  String get commonLoadingDots => 'جارٍ التحميل...';

  @override
  String get commonViewDetails => 'عرض التفاصيل';

  @override
  String get commonGender => 'الجنس';

  @override
  String get commonType => 'النوع';

  @override
  String get commonPerMonthShort => '/شهر';

  @override
  String commonDistanceKm(String km) {
    return '$km كم';
  }

  @override
  String priceMonthly(String price) {
    return '$price / شهر';
  }

  @override
  String priceMonthShort(String price) {
    return '$price / شهر';
  }

  @override
  String get homeLoadFailed => 'تعذر تحميل العقارات.';

  @override
  String get homeNoListings => 'لا توجد عقارات بعد';

  @override
  String get homeNoListingsSubtitle =>
      'ستظهر هنا العقارات التي ينشرها الملاك على UniStay.';

  @override
  String homeMatchScore(int score) {
    return 'تطابق $score%';
  }

  @override
  String get badgeFeatured => 'مميز';

  @override
  String badgeInspected(String date) {
    return 'تمت المعاينة $date';
  }

  @override
  String detailInspectionNote(String note) {
    return 'ملاحظة المعاينة: $note';
  }

  @override
  String get recReasonNew => 'جديد على UniStay';

  @override
  String get recReasonBudget => 'يناسب ميزانيتك الشهرية';

  @override
  String get recReasonMatchesAllFilters => 'يطابق كل فلاترك';

  @override
  String recReasonMatchesSomeFilters(int met, int total) {
    return 'يطابق $met من $total من فلاترك';
  }

  @override
  String recReasonNearUniversity(String university) {
    return 'قريب من $university';
  }

  @override
  String recReasonNearCampus(String km) {
    return 'على بعد $km كم من الجامعة';
  }

  @override
  String get recReasonRecentSearch => 'يطابق بحثك الأخير';

  @override
  String recReasonTopRated(String rating) {
    return 'سكن طلابي عالي التقييم ($rating★)';
  }

  @override
  String get recReasonAvailable => 'سكن طلابي متاح';

  @override
  String get recWhy => 'لماذا هذه الترشيحات؟';

  @override
  String get recWhyIntro => 'نختار هذه الترشيحات بناءً على:';

  @override
  String get recWhyViews => 'العقارات التي شاهدتها';

  @override
  String get recWhySaves => 'العقارات التي حفظتها';

  @override
  String get recWhyRequests => 'طلبات الحجز والزيارة التي أرسلتها';

  @override
  String get recWhySearches => 'عمليات بحثك الأخيرة';

  @override
  String get recWhyBudget => 'ميزانيتك الشهرية';

  @override
  String get recWhyCampus => 'جامعتك';

  @override
  String get recWhyNote =>
      'يؤخذ في الحساب أيضًا نوع السكن والجنس اللذان تفضّلهما، وتقييم كل عقار ومدى الإقبال عليه. وتوضّح نسبة التطابق مدى ملاءمة العقار لك.';

  @override
  String get searchRecent => 'الأخيرة:';

  @override
  String get searchLoadFailed => 'تعذر تحميل النتائج.';

  @override
  String searchFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على $count عقار',
      many: 'تم العثور على $count عقاراً',
      few: 'تم العثور على $count عقارات',
      two: 'تم العثور على عقارين',
      one: 'تم العثور على عقار واحد',
      zero: 'لم يتم العثور على عقارات',
    );
    return '$_temp0';
  }

  @override
  String searchFoundPlus(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على أكثر من $count عقار',
      many: 'تم العثور على أكثر من $count عقاراً',
      few: 'تم العثور على أكثر من $count عقارات',
      two: 'تم العثور على أكثر من عقارين',
      one: 'تم العثور على أكثر من عقار واحد',
    );
    return '$_temp0';
  }

  @override
  String get mapSearchHint => 'ابحث في هذه المنطقة';

  @override
  String get mapListView => 'عرض القائمة';

  @override
  String get mapClosest => 'الأقرب إلى الجامعة';

  @override
  String get mapNoMatches => 'لا توجد عقارات تطابق بحثك.';

  @override
  String get mapNoLocation =>
      'لا يحتوي أي من هذه العقارات على موقع على الخريطة بعد.';

  @override
  String mapCentered(String property) {
    return 'تم التمركز على $property';
  }

  @override
  String mapUnmapped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عقار بلا موقع على الخريطة',
      many: '$count عقاراً بلا موقع على الخريطة',
      few: '$count عقارات بلا موقع على الخريطة',
      two: 'عقاران بلا موقع على الخريطة',
      one: 'عقار واحد بلا موقع على الخريطة',
      zero: 'لا توجد عقارات بلا موقع على الخريطة',
    );
    return '$_temp0';
  }

  @override
  String get filtersRentRange => 'نطاق الإيجار الشهري';

  @override
  String get filtersAnyPrice => 'أي سعر';

  @override
  String filtersUpTo(String price) {
    return 'حتى $price';
  }

  @override
  String get filtersPropertyType => 'نوع الغرفة / العقار';

  @override
  String get filtersFurnishing => 'التأثيث';

  @override
  String get filtersMinRooms => 'أقل عدد من الغرف';

  @override
  String filtersMinRoomsValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count غرفة فأكثر',
      many: '$count غرفة فأكثر',
      few: '$count غرف فأكثر',
      two: 'غرفتان فأكثر',
      one: 'غرفة واحدة فأكثر',
    );
    return '$_temp0';
  }

  @override
  String get filtersMaxDistance => 'أقصى مسافة من الجامعة';

  @override
  String get filtersAnyDistance => 'أي مسافة';

  @override
  String get filtersFacilities => 'المرافق';

  @override
  String get filtersSelectAll => 'اختر كل ما ينطبق';

  @override
  String get detailTitle => 'العقار';

  @override
  String get detailVideo => 'فيديو';

  @override
  String get detailVideoFailed => 'تعذر فتح جولة الفيديو.';

  @override
  String get detailNoPhone => 'لم يضف المالك رقم هاتف بعد.';

  @override
  String get detailPhoneAfterVisit => 'يظهر رقم الهاتف والبريد بعد قبول زيارة';

  @override
  String get contactChat => 'محادثة';

  @override
  String get contactEmail => 'البريد';

  @override
  String get contactCall => 'اتصال';

  @override
  String contactChatLandlord(String name) {
    return 'مراسلة $name';
  }

  @override
  String contactEmailLandlord(String name) {
    return 'إرسال بريد إلى $name';
  }

  @override
  String get contactLocked =>
      'يمكنك المراسلة بالبريد أو الاتصال أو المراسلة على واتساب بعد أن يقبل المؤجر زيارتك أو حجزك.';

  @override
  String get contactNoEmail => 'ليس لدى المؤجر عنوان بريد إلكتروني.';

  @override
  String get contactEmailFailed => 'تعذّر تحميل عنوان البريد. حاول مرة أخرى.';

  @override
  String contactEmailCopied(String email) {
    return 'تم نسخ العنوان: $email';
  }

  @override
  String detailCallNumber(String phone) {
    return 'اتصل بـ $phone';
  }

  @override
  String get detailShareCopied => 'تم نسخ تفاصيل العقار!';

  @override
  String detailShareText(String title, String price, String address) {
    return '$title — $price / شهر، $address. وجدته على UniStay.';
  }

  @override
  String get detailPrevPhoto => 'الصورة السابقة';

  @override
  String get detailNextPhoto => 'الصورة التالية';

  @override
  String get reportTooltip => 'الإبلاغ عن الإعلان';

  @override
  String detailLocationLine(String address, String km, String university) {
    return '$address • $km كم من $university';
  }

  @override
  String get detailAvailableBeds => 'الأسرّة الشاغرة الآن';

  @override
  String detailBedsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سرير',
      many: '$count سريرًا',
      few: '$count أسرّة',
      two: 'سريران',
      one: 'سرير واحد',
      zero: 'لا توجد أسرّة',
    );
    return '$_temp0';
  }

  @override
  String get detailRooms => 'غرف المسكن';

  @override
  String detailRoomsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count غرفة',
      many: '$count غرفة',
      few: '$count غرف',
      two: 'غرفتان',
      one: 'غرفة واحدة',
      zero: 'لا توجد غرف',
    );
    return '$_temp0';
  }

  @override
  String get detailNearby => 'الخدمات القريبة';

  @override
  String get detailRules => 'قواعد العقار';

  @override
  String get detailLocation => 'الموقع على الخريطة';

  @override
  String get detailOpenMap => 'فتح الخريطة الكاملة';

  @override
  String get detailPropertyLandlord => 'مالك العقار';

  @override
  String get detailDeposit => 'التأمين: ';

  @override
  String detailRatingLine(String rating, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تقييم',
      many: '$count تقييماً',
      few: '$count تقييمات',
      two: 'تقييمان',
      one: 'تقييم واحد',
      zero: 'لا توجد تقييمات',
    );
    return '$rating من 5 ($_temp0)';
  }

  @override
  String get detailNewNoReviews => 'جديد · لا توجد تقييمات بعد';

  @override
  String get detailReadFeedback => 'اقرأ آراء الطلاب أو أضف تقييماً';

  @override
  String cardTypeGender(String type, String gender) {
    return '$type • $gender';
  }

  @override
  String get reviewAlreadyReviewed => 'قمت بتقييم هذا العقار';

  @override
  String get reviewNeedsStay => 'يمكنك التقييم بعد زيارة أو إقامة مقبولة';

  @override
  String get reviewsLoadFailed => 'تعذر تحميل التقييمات. يرجى المحاولة لاحقاً.';

  @override
  String get reviewsEmpty =>
      'لا توجد تقييمات بعد. كن أول طالب يقيّم هذا العقار!';

  @override
  String reviewsFromNewest(int count) {
    return 'المتوسطات محسوبة من أحدث التقييمات ($count)';
  }

  @override
  String get listingNoLongerAvailable => 'لم يعد هذا الإعلان متاحاً.';

  @override
  String get listingNotAvailableNow => 'غير متاح حالياً';

  @override
  String get listingNotAvailableNote =>
      'لا يمكن حجزه أو التواصل بشأنه من هنا. تبقى محادثاتك وطلباتك المقبولة.';

  @override
  String get listingHiddenFromStudents => 'مخفي عن الطلاب';

  @override
  String get listingHiddenSuspended => 'لأن حسابك موقوف.';

  @override
  String get listingHiddenRevoked => 'لأن توثيق حسابك أُلغي.';

  @override
  String get listingHiddenExpired => 'لأن صلاحية توثيق حسابك انتهت.';

  @override
  String reviewRateTitle(String property) {
    return 'قيّم $property';
  }

  @override
  String get reviewHint => 'شارك تجربتك عن النظافة والإنترنت والمالك...';

  @override
  String get reviewPublish => 'نشر التقييم';

  @override
  String get reviewCommentRequired => 'يرجى كتابة تعليق قصير.';

  @override
  String get reviewThanks => 'شكراً على تقييمك!';

  @override
  String get reviewPublishFailed => 'تعذر نشر تقييمك.';

  @override
  String reviewStars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نجمة',
      many: '$count نجمة',
      few: '$count نجوم',
      two: 'نجمتان',
      one: 'نجمة واحدة',
    );
    return '$_temp0';
  }

  @override
  String reviewCountText(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تقييم',
      many: '$count تقييماً',
      few: '$count تقييمات',
      two: 'تقييمان',
      one: 'تقييم واحد',
      zero: 'لا توجد تقييمات',
    );
    return '($_temp0)';
  }

  @override
  String get savedEmpty => 'لا توجد عقارات محفوظة بعد';

  @override
  String get savedExplore => 'تصفح السكن';

  @override
  String savedCompareCount(int count) {
    return 'مقارنة ($count)';
  }

  @override
  String get compareLimit => 'يمكنك مقارنة 3 عقارات كحد أقصى.';

  @override
  String get compareSelected => 'محدد';

  @override
  String get compareAdd => '+ مقارنة';

  @override
  String get compareTitle => 'مقارنة العقارات';

  @override
  String get compareFeature => 'الميزة';

  @override
  String get compareRowRent => 'الإيجار الشهري';

  @override
  String get compareRowDeposit => 'التأمين';

  @override
  String get compareRowDistance => 'المسافة';

  @override
  String get compareRowRating => 'التقييم';

  @override
  String get compareRowAmenities => 'المرافق';

  @override
  String compareIncluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مرفق متوفر',
      many: '$count مرفقاً متوفراً',
      few: '$count مرافق متوفرة',
      two: 'مرفقان متوفران',
      one: 'مرفق واحد متوفر',
      zero: 'لا توجد مرافق',
    );
    return '$_temp0';
  }

  @override
  String get compareNeedTwo => 'اختر عقارين محفوظين على الأقل للمقارنة.';

  @override
  String get recentEmpty => 'لم تشاهد أي عقارات مؤخراً بعد';

  @override
  String get recentRemove => 'إزالة من العقارات المشاهدة';

  @override
  String get recentClearAll => 'مسح الكل';

  @override
  String get recentClearTitle => 'مسح العقارات المشاهدة؟';

  @override
  String get recentClearMessage =>
      'سيُحذف سجل المشاهدة، ولن تعتمد عليه التوصيات بعد ذلك.';

  @override
  String get recentLoadFailed => 'تعذر تحميل العقارات المشاهدة مؤخراً.';

  @override
  String get recentUpdateFailed => 'تعذر تحديث السجل. يرجى المحاولة مرة أخرى.';

  @override
  String get homeContinueLooking => 'تابع التصفح';

  @override
  String get favSaved => 'تم الحفظ في المفضلة';

  @override
  String get favRemoved => 'تمت الإزالة من العقارات المحفوظة';

  @override
  String get favFailed => 'تعذر تحديث المفضلة.';

  @override
  String get reportTitle => 'الإبلاغ عن الإعلان أو المالك';

  @override
  String get reportSubmit => 'إرسال البلاغ';

  @override
  String get reportChooseReason => 'يرجى اختيار سبب للبلاغ.';

  @override
  String get reportSubmitted =>
      'تم إرسال البلاغ. شكراً لمساعدتك في الحفاظ على أمان UniStay.';

  @override
  String get reportSubmitFailed => 'تعذر إرسال بلاغك. يرجى المحاولة مرة أخرى.';

  @override
  String get bookingTitle => 'الحجز وجدولة الزيارة';

  @override
  String get bookingVisitScheduled => 'تمت جدولة الزيارة بنجاح!';

  @override
  String get bookingRequestSent => 'تم إرسال طلب الحجز إلى المالك!';

  @override
  String get bookingSendFailed => 'تعذر إرسال طلبك. يرجى المحاولة مرة أخرى.';

  @override
  String get bookingKindVisit => 'جدولة زيارة';

  @override
  String get bookingKindBooking => 'إرسال طلب حجز';

  @override
  String get bookingPreferredDate => 'تاريخ الزيارة المفضل';

  @override
  String get bookingMoveInDate => 'تاريخ الانتقال المتوقع';

  @override
  String get bookingSelectSlot => 'اختر الوقت';

  @override
  String get bookingStayDuration => 'مدة الإقامة (بالأشهر)';

  @override
  String get bookingNotesLabel => 'رسالة للمالك (اختياري)';

  @override
  String get bookingNotesHint => 'اذكر أي استفسارات أو تفضيلات...';

  @override
  String get bookingConfirmVisit => 'تأكيد موعد الزيارة';

  @override
  String get bookingSubmit => 'إرسال طلب الحجز';

  @override
  String get bookingFullyBooked => 'هذا العقار محجوز بالكامل';

  @override
  String get rescheduleNewDate => 'التاريخ الجديد';

  @override
  String get rescheduleNewSlot => 'الوقت الجديد';

  @override
  String get rescheduleSave => 'حفظ الموعد';

  @override
  String get rescheduleTitleVisit => 'إعادة جدولة الزيارة';

  @override
  String get rescheduleTitleBooking => 'إعادة جدولة الحجز';

  @override
  String bookingUpdatedTo(String status) {
    return 'تم التحديث إلى $status';
  }

  @override
  String get bookingUpdateFailed => 'تعذر تحديث هذا الحجز.';

  @override
  String get bookingsUpcoming => 'القادمة';

  @override
  String get bookingsHistory => 'السجل';

  @override
  String get bookingsEmptyUpcoming => 'لا توجد طلبات قادمة';

  @override
  String get bookingsEmptyHistory => 'لا توجد طلبات سابقة';

  @override
  String get requestKindBookings => 'طلبات الحجز';

  @override
  String get requestKindVisits => 'طلبات الزيارة';

  @override
  String requestsWaiting(String count) {
    return 'قيد الانتظار: ‎$count‎';
  }

  @override
  String requestsTotal(String count) {
    return 'الإجمالي: ‎$count‎';
  }

  @override
  String get requestsNeedsAnswer => 'بحاجة إلى رد';

  @override
  String get requestsNoneLoadedYet => 'لا شيء ضمن الطلبات المحمّلة حتى الآن';

  @override
  String get requestsLoadFailed =>
      'تعذر تحميل الطلبات. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get bookingTypeVisit => 'طلب زيارة';

  @override
  String get bookingTypeRequest => 'طلب حجز';

  @override
  String bookingWhen(String date, String time) {
    return '$date • $time';
  }

  @override
  String bookingWhenMonths(String date, String time, int months) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: '$months شهر',
      many: '$months شهراً',
      few: '$months أشهر',
      two: 'شهران',
      one: 'شهر',
    );
    return '$date • $time • $_temp0';
  }

  @override
  String get bookingReschedule => 'إعادة جدولة';

  @override
  String get bookingCancelTitleVisit => 'إلغاء الزيارة';

  @override
  String get bookingCancelTitleBooking => 'إلغاء الحجز';

  @override
  String bookingCancelMessage(String kind, String property, String date) {
    return 'هل تريد إلغاء $kind لـ $property بتاريخ $date؟';
  }

  @override
  String get bookingKindVisitLower => 'الزيارة';

  @override
  String get bookingKindBookingLower => 'الحجز';

  @override
  String get commonDelete => 'حذف';

  @override
  String get commonEdit => 'تعديل';

  @override
  String get commonAdd => 'إضافة';

  @override
  String get commonAccept => 'قبول';

  @override
  String get commonReject => 'رفض';

  @override
  String get commonChat => 'محادثة';

  @override
  String get commonRetry => 'إعادة المحاولة';

  @override
  String get commonSignOut => 'تسجيل الخروج';

  @override
  String get commonRefresh => 'تحديث';

  @override
  String get commonAll => 'الكل';

  @override
  String get landlordDashboardTitle => 'لوحة تحكم المالك';

  @override
  String landlordWelcomeBack(String name) {
    return 'مرحباً بعودتك، $name';
  }

  @override
  String get landlordStatTotalListings => 'إجمالي الإعلانات';

  @override
  String get landlordStatPropertyViews => 'مشاهدات العقارات';

  @override
  String get landlordStatTotalFavorites => 'إجمالي المفضلات';

  @override
  String get landlordStatPendingRequests => 'طلبات قيد الانتظار';

  @override
  String get landlordListingPerformance => 'أداء الإعلانات';

  @override
  String get landlordManageAll => 'إدارة الكل';

  @override
  String get landlordNoListingsHint =>
      'لا توجد إعلانات بعد. أضف عقارك الأول، أو حمّل الإعلانات التجريبية لتجربة UniStay.';

  @override
  String get landlordLoadSampleListings => 'تحميل إعلانات تجريبية';

  @override
  String get landlordSamplesPublished => 'تم نشر الإعلانات التجريبية!';

  @override
  String get landlordSamplesFailed => 'تعذر تحميل الإعلانات التجريبية.';

  @override
  String landlordViewsFavorites(String views, String favorites) {
    return '$views مشاهدة • $favorites ♥';
  }

  @override
  String get landlordPropertyUpdated => 'تم تحديث العقار!';

  @override
  String get landlordUpdateListingFailed => 'تعذر تحديث الإعلان.';

  @override
  String get landlordDeleteListingTitle => 'حذف الإعلان';

  @override
  String landlordDeleteListingMessage(String title) {
    return 'هل تريد حذف \"$title\" نهائياً؟';
  }

  @override
  String get landlordListingDeleted => 'تم حذف الإعلان';

  @override
  String get landlordDeleteListingFailed => 'تعذر حذف الإعلان.';

  @override
  String get landlordDeleteReviewedTitle => 'هذا الإعلان عليه تقييمات';

  @override
  String landlordDeleteReviewedMessage(String title) {
    return 'لا يمكن حذف \"$title\" ما دامت عليه تقييمات. يمكنك تحديده كمكتمل لإيقاف الطلبات الجديدة.';
  }

  @override
  String get landlordDeleteReviewedFull =>
      'لهذا الإعلان تقييمات فلا يمكن حذفه. وهو محدد كمكتمل بالفعل.';

  @override
  String landlordMyPropertiesTitle(String count) {
    return 'عقاراتي ($count)';
  }

  @override
  String get landlordNoPropertiesTitle => 'لا توجد عقارات بعد';

  @override
  String get landlordNoPropertiesSubtitle =>
      'انشر إعلانك الأول لتبدأ في استقبال الطلبات.';

  @override
  String get landlordMarkAvailable => 'تحديد كمتاح';

  @override
  String get landlordMarkFull => 'تحديد كمكتمل';

  @override
  String get landlordMyProperties => 'عقاراتي';

  @override
  String get landlordBookingRequests => 'طلبات الحجز';

  @override
  String get landlordNoRequestsInView => 'لا توجد طلبات في هذا العرض';

  @override
  String get landlordRequestUpdateFailed => 'تعذر تحديث هذا الطلب.';

  @override
  String get landlordRequestsTitle => 'طلبات الحجز والزيارة';

  @override
  String get landlordVisitRequest => 'طلب زيارة';

  @override
  String get landlordBookingRequest => 'طلب حجز';

  @override
  String get landlordStudentPrefix => 'الطالب: ';

  @override
  String get landlordEditProperty => 'تعديل العقار';

  @override
  String get landlordListingGone => 'هذا الإعلان لم يعد موجوداً.';

  @override
  String get landlordFormMissingFields => 'يرجى تعبئة العنوان والموقع.';

  @override
  String get landlordFormRentInvalid =>
      'يجب أن يكون الإيجار الشهري رقماً صحيحاً من 1 إلى 1,000,000.';

  @override
  String get landlordFormDepositInvalid =>
      'يجب أن يكون التأمين رقماً صحيحاً من 0 إلى 1,000,000.';

  @override
  String get landlordFormPlacePin => 'يرجى تحديد موقع الإعلان على الخريطة.';

  @override
  String get landlordFormVideoLink =>
      'يجب أن يبدأ رابط فيديو الجولة بـ http:// أو https://.';

  @override
  String get landlordFormPhotoLink =>
      'يجب أن تبدأ روابط الصور بـ http:// أو https://';

  @override
  String landlordFormPhotoLimit(int count) {
    return 'يمكنك إضافة حتى $count صور.';
  }

  @override
  String landlordFormPhotosAdded(String added, String limit) {
    return 'تمت إضافة $added صور. الحد الأقصى هو $limit.';
  }

  @override
  String get landlordFormPhotosUploaded => 'تم رفع الصور';

  @override
  String get landlordFormPhotoUploadFailed =>
      'فشل رفع الصورة. تحقق من إعداد Firebase Storage.';

  @override
  String get landlordFormSaveFailed =>
      'تعذر حفظ الإعلان. يرجى المحاولة مرة أخرى.';

  @override
  String get landlordNewPropertyPublished => 'تم نشر العقار الجديد!';

  @override
  String get landlordFormTitleHint =>
      'عنوان العقار (مثال: شقة طلاب بإطلالة على النيل)';

  @override
  String get landlordFormAddressHint => 'العنوان الكامل / المنطقة';

  @override
  String get landlordFormRentLabel => 'الإيجار الشهري (جنيه مصري)';

  @override
  String get landlordFormDepositLabel => 'التأمين (جنيه مصري)';

  @override
  String get landlordFormExampleAmount => 'مثال: 3500';

  @override
  String get landlordGenderAny => 'الجنس: الكل';

  @override
  String landlordGenderOnly(String gender) {
    return '$gender فقط';
  }

  @override
  String get landlordFormRooms => 'عدد الغرف';

  @override
  String get landlordFormAvailableBeds => 'الأسرّة المتاحة';

  @override
  String get landlordFormPhotosHint =>
      'الصور (حتى 10). الصورة الأولى هي الغلاف.';

  @override
  String get landlordFormRemovePhoto => 'إزالة الصورة';

  @override
  String get landlordFormUploading => 'جارٍ الرفع...';

  @override
  String get landlordFormUploadPhotos => 'رفع صور';

  @override
  String get landlordFormAddUrl => 'إضافة رابط';

  @override
  String get landlordFormPhotoLinkHint => 'https://... رابط الصورة';

  @override
  String get landlordFormVideoLabel => 'رابط فيديو جولة العقار (اختياري)';

  @override
  String get landlordFormCostsLabel =>
      'التكاليف الإضافية والقواعد (مفصولة بفواصل)';

  @override
  String get landlordFormCostsHint => 'الواي فاي مشمول؛ الكهرباء بالعداد';

  @override
  String get landlordFormRulesHint =>
      'ممنوع التدخين، ساعات الهدوء بعد 11 مساءً';

  @override
  String get landlordFormLocationLabel =>
      'موقع الإعلان (اضغط على الخريطة لتحديد الموقع)';

  @override
  String get landlordFormPlacePinHint =>
      'حدّد الموقع لحساب المسافة من الجامعة.';

  @override
  String landlordFormDistance(String km) {
    return 'المسافة من الجامعة: $km كم';
  }

  @override
  String get landlordFormAmenities => 'المرافق';

  @override
  String get landlordFormDescriptionHint =>
      'صف العقار والبيئة المحيطة والمرافق القريبة...';

  @override
  String get landlordFormSaveChanges => 'حفظ تعديلات العقار';

  @override
  String get landlordFormPublish => 'نشر العقار';

  @override
  String get adminSignInCheckFailed =>
      'تعذر التحقق من حالة تسجيل الدخول. يرجى إعادة تحميل الصفحة.';

  @override
  String get adminAccessCheckFailed => 'تعذر التحقق من صلاحيات المسؤول لديك.';

  @override
  String get adminNotAdministrator => 'هذا الحساب ليس حساب مسؤول.';

  @override
  String get adminVerificationSent => 'تم إرسال بريد التأكيد.';

  @override
  String get adminVerifyTitle => 'أكّد بريدك الإلكتروني لاستخدام لوحة الإدارة.';

  @override
  String get adminSendVerification => 'إرسال بريد التأكيد';

  @override
  String get adminSignOutFailed => 'تعذر تسجيل الخروج. يرجى المحاولة مرة أخرى.';

  @override
  String get adminNavOverview => 'نظرة عامة';

  @override
  String get adminComingSoon => 'قريباً';

  @override
  String get adminNavReports => 'البلاغات';

  @override
  String get adminNavListings => 'الإعلانات';

  @override
  String get adminNavReviews => 'التقييمات';

  @override
  String get adminLoginSubtitle => 'سجّل الدخول بحساب مسؤول.';

  @override
  String get adminSplashTagline => 'لوحة الإدارة';

  @override
  String get adminEmailLabel => 'البريد الإلكتروني';

  @override
  String get adminEnterValidEmail => 'أدخل بريداً إلكترونياً صالحاً.';

  @override
  String get adminEnterPassword => 'أدخل كلمة المرور.';

  @override
  String get adminSignInFailed => 'فشل تسجيل الدخول. يرجى المحاولة مرة أخرى.';

  @override
  String get adminSignIn => 'تسجيل الدخول';

  @override
  String get adminTotalsFailed => 'تعذر تحميل الإجماليات.';

  @override
  String get adminPlatformTotals => 'إجماليات المنصة';

  @override
  String get adminStatUsers => 'المستخدمون';

  @override
  String get adminStatListings => 'الإعلانات';

  @override
  String get adminStatBookings => 'الحجوزات';

  @override
  String get adminStatReviews => 'التقييمات';

  @override
  String get adminStatOpenReports => 'البلاغات المفتوحة';

  @override
  String get adminOpenSupportTickets => 'تذاكر الدعم المفتوحة';

  @override
  String get adminAnsweredSupportTickets => 'تذاكر الدعم التي تم الرد عليها';

  @override
  String get adminDeleteReviewTitle => 'حذف هذا التقييم؟';

  @override
  String adminDeleteReviewMessage(String name) {
    return 'سيُحذف تقييم $name وسيُحدَّث تقييم الإعلان. لا يمكن التراجع عن ذلك.';
  }

  @override
  String get adminReviewDeleted => 'تم حذف التقييم.';

  @override
  String get adminReviewDeleteFailed =>
      'تعذر حذف التقييم. يرجى المحاولة مرة أخرى.';

  @override
  String get adminReviewsLoadFailed => 'تعذر تحميل التقييمات.';

  @override
  String get adminNoReviews => 'لا توجد تقييمات بعد.';

  @override
  String adminListingId(String id) {
    return 'رقم الإعلان: $id';
  }

  @override
  String get adminListingsLoadFailed => 'تعذر تحميل الإعلانات.';

  @override
  String get adminListingFeatured => 'تم تمييز الإعلان.';

  @override
  String get adminListingUnfeatured => 'تم إلغاء تمييز الإعلان.';

  @override
  String get adminListingUpdateFailed =>
      'تعذر تحديث الإعلان. يرجى المحاولة مرة أخرى.';

  @override
  String get adminDeleteListingTitle => 'حذف هذا الإعلان؟';

  @override
  String adminDeleteListingMessage(String title) {
    return 'سيُحذف \"$title\" وصوره. لا يمكن التراجع عن ذلك.';
  }

  @override
  String get adminListingDeleted => 'تم حذف الإعلان.';

  @override
  String get adminListingDeleteFailed =>
      'تعذر حذف الإعلان. يرجى المحاولة مرة أخرى.';

  @override
  String get adminNoListings => 'لا توجد إعلانات بعد.';

  @override
  String adminListingPrice(String address, String price) {
    return '$address · $price/شهر';
  }

  @override
  String adminListingMeta(
      String landlord, String rating, String reviews, String views) {
    return 'المالك: $landlord · تقييم $rating ($reviews تقييم) · $views مشاهدة';
  }

  @override
  String get adminFeature => 'تمييز';

  @override
  String get adminUnfeature => 'إلغاء التمييز';

  @override
  String get adminMarkInspected => 'تسجيل المعاينة';

  @override
  String get adminRemoveInspection => 'إزالة المعاينة';

  @override
  String get adminInspectTitle => 'تسجيل معاينة العقار';

  @override
  String get adminInspectMessage =>
      'يرى كل المستخدمين التاريخ والملاحظة على الإعلان. تُزال العلامة إذا غيّر المالك العنوان أو اسم الإعلان أو الجامعة أو موقع الخريطة.';

  @override
  String get adminInspectionDate => 'تاريخ المعاينة';

  @override
  String get adminInspectionNote => 'ملاحظة قصيرة';

  @override
  String get adminInspectionNoteRequired => 'اكتب ملاحظة قصيرة أولاً.';

  @override
  String get adminRemoveInspectionTitle => 'إزالة علامة المعاينة؟';

  @override
  String adminRemoveInspectionMessage(String title) {
    return 'لن يظهر \"$title\" بعد الآن على أنه تمت معاينته.';
  }

  @override
  String get adminListingInspected => 'تم تسجيل معاينة العقار.';

  @override
  String get adminInspectionRemoved => 'تمت إزالة علامة المعاينة.';

  @override
  String get adminListingChanged =>
      'تغيّر هذا الإعلان بعد تحميله. تحقّق منه مرة أخرى قبل تسجيل المعاينة.';

  @override
  String get adminReportResolved => 'تم حل البلاغ.';

  @override
  String get adminReportResolveFailed =>
      'تعذر حل البلاغ. يرجى المحاولة مرة أخرى.';

  @override
  String get adminListingAlreadyRemoved =>
      'تم حذف هذا الإعلان من قبل. تم حل البلاغ.';

  @override
  String get adminRemoveListingTitle => 'حذف هذا الإعلان؟';

  @override
  String adminRemoveListingMessage(
      String title, String address, String landlord) {
    return '\"$title\"\n$address\nالمالك: $landlord\nسيُحذف الإعلان وصوره ويُحل هذا البلاغ. لا يمكن التراجع عن ذلك.';
  }

  @override
  String adminRemoveListingMessageRetitled(
      String title, String address, String landlord, String reportTitle) {
    return '\"$title\"\n$address\nالمالك: $landlord\nقُدّم البلاغ تحت العنوان \"$reportTitle\". سيُحذف الإعلان وصوره ويُحل هذا البلاغ. لا يمكن التراجع عن ذلك.';
  }

  @override
  String get adminListingRemovedAndResolved => 'تم حذف الإعلان وحل البلاغ.';

  @override
  String get adminRemoveListingFailed =>
      'تعذر حذف الإعلان. يرجى المحاولة مرة أخرى.';

  @override
  String get adminRemoveListingButton => 'حذف الإعلان';

  @override
  String get adminResolve => 'حل';

  @override
  String get adminStatusOpen => 'مفتوح';

  @override
  String get adminStatusResolved => 'تم الحل';

  @override
  String adminReportedOn(String date) {
    return 'تم الإبلاغ في $date';
  }

  @override
  String get adminNoReports => 'لا توجد بلاغات بعد.';

  @override
  String get adminReportsLoadFailed => 'تعذر تحميل البلاغات.';

  @override
  String get deletedUser => 'مستخدم محذوف';

  @override
  String get chatPeerDeleted =>
      'حذف هذا المستخدم حسابه، لذلك لا يمكن إرسال رسائل جديدة إليه.';

  @override
  String get failureNotAccepted =>
      'لم يُرسل. قد لا يقبل هذا الشخص رسائلك، أو أن حسابك مقيّد مؤقتًا.';

  @override
  String get failureReplyNotAccepted =>
      'لم يُرسل. إذا كان هذا الطالب قد راسلك أو أرسل طلبًا للتو، فأعد المحاولة بعد بضع ثوانٍ. وإلا فقد لا يقبل رسائلك، أو أن حسابك مقيّد مؤقتًا.';

  @override
  String get failureMessageAlreadyReported =>
      'تم الإبلاغ عن هذه الرسالة من قبل، أو لا يمكن الإبلاغ عنها الآن.';

  @override
  String get failureReviewAlreadyReported =>
      'تم الإبلاغ عن هذا التقييم من قبل، أو لا يمكن الإبلاغ عنه الآن.';

  @override
  String get landlordCancelRequestTitle => 'هل تريد إلغاء هذا الطلب؟';

  @override
  String get landlordCancelRequestBody =>
      'سيرى الطالب أن الطلب قد أُلغي. لا يمكن التراجع عن هذا.';

  @override
  String get landlordCancelRequestAction => 'إلغاء الطلب';

  @override
  String get landlordRejectRequestTitle => 'هل تريد رفض هذا الطلب؟';

  @override
  String get landlordRejectRequestBody =>
      'سيرى الطالب أن الطلب قد رُفض. لا يمكن التراجع عن هذا.';

  @override
  String get landlordRequestCancelled => 'تم إلغاء الطلب.';

  @override
  String get chatReportMessage => 'الإبلاغ عن الرسالة';

  @override
  String get messageReasonAbusive => 'رسالة مسيئة أو مهينة';

  @override
  String get messageReasonSpam => 'رسائل مزعجة أو احتيال';

  @override
  String get messageReasonHarassment => 'مضايقة أو تهديد';

  @override
  String get messageReportSubmitted =>
      'تم الإبلاغ عن الرسالة. شكرًا لمساعدتك في الحفاظ على أمان UniStay.';

  @override
  String get reviewReport => 'إبلاغ';

  @override
  String get reviewReportTitle => 'الإبلاغ عن التقييم';

  @override
  String get reviewReasonAbusive => 'تقييم مسيء أو مهين';

  @override
  String get reviewReasonFalse => 'تقييم كاذب أو مضلل';

  @override
  String get reviewReportSubmitted =>
      'تم الإبلاغ عن التقييم. شكرًا لمساعدتك في الحفاظ على أمان UniStay.';

  @override
  String get adminMessageReports => 'بلاغات الرسائل';

  @override
  String adminMessageReportMeta(String date, String reason) {
    return 'أُبلغ عنها $date · السبب: $reason';
  }

  @override
  String get adminMessageDelete => 'حذف الرسالة';

  @override
  String get adminMessageDeleteMessage =>
      'ستُحذف الرسالة لدى الطرفين وسيُعلَّم البلاغ كمحلول. لا يمكن التراجع عن هذا.';

  @override
  String get adminMessageDeleted => 'تم حذف الرسالة وحل البلاغ.';

  @override
  String get adminMessageDeleteFailed => 'تعذر حذف الرسالة. حاول مرة أخرى.';

  @override
  String get adminReportDismiss => 'تجاهل';

  @override
  String get adminReportDismissed => 'تم تجاهل البلاغ.';

  @override
  String get adminReportDismissFailed => 'تعذر تجاهل البلاغ. حاول مرة أخرى.';

  @override
  String get adminNoMessageReports => 'لا توجد بلاغات عن رسائل.';

  @override
  String get adminStatusDismissed => 'تم التجاهل';

  @override
  String get adminReviewReports => 'بلاغات التقييمات';

  @override
  String adminReviewReportMeta(String date, String reason) {
    return 'أُبلغ عنه $date · السبب: $reason';
  }

  @override
  String adminReportedBy(String name) {
    return 'المُبلِّغ: $name';
  }

  @override
  String get adminNoReviewReports => 'لا توجد بلاغات عن تقييمات.';

  @override
  String get adminReviewReportDelete => 'حذف التقييم';

  @override
  String get adminReviewReportDeleteMessage =>
      'سيتم حذف التقييم وتحديث متوسط تقييم الإعلان وإغلاق هذا البلاغ. لا يمكن التراجع عن ذلك.';

  @override
  String get adminReviewReportDeleted => 'تم حذف التقييم وحل البلاغ.';

  @override
  String get adminReviewReportGone =>
      'تمت إزالة هذا التقييم أو استبداله من قبل. تم حل البلاغ.';

  @override
  String get adminReviewAlreadyRemoved =>
      'أُزيل هذا التقييم أو استُبدل من قبل، ولم يُحذف شيء.';

  @override
  String get pushBlocked =>
      'الإشعارات متوقفة لتطبيق UniStay على هذا الجهاز. فعّلها من إعدادات الهاتف، ثم أعد تشغيل هذا الخيار.';

  @override
  String get pushUnavailable => 'الإشعارات الفورية غير متاحة على هذا الجهاز.';

  @override
  String get profilePushVerifyFirst =>
      'تم حفظ الإشعارات الفورية. أكّد بريدك الإلكتروني لبدء تلقيها على هذا الجهاز.';

  @override
  String get mapZoomIn => 'تكبير';

  @override
  String get mapZoomOut => 'تصغير';

  @override
  String get adminListingReports => 'بلاغات الإعلانات';

  @override
  String get legalTermsHeading1 => 'ما هو UniStay';

  @override
  String get legalTermsHeading2 => 'الاستخدام المقبول';

  @override
  String get legalTermsHeading3 => 'البلاغات والإشراف والحظر';

  @override
  String get legalTermsHeading4 => 'حذف الحساب';

  @override
  String get legalTermsHeading5 => 'المعلومات في الإعلانات';

  @override
  String get legalTerms3 =>
      'يمكن لأي مستخدم مسجّل الدخول الإبلاغ عن إعلان أو تقييم أو رسالة. يراجع فريقنا البلاغات، وقد يزيل إعلانًا أو رسالة أو تقييمًا، وقد يقيّد حسابًا يخالف هذه الشروط. يمكنك حظر أي شخص: لن يتمكن من مراسلتك أو إرسال طلبات الحجز إليك، وتُغلق الطلبات المعلّقة بينكما.';

  @override
  String get legalTerms4 =>
      'يمكنك حذف حسابك من صفحة الملف الشخصي. تُزال إعلاناتك وتُلغى حجوزاتك النشطة. تُزال أسماؤك وصورتك ورقم هاتفك وملاحظاتك من تقييماتك وحجوزاتك ورسائلك. تبقى التقييمات ونصوصها وسجل الحجوزات والرسائل التي أرسلتها، حتى يحتفظ الطرف الآخر بسجله.';

  @override
  String get legalTerms5 =>
      'تفاصيل الإعلانات يقدمها المؤجرون. يعرضها UniStay كما أُدخلت، ولا يتحقق من كل تفصيلة مقابل العقار.';

  @override
  String get legalPrivacyHeading1 => 'ما الذي نجمعه';

  @override
  String get legalPrivacyHeading2 => 'الإعلانات والنشاط والأجهزة';

  @override
  String get legalPrivacyHeading3 => 'الجهات الخارجية';

  @override
  String get legalPrivacyHeading4 => 'ما يراه الآخرون';

  @override
  String get legalPrivacyHeading5 => 'حذف حسابك';

  @override
  String get legalPrivacyHeading6 => 'خياراتك';

  @override
  String get legalPrivacy3 =>
      'يستخدم UniStay خدمات Google Firebase لتسجيل الدخول وقاعدة البيانات وتخزين الملفات والإشعارات وتقارير الأعطال والتحقق من التطبيق. تُعرض الخرائط بصور OpenStreetMap. تأتي طرق المشي من خدمة توجيه تعتمد على OpenStreetMap، ولا يُرسل إليها سوى موقعي الجامعة والسكن. لتأكيد عنوان بريدك الإلكتروني قد يرسل إليك UniStay رمزًا عبر خدمة Gmail من Google، ولا يُحتفظ إلا بنسخة مشفّرة من الرمز ولمدة قصيرة.تتلقى هذه الخدمات البيانات اللازمة لأداء عملها.';

  @override
  String get legalPrivacy4 =>
      'يرى المستخدمون الآخرون اسمك وصورتك وتفاصيل طلباتك ورسائلك وتقييماتك. يرى المؤجرون الطلبات والرسائل الخاصة بإعلاناتهم. كما يرى المؤجر الذي راسلته أو أرسلت إليه طلبًا جامعتك وتاريخ انضمامك وما إذا كان حسابك موثّقًا. وعندما يرد المؤجر مرات كافية، يظهر وقت الرد المعتاد له للمستخدمين المسجلين. بعد أن يقبل المؤجر زيارة الطالب أو طلب انتقاله، يمكن لهذا الطالب رؤية رقم الهاتف المضاف للإعلان وعنوان البريد الإلكتروني للمؤجر. ما تكتبه للدعم يقرأه مشرفو UniStay ويُحذف مع حسابك.';

  @override
  String get legalPrivacy5 =>
      'يؤدي حذف حسابك إلى إزالة إعلاناتك وإلغاء حجوزاتك النشطة وحذف إشعاراتك وأجهزتك وقائمة المحظورين. تُزال أسماؤك وصورتك ورقم هاتفك وملاحظاتك من تقييماتك وحجوزاتك ورسائلك، وتبقى التقييمات ونصوصها وسجل الحجوزات والرسائل المرسلة. وتبقى البلاغات عن الرسائل والتقييمات والطلبات مع نسختها من النص المُبلّغ عنه، بما فيه ملاحظات الطلب، حتى يتمكن المسؤولون من التصرف فيها. وتُحذف أوقات رد المؤجر، وكذلك ما يسجّل أن إعلانًا قد عدّ طلباتك (ويبقى العدد نفسه). ويُحذف سجل توثيقك ومستنداته وبصمات رقم هاتفك ومستنداتك.';

  @override
  String get actionTitle => 'حساب UniStay';

  @override
  String get actionInvalidCode =>
      'انتهت صلاحية هذا الرابط أو سبق استخدامه. افتح تطبيق UniStay واطلب رسالة بريد إلكتروني جديدة.';

  @override
  String get actionFailed => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get actionVerifyTitle => 'تأكيد بريدك الإلكتروني';

  @override
  String actionAccountFor(String email) {
    return 'الحساب: $email';
  }

  @override
  String get actionVerifyExplain =>
      'يجب أن يؤكد هذا الحساب صاحبه الذي أنشأه فقط. أدخل كلمة مروره للتأكيد.';

  @override
  String get actionPasswordLabel => 'كلمة المرور';

  @override
  String get actionVerifyButton => 'تأكيد البريد الإلكتروني';

  @override
  String get actionWrongPassword =>
      'كلمة المرور غير صحيحة. لم يتم تأكيد البريد الإلكتروني.';

  @override
  String get actionNotYourAccount =>
      'إذا لم تكن قد أنشأت هذا الحساب، فلا تؤكده. استخدم «نسيت كلمة المرور» للاستيلاء عليه واستعادته.';

  @override
  String get actionSendReset => 'إرسال بريد إعادة تعيين كلمة المرور';

  @override
  String actionResetSentTo(String email) {
    return 'تم إرسال بريد إعادة تعيين كلمة المرور إلى $email.';
  }

  @override
  String get actionVerifiedBody =>
      'تم التحقق من بريدك الإلكتروني. ارجع إلى UniStay للمتابعة.';

  @override
  String get actionResetTitle => 'اختر كلمة مرور جديدة';

  @override
  String get actionNewPassword => 'كلمة المرور الجديدة';

  @override
  String get actionConfirmPassword => 'تأكيد كلمة المرور الجديدة';

  @override
  String get actionSetPassword => 'تعيين كلمة المرور الجديدة';

  @override
  String get actionPasswordMismatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get actionResetDone =>
      'تم تغيير كلمة المرور. سجّل الدخول بكلمة المرور الجديدة.';

  @override
  String get actionRecoverTitle => 'استعادة بريدك الإلكتروني';

  @override
  String actionRecoverBody(String email) {
    return 'سيُعاد بريد حسابك الإلكتروني إلى $email. إذا لم تكن قد أجريت هذا التغيير، فاستعد بريدك الإلكتروني.';
  }

  @override
  String get actionRestoreButton => 'استعادة البريد الإلكتروني';

  @override
  String get actionRestoredBody =>
      'تمت استعادة بريدك الإلكتروني. سجّل الدخول به من الآن فصاعداً.';

  @override
  String actionRestoredHint(String email) {
    return 'قد يعرف شخص آخر كلمة مرور هذا الحساب. أرسل بريد إعادة تعيين كلمة المرور إلى $email لتغييرها.';
  }

  @override
  String get actionUnsupported => 'هذا الرابط غير مدعوم. لم يتم تغيير أي شيء.';

  @override
  String actionSignedInAs(String email) {
    return 'أنت مسجّل الدخول الآن في هذا المتصفح باسم $email.';
  }

  @override
  String get actionOtherMethodsTitle =>
      'لهذا الحساب طرق تسجيل دخول أخرى أيضاً:';

  @override
  String get actionOtherMethodsHint => 'إذا لم تكن قد أضفتها، فأزلها.';

  @override
  String get actionRemoveOtherMethods => 'إزالة طرق تسجيل الدخول الأخرى';

  @override
  String get actionOtherMethodsRemoved => 'تمت إزالة طرق تسجيل الدخول الأخرى.';

  @override
  String get actionBackToApp => 'العودة إلى UniStay';

  @override
  String get firebaseSetupTitle => 'Firebase غير مُعدّ لهذه المنصة';

  @override
  String firebaseSetupBody(String folder) {
    return 'شغّل الأمر `flutterfire configure` في مجلد $folder، ثم أعد تشغيل التطبيق.';
  }

  @override
  String get legalPrivacy6 =>
      'يمكنك في أي وقت تعديل ملفك الشخصي، وتغيير اللغة وإعدادات الإشعارات، وحظر أشخاص، وحذف حسابك، من شاشة الملف الشخصي.';

  @override
  String get adminNavVerifications => 'التوثيق';

  @override
  String get adminNavUsers => 'المستخدمون';

  @override
  String get adminNavBookings => 'الحجوزات';

  @override
  String get adminNavActivity => 'سجل النشاط';

  @override
  String get adminNavBilling => 'المدفوعات';

  @override
  String get adminToggleTheme => 'تبديل الوضع الداكن';

  @override
  String get adminClose => 'إغلاق';

  @override
  String get adminOverviewSubtitle => 'ما على المنصة وما يحتاج إليك.';

  @override
  String get adminAttention => 'يحتاج إلى متابعة';

  @override
  String get adminAllClear => 'لا يوجد ما ينتظرك.';

  @override
  String get adminPendingVerifications => 'طلبات توثيق معلّقة';

  @override
  String get adminOpenListingReports => 'بلاغات عقارات مفتوحة';

  @override
  String get adminOpenMessageReports => 'بلاغات رسائل مفتوحة';

  @override
  String get adminOpenReviewReports => 'بلاغات تقييمات مفتوحة';

  @override
  String get adminSuspendedAccounts => 'حسابات موقوفة';

  @override
  String get adminChartBookings => 'الطلبات حسب الحالة';

  @override
  String get adminChartAvailability => 'العقارات حسب التوفر';

  @override
  String get adminChartRoles => 'الحسابات حسب الدور';

  @override
  String get adminChartListingModeration => 'حالة مراجعة الإعلانات';

  @override
  String get adminChartUniversities => 'العقارات حسب الجامعة';

  @override
  String get adminHiddenListings => 'إعلانات مخفية';

  @override
  String get adminPausedListings => 'إعلانات متوقفة';

  @override
  String get adminFeaturedListings => 'إعلانات مميزة';

  @override
  String adminFeaturedCount(String count) {
    return 'العقارات المميزة: $count';
  }

  @override
  String get adminBreakdownFailed => 'تعذّر تحميل الرسوم البيانية.';

  @override
  String get adminRecentActivity => 'آخر النشاط';

  @override
  String get adminNoActivity => 'لا توجد إجراءات إدارية بعد.';

  @override
  String get adminActivityLoadFailed => 'تعذّر تحميل سجل النشاط.';

  @override
  String get adminActivitySubtitle => 'الإجراءات المتخذة من لوحة التحكم هذه.';

  @override
  String get adminUsersSubtitle =>
      'ابحث في الحسابات وراجع نشاطها واتخذ إجراءً.';

  @override
  String get adminSearchUsers => 'ابحث بالاسم أو البريد أو الهاتف';

  @override
  String get adminFilterStudents => 'الطلاب';

  @override
  String get adminFilterLandlords => 'الملاك';

  @override
  String get adminFilterAdministrators => 'المسؤولون';

  @override
  String get adminFilterPending => 'بانتظار المراجعة';

  @override
  String get adminFilterSuspended => 'الموقوفون';

  @override
  String get adminUsersLoadFailed => 'تعذّر تحميل الحسابات.';

  @override
  String get adminNoUsers => 'لا توجد حسابات مطابقة.';

  @override
  String get adminSuspended => 'موقوف';

  @override
  String get adminSuspend => 'إيقاف الحساب';

  @override
  String get adminRestore => 'استعادة الحساب';

  @override
  String get adminSuspendTitle => 'إيقاف هذا الحساب؟';

  @override
  String get adminSuspendEffect =>
      'الحساب الموقوف لا يمكنه نشر العقارات أو تعديلها أو الحجز أو التقييم أو المراسلة أو الإبلاغ. تُخفى عقارات المالك عن الطلاب حتى استعادة الحساب. تبقى المحادثات والحجوزات المقبولة وبقية المحتوى.';

  @override
  String get adminUserSuspended => 'تم إيقاف الحساب.';

  @override
  String get adminUserRestored => 'تمت استعادة الحساب.';

  @override
  String get adminActionFailed => 'لم يتم الإجراء. حاول مرة أخرى.';

  @override
  String get adminCannotSuspendSelf => 'لا يمكنك إيقاف حسابك.';

  @override
  String get adminReasonLabel => 'السبب';

  @override
  String get adminReasonRequired => 'اكتب السبب أولاً.';

  @override
  String get adminNoteLabel => 'ملاحظة لصاحب الحساب';

  @override
  String get adminUserPhone => 'الهاتف';

  @override
  String get adminUserUniversity => 'الجامعة';

  @override
  String get adminUserBudget => 'الميزانية الشهرية';

  @override
  String get adminUserLanguage => 'اللغة';

  @override
  String get adminNotProvided => 'غير متوفر';

  @override
  String get adminSectionVerification => 'التوثيق';

  @override
  String get adminSectionListings => 'العقارات';

  @override
  String get adminSectionBookings => 'الطلبات';

  @override
  String get adminSectionReviews => 'التقييمات المكتوبة';

  @override
  String get adminSectionReports => 'بلاغات عن عقاراته';

  @override
  String get adminNothingHere => 'لا يوجد شيء هنا.';

  @override
  String get adminUserActivityFailed => 'تعذّر تحميل نشاط هذا الحساب.';

  @override
  String get adminVerificationNone => 'لم يُقدَّم';

  @override
  String get adminVerificationPending => 'قيد المراجعة';

  @override
  String get adminVerificationApproved => 'موثّق';

  @override
  String get adminVerificationResubmit => 'يلزم إعادة التقديم';

  @override
  String get adminVerificationRejected => 'مرفوض';

  @override
  String get adminVerificationRevoked => 'ملغى';

  @override
  String get adminVerificationExpired => 'منتهي الصلاحية';

  @override
  String get adminApprove => 'موافقة';

  @override
  String get adminAskResubmit => 'طلب إعادة التقديم';

  @override
  String get adminReject => 'رفض';

  @override
  String get adminRevoke => 'إلغاء التوثيق';

  @override
  String get adminDecisionSaved => 'تم حفظ القرار.';

  @override
  String get adminVerificationsSubtitle =>
      'وافق على الحسابات التي طلبت التوثيق أو ارفضها.';

  @override
  String get adminVerificationNotice =>
      'يرسل الطلاب والمؤجرون مستنداتهم من التطبيقين، ولا يفتحها إلا المسؤولون.';

  @override
  String get adminVerificationsLoadFailed => 'تعذّر تحميل طلبات التوثيق.';

  @override
  String get adminNoVerifications => 'لا توجد سجلات بهذه الحالة.';

  @override
  String adminSubmittedOn(String date) {
    return 'قُدِّم في $date';
  }

  @override
  String adminReviewedOn(String date) {
    return 'صدر القرار في $date';
  }

  @override
  String adminApprovalEnds(String date) {
    return 'ينتهي التوثيق في $date';
  }

  @override
  String adminApprovalEnded(String date) {
    return 'انتهى التوثيق في $date';
  }

  @override
  String adminDocuments(String names) {
    return 'المستندات: $names';
  }

  @override
  String get adminNoDocuments => 'لا توجد مستندات مدرجة';

  @override
  String get adminDocumentsDeleted => 'حُذفت المستندات بعد 30 يومًا من القرار.';

  @override
  String get adminSamePhone => 'رقم الهاتف نفسه في حساب آخر';

  @override
  String get adminSameDocument => 'المستند نفسه في حساب آخر';

  @override
  String get adminReuseNotice =>
      'تنبيه لتتحقق منه، ولا يمنع أي شيء. قد يكون له سبب مقبول، كأن يكون الحسابان لقريبين.';

  @override
  String get adminReuseMore => 'تشترك في هذا حسابات أكثر من المذكورة هنا.';

  @override
  String get adminReuseNoProfile => 'لا يوجد ملف شخصي لهذا الحساب';

  @override
  String get adminReuseCheckFailed =>
      'تعذّر التحقق من تكرار رقم الهاتف أو المستند.';

  @override
  String adminNoteShown(String note) {
    return 'ملاحظة: $note';
  }

  @override
  String get adminBookingsSubtitle => 'كل طلبات الحجز والزيارة، الأحدث أولاً.';

  @override
  String get adminBookingsLoadFailed => 'تعذّر تحميل الطلبات.';

  @override
  String get adminNoBookings => 'لا توجد طلبات مطابقة.';

  @override
  String get adminKindVisit => 'زيارة';

  @override
  String get adminKindBooking => 'حجز';

  @override
  String adminBookingParties(String student, String landlord) {
    return 'الطالب: $student · المالك: $landlord';
  }

  @override
  String adminBookingWhen(String date, String time) {
    return '$date · $time';
  }

  @override
  String get adminDeleteBookingTitle => 'حذف هذا الطلب؟';

  @override
  String get adminDeleteBookingMessage =>
      'سيُحذف لدى الطالب والمالك. لا يمكن التراجع عن ذلك.';

  @override
  String get adminBookingDeleted => 'تم حذف الطلب.';

  @override
  String get adminSearchBookings => 'ابحث بالعقار أو الطالب أو المالك';

  @override
  String get adminSearchListings => 'ابحث بالعنوان أو المنطقة أو المالك';

  @override
  String get adminNoListingsMatch => 'لا يوجد عقار مطابق في الصفحات المحمّلة.';

  @override
  String get adminShowDetails => 'التفاصيل';

  @override
  String get adminHideDetails => 'إخفاء التفاصيل';

  @override
  String get adminListingType => 'النوع';

  @override
  String get adminListingAvailability => 'التوفر';

  @override
  String get adminListingDeposit => 'التأمين';

  @override
  String get adminListingPhotosUnavailable =>
      'مراجعة الصور غير متاحة عبر واجهة API حتى الآن.';

  @override
  String get adminSearchReviews => 'ابحث بالطالب أو العقار أو التعليق';

  @override
  String get adminNoReviewsMatch => 'لا يوجد تقييم مطابق.';

  @override
  String get adminViewListing => 'عرض العقار';

  @override
  String get adminListingGone => 'لم يعد هذا العقار موجوداً.';

  @override
  String get adminLogVerificationApproved => 'وافق على التوثيق';

  @override
  String get adminLogVerificationResubmit => 'طلب إعادة التقديم';

  @override
  String get adminLogVerificationRejected => 'رفض التوثيق';

  @override
  String get adminLogVerificationRevoked => 'ألغى التوثيق';

  @override
  String get adminLogUserSuspended => 'أوقف حساباً';

  @override
  String get adminLogUserRestored => 'استعاد حساباً';

  @override
  String get adminLogListingFeatured => 'ميّز عقاراً';

  @override
  String get adminLogListingUnfeatured => 'ألغى تمييز عقار';

  @override
  String get adminLogListingDeleted => 'حذف عقاراً';

  @override
  String get adminLogListingInspected => 'سجّل معاينة عقار';

  @override
  String get adminLogListingInspectionRemoved => 'أزال علامة معاينة';

  @override
  String get adminLogBookingDeleted => 'حذف طلباً';

  @override
  String get adminLogReviewDeleted => 'حذف تقييماً';

  @override
  String get adminLogReportResolved => 'أغلق بلاغاً';

  @override
  String get adminLogMessageDeleted => 'حذف رسالة';

  @override
  String get adminLogMessageReportDismissed => 'تجاهل بلاغ رسالة';

  @override
  String get adminLogReviewReportDismissed => 'تجاهل بلاغ تقييم';

  @override
  String get adminLogUnknown => 'إجراء آخر';

  @override
  String get recReasonSimilarSaved => 'يشبه ما حفظته';

  @override
  String get recReasonSimilarViewed => 'يشبه ما شاهدته';

  @override
  String get recReasonPreferredType => 'النوع الذي تفضله';

  @override
  String get assistantTitle => 'مساعد يونيستاي';

  @override
  String get assistantSubtitle => 'لا تشارك بياناتك الشخصية هنا.';

  @override
  String get assistantGreeting =>
      'أهلاً! اذكر ميزانيتك أو جامعتك أو نوع السكن الذي تريده، أو اسأل عن طريقة استخدام التطبيق.';

  @override
  String get assistantInputHint => 'اسأل عن السكن أو التطبيق';

  @override
  String get assistantSend => 'إرسال';

  @override
  String get assistantOpen => 'اسأل المساعد';

  @override
  String get assistantTyping => 'المساعد يكتب الرد';

  @override
  String assistantDistance(String km) {
    return '$km كم من الجامعة';
  }

  @override
  String get assistantSuggestBudget => 'غرفة أقل من 3000 قرب جامعة القاهرة';

  @override
  String get assistantSuggestGirls => 'شقة بنات فيها واي فاي';

  @override
  String get assistantSuggestVisit => 'ازاي احجز زيارة؟';

  @override
  String get assistantSuggestSafety => 'هل دفع العربون آمن؟';

  @override
  String get failureAssistantBusy => 'رسائل كثيرة. حاول مرة أخرى بعد دقائق.';

  @override
  String get failureAssistantDailyLimit =>
      'وصلت إلى حد رسائل المساعد لهذا اليوم. حاول مرة أخرى غدًا.';

  @override
  String get failureAssistantFailed => 'المساعد غير متاح الآن. حاول مرة أخرى.';

  @override
  String get failureVerificationRequired =>
      'يتطلب هذا توثيقًا معتمدًا. افتح الملف الشخصي ثم التوثيق.';

  @override
  String get failureVerificationDocuments => 'يرجى إضافة المستندات المطلوبة.';

  @override
  String get failureVerificationRefused =>
      'تعذّر إرسال مستنداتك. تحقق من حالة التوثيق وحاول مرة أخرى.';

  @override
  String get documentEnrolment => 'إثبات القيد الجامعي';

  @override
  String get documentStudentId => 'البطاقة الجامعية';

  @override
  String get documentNationalId => 'بطاقة الرقم القومي';

  @override
  String get documentRightToRent => 'إثبات حق التأجير';

  @override
  String get verificationTitle => 'التوثيق';

  @override
  String get verificationBannerStudent =>
      'التوثيق مطلوب للحجز والمراسلة وكتابة التقييمات.';

  @override
  String get verificationBannerLandlord =>
      'التوثيق مطلوب لنشر الإعلانات وإرسال الرسائل.';

  @override
  String get verificationBannerOpen => 'فتح التوثيق';

  @override
  String get verificationStatusNone => 'لم ترسل مستنداتك بعد.';

  @override
  String get verificationStatusPending =>
      'سيراجع أحد المسؤولين مستنداتك، وتظهر النتيجة هنا.';

  @override
  String get verificationStatusApproved => 'حسابك موثّق.';

  @override
  String get verificationStatusResubmit =>
      'مطلوب مستندات جديدة. اقرأ الملاحظة وأرسلها مرة أخرى.';

  @override
  String get verificationStatusRejected =>
      'رُفض طلبك. يمكنك إرسال مستندات جديدة.';

  @override
  String get verificationStatusRevoked =>
      'أُلغي توثيق حسابك. تواصل مع الدعم إذا رأيت أن ذلك خطأ.';

  @override
  String get verificationStatusExpired =>
      'انتهت صلاحية توثيق حسابك. أرسل مستندات جديدة لتوثيقه من جديد.';

  @override
  String get verificationStatusLapsed =>
      'انتهت صلاحية توثيق حسابك. يمكنك إرسال مستندات جديدة خلال يوم.';

  @override
  String verificationValidUntil(String date) {
    return 'ينتهي توثيق حسابك في $date.';
  }

  @override
  String verificationExpiredOn(String date) {
    return 'انتهت صلاحية توثيق حسابك في $date.';
  }

  @override
  String get verificationDocumentsDeleted =>
      'حُذفت مستنداتك بعد 30 يومًا من القرار.';

  @override
  String verificationAdminNote(String note) {
    return 'ملاحظة المسؤول: $note';
  }

  @override
  String get verificationPrivacyTitle => 'من يرى هذه الملفات';

  @override
  String get verificationPrivacyBody =>
      'لا يفتحها إلا مسؤولو UniStay، للتحقق من هويتك، ومن حق المؤجر في تأجير العقار. لا يراها الطلاب ولا المؤجرون، وتُحذف بعد 30 يومًا من قرار المسؤول بشأنها، أو قبل ذلك إذا حذفت حسابك. تتيح بصمة لكل ملف، لا تحتوي على أي صورة، وبصمة لرقم هاتفك للمسؤولين ملاحظة استخدام حساب آخر للملف أو الرقم نفسه. وتبقى بصمات الملفات بعد حذفها، إلى أن تحذف حسابك.';

  @override
  String get verificationAskStudent =>
      'أضف صورة لإثبات القيد الجامعي أو لبطاقتك الجامعية.';

  @override
  String get verificationAskLandlord =>
      'أضف صورًا لبطاقة الرقم القومي ولإثبات حقك في تأجير العقار، مثل عقد الملكية أو عقد إيجار يسمح بالتأجير من الباطن.';

  @override
  String get verificationAddPhoto => 'إضافة صورة';

  @override
  String get verificationRemovePhoto => 'إزالة الصورة';

  @override
  String verificationPhotoCount(int count, int max) {
    return 'الصور: $count من $max. بصيغة JPG أو PNG أو WebP أو GIF، وأقل من 8 ميجابايت لكل صورة.';
  }

  @override
  String get verificationSubmit => 'إرسال للمراجعة';

  @override
  String get verificationSubmitted =>
      'أُرسلت المستندات، وسيراجعها أحد المسؤولين.';

  @override
  String get verificationSubmitFailed =>
      'تعذّر إرسال المستندات. حاول مرة أخرى.';

  @override
  String get verificationPickFailed => 'تعذّر فتح الصورة.';

  @override
  String get verificationLoadFailed => 'تعذّر تحميل حالة التوثيق.';

  @override
  String get adminEnforceTitle => 'اشتراط التوثيق';

  @override
  String get adminEnforceOnBody =>
      'مُفعّل: يتطلب نشر الإعلانات والحجز والمراسلة والتقييم حسابًا معتمدًا.';

  @override
  String get adminEnforceOffBody => 'متوقف: تعمل الحسابات دون موافقة.';

  @override
  String get adminEnforceOnTitle => 'اشتراط التوثيق؟';

  @override
  String get adminEnforceOnWarning =>
      'ستفقد الحسابات غير المعتمدة فورًا القدرة على نشر إعلان أو الحجز أو المراسلة أو التقييم. تبقى الإعلانات والطلبات الحالية.';

  @override
  String get adminEnforceOnConfirm => 'تفعيل الاشتراط';

  @override
  String get adminEnforceOffTitle => 'إيقاف اشتراط التوثيق؟';

  @override
  String get adminEnforceOffWarning =>
      'ستتمكن الحسابات غير المعتمدة من النشر والحجز والمراسلة والتقييم من جديد.';

  @override
  String get adminEnforceOffConfirm => 'إيقاف الاشتراط';

  @override
  String get adminEnforceLoadFailed => 'تعذّر تحميل إعداد التوثيق.';

  @override
  String adminOpenDocument(String name) {
    return 'فتح $name';
  }

  @override
  String get adminDocumentFailed => 'تعذّر فتح المستند.';

  @override
  String get adminDocumentMissing => 'هذا الملف غير موجود.';

  @override
  String get adminLogVerificationEnforced => 'فعّل اشتراط التوثيق';

  @override
  String get adminLogVerificationNotEnforced => 'أوقف اشتراط التوثيق';

  @override
  String get studentProfileTitle => 'ملف الطالب';

  @override
  String get studentProfileOpen => 'عرض ملف الطالب';

  @override
  String get studentProfileVerified => 'حساب موثّق';

  @override
  String get studentProfileMemberSince => 'عضو منذ';

  @override
  String get studentProfilePrivacy => 'هذا كل ما يراه المُلّاك من ملف الطالب.';

  @override
  String get studentProfileUnavailable => 'هذا الملف غير متاح';

  @override
  String get studentProfileUnavailableHint =>
      'يُفتح ملف الطالب بعد أن يرسل إليك رسالة أو طلبًا. قد يستغرق ظهور ملف جديد بضع ثوانٍ.';

  @override
  String get studentProfileLoadFailed =>
      'تعذّر تحميل هذا الملف. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get analyticsTitle => 'التحليلات';

  @override
  String get analyticsViewAll => 'عرض كل التحليلات';

  @override
  String get analyticsOpen => 'عرض التحليلات';

  @override
  String get analyticsAllProperties => 'كل العقارات';

  @override
  String get analyticsLifetimeNote =>
      'المشاهدات ومرات الحفظ إجماليات منذ نشر الإعلان وليست أرقاماً لفترة محددة. تُحتسب مشاهدة كل حساب للإعلان مرة واحدة، ولا يُحتسب الحفظ بعد إزالته.';

  @override
  String get analyticsViews => 'المشاهدات';

  @override
  String get analyticsSaves => 'مرات الحفظ';

  @override
  String get analyticsRequests => 'الطلبات';

  @override
  String get analyticsFunnelTitle => 'من المشاهدات إلى الطلبات المقبولة';

  @override
  String get analyticsRequestsTitle => 'الطلبات حسب النوع والحالة';

  @override
  String get analyticsBookings => 'الحجز';

  @override
  String get analyticsVisits => 'الزيارة';

  @override
  String get analyticsTotal => 'الإجمالي';

  @override
  String get analyticsAcceptanceRate => 'نسبة القبول';

  @override
  String get analyticsCancellationRate => 'نسبة الإلغاء';

  @override
  String get analyticsRatesNote =>
      'نسب من كل الطلبات المستلمة، بحسب حالتها الآن.';

  @override
  String analyticsPercent(int value) {
    return '‎$value%‎';
  }

  @override
  String get analyticsRatingTitle => 'التقييم ودرجات الفئات';

  @override
  String get analyticsRating => 'التقييم';

  @override
  String get analyticsNoReviews => 'لا توجد تقييمات بعد';

  @override
  String get analyticsByProperty => 'حسب العقار';

  @override
  String get analyticsSortBy => 'الترتيب حسب';

  @override
  String analyticsStatusRequests(String status) {
    return 'الطلبات: $status';
  }

  @override
  String analyticsCategoryScore(String category) {
    return 'درجة: $category';
  }

  @override
  String analyticsPropertySummary(
      String views, String saves, String requests, String accepted) {
    return 'المشاهدات: $views • مرات الحفظ: $saves • الطلبات: $requests • المقبولة: $accepted';
  }

  @override
  String get analyticsRequestsFailed =>
      'تعذر تحميل كل الطلبات، لذلك لا تظهر أي أرقام للطلبات.';

  @override
  String get analyticsReviewsFailed =>
      'تعذر تحميل كل التقييمات، لذلك لا تظهر درجات الفئات.';

  @override
  String get analyticsLoadFailed =>
      'تعذر تحميل التحليلات. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get analyticsDailyTitle => 'يومًا بيوم';

  @override
  String get analyticsDailyNote =>
      'تُجمع الأرقام اليومية بدءًا من إطلاق هذه الميزة، ولا يظهر شيء قبل ذلك. تُحسب الأيام بتوقيت القاهرة. تُحتسب أول مشاهدة من الحساب للإعلان، ويُحتسب حفظ الطالب مرة واحدة في اليوم حتى لو أزاله لاحقًا، ويُحتسب الطلب بعد اجتيازه الفحص.';

  @override
  String analyticsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
    );
    return '$_temp0';
  }

  @override
  String get analyticsDailyTotal => 'الإجمالي في هذه الأيام';

  @override
  String get analyticsDailyPeak => 'الأكثر في يوم واحد';

  @override
  String analyticsDayValue(String date, String value) {
    return '$date: $value';
  }

  @override
  String get analyticsDailyEmpty => 'لم يُسجَّل شيء في هذه الأيام.';

  @override
  String get analyticsDailyFailed =>
      'تعذر تحميل كل الأرقام اليومية، لذلك لا يظهر رسم بياني.';

  @override
  String searchRemoveFilter(String name) {
    return 'إزالة التصفية: $name';
  }

  @override
  String searchPriceFrom(String price) {
    return 'من $price';
  }

  @override
  String searchPriceBetween(String min, String max) {
    return 'من $min إلى $max';
  }

  @override
  String get filtersNear => 'بالقرب من';

  @override
  String get filtersNearHint =>
      'العقارات التي ذكر مالكها خدمة قريبة من هذا النوع';

  @override
  String get nearbyTransport => 'مواصلات';

  @override
  String get nearbySupermarket => 'سوبر ماركت';

  @override
  String get nearbyPharmacy => 'صيدلية';

  @override
  String landlordFormNearbyLabel(int max) {
    return 'الخدمات القريبة (حتى $max)';
  }

  @override
  String get landlordFormNearbyAdd => 'إضافة مكان قريب';

  @override
  String get landlordFormNearbyName => 'الاسم، مثل محطة المترو';

  @override
  String get landlordFormNearbyDistance => 'المسافة، مثل 200 م';

  @override
  String get landlordFormNearbyRemove => 'إزالة المكان القريب';

  @override
  String get landlordFormNearbyIncomplete =>
      'أدخل اسمًا ومسافة لكل مكان قريب، أو أزِله.';

  @override
  String get landlordFormNearbyTooLong =>
      'بيانات أحد الأماكن القريبة طويلة جدًا. اختصر الاسم أو المسافة.';

  @override
  String get failureAccountSuspended =>
      'حسابك موقوف، لذلك لا يمكن تنفيذ هذا. افتح حسابي ثم المساعدة والدعم.';

  @override
  String get failureRateLimited =>
      'عمليات كثيرة في وقت قصير. يرجى المحاولة مرة أخرى بعد ساعة.';

  @override
  String get firebaseEmulatorTitle => 'تعذّر تشغيل نسخة الاختبار هذه';

  @override
  String firebaseEmulatorBody(String project) {
    return 'تعمل نسخة المحاكي مع المشروع $project فقط، لكن هذا الجهاز مهيأ لمشروع آخر. شغّلها على الويب، أو كنسخة تصحيح (debug) من تطبيق UniStay على أندرويد، أو أضف للتطبيق ملف إعداد خاصًا بالمشروع $project.';
  }

  @override
  String verifyResendIn(int seconds) {
    return 'إعادة الإرسال بعد $seconds ث';
  }

  @override
  String get emailCodeTitle => 'تحقق من بريدك';

  @override
  String emailCodeSendingTo(String email) {
    return 'جارٍ إرسال رمز من 6 أرقام إلى $email…';
  }

  @override
  String emailCodeSentTo(String email) {
    return 'أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى $email.';
  }

  @override
  String emailCodeEnterFor(String email) {
    return 'أدخل الرمز المكوّن من 6 أرقام الخاص بـ $email.';
  }

  @override
  String emailCodeBoxesLabel(int filled) {
    return 'رمز التحقق، أُدخل $filled من 6 أرقام';
  }

  @override
  String get emailCodeBoxesHint => 'اكتب الأرقام الستة أو الصقها';

  @override
  String get emailCodePaste => 'لصق الرمز';

  @override
  String get emailCodeClipboardFailed =>
      'تعذرت قراءة الحافظة. الصق من لوحة المفاتيح بدلًا من ذلك.';

  @override
  String get emailCodePasteNothing => 'لا توجد أرقام في النص المنسوخ.';

  @override
  String get emailCodePasteSeveral =>
      'يحتوي النص على أكثر من رمز. انسخ الأحدث فقط.';

  @override
  String get emailCodeChecking => 'جارٍ التحقق من الرمز…';

  @override
  String emailCodeWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'الرمز غير صحيح. بقيت $count محاولة.',
      few: 'الرمز غير صحيح. بقيت $count محاولات.',
      two: 'الرمز غير صحيح. بقيت محاولتان.',
      one: 'الرمز غير صحيح. بقيت محاولة واحدة.',
    );
    return '$_temp0';
  }

  @override
  String get emailCodeExpired => 'لم يعد هذا الرمز صالحًا. اطلب رمزًا جديدًا.';

  @override
  String get emailCodeTooMany => 'محاولات خاطئة كثيرة. اطلب رمزًا جديدًا.';

  @override
  String get emailCodeOffline =>
      'تعذر الوصول إلى UniStay. تحقق من اتصالك ثم حاول مرة أخرى.';

  @override
  String get emailCodeFailed => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get emailCodeLimit =>
      'طلبت رموزًا كثيرة. انتظر قبل طلب رمز آخر، أو تحقق بواسطة رابط.';

  @override
  String get emailCodeResend => 'إعادة إرسال الرمز';

  @override
  String emailCodeResendIn(int seconds) {
    return 'إعادة إرسال الرمز بعد $seconds ث';
  }

  @override
  String emailCodeResendInMinutes(int minutes) {
    return 'إعادة إرسال الرمز بعد $minutes د';
  }

  @override
  String emailCodeResendInHours(int hours) {
    return 'إعادة إرسال الرمز بعد $hours س';
  }

  @override
  String get emailCodeResent =>
      'رمز جديد في الطريق إليك. الأحدث وحده هو الصالح.';

  @override
  String get emailCodeSpamHint =>
      'لا تجد الرسالة؟ ابحث في مجلد الرسائل غير المرغوب فيها.';

  @override
  String get emailCodeLinkInstead => 'أرسل لي رابطًا بدلًا من ذلك';

  @override
  String get emailCodeLater => 'لاحقًا';

  @override
  String get emailCodeDone => 'تم تأكيد البريد';

  @override
  String get emailCodeDoneBody => 'كل شيء جاهز.';

  @override
  String get emailCodeEnter => 'إدخال رمز';

  @override
  String get emailCodeLinkTitle => 'التحقق بواسطة رابط';

  @override
  String emailCodeLinkSending(String email) {
    return 'جارٍ إرسال رابط التحقق إلى $email…';
  }

  @override
  String emailCodeLinkSent(String email) {
    return 'أرسلنا رابطًا إلى $email. افتحه ثم عد إلى هنا.';
  }

  @override
  String emailCodeLinkNotSent(String email) {
    return 'تعذر إرسال الرابط إلى $email. حاول مرة أخرى.';
  }

  @override
  String get emailCodeUnavailable =>
      'لا يمكن إرسال الرموز الآن، فاستخدم الرابط بدلًا منها.';

  @override
  String get emailCodeUseCode => 'إدخال رمز بدلًا من ذلك';

  @override
  String get emailCodeTestTitle => 'وضع الاختبار فقط';

  @override
  String get emailCodeTestBody => 'لم تُرسل أي رسالة. رمزك هو:';

  @override
  String get emailCodeTestCopy => 'نسخ رمز الاختبار';

  @override
  String get emailCodeTestCopied => 'تم نسخ رمز الاختبار';

  @override
  String get profileContactNotUpdatedTitle => 'لم يتم تحديث بعض الإعلانات';

  @override
  String profileContactNotUpdated(String listings) {
    return 'تم حفظ ملفك الشخصي، لكن هذه الإعلانات ما زالت تعرض بيانات التواصل القديمة: $listings. احفظ ملفك مرة أخرى لإعادة المحاولة.';
  }

  @override
  String get profileContactNotUpdatedAll =>
      'تم حفظ ملفك الشخصي، لكن تعذّر تحديث إعلاناتك وقد تعرض بيانات التواصل القديمة. احفظ ملفك مرة أخرى لإعادة المحاولة.';

  @override
  String get logoutUnsentTitle => 'تغييرات لم تُرسل بعد';

  @override
  String get logoutUnsentBody =>
      'بعض التغييرات التي أجريتها على هذا الجهاز لم تصل إلى الخادم، ربما لأنك غير متصل. تسجيل الخروج يحذفها.';

  @override
  String get logoutUnsentConfirm => 'تسجيل الخروج على أي حال';

  @override
  String get pushOtherAccount => 'هذا الإشعار يخص حسابًا آخر.';

  @override
  String get notifMessageRefusedTitle => 'لم تُرسل الرسالة';

  @override
  String notifMessageRefusedBody(String property) {
    return '$property غير متاح حالياً، لذلك لا يمكن بدء محادثة جديدة.';
  }

  @override
  String walkAbout(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'حوالي $minutes دقيقة مشياً',
      many: 'حوالي $minutes دقيقة مشياً',
      few: 'حوالي $minutes دقائق مشياً',
      two: 'حوالي دقيقتين مشياً',
      one: 'حوالي دقيقة واحدة مشياً',
    );
    return '$_temp0';
  }

  @override
  String distanceFromCampus(String km, String campus) {
    return '$km كم من $campus';
  }

  @override
  String routeFrom(String campus) {
    return 'من $campus';
  }

  @override
  String routeAboutKm(String km) {
    return 'حوالي $km كم';
  }

  @override
  String get routeTooFar => 'المسافة أبعد من أن تُقطع مشياً';

  @override
  String get routeDirectNote =>
      'خط مستقيم وليس مسار طريق. المسافة والوقت تقديريان.';

  @override
  String get routeNoPin => 'ليس لهذا السكن موقع على الخريطة، لذلك لا يُرسم خط.';

  @override
  String routeNoCampus(String campus) {
    return '$campus ليس لها موقع على الخريطة، لذلك لا يُرسم خط.';
  }

  @override
  String routeSemantics(
      String campus, String property, String km, String walk) {
    return 'من $campus إلى $property: حوالي $km كم في خط مستقيم. $walk. ليس مسار طريق.';
  }

  @override
  String get routeShow => 'عرض طريق المشي';

  @override
  String get routeFinding => 'جارٍ البحث عن طريق المشي…';

  @override
  String get routeStreetNote => 'طريق مشي على الشوارع. الوقت تقديري.';

  @override
  String get routeFixMap => 'الإبلاغ عن خطأ في الخريطة';

  @override
  String routeStreetSemantics(
      String campus, String property, String km, String walk) {
    return 'من $campus إلى $property: حوالي $km كم على الشوارع. $walk.';
  }

  @override
  String get routeClose => 'إغلاق هذا السكن';

  @override
  String searchDistancesFrom(String campus) {
    return 'المسافات من $campus';
  }

  @override
  String chipWithinKm(String km) {
    return 'في حدود $km كم من جامعة السكن';
  }

  @override
  String chipWithinKmOf(String km, String campus) {
    return 'في حدود $km كم من $campus';
  }

  @override
  String chipWalk(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'حوالي $minutes دقيقة مشياً من جامعة السكن',
      many: 'حوالي $minutes دقيقة مشياً من جامعة السكن',
      few: 'حوالي $minutes دقائق مشياً من جامعة السكن',
      two: 'حوالي دقيقتين مشياً من جامعة السكن',
      one: 'حوالي دقيقة واحدة مشياً من جامعة السكن',
    );
    return '$_temp0';
  }

  @override
  String chipWalkFrom(int minutes, String campus) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'حوالي $minutes دقيقة مشياً من $campus',
      many: 'حوالي $minutes دقيقة مشياً من $campus',
      few: 'حوالي $minutes دقائق مشياً من $campus',
      two: 'حوالي دقيقتين مشياً من $campus',
      one: 'حوالي دقيقة واحدة مشياً من $campus',
    );
    return '$_temp0';
  }

  @override
  String chipNear(String place) {
    return 'بالقرب من: $place';
  }

  @override
  String get filtersMeasuredFrom => 'قياس المسافة من';

  @override
  String get filtersOwnCampus => 'جامعة كل سكن';

  @override
  String get filtersMeasuredFromNote =>
      'اختيار جامعة يعرض أيضاً سكن الجامعات الأخرى القريب منها.';

  @override
  String get authBudget => 'الميزانية الشهرية بالجنيه (اختياري)';

  @override
  String get authBudgetHint => 'مثال: 3500';

  @override
  String get authBudgetNote =>
      'تُستخدم في الترشيحات. يمكنك تخطيها وإضافتها لاحقاً من ملفك الشخصي.';

  @override
  String get profileBudgetHint => 'اختياري';

  @override
  String get commonNotSet => 'غير محدد';

  @override
  String get recNotInterested => 'غير مهتم';

  @override
  String get recRedo => 'إعادة';

  @override
  String recPosition(int position, int total) {
    return '$position من $total';
  }

  @override
  String recPositionLabel(int position, int total) {
    return 'الترشيح $position من $total';
  }

  @override
  String get recEndTitle => 'هذا كل شيء الآن';

  @override
  String homeNoneForUniversity(String university) {
    return 'لا توجد أماكن لـ $university بعد';
  }

  @override
  String get homeNoneForUniversitySubtitle =>
      'اطّلع على المعروض بالقرب من الجامعات الأخرى.';

  @override
  String get homeShowAllUniversities => 'عرض كل الجامعات';

  @override
  String recHiddenCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم استبعاد $count مكان لم تهتم بها.',
      many: 'تم استبعاد $count مكاناً لم تهتم بها.',
      few: 'تم استبعاد $count أماكن لم تهتم بها.',
      two: 'تم استبعاد مكانين لم تهتم بهما.',
      one: 'تم استبعاد مكان واحد لم تهتم به.',
    );
    return '$_temp0';
  }

  @override
  String get recShowAgain => 'أظهرها من جديد';

  @override
  String get recLearnTitle => 'التعلّم مما أفعله';

  @override
  String get recLearnBody =>
      'بعد عدة أماكن تفتحها أو تحفظها أو ترسل طلبًا بشأنها أو تعلّمها بأنها لا تهمّك، يتغيّر وزن كل عامل في ترشيحاتك تبعًا لها. وتُحتسب أيضًا الأماكن التي تتجاوزها مرارًا، ويبقى مكان للإعلانات الجديدة. وعند إيقافه تُستخدم القواعد المعتادة.';

  @override
  String get recLearnDevice =>
      'يبقى ما يتعلّمه التطبيق على هذا الجهاز ولحسابك وحده. تسجيل الخروج يمحوه ويعيد تشغيل هذا الخيار.';

  @override
  String get recLearnReset => 'مسح ما تم تعلّمه';

  @override
  String get profileGroupActivity => 'النشاط';

  @override
  String get profileGroupPreferences => 'التفضيلات';

  @override
  String get profileGroupSupport => 'الدعم';

  @override
  String get messagesLoadFailed =>
      'تعذّر تحميل رسائلك. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get notificationsLoadFailed =>
      'تعذّر تحميل إشعاراتك. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get savedLoadFailed =>
      'تعذّر تحميل العقارات المحفوظة. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get compareLoadFailed =>
      'تعذّر تحميل العقارات للمقارنة. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get listingLoadFailed =>
      'تعذّر تحميل هذا العقار. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get landlordPropertiesLoadFailed =>
      'تعذّر تحميل عقاراتك. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String landlordCardViews(String count) {
    return 'المشاهدات: $count';
  }

  @override
  String landlordCardRequests(String count) {
    return 'الطلبات: $count';
  }

  @override
  String landlordMoreActions(String title) {
    return 'إجراءات أخرى لـ $title';
  }

  @override
  String get detailLandlordHeading => 'المالك';

  @override
  String detailCallLandlord(String name) {
    return 'الاتصال بـ $name';
  }

  @override
  String get badgeVerifiedLandlord => 'مالك موثق';

  @override
  String get requestReport => 'الإبلاغ عن الطلب';

  @override
  String get requestReportTitle => 'الإبلاغ عن هذا الطلب';

  @override
  String get requestReportSubmitted => 'تم إرسال البلاغ. سيراجعه أحد المشرفين.';

  @override
  String get bookingReasonAbusive => 'سلوك مسيء';

  @override
  String get bookingReasonNoShow => 'لم يحضر';

  @override
  String get failureBookingAlreadyReported =>
      'سبق الإبلاغ عن هذا الطلب، أو لا يمكن الإبلاغ عنه الآن.';

  @override
  String get adminBookingReports => 'بلاغات الطلبات';

  @override
  String get adminNoBookingReports => 'لا توجد بلاغات عن الطلبات.';

  @override
  String get adminOpenBookingReports => 'بلاغات طلبات مفتوحة';

  @override
  String adminReportedAccount(String name) {
    return 'الحساب المبلغ عنه: $name';
  }

  @override
  String get adminBookingReportNoNotes => 'لا توجد ملاحظات في الطلب.';

  @override
  String get adminBookingReportDelete => 'حذف الطلب';

  @override
  String get adminBookingReportDeleteMessage =>
      'سيُحذف الطلب لدى الطرفين، وسيُغلق هذا البلاغ.';

  @override
  String get adminBookingReportDeleted => 'تم حذف الطلب وإغلاق البلاغ.';

  @override
  String get adminBookingReportGone => 'سبق حذف هذا الطلب. تم إغلاق البلاغ.';

  @override
  String get adminBookingDeleteFailed => 'تعذر حذف الطلب. حاول مرة أخرى.';

  @override
  String get adminLogBookingReportDismissed => 'تم رفض بلاغ عن طلب';

  @override
  String get replyWithinHour => 'يرد عادة خلال ساعة';

  @override
  String replyWithinHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'يرد عادة خلال $hours ساعة تقريبًا',
      few: 'يرد عادة خلال $hours ساعات تقريبًا',
      two: 'يرد عادة خلال ساعتين تقريبًا',
      one: 'يرد عادة خلال ساعة تقريبًا',
    );
    return '$_temp0';
  }

  @override
  String replyWithinDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'يرد عادة خلال $days يومًا تقريبًا',
      few: 'يرد عادة خلال $days أيام تقريبًا',
      two: 'يرد عادة خلال يومين تقريبًا',
      one: 'يرد عادة خلال يوم تقريبًا',
    );
    return '$_temp0';
  }

  @override
  String get analyticsReplyTitle => 'مدة الرد المعتادة';

  @override
  String analyticsReplyNote(int count) {
    return 'القيمة الوسطى لآخر ردودك على رسائل الطلاب وطلباتهم (العدد: $count). يراها الطلاب في إعلاناتك.';
  }

  @override
  String analyticsReplyTooFew(int count) {
    return 'تظهر بعد أن ترد على $count رسائل أو طلبات على الأقل.';
  }

  @override
  String get analyticsReplyFailed => 'تعذر تحميل مدة ردك.';

  @override
  String get priceGuideTitle => 'دليل الأسعار';

  @override
  String priceGuideBelow(int percent, String rent) {
    return 'أقل من الإيجار المعتاد ($rent) بنسبة $percent%';
  }

  @override
  String priceGuideAbove(int percent, String rent) {
    return 'أعلى من الإيجار المعتاد ($rent) بنسبة $percent%';
  }

  @override
  String priceGuideTypical(String rent) {
    return 'قريب من الإيجار المعتاد ($rent)';
  }

  @override
  String priceGuideArea(int count, String area) {
    return 'بالمقارنة مع إعلانات أخرى من النوع نفسه في $area (العدد: $count). المعتاد هو الإيجار الأوسط.';
  }

  @override
  String priceGuideUniversity(int count, String university) {
    return 'بالمقارنة مع إعلانات أخرى من النوع نفسه تخص $university (العدد: $count). المعتاد هو الإيجار الأوسط.';
  }

  @override
  String get tenancyOpen => 'مسودة العقد';

  @override
  String get tenancyTitle => 'مسودة عقد الإيجار';

  @override
  String get tenancyLoadFailed => 'تعذر تحميل بيانات المسودة.';

  @override
  String get tenancyIntro =>
      'تمت تعبئتها من الحجز المقبول. لا يُحفظ شيء ولا يوقَّع داخل التطبيق: انسخ النص أو شاركه، وراجعه مع محامٍ، واملأ الفراغات.';

  @override
  String get tenancyCopy => 'نسخ النص';

  @override
  String get tenancyCopied => 'تم نسخ المسودة.';

  @override
  String get tenancyDraftNotice =>
      'مسودة - ليست عقدًا موقعًا. يجب أن يراجعها محامٍ قبل الاعتماد عليها.';

  @override
  String get tenancyAgreementHeading => 'عقد إيجار سكن طلابي';

  @override
  String tenancyLandlordLine(String name) {
    return 'المؤجر (الطرف الأول): $name';
  }

  @override
  String tenancyStudentLine(String name) {
    return 'المستأجر الطالب (الطرف الثاني): $name';
  }

  @override
  String tenancyIdLine(String blank) {
    return 'رقم البطاقة القومية أو جواز السفر: $blank';
  }

  @override
  String tenancyListingLine(String title) {
    return 'العين المؤجرة: $title';
  }

  @override
  String tenancyAddressLine(String address) {
    return 'العنوان: $address';
  }

  @override
  String tenancyUnitLine(String type) {
    return 'نوع الوحدة: $type';
  }

  @override
  String tenancyRentLine(String amount) {
    return 'الإيجار الشهري: $amount';
  }

  @override
  String tenancyDepositLine(String amount) {
    return 'مبلغ التأمين: $amount';
  }

  @override
  String tenancyCostsLine(String costs) {
    return 'تكاليف أخرى: $costs';
  }

  @override
  String tenancyTermLine(int months, String start, String end) {
    return 'مدة الإيجار بالأشهر: $months، من $start إلى $end';
  }

  @override
  String tenancyClausePayment(String blank) {
    return '1. يسدد الطالب الإيجار الشهري مقدمًا في موعد أقصاه يوم $blank من كل شهر، ويحتفظ بما يثبت كل دفعة.';
  }

  @override
  String tenancyClauseDeposit(String blank) {
    return '2. يحتفظ المؤجر بمبلغ التأمين ويرده خلال $blank يومًا من مغادرة الطالب، بعد خصم المبالغ غير المسددة والتلفيات التي تتجاوز الاستعمال المعتاد، مع بيان كل منها كتابةً.';
  }

  @override
  String get tenancyClauseUse =>
      '3. تُستعمل العين للسكن فقط، ويحافظ عليها الطالب، ولا يؤجرها من الباطن دون موافقة كتابية من المؤجر.';

  @override
  String get tenancyClauseRepairs =>
      '4. يتولى المؤجر الإصلاحات التي لم يتسبب فيها الطالب، ويخطره قبل زيارة العين.';

  @override
  String tenancyClauseEnd(String blank) {
    return '5. يجوز لأي من الطرفين إنهاء العقد قبل مدته بإخطار كتابي مدته $blank يومًا، وفق الشروط المتفق عليها: $blank';
  }

  @override
  String get tenancyRulesHeading => 'قواعد السكن الواردة في الإعلان:';

  @override
  String tenancyDateLine(String blank) {
    return 'التاريخ: $blank';
  }

  @override
  String tenancySignaturesLine(String blank) {
    return 'التوقيعات، على الورق فقط: المؤجر $blank  الطالب $blank';
  }

  @override
  String get tenancyChecklistHeading => 'قائمة فحص حالة السكن عند الاستلام';

  @override
  String get tenancyChecklistNote =>
      'سجلا معًا حالة كل بند يوم الاستلام، مع التقاط صور.';

  @override
  String tenancyCheckLine(String item, String blank) {
    return '[ ] $item: الحالة $blank';
  }

  @override
  String get tenancyCheckDoors => 'الأبواب والأقفال والمفاتيح (عدد المفاتيح)';

  @override
  String get tenancyCheckWalls => 'الحوائط والأرضيات والأسقف';

  @override
  String get tenancyCheckWindows => 'النوافذ والشيش والسلك';

  @override
  String get tenancyCheckElectricity => 'الإضاءة والمقابس وقراءة عداد الكهرباء';

  @override
  String get tenancyCheckWater => 'الصنابير والصرف والسخان وقراءة عداد المياه';

  @override
  String get tenancyCheckGas => 'البوتاجاز ووصلة الغاز';

  @override
  String get tenancyCheckAppliances => 'الأجهزة (الثلاجة والغسالة والتكييف)';

  @override
  String get tenancyCheckFurniture => 'الأثاث والمراتب';

  @override
  String get tenancyCheckInternet => 'اتصال الإنترنت';

  @override
  String get tenancyCheckOther => 'أي ملاحظات أخرى';

  @override
  String get tenancyReceiptHeading => 'إيصال استلام مبلغ التأمين';

  @override
  String tenancyReceiptBody(String landlord, String student, String received,
      String title, String amount) {
    return 'يقر المؤجر $landlord بأنه استلم من الطالب $student مبلغ $received على سبيل التأمين عن $title (مبلغ التأمين المتفق عليه: $amount).';
  }

  @override
  String tenancyReceiptMethodLine(String blank) {
    return 'طريقة السداد (نقدًا أو تحويل أو غير ذلك): $blank';
  }

  @override
  String tenancyReceiptSignatureLine(String blank) {
    return 'توقيع المؤجر، على الورق فقط: $blank';
  }

  @override
  String get adminNavSupport => 'الدعم';

  @override
  String get supportHeading => 'كيف نساعدك؟';

  @override
  String get supportSubheading => 'تحدث معنا أو افتح تذكرة أو أرسل بريدًا.';

  @override
  String get supportChat => 'محادثة الدعم';

  @override
  String get supportChatDetail => 'اكتب إلينا وشاهد الرد هنا.';

  @override
  String get supportChatSubject => 'محادثة مع الدعم';

  @override
  String get supportChatEmpty => 'اكتب رسالتك الأولى، وسيرد فريقنا هنا.';

  @override
  String get supportNewTicket => 'تذكرة جديدة';

  @override
  String get supportNewTicketDetail => 'أبلغ عن مشكلة وتابع حالتها.';

  @override
  String get supportEmail => 'راسلنا بالبريد';

  @override
  String get supportMyTickets => 'تذاكري';

  @override
  String get supportNoTickets => 'ليس لديك تذاكر بعد.';

  @override
  String get supportQuestions => 'أسئلة شائعة';

  @override
  String get supportAbout => 'ما موضوع المشكلة؟';

  @override
  String get supportCategoryChat => 'محادثة';

  @override
  String get supportCategoryAccount => 'الحساب';

  @override
  String get supportCategoryBooking => 'زيارة أو حجز';

  @override
  String get supportCategoryListing => 'إعلان';

  @override
  String get supportCategoryOther => 'أمر آخر';

  @override
  String get supportSubject => 'العنوان';

  @override
  String get supportMessage => 'اشرح المشكلة';

  @override
  String get supportSubmit => 'إرسال';

  @override
  String get supportFillBoth => 'أضف عنوانًا ورسالة.';

  @override
  String get supportSent => 'تم إرسال تذكرتك.';

  @override
  String get supportSendFailed =>
      'لم يتم الإرسال. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get supportLoadFailed => 'تعذّر تحميل الدعم.';

  @override
  String get supportStatusOpen => 'مفتوحة';

  @override
  String get supportStatusAnswered => 'تم الرد';

  @override
  String get supportStatusClosed => 'مغلقة';

  @override
  String get supportAll => 'الكل';

  @override
  String get supportUnread => 'رد جديد';

  @override
  String get supportTeam => 'دعم UniStay';

  @override
  String get supportWriteHint => 'اكتب رسالة';

  @override
  String get supportReplyHint => 'اكتب ردًا';

  @override
  String get supportClose => 'إغلاق التذكرة';

  @override
  String get supportReopen => 'إعادة الفتح';

  @override
  String get supportClosedNote =>
      'هذه التذكرة مغلقة. أي رسالة جديدة تعيد فتحها.';

  @override
  String get supportInboxEmpty => 'لا توجد تذاكر هنا.';

  @override
  String get availableFromLabel => 'متاح من (اختياري)';

  @override
  String get availableFromNotSet => 'غير محدد';

  @override
  String get moveInLabel => 'تاريخ الانتقال';

  @override
  String get moveInAnyDate => 'أي تاريخ';

  @override
  String get dayClear => 'مسح التاريخ';

  @override
  String get detailAvailableFrom => 'الأسرّة متاحة من';

  @override
  String badgeAvailableFrom(String date) {
    return 'من $date';
  }

  @override
  String chipMoveIn(String date) {
    return 'الانتقال $date';
  }

  @override
  String get contactWhatsApp => 'واتساب';

  @override
  String contactWhatsAppLandlord(String name) {
    return 'مراسلة $name على واتساب';
  }

  @override
  String contactWhatsAppMessage(String title) {
    return 'مرحباً، أنا مهتم بالإعلان \"$title\" على UniStay.';
  }

  @override
  String get contactWhatsAppFailed => 'تعذر فتح واتساب.';

  @override
  String get landlordAvailabilityTitle => 'الأسرّة المتاحة';

  @override
  String get landlordAvailabilityBeds => 'الأسرّة المتاحة الآن';

  @override
  String get landlordAvailabilityFrom => 'متاح من (اختياري)';

  @override
  String get landlordAvailabilityFromHint =>
      'حدد التاريخ عندما لا يوجد سرير متاح الآن لكن سيتوفر سرير.';

  @override
  String get landlordAvailabilitySave => 'حفظ';

  @override
  String get landlordAvailabilityEdit => 'الأسرّة والتواريخ';

  @override
  String get landlordAvailabilityMinus => 'سرير أقل';

  @override
  String get landlordAvailabilityPlus => 'سرير أكثر';

  @override
  String landlordStudentWhatsAppMessage(String title) {
    return 'مرحباً، بخصوص طلبك للإعلان \"$title\" على UniStay.';
  }

  @override
  String get rejectReasonTitle => 'لماذا ترفض هذا الطلب؟';

  @override
  String get rejectReasonFull => 'لا يوجد سرير متاح';

  @override
  String get rejectReasonDate => 'هذا التاريخ غير مناسب';

  @override
  String get rejectReasonOther => 'سبب آخر';

  @override
  String get rejectNoteLabel => 'رسالة إلى الطالب (اختياري)';

  @override
  String rejectReasonShown(String reason) {
    return 'السبب: $reason';
  }

  @override
  String get rejectFromLandlord => 'من المؤجر';

  @override
  String get agendaTitle => 'اليوم والأيام السبعة القادمة';

  @override
  String get agendaEmpty =>
      'لا توجد زيارات أو انتقالات خلال الأيام السبعة القادمة.';

  @override
  String get agendaTomorrow => 'غداً';

  @override
  String agendaWaiting(String count) {
    return 'بانتظار ردك: $count';
  }

  @override
  String get agendaReview => 'مراجعة';

  @override
  String agendaMore(String count) {
    return 'عرض $count أخرى';
  }

  @override
  String agendaItem(String who, String what) {
    return '$who · $what';
  }

  @override
  String get agendaMoveIn => 'انتقال';

  @override
  String get agendaVisit => 'زيارة';

  @override
  String get landlordPause => 'إيقاف الإعلان مؤقتاً';

  @override
  String get landlordResume => 'استئناف الإعلان';

  @override
  String get landlordPauseTitle => 'إيقاف هذا الإعلان مؤقتاً؟';

  @override
  String landlordPauseMessage(String title) {
    return 'لن يرى الطلاب \"$title\" ولن يرسلوا طلبات جديدة أثناء الإيقاف. الطلبات المرسلة سابقاً تستمر، ويمكنك الاستئناف في أي وقت.';
  }

  @override
  String get landlordPausedBadge => 'متوقف مؤقتاً: مخفي عن الطلاب';

  @override
  String get landlordPausedToast => 'تم إيقاف الإعلان مؤقتاً';

  @override
  String get landlordResumedToast => 'الإعلان ظاهر مرة أخرى';
}
