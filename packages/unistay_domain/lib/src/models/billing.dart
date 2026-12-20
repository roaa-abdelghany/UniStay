import 'json_utils.dart';

/// What a landlord can buy: a plan (more listing slots for a period) or a boost (one listing shown first).
enum BillingKind {
  plan,
  boost;

  static BillingKind of(Object? v) => v == 'boost' ? boost : plan;
}

/// One thing for sale. Prices are whole Egyptian pounds. The server works out the price of an order; the figures
/// here are what the apps show.
class BillingItem {
  const BillingItem({
    required this.id,
    required this.kind,
    required this.nameEn,
    this.nameAr = '',
    required this.priceEgp,
    required this.periodDays,
    this.listingSlots = 0,
    this.photoLimit = 0,
    this.videoAllowed = false,
    this.active = true,
    this.sort = 0,
  });

  final String id;
  final BillingKind kind;
  final String nameEn;
  final String nameAr;
  final int priceEgp;
  final int periodDays;
  final int listingSlots;
  final int photoLimit;
  final bool videoAllowed;
  final bool active;
  final int sort;

  /// The name in [arabic] or English; English when there is no Arabic one.
  String name({required bool arabic}) => arabic && nameAr.isNotEmpty ? nameAr : nameEn;

  factory BillingItem.fromMap(Map<String, dynamic> m) => BillingItem(
        id: readString(m['id']),
        kind: BillingKind.of(m['kind']),
        nameEn: readString(m['nameEn']),
        nameAr: readString(m['nameAr']),
        priceEgp: readInt(m['priceEgp']),
        periodDays: readInt(m['periodDays'], 1),
        listingSlots: readInt(m['listingSlots']),
        photoLimit: readInt(m['photoLimit']),
        videoAllowed: readBool(m['videoAllowed']),
        active: readBool(m['active'], true),
        sort: readInt(m['sort']),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind.name,
        'nameEn': nameEn,
        'nameAr': nameAr,
        'priceEgp': priceEgp,
        'periodDays': periodDays,
        'listingSlots': listingSlots,
        'photoLimit': photoLimit,
        'videoAllowed': videoAllowed,
        'active': active,
        'sort': sort,
      };

  BillingItem copyWith({
    String? id,
    String? nameEn,
    String? nameAr,
    int? priceEgp,
    int? periodDays,
    int? listingSlots,
    int? photoLimit,
    bool? videoAllowed,
    bool? active,
  }) =>
      BillingItem(
        id: id ?? this.id,
        kind: kind,
        nameEn: nameEn ?? this.nameEn,
        nameAr: nameAr ?? this.nameAr,
        priceEgp: priceEgp ?? this.priceEgp,
        periodDays: periodDays ?? this.periodDays,
        listingSlots: listingSlots ?? this.listingSlots,
        photoLimit: photoLimit ?? this.photoLimit,
        videoAllowed: videoAllowed ?? this.videoAllowed,
        active: active ?? this.active,
        sort: sort,
      );
}

/// An offer an administrator runs: usage free, or a percentage off, for chosen items and dates.
class BillingOffer {
  const BillingOffer({
    required this.id,
    required this.labelEn,
    this.labelAr = '',
    required this.free,
    this.percent = 100,
    this.appliesTo = const [],
    this.startsAt = 0,
    this.endsAt = 0,
    this.active = true,
  });

  final String id;
  final String labelEn;
  final String labelAr;

  /// Free of charge (else [percent] off).
  final bool free;
  final int percent;

  /// Item ids it covers; empty: every item.
  final List<String> appliesTo;

  /// Milliseconds; 0 for "no start" and "no end".
  final int startsAt;
  final int endsAt;
  final bool active;

  String label({required bool arabic}) => arabic && labelAr.isNotEmpty ? labelAr : labelEn;

  /// Whether it runs at [now] (milliseconds) for [itemId]. The server applies the same rule.
  bool runsFor(String itemId, int now) =>
      active &&
      (appliesTo.isEmpty || appliesTo.contains(itemId)) &&
      (startsAt == 0 || startsAt <= now) &&
      (endsAt == 0 || now < endsAt);

