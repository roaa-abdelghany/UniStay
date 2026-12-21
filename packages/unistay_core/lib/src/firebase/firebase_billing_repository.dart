import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'firestore_repositories.dart' show imageContentType;

/// Billing on Firebase: the catalog, orders and plans are read from Firestore (firestore.rules lets no client write
/// them), and every change goes through a Cloud Function (functions/lib/billing-calls.js), which prices the order
/// itself. Receipt pictures go to Storage under `receipts/{uid}/`.
class FirebaseBillingRepository implements BillingRepository {
  FirebaseBillingRepository({FirebaseFirestore? firestore, FirebaseFunctions? functions, FirebaseStorage? storage})
      : _firestore = firestore,
        _functions = functions,
        _storage = storage;

  final FirebaseFirestore? _firestore;
  final FirebaseFunctions? _functions;
  final FirebaseStorage? _storage;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  Future<Map> _call(String name, Map<String, Object?> data) async {
    try {
      final result = await (_functions ?? FirebaseFunctions.instance)
          .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
          .call<Object?>(data);
      final body = result.data;
      return body is Map ? body : const {};
    } on FirebaseFunctionsException catch (e) {
      throw _failure(e);
    }
  }

  /// The server's refusal, as a failure the screen can show. `message` is the server's English text.
  static AppFailure _failure(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return const AppFailure('Network problem. Please try again.', code: FailureCodes.networkFailed);
      case 'resource-exhausted':
        return AppFailure(e.message ?? 'Too many open orders.', code: FailureCodes.rateLimited);
      default:
        return AppFailure(e.message ?? 'Something went wrong. Please try again.', code: FailureCodes.somethingWrong);
    }
  }

  @override
  Stream<BillingCatalog> watchCatalog() =>
      _db.doc('billingCatalog/config').snapshots().map((s) => BillingCatalog.fromMap(s.data()));

  @override
  Stream<LandlordBilling> watchBilling(String landlordId) =>
      _db.doc('landlordBilling/$landlordId').snapshots().map((s) => LandlordBilling.fromMap(s.data()));

  static List<BillingOrder> _orders(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) BillingOrder.fromMap(d.id, d.data())];

  @override
  Stream<List<BillingOrder>> watchOrders(String landlordId) => _db
      .collection('orders')
      .where('landlordId', isEqualTo: landlordId)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map(_orders);

  @override
  Stream<List<BillingOrder>> watchAllOrders({OrderStatus? status}) {
    Query<Map<String, dynamic>> q = _db.collection('orders');
    if (status != null) q = q.where('status', isEqualTo: status.value);
    return q.orderBy('createdAt', descending: true).limit(100).snapshots().map(_orders);
  }

  @override
  Future<OrderResult> createOrder({required String itemId, String? propertyId}) async {
    final r = await _call('createOrder', {'itemId': itemId, if (propertyId != null) 'propertyId': propertyId});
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
    final path = await uploadReceipt(landlordId: landlordId, bytes: bytes, fileName: fileName);
    await _call('attachReceipt', {'orderId': orderId, 'receiptPath': path});
  }

  /// Checks a receipt picture and stores it; returns its path. Pictures stay in Storage whichever server keeps the orders.
  Future<String> uploadReceipt({required String landlordId, required List<int> bytes, required String fileName}) async {
    final type = imageContentType(fileName);
    if (type == null || type == 'image/gif') {
      throw const AppFailure('Please choose a JPG, PNG or WebP image.', code: FailureCodes.photoType);
    }
    if (bytes.length >= 5 * 1024 * 1024) {
      throw const AppFailure('Photos must be smaller than 5 MB.', code: FailureCodes.photoTooLarge);
    }
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = 'receipts/$landlordId/${DateTime.now().millisecondsSinceEpoch}_$safe';
    try {
      await (_storage ?? FirebaseStorage.instance)
          .ref(path)
          .putData(bytes is Uint8List ? bytes : Uint8List.fromList(bytes), SettableMetadata(contentType: type));
    } on FirebaseException {
      throw const AppFailure('The upload failed. Please try again.', code: FailureCodes.uploadFailed);
    }
    return path;
  }

  @override
  Future<void> cancelOrder(String orderId) async {
    await _call('cancelOrder', {'orderId': orderId});
  }

  @override
  Future<void> approveOrder(String orderId) async {
    await _call('reviewOrder', {'orderId': orderId, 'decision': 'approve'});
  }

  @override
  Future<void> rejectOrder(String orderId, String reason) async {
    await _call('reviewOrder', {'orderId': orderId, 'decision': 'reject', 'reason': reason});
  }

  @override
  Future<void> grant({
    required String landlordId,
    required String itemId,
    String? propertyId,
    required String note,
  }) async {
    await _call('grantEntitlement', {
      'landlordId': landlordId,
      'itemId': itemId,
      if (propertyId != null) 'propertyId': propertyId,
      'note': note,
    });
  }

  @override
  Future<void> saveCatalog(BillingCatalog catalog) async {
    await _call('setCatalog', catalog.toMap());
  }

  @override
  Future<String> startOnlinePayment(String orderId) async {
    final r = await _call('startOnlinePayment', {'orderId': orderId});
    return '${r['url'] ?? ''}';
  }

  @override
  Future<bool> refundOrder(String orderId, String reason) async {
    final r = await _call('refundOrder', {'orderId': orderId, 'reason': reason});
    return r['manual'] == true;
  }

  @override
  Future<PaymentCheck> paymentCheck({int days = 30}) async =>
      PaymentCheck.fromMap(Map<String, dynamic>.from(await _call('paymentReport', {'days': days})));

  @override
  Future<String> receiptUrl(String path) => (_storage ?? FirebaseStorage.instance).ref(path).getDownloadURL();
}
