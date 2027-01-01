// Prices, orders and plans served by the UniStay API: what is asked, and what is never sent.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

http.Response _ok(Object body, [int s = 200]) =>
    http.Response(jsonEncode(body), s,
        headers: {'content-type': 'application/json'});

void main() {
  late List<http.Request> seen;
  late List<String> uploads;
  late http.Response Function(http.Request) answer;
  late ApiClient api;
  late ApiBillingRepository repo;

  setUp(() {
    seen = [];
    uploads = [];
    answer = (_) => _ok({});
    api = ApiClient(
        baseUrl: 'https://a.test',
        token: () async => 't',
        client: MockClient((r) async {
          seen.add(r);
          return answer(r);
        }));
    repo = ApiBillingRepository(api,
        upload: (
            {required landlordId, required bytes, required fileName}) async {
          uploads.add(fileName);
          return 'receipts/$landlordId/1_$fileName';
        },
        urlOf: (path) async => 'https://files.test/$path',
        pollEvery: const Duration(milliseconds: 30));
  });

  String line(http.Request r) => '${r.method} ${r.url.path}';

  test('an order names only what is bought: the server sets the price',
      () async {
    answer = (_) => _ok(
        {'orderId': 'o1', 'status': 'pending_payment', 'finalPrice': 150}, 201);
    final r = await repo.createOrder(itemId: 'boost7', propertyId: 'p1');
    expect(line(seen.single), 'POST /v1/billing/orders');
    expect(
        jsonDecode(seen.single.body), {'itemId': 'boost7', 'propertyId': 'p1'});
    expect((r.orderId, r.finalPrice, r.status),
        ('o1', 150, OrderStatus.pendingPayment));
  });

  test('a receipt is uploaded to Storage, then its path is attached', () async {
    await repo.sendReceipt(
        landlordId: 'l1', orderId: 'o1', bytes: [1, 2], fileName: 'r.jpg');
    expect(uploads, ['r.jpg']);
    expect(line(seen.single), 'POST /v1/billing/orders/o1/receipt');
    expect(
        jsonDecode(seen.single.body), {'receiptPath': 'receipts/l1/1_r.jpg'});
  });

  test('receipt images are unavailable when private storage is not configured',
      () async {
    final noImages = ApiBillingRepository(api);

    await expectLater(
      noImages.sendReceipt(
          landlordId: 'l1', orderId: 'o1', bytes: [1, 2], fileName: 'r.jpg'),
      throwsA(isA<AppFailure>()),
    );
    await expectLater(
        noImages.receiptUrl('receipts/l1/r.jpg'), throwsA(isA<AppFailure>()));
    expect(seen, isEmpty);
  });

  test('lists: the landlord\'s own, and the administrator\'s by status',
      () async {
    answer = (_) => _ok([
          {
            'id': 'o1',
            'status': 'paid',
            'landlordId': 'l1',
            'finalPrice': 10,
            'createdAt': 1
          }
        ]);
    expect((await repo.watchOrders('l1').first).single.id, 'o1');
    await repo.watchAllOrders(status: OrderStatus.awaitingReview).first;
    expect(seen.map((r) => r.url.path),
        ['/v1/billing/orders', '/v1/billing/admin/orders']);
    expect(seen.last.url.queryParameters['status'], 'awaiting_review');
  });

  test('the administrator\'s actions', () async {
    answer = (_) => _ok({'manual': true, 'url': 'https://pay.test'});
    await repo.approveOrder('o1');
    await repo.rejectOrder('o1', 'blurry');
    expect(await repo.refundOrder('o1', 'mistake'), isTrue);
    expect(await repo.startOnlinePayment('o1'), 'https://pay.test');
    await repo.cancelOrder('o1');
    await repo.grant(landlordId: 'l1', itemId: 'pro', note: 'gift');
    expect(seen.map(line), [
      'POST /v1/billing/orders/o1/review',
      'POST /v1/billing/orders/o1/review',
      'POST /v1/billing/orders/o1/refund',
      'POST /v1/billing/orders/o1/pay-online',
      'POST /v1/billing/orders/o1/cancel',
      'POST /v1/billing/grants',
    ]);
  });

  test('a refusal carries the server\'s words', () async {
    answer = (_) => _ok({
          'error': {
            'code': 'failed-precondition',
            'message': 'The order is paid.'
          }
        }, 409);
    await expectLater(
        repo.cancelOrder('o1'),
        throwsA(isA<AppFailure>()
            .having((f) => f.message, 'm', 'The order is paid.')));
  });

  test('billing moves only together with listings', () {
    expect(ApiConfig.parse('https://a.test', 'billing').uses(ApiConfig.billing),
        isFalse);
    expect(
        ApiConfig.parse('https://a.test', 'billing,listings')
            .uses(ApiConfig.billing),
        isTrue);
  });
}
