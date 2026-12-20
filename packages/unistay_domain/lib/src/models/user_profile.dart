import '../catalog.dart';
import '../enums.dart';
import '../logic/text_tokens.dart';
import 'json_utils.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone = '',
    this.university = Catalog.defaultUniversity,
    this.budget = 4200,
    this.preferredGender = GenderPref.any,
    this.preferredType,
    this.avatarUrl,
    this.favorites = const [],
    this.recentSearches = const [],
    this.recentlyViewed = const [],
    this.pushEnabled = true,
    this.language = 'en',
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final String university;
  final int budget;
  final GenderPref preferredGender;

  /// `null` means "Any".
  final PropertyType? preferredType;
  final String? avatarUrl;
  final List<String> favorites;
  final List<String> recentSearches;
  final List<String> recentlyViewed;
  final bool pushEnabled;

  /// Language the app last saved for this user: `en` or `ar`.
  final String language;

  /// The [budget] of a student who gave none.
  static const noBudget = 0;

  /// The lowest and highest monthly budget that can be given, in EGP.
  static const minBudget = 1000;
  static const maxBudget = 25000;

  /// A typed budget: [noBudget] when left empty, null when it is not an amount in range. Arabic
  /// digits and thousands separators are read too.
  static int? parseBudget(String typed) {
    final text = foldText(typed).replaceAll(RegExp(r'[\s,٬]'), '');
    if (text.isEmpty) return noBudget;
    final value = int.tryParse(text);
    return value != null && value >= minBudget && value <= maxBudget ? value : null;
  }

  bool get isLandlord => role == UserRole.landlord;

  /// Whether a monthly budget was given.
  bool get hasBudget => budget > noBudget;

  UserProfile copyWith({
    String? name,
    String? phone,
    String? university,
    int? budget,
    GenderPref? preferredGender,
    PropertyType? preferredType,
    bool clearPreferredType = false,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    List<String>? favorites,
    List<String>? recentSearches,
    List<String>? recentlyViewed,
    bool? pushEnabled,
    String? language,
  }) =>
      UserProfile(
        id: id,
        name: name ?? this.name,
        email: email,
        role: role,
        phone: phone ?? this.phone,
        university: university ?? this.university,
        budget: budget ?? this.budget,
        preferredGender: preferredGender ?? this.preferredGender,
        preferredType: clearPreferredType ? null : (preferredType ?? this.preferredType),
        avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
        favorites: favorites ?? this.favorites,
        recentSearches: recentSearches ?? this.recentSearches,
        recentlyViewed: recentlyViewed ?? this.recentlyViewed,
        pushEnabled: pushEnabled ?? this.pushEnabled,
        language: language ?? this.language,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'email': email,
        'phone': phone,
        'role': role.value,
        'university': university,
        'budget': budget,
        'preferredGender': preferredGender.label,
        'preferredType': preferredType?.label ?? 'Any',
        'avatarUrl': avatarUrl,
        'favorites': favorites,
        'recentSearches': recentSearches,
        'recentlyViewed': recentlyViewed,
        'pushEnabled': pushEnabled,
        'language': language,
      };

  factory UserProfile.fromMap(String id, Map<String, dynamic> m) => UserProfile(
        id: id,
        name: readString(m['name'], 'UniStay User'),
        email: readString(m['email']),
        phone: readString(m['phone']),
        role: UserRole.fromValue(readStringOrNull(m['role'])),
        university: readString(m['university'], Catalog.defaultUniversity),
        budget: readInt(m['budget'], 4200),
        preferredGender: GenderPref.fromLabel(readStringOrNull(m['preferredGender'])),
        preferredType: m['preferredType'] == null || m['preferredType'] == 'Any'
            ? null
            : PropertyType.fromLabel(readStringOrNull(m['preferredType'])),
        avatarUrl: readStringOrNull(m['avatarUrl']),
        favorites: readStringList(m['favorites']),
        recentSearches: readStringList(m['recentSearches']),
        recentlyViewed: readStringList(m['recentlyViewed']),
        pushEnabled: readBool(m['pushEnabled'], true),
        language: readStringOrNull(m['language']) == 'ar' ? 'ar' : 'en',
      );
}

/// Up to two initials for an avatar: `Sara Adel` → `SA`. Uses code points, so
/// emoji and other surrogate pairs are not split.
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  return parts.map((p) => String.fromCharCode(p.runes.first)).take(2).join().toUpperCase();
}
