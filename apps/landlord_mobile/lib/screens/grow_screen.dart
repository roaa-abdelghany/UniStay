import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/landlord_state.dart';

/// "Grow": what a landlord can buy (plans for more listings, boosts that show a listing first), what they have
/// bought and where each payment stands. Prices come from the catalog the administrators keep; the server works out
/// every price again when an order is made.
class GrowScreen extends StatefulWidget {
  const GrowScreen({super.key, this.openUrl});

  /// Opens the payment page. The phone's browser unless a test gives another.
  final Future<bool> Function(Uri url)? openUrl;

  @override
  State<GrowScreen> createState() => _GrowScreenState();
}

class _GrowScreenState extends State<GrowScreen> {
  late final BillingRepository? _billing = context.services.billing;
  late final String _uid = context.read<SessionCubit>().state.profile?.id ?? '';
  final _subs = <StreamSubscription<Object?>>[];
  BillingCatalog? _catalog;
  LandlordBilling _mine = const LandlordBilling();
  List<BillingOrder> _orders = const [];
  bool _failed = false;
  String? _boostFor;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final b = _billing;
    if (b == null) return;
    // Held here, not read through StreamBuilders: the list below is built lazily, and a snapshot stream cannot be
    // listened to again after its listener left.
    void failed(Object _) => mounted ? setState(() => _failed = true) : null;
    _subs.add(b.watchCatalog().listen((c) => setState(() => _catalog = c), onError: failed));
    _subs.add(b.watchBilling(_uid).listen((m) => setState(() => _mine = m), onError: failed));
    _subs.add(b.watchOrders(_uid).listen((o) => setState(() => _orders = o), onError: failed));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  bool get _ar => context.l10n.localeName.startsWith('ar');
  String t(String en, String ar) => _ar ? ar : en;

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, t('Something went wrong. Please try again.', 'حدث خطأ. حاول مرة أخرى.'), ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buy(BillingItem item, BillingCatalog catalog, {String? propertyId}) => _run(() async {
        final result = await _billing!.createOrder(itemId: item.id, propertyId: propertyId);
        if (!mounted) return;
        if (result.status == OrderStatus.paid) {
          showToast(context, t('Activated. Nothing to pay.', 'تم التفعيل. لا يوجد شيء للدفع.'));
        } else {
          showToast(context, t('Order created. Pay, then send the receipt below.', 'تم إنشاء الطلب. ادفع ثم أرسل الإيصال بالأسفل.'));
        }
      });

  Future<void> _payOnline(BillingOrder order) => _run(() async {
        final url = await _billing!.startOnlinePayment(order.id);
        final uri = Uri.tryParse(url);
        // Only the payment page over a secure link is ever opened.
        if (uri == null || uri.scheme != 'https') {
          throw const AppFailure('The payment page could not be opened.');
        }
        final opened = await (widget.openUrl ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);
        if (!mounted) return;
        showToast(
          context,
          opened
              ? t('Finish paying on the page that opened. This order updates by itself.', 'أكمل الدفع في الصفحة التي فُتحت. سيتحدث الطلب تلقائيا.')
              : t('Could not open the payment page.', 'تعذر فتح صفحة الدفع.'),
          opened ? ToastType.info : ToastType.error,
        );
      });

