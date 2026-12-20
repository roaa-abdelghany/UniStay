import '../enums.dart';
import 'json_utils.dart';

class Booking {
  const Booking({
    required this.id,
    required this.propertyId,
    required this.propertyTitle,
    required this.propertyPhoto,
    required this.propertyRent,
    required this.studentId,
    required this.studentName,
    required this.studentPhone,
    required this.landlordId,
    required this.kind,
    required this.date,
    required this.timeSlot,
    this.durationMonths,
    required this.roomOption,
    required this.notes,
    required this.status,
    required this.createdAt,
    this.studentVerified = false,
    this.updatedBy = '',
    this.rejectReason = '',
    this.rejectNote = '',
  });

  final String id;
  final String propertyId;
  final String propertyTitle;
  final String propertyPhoto;
  final int propertyRent;
  final String studentId;
  final String studentName;
  final String studentPhone;
  final String landlordId;
  final BookingKind kind;

  /// ISO date, `yyyy-MM-dd`.
  final String date;
  final String timeSlot;
  final int? durationMonths;
  final String roomOption;
  final String notes;
  final BookingStatus status;
  final int createdAt;

  /// Student had a verified university email when the request was made.
  final bool studentVerified;

  /// Uid of the user who last wrote the booking (`system` for server changes).
  final String updatedBy;

  /// Why the landlord rejected it: one of [rejectReasons], or '' when no reason was given.
  final String rejectReason;

  /// An optional line from the landlord to the student, at most [rejectNoteMax] characters.
  final String rejectNote;

  static const rejectReasons = ['full', 'date', 'other'];
  static const rejectNoteMax = 300;

  /// Time slot used for move-in (`booking`) requests, which have no visit time.
  static const moveInSlot = 'Move-in';

  /// How long a move-in lasts when [durationMonths] is absent.
  static const defaultStayMonths = 12;

  bool get isVisit => kind == BookingKind.visit;

  /// The day the booking is over, `yyyy-MM-dd`. A move-in ends [durationMonths] months after [date]
  /// ([defaultStayMonths] when absent), on the last day of that month when it is shorter. A visit
  /// ends on [date], as does a request whose date cannot be read.
  String get endDate {
    final start = isVisit ? null : RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date);
    if (start == null) return date;
    final year = int.parse(start[1]!);
    final month = int.parse(start[2]!) + (durationMonths ?? defaultStayMonths);
    final day = int.parse(start[3]!);
    // Day 0 of the following month is the last day of this one.
    final last = DateTime.utc(year, month + 1, 0).day;
    return DateTime.utc(year, month, day < last ? day : last).toIso8601String().substring(0, 10);
  }

  /// Still pending or accepted and not yet past. An accepted move-in is current until [endDate];
  /// everything else until [date]. [todayIso] is `yyyy-MM-dd`.
  bool isUpcoming(String todayIso) =>
      status.isActive && (status == BookingStatus.accepted ? endDate : date).compareTo(todayIso) >= 0;

  /// A request nobody answered before its date. Shown as expired; the stored status stays pending.
  bool isExpired(String todayIso) => status == BookingStatus.pending && date.compareTo(todayIso) < 0;

  Map<String, dynamic> toMap() => {
        'propertyId': propertyId,
        'propertyTitle': propertyTitle,
        'propertyPhoto': propertyPhoto,
        'propertyRent': propertyRent,
        'studentId': studentId,
        'studentName': studentName,
        'studentPhone': studentPhone,
        'landlordId': landlordId,
        'kind': kind.value,
        'date': date,
        'timeSlot': timeSlot,
        'durationMonths': durationMonths,
        'roomOption': roomOption,
        'notes': notes,
        'status': status.label,
        'createdAt': createdAt,
        'studentVerified': studentVerified,
        'updatedBy': updatedBy,
        // Only a rejection has them; a new request is written without.
        if (rejectReason.isNotEmpty) 'rejectReason': rejectReason,
        if (rejectNote.isNotEmpty) 'rejectNote': rejectNote,
      };

  factory Booking.fromMap(String id, Map<String, dynamic> m) => Booking(
        id: id,
        propertyId: readString(m['propertyId']),
        propertyTitle: readString(m['propertyTitle']),
        propertyPhoto: readString(m['propertyPhoto']),
        propertyRent: readInt(m['propertyRent']),
        studentId: readString(m['studentId']),
        studentName: readString(m['studentName']),
        studentPhone: readString(m['studentPhone']),
        landlordId: readString(m['landlordId']),
        kind: BookingKind.fromValue(readStringOrNull(m['kind'])),
        date: readString(m['date']),
        timeSlot: readString(m['timeSlot']),
        durationMonths: m['durationMonths'] == null ? null : readInt(m['durationMonths']),
        roomOption: readString(m['roomOption']),
        notes: readString(m['notes']),
        status: BookingStatus.fromLabel(readStringOrNull(m['status'])),
        createdAt: readMillis(m['createdAt']),
        studentVerified: readBool(m['studentVerified']),
        updatedBy: readString(m['updatedBy']),
        rejectReason: _knownReason(readString(m['rejectReason'])),
        rejectNote: readString(m['rejectNote']),
      );

  static String _knownReason(String v) => rejectReasons.contains(v) ? v : '';
}
