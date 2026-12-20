import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:landlord_mobile/services/places_service.dart';

void main() {
  group('PlacesService.parsePosition', () {
    test('reads two numbers, with a comma, a semicolon or a space', () {
      expect(PlacesService.parsePosition('30.0277, 31.2101'), (lat: 30.0277, lng: 31.2101));
      expect(PlacesService.parsePosition('30.0277;31.2101'), (lat: 30.0277, lng: 31.2101));
      expect(PlacesService.parsePosition(' -29.9 30.9 '), (lat: -29.9, lng: 30.9));
    });

    test('reads the usual Google Maps links', () {
      expect(PlacesService.parsePosition('https://www.google.com/maps/@30.0277,31.2101,17z'),
          (lat: 30.0277, lng: 31.2101));
      expect(PlacesService.parsePosition('https://www.google.com/maps/place/X/data=!3d29.9770!4d30.9480'),
          (lat: 29.977, lng: 30.948));
      expect(PlacesService.parsePosition('https://maps.google.com/?q=30.07,31.28'), (lat: 30.07, lng: 31.28));
      expect(PlacesService.parsePosition('https://www.google.com/maps?ll=30.07,31.28&z=15'), (lat: 30.07, lng: 31.28));
    });

    test('refuses text with no position and positions outside the globe', () {
      expect(PlacesService.parsePosition('Tahrir Square'), isNull);
      expect(PlacesService.parsePosition(''), isNull);
      expect(PlacesService.parsePosition('91, 31'), isNull);
      expect(PlacesService.parsePosition('30, 181'), isNull);
      expect(PlacesService.parsePosition('1 2 3'), isNull);
    });
  });

  group('PlacesService', () {
    test('a search returns places, names itself and prefers the area around the campus', () async {
      Uri? asked;
      Map<String, String>? headers;
      final service = PlacesService(
        client: MockClient((request) async {
          asked = request.url;
          headers = request.headers;
          return http.Response(
              jsonEncode([
                {'name': 'Dokki Metro', 'display_name': 'Dokki Metro, Giza, Egypt', 'lat': '30.038', 'lon': '31.211'},
                {'display_name': 'Second Place, Cairo', 'lat': 30.0, 'lon': 31.0},
                {'name': 'No position'},
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }),
      );
      final found = await service.search('dokki metro', nearLat: 30.0, nearLng: 31.2);

      expect(found.map((p) => p.name), ['Dokki Metro', 'Second Place']);
      expect(found.first.lat, 30.038);
      expect(found.first.subtitle, 'Giza, Egypt');
      expect(asked!.queryParameters['countrycodes'], 'eg');
      expect(headers!['User-Agent'], PlacesService.userAgent);
    });

    test('a short search or a failing service gives nothing, not an error', () async {
      var calls = 0;
      final service = PlacesService(client: MockClient((_) async {
        calls++;
        return http.Response('boom', 500);
      }));
      expect(await service.search('ab'), isEmpty);
      expect(calls, 0);
      expect(await service.search('dokki'), isEmpty);
      expect(await service.addressOf(30, 31), isNull);
    });

    test('an address is looked up from a position', () async {
      final service = PlacesService(
          client: MockClient((_) async => http.Response(jsonEncode({'display_name': ' 12 Tahrir St, Giza '}), 200)));
      expect(await service.addressOf(30.03, 31.21), '12 Tahrir St, Giza');
    });

    test('a pasted position needs no network, and an unknown short link is not followed', () async {
      var calls = 0;
      final service = PlacesService(client: MockClient((_) async {
        calls++;
        return http.Response('', 200);
      }));
      expect(await service.positionIn('30.1, 31.2'), (lat: 30.1, lng: 31.2));
      expect(await service.positionIn('https://evil.example/redirect'), isNull);
      expect(calls, 0);
    });
  });
}