  Future<void> _sendReceipt(BillingOrder order) => _run(() async {
        final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
        if (file == null) return;
        await _billing!.sendReceipt(
          landlordId: _uid,
          orderId: order.id,
          bytes: await file.readAsBytes(),
          fileName: file.name,
        );
        if (mounted) showToast(context, t('Receipt sent. We will review it soon.', 'تم إرسال الإيصال. سنراجعه قريبا.'));
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(SharedRoutes.profile)),
        title: Text(t('Grow your listings', 'نمّي إعلاناتك')),
      ),
      body: _billing == null || _failed
          ? Center(child: Text(l.failureSomethingWrong))
          : _catalog == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _status(_catalog!, _mine, p),
                    const SizedBox(height: 16),
                    ..._section(t('Plans', 'الباقات'), t('Show more listings at once.', 'اعرض إعلانات أكثر في نفس الوقت.'),
                        [for (final i in _catalog!.plans) _itemCard(i, _catalog!, p)], t('No plans for sale yet.', 'لا توجد باقات حاليا.')),
                    ..._boostSection(_catalog!, p),
                    ..._ordersSection(_catalog!, p),
                  ],
                ),
    );
  }

  Widget _status(BillingCatalog catalog, LandlordBilling mine, UniPalette p) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final listings = context.watch<LandlordPropertiesCubit>().state.items;
    final paused = listings.where((x) => x.paused).length;
    final live = listings.length - paused;
    final allowed = mine.allowed(catalog, now);
    final running = mine.runsAt(now);
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            running ? t('Plan: ${mine.planName}', 'الباقة: ${mine.planName}') : t('Free plan', 'الباقة المجانية'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            allowed == null
                ? t('$live listings shown. There is no limit right now.', '$live إعلانات ظاهرة. لا يوجد حد حاليا.')
                : t('$live of $allowed listings shown.', '$live من $allowed إعلانات ظاهرة.'),
            style: TextStyle(color: p.textSecondary),
          ),
          if (running)
            Text(t('Ends ${formatDate(mine.planEndsAt)}', 'تنتهي ${formatDate(mine.planEndsAt)}'), style: TextStyle(color: p.textSecondary)),
          if (paused > 0)
            _note(Icons.pause_circle_outline, t('$paused listing(s) are paused. Nothing was deleted: renew a plan to show them again.', '$paused إعلان متوقف. لم يُحذف شيء: جدّد الباقة لإظهارها من جديد.')),
          if (mine.graceUntil > now)
            _note(Icons.schedule, t('Some listings will be paused on ${formatDate(mine.graceUntil)} unless you renew or upgrade.', 'سيتم إيقاف بعض الإعلانات في ${formatDate(mine.graceUntil)} ما لم تجدد أو ترقّي.')),
        ],
      ),
    );
  }

  Widget _note(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );

  List<Widget> _section(String title, String hint, List<Widget> cards, String empty) => [
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(hint, style: TextStyle(color: context.palette.textSecondary)),
        const SizedBox(height: 10),
        if (cards.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(empty)) else ...cards,
        const SizedBox(height: 16),
      ];

  Widget _itemCard(BillingItem item, BillingCatalog catalog, UniPalette p, {String? propertyId}) {
    final price = catalog.priceOf(item, DateTime.now().millisecondsSinceEpoch);
    final offer = price.offer;
    final facts = [
      t('${item.periodDays} days', '${item.periodDays} يوم'),
      if (item.kind == BillingKind.plan) t('${item.listingSlots} more listings', '${item.listingSlots} إعلانات إضافية'),
      if (item.photoLimit > 0) t('${item.photoLimit} photos each', '${item.photoLimit} صورة لكل إعلان'),
      if (item.videoAllowed) t('Video', 'فيديو'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(item.name(arabic: _ar), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              if (offer != null)
                Pill(label: offer.label(arabic: _ar), background: AppColors.primary, foreground: Colors.white, fontSize: 12),
            ]),
            const SizedBox(height: 4),
            Text(facts.join(' · '), style: TextStyle(color: p.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (price.finalPrice != price.listPrice)
                  Text(formatEgp(price.listPrice),
                      style: TextStyle(decoration: TextDecoration.lineThrough, color: p.textSecondary)),
                Text(price.isFree ? t('Free', 'مجاني') : formatEgp(price.finalPrice),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: PrimaryButton(
                key: ValueKey('buy-${item.id}'),
                label: price.isFree ? t('Activate', 'فعّل') : t('Buy', 'اشترِ'),
                expand: false,
                height: 42,
                loading: _busy,
                onPressed: _busy || (item.kind == BillingKind.boost && propertyId == null)
                    ? null
                    : () => _buy(item, catalog, propertyId: propertyId),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _boostSection(BillingCatalog catalog, UniPalette p) {
    final listings = [for (final x in context.watch<LandlordPropertiesCubit>().state.items) if (!x.hidden) x];
    if (_boostFor != null && !listings.any((x) => x.id == _boostFor)) _boostFor = null;
    return _section(
      t('Boost a listing', 'ميّز إعلانا'),
      t('A boosted listing is shown first and labelled Featured.', 'الإعلان المميز يظهر أولا وعليه علامة مميز.'),
      [
        if (listings.isNotEmpty && catalog.boosts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DropdownButtonFormField<String>(
              key: const ValueKey('boostListing'),
              initialValue: _boostFor,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('Listing', 'الإعلان')),
              items: [for (final x in listings) DropdownMenuItem(value: x.id, child: Text(x.title, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _boostFor = v),
            ),
          ),
        if (listings.isNotEmpty) for (final i in catalog.boosts) _itemCard(i, catalog, p, propertyId: _boostFor),
      ],
      listings.isEmpty ? t('Add a listing first.', 'أضف إعلانا أولا.') : t('No boosts for sale yet.', 'لا توجد خدمات تمييز حاليا.'),
    );
  }

  List<Widget> _ordersSection(BillingCatalog catalog, UniPalette p) => [
        Text(t('My orders', 'طلباتي'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (_orders.isEmpty)
          Text(t('No orders yet.', 'لا توجد طلبات بعد.'))
        else
          for (final o in _orders) _orderCard(o, catalog, p),
      ];

  Widget _orderCard(BillingOrder o, BillingCatalog catalog, UniPalette p) {
    final (label, color) = switch (o.status) {
      OrderStatus.pendingPayment => (t('Waiting for payment', 'في انتظار الدفع'), Colors.orange.shade800),
      OrderStatus.awaitingReview => (t('Receipt under review', 'الإيصال قيد المراجعة'), Colors.blue.shade700),
      OrderStatus.paid => (t('Paid', 'تم الدفع'), Colors.green.shade700),
      OrderStatus.rejected => (t('Not accepted', 'غير مقبول'), Colors.red.shade700),
      OrderStatus.cancelled => (t('Cancelled', 'ملغي'), p.textSecondary),
      OrderStatus.refunded => (t('Refunded', 'تم الرد'), p.textSecondary),
    };
    final pay = catalog.payment;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        key: ValueKey('order-${o.id}'),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(o.itemName(arabic: _ar), style: const TextStyle(fontWeight: FontWeight.w800))),
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 4),
            Text('${o.finalPrice == 0 ? t('Free', 'مجاني') : formatEgp(o.finalPrice)} · ${formatDate(o.createdAt)}',
                style: TextStyle(color: p.textSecondary)),
            if (o.status == OrderStatus.paid && o.receiptNo.isNotEmpty)
              Text(t('Receipt ${o.receiptNo}', 'إيصال ${o.receiptNo}'), style: TextStyle(color: p.textSecondary)),
            if (o.status == OrderStatus.rejected && o.reason.isNotEmpty) Text(o.reason, style: TextStyle(color: color)),
            if (o.status.isOpen && o.finalPrice > 0) ...[
              if (o.status == OrderStatus.pendingPayment && pay.onlineEnabled) ...[
                const SizedBox(height: 8),
                PrimaryButton(
                  key: ValueKey('online-${o.id}'),
                  label: t('Pay ${formatEgp(o.finalPrice)} online', 'ادفع ${formatEgp(o.finalPrice)} أونلاين'),
                  icon: Icons.lock_outline,
                  height: 44,
                  onPressed: _busy ? null : () => _payOnline(o),
                ),
                const SizedBox(height: 4),
                Text(t('Or pay by transfer:', 'أو ادفع بالتحويل:'), style: TextStyle(color: p.textSecondary)),
              ],
              const SizedBox(height: 8),
              Text(t('Pay ${formatEgp(o.finalPrice)} to:', 'ادفع ${formatEgp(o.finalPrice)} إلى:'), style: const TextStyle(fontWeight: FontWeight.w700)),
              if (pay.walletNumber.isNotEmpty) SelectableText(t('Wallet: ${pay.walletNumber}', 'المحفظة: ${pay.walletNumber}')),
              if (pay.instapayHandle.isNotEmpty) SelectableText('InstaPay: ${pay.instapayHandle}'),
              if (pay.instructions(arabic: _ar).isNotEmpty) Text(pay.instructions(arabic: _ar)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: PrimaryButton(
                    key: ValueKey('receipt-${o.id}'),
                    label: o.status == OrderStatus.pendingPayment ? t('Send receipt', 'أرسل الإيصال') : t('Send another receipt', 'أرسل إيصالا آخر'),
                    icon: Icons.upload_file_outlined,
                    height: 44,
                    onPressed: _busy ? null : () => _sendReceipt(o),
                  ),
                ),
                if (o.status == OrderStatus.pendingPayment)
                  TextButton(
                    key: ValueKey('cancel-${o.id}'),
                    onPressed: _busy ? null : () => _run(() => _billing!.cancelOrder(o.id)),
                    child: Text(t('Cancel', 'إلغاء')),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
