import '../models/billing.dart';

/// Money taken in over a period, from the paid orders.
class RevenueSummary {
  const RevenueSummary({
    required this.today,
    required this.last7Days,
    required this.last30Days,
    required this.paidOrders,
    required this.byItem,
    required this.givenAway,
  });

  /// Whole pounds actually paid (free, gift and offer-free orders add nothing).
  final int today;
  final int last7Days;
  final int last30Days;

  /// Paid orders that cost money, all periods given.
  final int paidOrders;

  /// Pounds paid per item name over the last 30 days, biggest first.
  final List<MapEntry<String, int>> byItem;

  /// What offers and free grants gave up over the last 30 days: list price minus price paid.
  final int givenAway;
}

const _day = 24 * 60 * 60 * 1000;

/// Works out [RevenueSummary] at [now] (milliseconds) from [orders]; only paid ones count. A day is the last 24 hours.
RevenueSummary revenueOf(List<BillingOrder> orders, int now) {
  var today = 0, week = 0, month = 0, count = 0, given = 0;
  final byItem = <String, int>{};
  for (final o in orders) {
    if (o.status != OrderStatus.paid) continue;
    final at = o.paidAt == 0 ? o.createdAt : o.paidAt;
    final age = now - at;
    if (o.finalPrice > 0) count++;
    if (age < 0 || age >= 30 * _day) continue;
    month += o.finalPrice;
    given += o.listPrice - o.finalPrice;
    if (o.finalPrice > 0) byItem.update(o.itemNameEn, (v) => v + o.finalPrice, ifAbsent: () => o.finalPrice);
    if (age < 7 * _day) week += o.finalPrice;
    if (age < _day) today += o.finalPrice;
  }
  final sorted = byItem.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return RevenueSummary(today: today, last7Days: week, last30Days: month, paidOrders: count, byItem: sorted, givenAway: given);
}