  factory BillingOffer.fromMap(Map<String, dynamic> m) => BillingOffer(
        id: readString(m['id']),
        labelEn: readString(m['labelEn']),
        labelAr: readString(m['labelAr']),
        free: m['mode'] == 'free',
        percent: readInt(m['percent'], 100),
        appliesTo: [for (final v in (m['appliesTo'] is List ? m['appliesTo'] as List : const [])) '$v'],
        startsAt: readInt(m['startsAt']),
        endsAt: readInt(m['endsAt']),
        active: readBool(m['active'], true),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'labelEn': labelEn,
        'labelAr': labelAr,
        'mode': free ? 'free' : 'percentOff',
        if (!free) 'percent': percent,
        'appliesTo': appliesTo,
        'startsAt': startsAt,
        'endsAt': endsAt,
        'active': active,
      };
}

/// What an item costs now.
class BillingPrice {
  const BillingPrice({required this.listPrice, required this.finalPrice, this.offer});

  final int listPrice;
  final int finalPrice;

  /// The offer that lowered it, if any.
  final BillingOffer? offer;

  bool get isFree => finalPrice == 0;
}

class BillingPayment {
  const BillingPayment({
    this.instructionsEn = '',
    this.instructionsAr = '',
    this.walletNumber = '',
    this.instapayHandle = '',
    this.onlineEnabled = false,
  });

  final String instructionsEn;
  final String instructionsAr;
  final String walletNumber;
  final String instapayHandle;

  /// Landlords may pay by card or wallet on the provider's page. Needs the provider's settings on the server too.
  final bool onlineEnabled;

  String instructions({required bool arabic}) => arabic && instructionsAr.isNotEmpty ? instructionsAr : instructionsEn;

  factory BillingPayment.fromMap(Object? v) {
    final m = v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};
    return BillingPayment(
      instructionsEn: readString(m['instructionsEn']),
      instructionsAr: readString(m['instructionsAr']),
      walletNumber: readString(m['walletNumber']),
      instapayHandle: readString(m['instapayHandle']),
      onlineEnabled: readBool(m['onlineEnabled']),
    );
  }

  Map<String, dynamic> toMap() => {
        'instructionsEn': instructionsEn,
        'instructionsAr': instructionsAr,
        'walletNumber': walletNumber,
        'instapayHandle': instapayHandle,
        'onlineEnabled': onlineEnabled,
      };
}

/// The catalog an administrator keeps: items, the free tier, offers and how to pay.
class BillingCatalog {
  const BillingCatalog({
    this.items = const [],
    this.freeTierOn = false,
    this.freeListings = 3,
    this.offers = const [],
    this.payment = const BillingPayment(),
  });

  final List<BillingItem> items;

  /// With the free tier on, a landlord may show [freeListings] listings free and needs a plan for more. Off: no limit.
  final bool freeTierOn;
  final int freeListings;
  final List<BillingOffer> offers;
  final BillingPayment payment;

  List<BillingItem> get plans => _sorted(BillingKind.plan);
  List<BillingItem> get boosts => _sorted(BillingKind.boost);

  List<BillingItem> _sorted(BillingKind kind) =>
      items.where((i) => i.kind == kind && i.active).toList()..sort((a, b) => a.sort.compareTo(b.sort));

  /// The price of [item] at [now]: the running offer that takes most off (the earlier one wins a tie).
  BillingPrice priceOf(BillingItem item, int now) {
    BillingOffer? best;
    var bestOff = 0;
    for (final o in offers) {
      if (!o.runsFor(item.id, now)) continue;
      final off = o.free ? item.priceEgp : (item.priceEgp * o.percent ~/ 100);
      if (off > bestOff) {
        best = o;
        bestOff = off;
      }
    }
    return BillingPrice(listPrice: item.priceEgp, finalPrice: item.priceEgp - bestOff, offer: best);
  }

  factory BillingCatalog.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const BillingCatalog();
    final free = m['freeTier'] is Map ? Map<String, dynamic>.from(m['freeTier'] as Map) : const <String, dynamic>{};
    List<Map<String, dynamic>> list(Object? v) =>
        v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];
    return BillingCatalog(
      items: list(m['items']).map(BillingItem.fromMap).toList(),
      freeTierOn: readBool(free['enabled']),
      freeListings: readInt(free['freeListings'], 3),
      offers: list(m['offers']).map(BillingOffer.fromMap).toList(),
      payment: BillingPayment.fromMap(m['payment']),
    );
  }

  /// The map the `setCatalog` function takes.
  Map<String, dynamic> toMap() => {
        'items': [for (final i in items) i.toMap()],
        'freeTier': {'enabled': freeTierOn, 'freeListings': freeListings},
        'offers': [for (final o in offers) o.toMap()],
        'payment': payment.toMap(),
      };

  BillingCatalog copyWith({
    List<BillingItem>? items,
    bool? freeTierOn,
    int? freeListings,
    List<BillingOffer>? offers,
    BillingPayment? payment,
  }) =>
      BillingCatalog(
        items: items ?? this.items,
        freeTierOn: freeTierOn ?? this.freeTierOn,
        freeListings: freeListings ?? this.freeListings,
        offers: offers ?? this.offers,
        payment: payment ?? this.payment,
      );
}

