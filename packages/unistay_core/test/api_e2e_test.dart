// Runs the Dart side against a REAL API process, so that the two agree on every field. Skipped unless
// UNISTAY_API_E2E_URL is set. To run it (memory mode, nothing is kept):
//
//   cd api && npm run build && JWT_SECRET=$(node -e "console.log('x'.repeat(40))") PORT=3456 node dist/main.js &
//   cd packages/unistay_core && flutter test --dart-define=UNISTAY_API_E2E_URL=http://localhost:3456 test/api_e2e_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _url = String.fromEnvironment('UNISTAY_API_E2E_URL');

void main() {
  test('a landlord lists, a student finds it, the phone stays private', () async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    Future<ApiClient> person(String role) async {
      final anon = ApiClient(baseUrl: _url, token: () async => null);
      final r = await anon.post('/v1/auth/register', {
        'email': '$role$stamp@example.test', 'password': 'a-long-enough-pass', 'name': 'Test $role', 'role': role,
      }) as Map;
      final token = r['accessToken'] as String;
      return ApiClient(baseUrl: _url, token: () async => token);
    }

    final landlordApi = await person('landlord');
    final studentApi = await person('student');
    final landlord = ApiPropertyRepository(landlordApi, _Nothing());
    final student = ApiPropertyRepository(studentApi, _Nothing());

    final draft = Property.fromMap('', {
      'title': 'E2E room', 'address': '12 Tahrir St', 'area': 'Dokki', 'university': 'Cairo University, Giza',
      'monthlyRent': 3100, 'type': 'Private Room', 'gender': 'Any', 'furnished': true, 'rooms': 2, 'availableBeds': 2,
      'availability': 'Available', 'amenities': ['WiFi'], 'photos': ['https://img.example.test/a.jpg'], 'distanceKm': 1.5,
      'nearbyServices': [
        {'name': 'Metro', 'type': NearbyServiceType.values.first.value, 'distance': '5 min'},
      ],
      'landlordPhone': '+20 100 000 0000',
    });
    final id = await landlord.save(draft);
    expect(id, isNotEmpty);

    final page = await student.search(const FilterState(maxRent: 4000), 'e2e');
    expect(page.items.map((p) => p.id), contains(id));
    final found = page.items.firstWhere((p) => p.id == id);
    expect(found.title, 'E2E room');
    expect(found.monthlyRent, 3100);
    expect(found.furnished, isTrue);
    expect(found.landlordPhone, '', reason: 'the owner\'s number is not in what students read');
    expect(found.nearbyServices.single.name, 'Metro');
    expect((await student.search(const FilterState(maxRent: 4000, minRent: 3500), 'e2e')).items.where((p) => p.id == id), isEmpty);

    expect(await student.contactPhone(id), isNull);
    expect(await landlord.contactPhone(id), '+20 100 000 0000');
    await student.incrementViews(id, 'x');
    expect((await student.getById(id))!.views, 1);

    await landlord.setAvailability(id, AvailabilityStatus.fewLeft, availableBeds: 1);
    expect((await student.getById(id))!.availability, AvailabilityStatus.fewLeft);
    expect((await landlord.allByLandlord('me')).map((p) => p.id), contains(id));

    await landlord.delete(found);
    expect(await student.getById(id), isNull);
    await expectLater(landlord.save(Property.fromMap('', {...draft.toMap(), 'monthlyRent': -1})), throwsA(isA<AppFailure>()));
  }, skip: _url.isEmpty ? 'set UNISTAY_API_E2E_URL to run against a real API' : null);
}

class _Nothing implements PropertyRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('Firestore is not reached in this test: ${invocation.memberName}');
}
