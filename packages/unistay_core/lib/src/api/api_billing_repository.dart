import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Stores a receipt picture and returns its path.
typedef ReceiptUpload = Future<String> Function(
    {required String landlordId,
    required List<int> bytes,
    required String fileName});

/// Prices, orders and plans served by the UniStay API (`/v1/billing`), for builds with the `billing` area on. The server
/// prices every order; the app never sends an amount. Receipt image storage is supplied separately.
class ApiBillingRepository implements BillingRepository {
  ApiBillingRepository(this._api,
      {this.upload, this.urlOf, this.pollEvery = const Duration(seconds: 15)});

  final ApiClient _api;
  final ReceiptUpload? upload;
  final Future<String> Function(String path)? urlOf;
  final Duration pollEvery;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiException catch (e) {
      if (e.isNetwork)
        throw const AppFailure('Network problem. Please try again.',
            code: FailureCodes.networkFailed);
      if (e.code == 'resource-exhausted')
        throw AppFailure(e.message, code: FailureCodes.rateLimited);
      throw AppFailure(e.message, code: FailureCodes.somethingWrong);
    }
  }

  Future<Map<String, dynamic>> _map(Future<Object?> Function() call) =>
      _guard(() async => Map<String, dynamic>.from((await call()) as Map));

  String _order(String orderId) =>
      '/v1/billing/orders/${Uri.encodeComponent(orderId)}';

  Future<List<BillingOrder>> _orders(String path,
          [Map<String, String>? query]) =>
      _guard(() async => [
            for (final raw in (await _api.get(path, query: query)) as List)
              BillingOrder.fromMap(
                  '${(raw as Map)['id']}', Map<String, dynamic>.from(raw)),
          ]);

  @override
  Stream<BillingCatalog> watchCatalog() => pollStream(
      () async => BillingCatalog.fromMap(
          await _map(() => _api.get('/v1/billing/catalog'))),
      pollEvery);

  /// The API answers for the person signed in; [landlordId] is that person.
  @override
  Stream<LandlordBilling> watchBilling(String landlordId) => pollStream(
      () async =>
          LandlordBilling.fromMap(await _map(() => _api.get('/v1/billing/me'))),
      pollEvery);

  @override
  Stream<List<BillingOrder>> watchOrders(String landlordId) => pollStream(
      () async => (await _orders('/v1/billing/orders')).take(50).toList(),
      pollEvery);

  @override
  Stream<List<BillingOrder>> watchAllOrders({OrderStatus? status}) =>
      pollStream(
          () async => (await _orders('/v1/billing/admin/orders',
                  status == null ? null : {'status': status.value}))
              .take(100)
              .toList(),
          pollEvery);

  @override
  Future<OrderResult> createOrder(
      {required String itemId, String? propertyId}) async {
    final r = await _map(() => _api.post('/v1/billing/orders',
        {'itemId': itemId, if (propertyId != null) 'propertyId': propertyId}));
    return OrderResult(
      orderId: '${r['orderId']}',
      status: OrderStatus.of(r['status']),
      finalPrice: (r['finalPrice'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> sendReceipt({
    required String landlordId,
    required String orderId,
    required List<int> bytes,
    required String fileName,
  }) async {
    final upload = this.upload;
    if (upload == null) {
      throw const AppFailure(
        'Receipt images are coming soon.',
        code: FailureCodes.somethingWrong,
      );
    }
    final path =
        await upload(landlordId: landlordId, bytes: bytes, fileName: fileName);
    await _guard(
        () => _api.post('${_order(orderId)}/receipt', {'receiptPath': path}));
  }

  @override
  Future<void> cancelOrder(String orderId) =>
      _guard(() => _api.post('${_order(orderId)}/cancel'));

  @override
  Future<void> approveOrder(String orderId) => _guard(
      () => _api.post('${_order(orderId)}/review', {'decision': 'approve'}));

  @override
  Future<void> rejectOrder(String orderId, String reason) =>
      _guard(() => _api.post('${_order(orderId)}/review',
          {'decision': 'reject', 'reason': reason}));

  @override
  Future<void> grant(
          {required String landlordId,
          required String itemId,
          String? propertyId,
          required String note}) =>
      _guard(() => _api.post('/v1/billing/grants', {
            'landlordId': landlordId,
            'itemId': itemId,
            if (propertyId != null) 'propertyId': propertyId,
            'note': note,
          }));

  @override
  Future<void> saveCatalog(BillingCatalog catalog) =>
      _guard(() => _api.put('/v1/billing/catalog', catalog.toMap()));

  @override
  Future<String> startOnlinePayment(String orderId) async {
    final r = await _map(() => _api.post('${_order(orderId)}/pay-online'));
    return '${r['url'] ?? ''}';
  }

  @override
  Future<bool> refundOrder(String orderId, String reason) async {
    final r = await _map(
        () => _api.post('${_order(orderId)}/refund', {'reason': reason}));
    return r['manual'] == true;
  }

  @override
  Future<PaymentCheck> paymentCheck({int days = 30}) async =>
      PaymentCheck.fromMap(await _map(() =>
          _api.get('/v1/billing/payment-report', query: {'days': '$days'})));

  @override
  Future<String> receiptUrl(String path) async {
    final urlOf = this.urlOf;
    if (urlOf == null) {
      throw const AppFailure(
        'Receipt images are coming soon.',
        code: FailureCodes.somethingWrong,
      );
    }
    return urlOf(path);
  }
}