enum OrderStatus {
  pendingPayment('pending_payment'),
  awaitingReview('awaiting_review'),
  paid('paid'),
  rejected('rejected'),
  cancelled('cancelled'),
  refunded('refunded');

  const OrderStatus(this.value);
  final String value;

  static OrderStatus of(Object? v) => values.firstWhere((s) => s.value == v, orElse: () => pendingPayment);

  /// Still waiting for the landlord or an administrator.
  bool get isOpen => this == pendingPayment || this == awaitingReview;
}

/// A purchase.
class BillingOrder {
  const BillingOrder({
    required this.id,
    required this.landlordId,
    required this.itemId,
    required this.kind,
    required this.itemNameEn,
    this.itemNameAr = '',
    this.propertyId = '',
    required this.listPrice,
    required this.finalPrice,
    this.offerLabelEn = '',
    this.offerLabelAr = '',
    required this.status,
    this.provider = 'manual',
    this.receiptPath = '',
    this.receiptNo = '',
    this.reason = '',
    required this.createdAt,
    this.paidAt = 0,
  });

  final String id;
  final String landlordId;
  final String itemId;
  final BillingKind kind;
  final String itemNameEn;
  final String itemNameAr;
  final String propertyId;
  final int listPrice;
  final int finalPrice;
  final String offerLabelEn;
  final String offerLabelAr;
  final OrderStatus status;

  /// manual, free or gift (later: paymob).
  final String provider;
  final String receiptPath;
  final String receiptNo;

  /// Why an administrator rejected it.
  final String reason;
  final int createdAt;
  final int paidAt;

  String itemName({required bool arabic}) => arabic && itemNameAr.isNotEmpty ? itemNameAr : itemNameEn;
  String offerLabel({required bool arabic}) => arabic && offerLabelAr.isNotEmpty ? offerLabelAr : offerLabelEn;

  factory BillingOrder.fromMap(String id, Map<String, dynamic> m) {
    final decision = m['decision'] is Map ? Map<String, dynamic>.from(m['decision'] as Map) : const <String, dynamic>{};
    return BillingOrder(
      id: id,
      landlordId: readString(m['landlordId']),
      itemId: readString(m['itemId']),
      kind: BillingKind.of(m['itemKind']),
      itemNameEn: readString(m['itemNameEn']),
      itemNameAr: readString(m['itemNameAr']),
      propertyId: readString(m['propertyId']),
      listPrice: readInt(m['listPrice']),
      finalPrice: readInt(m['finalPrice']),
      offerLabelEn: readString(m['offerLabelEn']),
      offerLabelAr: readString(m['offerLabelAr']),
      status: OrderStatus.of(m['status']),
      provider: readString(m['provider'], 'manual'),
      receiptPath: readString(m['receiptPath']),
      receiptNo: readString(m['receiptNo']),
      reason: readString(decision['reason']),
      createdAt: readMillis(m['createdAt']),
      paidAt: readMillis(m['paidAt']),
    );
  }
}

/// A landlord's plan and where their listings stand against it.
class LandlordBilling {
  const LandlordBilling({
    this.planId = '',
    this.planName = '',
    this.planSlots = 0,
    this.planEndsAt = 0,
    this.graceUntil = 0,
  });

  final String planId;
  final String planName;
  final int planSlots;
  final int planEndsAt;

  /// When listings over the allowance will be paused (0: nothing is over).
  final int graceUntil;

  bool runsAt(int now) => planId.isNotEmpty && planEndsAt > now;

  factory LandlordBilling.fromMap(Map<String, dynamic>? m) => m == null
      ? const LandlordBilling()
      : LandlordBilling(
          planId: readString(m['planId']),
          planName: readString(m['planName']),
          planSlots: readInt(m['planSlots']),
          planEndsAt: readMillis(m['planEndsAt']),
          graceUntil: readMillis(m['graceUntil']),
        );

