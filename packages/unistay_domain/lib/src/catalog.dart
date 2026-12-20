/// Static catalogs used by forms, filters and seed data.
library;

part 'universities_data.dart';

abstract final class Catalog {
  static const String allUniversities = 'All Universities';

  /// "All" first, then every university and institute the apps offer (see `universities_data.dart`).
  static final List<String> universities = List.unmodifiable([
    allUniversities,
    for (final u in _egyptUniversities) u.name,
  ]);

  /// The kinds a university has, in the order the picker lists them.
  static const List<String> universityKinds = ['public', 'private', 'national', 'institute'];

  /// The kind of [university] (one of [universityKinds]), or null for a name that is not listed.
  static String? kindOf(String university) => _kinds[university];
  static final Map<String, String> _kinds = {for (final u in _egyptUniversities) u.name: u.kind};

  /// The Arabic name of [university], or null for a name that is not listed.
  static String? arabicNameOf(String university) => _arabicNames[university];
  static final Map<String, String> _arabicNames = {for (final u in _egyptUniversities) u.name: u.ar};

  /// Facilities a landlord can add beyond [amenities], with their Arabic names. They are stored by their English
  /// name, like the others.
  static const Map<String, String> extraAmenityArabic = {
    'Elevator': 'مصعد',
    'Balcony': 'بلكونة',
    'Kitchen': 'مطبخ',
    'Fridge': 'ثلاجة',
    'Water Heater': 'سخان مياه',
    'Heating': 'تدفئة',
    'TV': 'تلفزيون',
    'Cleaning': 'تنظيف',
    'Study Room': 'غرفة مذاكرة',
    'CCTV': 'كاميرات مراقبة',
  };

  /// Universities a user can actually pick (excludes the "All" option).
  static List<String> get selectableUniversities =>
      universities.where((u) => u != allUniversities).toList();

  static const String defaultUniversity = '6th of October University';

  /// One supported university: its approximate campus position and the student mail domain.
  ///
  /// Coordinates are approximate and student mail domains are assumed from the universities'
  /// websites; the owner should confirm them. The security rules repeat the same domains, so
  /// change both together.
  static final List<({String name, double lat, double lng, String emailDomain})> universityInfo = List.unmodifiable([
    for (final u in _egyptUniversities) (name: u.name, lat: u.lat, lng: u.lng, emailDomain: u.emailDomain),
  ]);

  /// Campus coordinates of [university], or `null` for an unknown name.
  static ({double lat, double lng})? locationOf(String university) {
    for (final u in universityInfo) {
      if (u.name == university) return (lat: u.lat, lng: u.lng);
    }
    return null;
  }

  /// Same shape as the rules' `isUniversityEmail()`: the domain must equal a listed domain or be a
  /// subdomain of one (`evilcu.edu.eg` is not `cu.edu.eg`).
  static final RegExp _universityEmail = RegExp(
    '^.*@([a-z0-9-]+[.])*(${{
      for (final u in universityInfo)
        if (u.emailDomain.isNotEmpty) u.emailDomain.replaceAll('.', r'\.'),
    }.join('|')})\$',
  );

  /// True when [email] is a student address of a listed university (case-insensitive).
  static bool isUniversityEmail(String email) => _universityEmail.hasMatch(email.toLowerCase());

  /// Amenity ids as stored on [Property.amenities], with their short labels.
  /// Icons are mapped in the design system (`AmenityIcons`).
  static const List<({String id, String label})> amenities = [
    (id: 'Wi-Fi', label: 'Wi-Fi'),
    (id: 'Air Conditioning', label: 'A/C'),
    (id: 'Washing Machine', label: 'Washer'),
    (id: 'Private Bathroom', label: 'Private Bath'),
    (id: 'Constant Electricity', label: '24/7 Power'),
    (id: 'Security', label: 'Security'),
    (id: 'Parking', label: 'Parking'),
    (id: 'Furnished', label: 'Furnished'),
  ];

  static const List<String> visitTimeSlots = [
    '10:00 AM',
    '11:00 AM',
    '01:00 PM',
    '03:00 PM',
    '05:00 PM',
    '07:00 PM',
  ];

  static const List<({int months, String label})> stayDurations = [
    (months: 4, label: '1 Semester (4 Months)'),
    (months: 9, label: 'Academic Year (9 Months)'),
    (months: 12, label: 'Full Year (12 Months)'),
  ];

  static const List<String> reportReasons = [
    'Misleading photos or details',
    'Fake or scam listing',
    'Unresponsive or rude landlord',
    'Incorrect price or availability',
  ];

  /// Why a received chat message is reported (stored in English, like [reportReasons]).
  static const List<String> messageReportReasons = [
    'Abusive or offensive message',
    'Spam or scam',
    'Harassment or threats',
  ];

  /// Why a booking or visit request is reported, by either party (stored in English, like
  /// [reportReasons]).
  static const List<String> bookingReportReasons = [
    'Abusive or offensive behaviour',
    'Spam or scam',
    'Harassment or threats',
    'Did not show up',
  ];

  /// Why a review is reported (stored in English, like [reportReasons]).
  static const List<String> reviewReportReasons = [
    'Abusive or offensive review',
    'False or misleading review',
    'Spam or scam',
    'Harassment or threats',
  ];
}
