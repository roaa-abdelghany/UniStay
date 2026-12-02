/// Static catalogs used by forms, filters and seed data.
library;

abstract final class Catalog {
  static const String allUniversities = 'All Universities';

  static const List<String> universities = [
    allUniversities,
    'Cairo University, Giza',
    '6th of October University',
    'MSA University, October',
    'Ain Shams University',
  ];

  /// Universities a user can actually pick (excludes the "All" option).
  static List<String> get selectableUniversities =>
      universities.where((u) => u != allUniversities).toList();

  static const String defaultUniversity = '6th of October University';

  /// One supported university: its approximate campus position and the student mail domain.
  ///
  /// Coordinates are approximate and student mail domains are assumed from the universities'
  /// websites; the owner should confirm them. The security rules repeat the same domains, so
  /// change both together.
  static const List<({String name, double lat, double lng, String emailDomain})> universityInfo = [
    (name: 'Cairo University, Giza', lat: 30.0277, lng: 31.2101, emailDomain: 'cu.edu.eg'),
    (name: '6th of October University', lat: 29.9770, lng: 30.9480, emailDomain: 'o6u.edu.eg'),
    (name: 'MSA University, October', lat: 29.9567, lng: 30.9582, emailDomain: 'msa.edu.eg'),
    (name: 'Ain Shams University', lat: 30.0770, lng: 31.2850, emailDomain: 'asu.edu.eg'),
  ];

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
    '^.*@([a-z0-9-]+[.])*(${universityInfo.map((u) => u.emailDomain.replaceAll('.', r'\.')).join('|')})\$',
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