  /// How many listings may be shown now with [catalog]; null when nothing is limited.
  int? allowed(BillingCatalog catalog, int now) =>
      catalog.freeTierOn ? catalog.freeListings + (runsAt(now) ? planSlots : 0) : null;
}

/// What the server answers to a new order.
class OrderResult {
  const OrderResult({required this.orderId, required this.status, required this.finalPrice});

  final String orderId;
  final OrderStatus status;
  final int finalPrice;
}

/// Landlord billing: the catalog, orders and plans. Every change goes through the server.
abstract interface class BillingRepository {
  Stream<BillingCatalog> watchCatalog();
  Stream<LandlordBilling> watchBilling(String landlordId);
  Stream<List<BillingOrder>> watchOrders(String landlordId);

  /// Administrators: the newest orders, optionally only [status].
  Stream<List<BillingOrder>> watchAllOrders({OrderStatus? status});

  Future<OrderResult> createOrder({required String itemId, String? propertyId});

  /// Stores the receipt picture and tells the server it is there.
  Future<void> sendReceipt({required String landlordId, required String orderId, required List<int> bytes, required String fileName});
  Future<void> cancelOrder(String orderId);

  /// Administrators.
  Future<void> approveOrder(String orderId);
  Future<void> rejectOrder(String orderId, String reason);
  Future<void> grant({required String landlordId, required String itemId, String? propertyId, required String note});
  Future<void> saveCatalog(BillingCatalog catalog);

  /// A link to look at a receipt picture (administrators and its landlord).
  Future<String> receiptUrl(String path);

  /// A landlord: the provider's checkout page for an order waiting for payment.
  Future<String> startOnlinePayment(String orderId);

  /// An administrator: gives a paid order's money back and ends what it bought. True when the money must be sent
  /// back by hand (the order was paid by transfer).
  Future<bool> refundOrder(String orderId, String reason);

  /// An administrator: the provider's payments of the last [days] days checked against the orders.
  Future<PaymentCheck> paymentCheck({int days = 30});
}

/// One thing in the payment check that a person should look at.
class PaymentIssue {
  const PaymentIssue({required this.orderId, required this.what, this.amountEgp = 0, this.transactionId = ''});

  final String orderId;

  /// `unpaid` (money taken, order not paid), `missing` (order paid, no payment), `amount` (they differ),
  /// or the server's flag for a payment it did not apply.
  final String what;
  final int amountEgp;
  final String transactionId;
}

/// The provider's payments against our orders over a window.
class PaymentCheck {
  const PaymentCheck({
    this.days = 30,
    this.orders = 0,
    this.payments = 0,
    this.matched = 0,
    this.paidEgp = 0,
    this.issues = const [],
    this.truncated = false,
  });

  final int days;
  final int orders;
  final int payments;
  final int matched;
  final int paidEgp;
  final List<PaymentIssue> issues;

  /// More than the check can read in one go; it covers only the newest.
  final bool truncated;

  bool get clean => issues.isEmpty;

  factory PaymentCheck.fromMap(Map<String, dynamic> m) {
    List<Map<String, dynamic>> list(Object? v) =>
        v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];
    return PaymentCheck(
      days: readInt(m['days']),
      orders: readInt(m['orders']),
      payments: readInt(m['payments']),
      matched: readInt(m['matched']),
      paidEgp: readInt(m['paidEgp']),
      truncated: readBool(m['truncated']),
      issues: [
        for (final e in list(m['unpaidPayments']))
          PaymentIssue(orderId: readString(e['orderId']), what: 'unpaid', amountEgp: readInt(e['paidEgp']), transactionId: readString(e['transactionId'])),
        for (final e in list(m['missingPayments']))
          PaymentIssue(orderId: readString(e['orderId']), what: 'missing', amountEgp: readInt(e['amountEgp'])),
        for (final e in list(m['amountMismatches']))
          PaymentIssue(orderId: readString(e['orderId']), what: 'amount', amountEgp: readInt(e['paidEgp']), transactionId: readString(e['transactionId'])),
        for (final e in list(m['flagged']))
          PaymentIssue(orderId: readString(e['orderId']), what: readString(e['flag']), amountEgp: readInt(e['amountEgp']), transactionId: readString(e['transactionId'])),
      ],
    );
  }
}
