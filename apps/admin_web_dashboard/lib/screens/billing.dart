import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';

/// Money: the queue of receipts to approve, the prices and offers, what came in, and gifts. Every change goes
/// through the server (functions/lib/billing-calls.js), which logs it.
class BillingScreen extends StatefulWidget {
  const BillingScreen(
      {super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final billing = widget.services.billing;
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    if (billing == null) {
      return Center(child: Text(context.l10n.failureSomethingWrong));
    }
    return AdminBody(
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: [
              Tab(text: t('Orders', 'الطلبات')),
              Tab(text: t('Pricing & offers', 'الأسعار والعروض')),
              Tab(text: t('Revenue', 'الإيرادات')),
              Tab(text: t('Gift', 'إهداء')),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _OrdersTab(billing: billing),
                _PricingTab(billing: billing),
                _RevenueTab(billing: billing),
                _GiftTab(billing: billing),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

bool _arabic(BuildContext c) => c.l10n.localeName.startsWith('ar');

Future<void> _guard(BuildContext context, Future<void> Function() job,
    {String? done}) async {
  try {
    await job();
    if (context.mounted && done != null) showToast(context, done);
  } on AppFailure catch (e) {
    // The server's English reason is the most useful text for an administrator.
    if (context.mounted) showToast(context, e.message, ToastType.error);
  } catch (_) {
    if (context.mounted) {
      showToast(context, context.l10n.failureSomethingWrong, ToastType.error);
    }
  }
}

// ---- Orders ----

class _OrdersTab extends StatefulWidget {
  const _OrdersTab({required this.billing});

  final BillingRepository billing;

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  OrderStatus? _status = OrderStatus.awaitingReview;
  StreamSubscription<List<BillingOrder>>? _sub;
  List<BillingOrder>? _orders;
  bool _failed = false;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _listen() {
    _sub?.cancel();
    _orders = null;
    _failed = false;
    _sub = widget.billing.watchAllOrders(status: _status).listen(
          (o) => mounted ? setState(() => _orders = o) : null,
          onError: (_) => mounted ? setState(() => _failed = true) : null,
        );
  }

  void _filter(OrderStatus? s) => setState(() {
        _status = s;
        _listen();
      });

  Future<void> _decide(BillingOrder o, bool approve) async {
    String? reason;
    if (!approve) {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_arabic(context) ? 'سبب الرفض' : 'Reason for rejecting'),
          content: TextField(
              key: const ValueKey('rejectReason'),
              controller: controller,
              maxLength: 300,
              autofocus: true),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child:
                    Text(MaterialLocalizations.of(context).cancelButtonLabel)),
            FilledButton(
              key: const ValueKey('rejectOk'),
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: Text(_arabic(context) ? 'ارفض' : 'Reject'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null) return;
    }
    if (!mounted) return;
    setState(() => _busy.add(o.id));
    final ar = _arabic(context);
    // ignore: use_build_context_synchronously
    await _guard(
      context,
      () => approve
          ? widget.billing.approveOrder(o.id)
          : widget.billing.rejectOrder(o.id, reason!),
      done: approve
          ? (ar ? 'تمت الموافقة' : 'Approved')
          : (ar ? 'تم الرفض' : 'Rejected'),
    );
    if (mounted) setState(() => _busy.remove(o.id));
  }

  Future<void> _refund(BillingOrder o) async {
    final controller = TextEditingController();
    final ar = _arabic(context);
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(ar
            ? 'رد ${formatEgp(o.finalPrice)}؟'
            : 'Refund ${formatEgp(o.finalPrice)}?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(o.provider == 'paymob'
              ? (ar
                  ? 'يعاد المبلغ عبر بوابة الدفع وتنتهي الخدمة.'
                  : 'The money goes back through the payment gateway and what it bought ends.')
              : (ar
                  ? 'ستحول المبلغ بنفسك. هنا تنتهي الخدمة فقط.'
                  : 'You send the money back yourself. This only ends what it bought.')),
          TextField(
              key: const ValueKey('refundReason'),
              controller: controller,
              maxLength: 300,
              autofocus: true),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(
            key: const ValueKey('refundOk'),
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(ar ? 'رد المبلغ' : 'Refund'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || !mounted) return;
    setState(() => _busy.add(o.id));
    // ignore: use_build_context_synchronously
    await _guard(context, () => widget.billing.refundOrder(o.id, reason),
        done: ar ? 'تم الرد' : 'Refunded');
    if (mounted) setState(() => _busy.remove(o.id));
  }

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    final names = <OrderStatus?, String>{
      null: t('All', 'الكل'),
      OrderStatus.awaitingReview: t('Needs review', 'تحتاج مراجعة'),
      OrderStatus.pendingPayment: t('Waiting for payment', 'في انتظار الدفع'),
      OrderStatus.paid: t('Paid', 'مدفوعة'),
      OrderStatus.rejected: t('Rejected', 'مرفوضة'),
      OrderStatus.cancelled: t('Cancelled', 'ملغاة'),
      OrderStatus.refunded: t('Refunded', 'مرتجعة'),
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in names.entries)
              ChoiceChip(
                key: ValueKey('filter-${e.key?.value ?? 'all'}'),
                label: Text(e.value),
                selected: _status == e.key,
                onSelected: (_) => _filter(e.key),
              ),
          ]),
        ),
        Expanded(
          child: _failed
              ? Center(child: Text(context.l10n.failureSomethingWrong))
              : _orders == null
                  ? const Center(child: CircularProgressIndicator())
                  : _orders!.isEmpty
                      ? Center(
                          child: Text(t('Nothing here.', 'لا يوجد شيء هنا.')))
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _orders!.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, i) =>
                              _orderCard(context, _orders![i], names),
                        ),
        ),
      ],
    );
  }

  Widget _orderCard(
      BuildContext context, BillingOrder o, Map<OrderStatus?, String> names) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    final price =
        o.finalPrice == 0 ? t('Free', 'مجاني') : formatEgp(o.finalPrice);
    final was =
        o.finalPrice != o.listPrice ? ' (${formatEgp(o.listPrice)})' : '';
    return SurfaceCard(
      key: ValueKey('order-${o.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${o.itemNameEn} · $price$was',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(
            '${t('Landlord', 'المالك')}: ${o.landlordId} · ${formatDate(o.createdAt)} · ${names[o.status]} · ${o.provider}',
            style: TextStyle(color: context.palette.textSecondary),
          ),
          if (o.propertyId.isNotEmpty)
            Text('${t('Listing', 'الإعلان')}: ${o.propertyId}'),
          if (o.receiptNo.isNotEmpty)
            Text('${t('Receipt', 'إيصال')} ${o.receiptNo}'),
          if (o.reason.isNotEmpty) Text(o.reason),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (o.receiptPath.isNotEmpty)
              OutlinedButton.icon(
                key: ValueKey('view-${o.id}'),
                onPressed: null,
                icon: const Icon(Icons.image_outlined),
                label: Text(
                    '${t('Receipt image', 'صورة الإيصال')} · ${context.l10n.adminComingSoon}'),
              ),
            if (o.status == OrderStatus.paid && o.finalPrice > 0)
              OutlinedButton(
                key: ValueKey('refund-${o.id}'),
                onPressed: _busy.contains(o.id) ? null : () => _refund(o),
                child: Text(t('Refund', 'رد المبلغ')),
              ),
            if (o.status == OrderStatus.awaitingReview) ...[
              FilledButton(
                key: ValueKey('approve-${o.id}'),
                onPressed: _busy.contains(o.id) ? null : () => _decide(o, true),
                child: Text(t('Approve', 'موافقة')),
              ),
              OutlinedButton(
                key: ValueKey('reject-${o.id}'),
                onPressed:
                    _busy.contains(o.id) ? null : () => _decide(o, false),
                child: Text(t('Reject', 'رفض')),
              ),
            ],
          ]),
        ],
      ),
    );
  }
}

// ---- Pricing and offers ----

class _PricingTab extends StatefulWidget {
  const _PricingTab({required this.billing});

  final BillingRepository billing;

  @override
  State<_PricingTab> createState() => _PricingTabState();
}

class _PricingTabState extends State<_PricingTab> {
  BillingCatalog? _catalog;
  bool _dirty = false;
  bool _saving = false;
  bool _failed = false;
  late final _sub = widget.billing.watchCatalog().listen(
    (c) {
      // What the administrator is editing is not replaced under them.
      if (!_dirty && mounted) setState(() => _catalog = c);
    },
    onError: (_) => mounted ? setState(() => _failed = true) : null,
  );
  final _wallet = TextEditingController();
  final _instapay = TextEditingController();
  final _instEn = TextEditingController();
  final _instAr = TextEditingController();
  final _free = TextEditingController();
  bool _fieldsFilled = false;

  @override
  void initState() {
    super.initState();
    // Starts listening.
    _sub;
  }

  @override
  void dispose() {
    _sub.cancel();
    for (final c in [_wallet, _instapay, _instEn, _instAr, _free]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(BillingCatalog c) {
    if (_fieldsFilled) return;
    _fieldsFilled = true;
    _wallet.text = c.payment.walletNumber;
    _instapay.text = c.payment.instapayHandle;
    _instEn.text = c.payment.instructionsEn;
    _instAr.text = c.payment.instructionsAr;
    _free.text = '${c.freeListings}';
  }

  void _edit(BillingCatalog next) => setState(() {
        _catalog = next;
        _dirty = true;
      });

  BillingCatalog _withFields(BillingCatalog c) => c.copyWith(
        freeListings: int.tryParse(_free.text.trim()) ?? c.freeListings,
        payment: BillingPayment(
          walletNumber: _wallet.text.trim(),
          instapayHandle: _instapay.text.trim(),
          instructionsEn: _instEn.text.trim(),
          instructionsAr: _instAr.text.trim(),
          onlineEnabled: false,
        ),
      );

  Future<void> _save() async {
    final c = _withFields(_catalog!);
    final ar = _arabic(context);
    setState(() => _saving = true);
    await _guard(context, () => widget.billing.saveCatalog(c),
        done: ar ? 'تم الحفظ' : 'Saved');
    if (!mounted) return;
    setState(() {
      _saving = false;
      _dirty = false;
    });
  }

  Future<void> _editItem(BillingItem? existing) async {
    final c = _catalog!;
    final item = await showDialog<BillingItem>(
      context: context,
      builder: (_) => _ItemDialog(
          existing: existing, taken: {for (final i in c.items) i.id}),
    );
    if (item == null) return;
    final items = [
      for (final i in c.items)
        if (i.id != item.id) i
    ];
    final index = c.items.indexWhere((i) => i.id == item.id);
    items.insert(index < 0 ? items.length : index, item);
    _edit(c.copyWith(items: items));
  }

  Future<void> _editOffer(BillingOffer? existing) async {
    final c = _catalog!;
    final offer = await showDialog<BillingOffer>(
      context: context,
      builder: (_) => _OfferDialog(
          existing: existing,
          items: c.items,
          taken: {for (final o in c.offers) o.id}),
    );
    if (offer == null) return;
    final offers = [
      for (final o in c.offers)
        if (o.id != offer.id) o
    ];
    final index = c.offers.indexWhere((o) => o.id == offer.id);
    offers.insert(index < 0 ? offers.length : index, offer);
    _edit(c.copyWith(offers: offers));
  }

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    final c = _catalog;
    if (_failed) return Center(child: Text(context.l10n.failureSomethingWrong));
    if (c == null) return const Center(child: CircularProgressIndicator());
    _fill(c);
    final now = DateTime.now().millisecondsSinceEpoch;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SurfaceCard(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('Free tier', 'الباقة المجانية'),
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            SwitchListTile(
              key: const ValueKey('freeTier'),
              contentPadding: EdgeInsets.zero,
              title:
                  Text(t('Limit free listings', 'حدّد عدد الإعلانات المجانية')),
              subtitle: Text(t(
                  'Off: every landlord may show any number of listings, free.',
                  'إيقاف: يعرض كل مالك أي عدد من الإعلانات مجانا.')),
              value: c.freeTierOn,
              onChanged: (v) => _edit(c.copyWith(freeTierOn: v)),
            ),
            TextField(
              key: const ValueKey('freeListings'),
              controller: _free,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: t('Free listings per landlord',
                      'عدد الإعلانات المجانية لكل مالك')),
              onChanged: (_) => setState(() => _dirty = true),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        _head(t('Plans and boosts', 'الباقات وخدمات التمييز'),
            () => _editItem(null), 'addItem'),
        for (final i in c.items)
          ListTile(
            key: ValueKey('item-${i.id}'),
            title: Text(
                '${i.nameEn} (${i.kind.name})${i.active ? '' : ' · ${t('off', 'متوقف')}'}'),
            subtitle: Text(
              '${formatEgp(i.priceEgp)} · ${i.periodDays} ${t('days', 'يوم')}'
              '${i.kind == BillingKind.plan ? ' · ${i.listingSlots} ${t('slots', 'أماكن')}' : ''}',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editItem(i),
          ),
        const SizedBox(height: 12),
        _head(t('Offers', 'العروض'), () => _editOffer(null), 'addOffer'),
        for (final o in c.offers)
          ListTile(
            key: ValueKey('offer-${o.id}'),
            title: Text(
                '${o.labelEn} · ${o.free ? t('free', 'مجاني') : '${o.percent}%'}${o.active ? '' : ' · ${t('off', 'متوقف')}'}'),
            subtitle: Text([
              o.appliesTo.isEmpty
                  ? t('all items', 'كل الخدمات')
                  : o.appliesTo.join(', '),
              if (o.startsAt > 0)
                '${t('from', 'من')} ${formatDate(o.startsAt)}',
              if (o.endsAt > 0) '${t('until', 'حتى')} ${formatDate(o.endsAt)}',
              if (o.runsFor(o.appliesTo.isEmpty ? '' : o.appliesTo.first, now))
                t('running now', 'يعمل الآن'),
            ].join(' · ')),
            trailing: IconButton(
              tooltip: t('End offer', 'إنهاء العرض'),
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: () => _edit(c.copyWith(offers: [
                for (final x in c.offers)
                  if (x.id != o.id) x
              ])),
            ),
            onTap: () => _editOffer(o),
          ),
        const SizedBox(height: 12),
        SurfaceCard(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('How landlords pay', 'طريقة الدفع'),
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            SwitchListTile(
              key: const ValueKey('onlineSwitch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                  t('Online payment (Paymob)', 'الدفع الإلكتروني (Paymob)')),
              subtitle: Text(
                  t('Online payments are off.', 'الدفع الإلكتروني متوقف.')),
              value: false,
              onChanged: null,
            ),
            TextField(
              key: const ValueKey('wallet'),
              controller: _wallet,
              maxLength: 40,
              decoration:
                  InputDecoration(labelText: t('Wallet number', 'رقم المحفظة')),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextField(
              controller: _instapay,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'InstaPay'),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextField(
              controller: _instEn,
              maxLength: 600,
              maxLines: 3,
              decoration: InputDecoration(
                  labelText:
                      t('Instructions (English)', 'التعليمات (إنجليزي)')),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextField(
              controller: _instAr,
              maxLength: 600,
              maxLines: 3,
              decoration: InputDecoration(
                  labelText: t('Instructions (Arabic)', 'التعليمات (عربي)')),
              onChanged: (_) => setState(() => _dirty = true),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          key: const ValueKey('saveCatalog'),
          label: t('Save changes', 'حفظ التغييرات'),
          loading: _saving,
          onPressed: _dirty ? _save : null,
        ),
      ],
    );
  }

  Widget _head(String title, VoidCallback add, String key) => Row(children: [
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16))),
        IconButton(
            key: ValueKey(key),
            tooltip: _arabic(context) ? 'إضافة' : 'Add',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: add),
      ]);
}

final _idPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$');

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({this.existing, required this.taken});

  final BillingItem? existing;
  final Set<String> taken;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final BillingItem? e = widget.existing;
  late final _id = TextEditingController(text: e?.id ?? '');
  late final _en = TextEditingController(text: e?.nameEn ?? '');
  late final _ar = TextEditingController(text: e?.nameAr ?? '');
  late final _price = TextEditingController(text: '${e?.priceEgp ?? 0}');
  late final _days = TextEditingController(text: '${e?.periodDays ?? 30}');
  late final _slots = TextEditingController(text: '${e?.listingSlots ?? 0}');
  late final _photos = TextEditingController(text: '${e?.photoLimit ?? 0}');
  late BillingKind _kind = e?.kind ?? BillingKind.plan;
  late bool _video = e?.videoAllowed ?? false;
  late bool _active = e?.active ?? true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_id, _en, _ar, _price, _days, _slots, _photos]) {
      c.dispose();
    }
    super.dispose();
  }

  void _ok() {
    final ar = _arabic(context);
    final id = _id.text.trim();
    final price = int.tryParse(_price.text.trim());
    final days = int.tryParse(_days.text.trim());
    final slots = int.tryParse(_slots.text.trim()) ?? 0;
    final photos = int.tryParse(_photos.text.trim()) ?? 0;
    String? error;
    if (!_idPattern.hasMatch(id)) {
      error = ar
          ? 'المعرف: حروف صغيرة وأرقام و - و _'
          : 'Id: a-z, 0-9, - and _ only';
    } else if (e == null && widget.taken.contains(id)) {
      error = ar ? 'المعرف مستخدم' : 'This id is used';
    } else if (_en.text.trim().isEmpty) {
      error = ar ? 'الاسم الإنجليزي مطلوب' : 'English name is required';
    } else if (price == null || price < 0 || days == null || days < 1) {
      error =
          ar ? 'السعر والأيام أرقام صحيحة' : 'Price and days are whole numbers';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      BillingItem(
        id: id,
        kind: _kind,
        nameEn: _en.text.trim(),
        nameAr: _ar.text.trim(),
        priceEgp: price!,
        periodDays: days!,
        listingSlots: _kind == BillingKind.plan ? slots : 0,
        photoLimit: _kind == BillingKind.plan ? photos : 0,
        videoAllowed: _kind == BillingKind.plan && _video,
        active: _active,
        sort: e?.sort ?? widget.taken.length,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    return AlertDialog(
      title: Text(e == null
          ? t('New item', 'خدمة جديدة')
          : t('Edit item', 'تعديل الخدمة')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              key: const ValueKey('itemId'),
              controller: _id,
              enabled: e == null,
              decoration: InputDecoration(labelText: t('Id', 'المعرف'))),
          if (e == null)
            DropdownButtonFormField<BillingKind>(
              key: const ValueKey('itemKind'),
              initialValue: _kind,
              decoration: InputDecoration(labelText: t('Type', 'النوع')),
              items: [
                DropdownMenuItem(
                    value: BillingKind.plan,
                    child:
                        Text(t('Plan (more listings)', 'باقة (إعلانات أكثر)'))),
                DropdownMenuItem(
                    value: BillingKind.boost,
                    child: Text(t('Boost (one listing first)',
                        'تمييز (إعلان واحد أولا)'))),
              ],
              onChanged: (v) => setState(() => _kind = v ?? _kind),
            ),
          TextField(
              key: const ValueKey('itemNameEn'),
              controller: _en,
              decoration: InputDecoration(
                  labelText: t('Name (English)', 'الاسم (إنجليزي)'))),
          TextField(
              controller: _ar,
              decoration: InputDecoration(
                  labelText: t('Name (Arabic)', 'الاسم (عربي)'))),
          TextField(
            key: const ValueKey('itemPrice'),
            controller: _price,
            keyboardType: TextInputType.number,
            decoration:
                InputDecoration(labelText: t('Price (EGP)', 'السعر (جنيه)')),
          ),
          TextField(
            key: const ValueKey('itemDays'),
            controller: _days,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('Days', 'عدد الأيام')),
          ),
          if (_kind == BillingKind.plan) ...[
            TextField(
              key: const ValueKey('itemSlots'),
              controller: _slots,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: t('Extra listings', 'إعلانات إضافية')),
            ),
            TextField(
              controller: _photos,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: t('Photos per listing', 'صور لكل إعلان')),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Video allowed', 'الفيديو مسموح')),
              value: _video,
              onChanged: (v) => setState(() => _video = v),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('For sale', 'متاح للبيع')),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
            key: const ValueKey('itemOk'),
            onPressed: _ok,
            child: Text(MaterialLocalizations.of(context).okButtonLabel)),
      ],
    );
  }
}

class _OfferDialog extends StatefulWidget {
  const _OfferDialog({this.existing, required this.items, required this.taken});

  final BillingOffer? existing;
  final List<BillingItem> items;
  final Set<String> taken;

  @override
  State<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<_OfferDialog> {
  late final BillingOffer? e = widget.existing;
  late final _id = TextEditingController(text: e?.id ?? '');
  late final _en = TextEditingController(text: e?.labelEn ?? '');
  late final _ar = TextEditingController(text: e?.labelAr ?? '');
  late final _percent = TextEditingController(text: '${e?.percent ?? 20}');
  late bool _free = e?.free ?? false;
  late bool _active = e?.active ?? true;
  late final Set<String> _items = {...?e?.appliesTo};
  late int _from = e?.startsAt ?? 0;
  late int _to = e?.endsAt ?? 0;
  String? _error;

  @override
  void dispose() {
    for (final c in [_id, _en, _ar, _percent]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final current = start ? _from : _to;
    final date = await showDatePicker(
      context: context,
      initialDate:
          current > 0 ? DateTime.fromMillisecondsSinceEpoch(current) : now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null) return;
    setState(() {
      // An end date covers its whole day.
      if (start) {
        _from =
            DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;
      } else {
        _to = DateTime(date.year, date.month, date.day + 1)
            .millisecondsSinceEpoch;
      }
    });
  }

  void _ok() {
    final ar = _arabic(context);
    final id = _id.text.trim();
    final percent = int.tryParse(_percent.text.trim()) ?? 0;
    String? error;
    if (!_idPattern.hasMatch(id)) {
      error = ar
          ? 'المعرف: حروف صغيرة وأرقام و - و _'
          : 'Id: a-z, 0-9, - and _ only';
    } else if (e == null && widget.taken.contains(id)) {
      error = ar ? 'المعرف مستخدم' : 'This id is used';
    } else if (_en.text.trim().isEmpty) {
      error = ar
          ? 'الاسم الظاهر مطلوب (إنجليزي)'
          : 'The label is required (English)';
    } else if (!_free && (percent < 1 || percent > 100)) {
      error = ar ? 'النسبة من 1 إلى 100' : 'Percent is 1 to 100';
    } else if (_from > 0 && _to > 0 && _to <= _from) {
      error = ar
          ? 'يجب أن ينتهي العرض بعد بدايته'
          : 'The offer must end after it starts';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      BillingOffer(
        id: id,
        labelEn: _en.text.trim(),
        labelAr: _ar.text.trim(),
        free: _free,
        percent: _free ? 100 : percent,
        appliesTo: _items.toList(),
        startsAt: _from,
        endsAt: _to,
        active: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    String day(int ms) => ms == 0 ? t('not set', 'غير محدد') : formatDate(ms);
    return AlertDialog(
      title: Text(e == null
          ? t('New offer', 'عرض جديد')
          : t('Edit offer', 'تعديل العرض')),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                  key: const ValueKey('offerId'),
                  controller: _id,
                  enabled: e == null,
                  decoration: InputDecoration(labelText: t('Id', 'المعرف'))),
              TextField(
                key: const ValueKey('offerLabelEn'),
                controller: _en,
                decoration: InputDecoration(
                    labelText:
                        t('Label shown (English)', 'النص الظاهر (إنجليزي)')),
              ),
              TextField(
                  controller: _ar,
                  decoration: InputDecoration(
                      labelText:
                          t('Label shown (Arabic)', 'النص الظاهر (عربي)'))),
              SwitchListTile(
                key: const ValueKey('offerFree'),
                contentPadding: EdgeInsets.zero,
                title: Text(t('Free of charge', 'مجاني')),
                value: _free,
                onChanged: (v) => setState(() => _free = v),
              ),
              if (!_free)
                TextField(
                  key: const ValueKey('offerPercent'),
                  controller: _percent,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: t('Percent off', 'نسبة الخصم')),
                ),
              const SizedBox(height: 8),
              Text(t('Applies to (none selected: everything)',
                  'ينطبق على (بدون تحديد: كل شيء)')),
              Wrap(spacing: 6, children: [
                for (final i in widget.items)
                  FilterChip(
                    label: Text(i.nameEn),
                    selected: _items.contains(i.id),
                    onSelected: (v) => setState(
                        () => v ? _items.add(i.id) : _items.remove(i.id)),
                  ),
              ]),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${t('Starts', 'يبدأ')}: ${day(_from)}'),
                trailing: const Icon(Icons.event),
                onTap: () => _pick(true),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${t('Ends', 'ينتهي')}: ${day(_to)}'),
                trailing: const Icon(Icons.event),
                onTap: () => _pick(false),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('Active', 'مفعّل')),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
            key: const ValueKey('offerOk'),
            onPressed: _ok,
            child: Text(MaterialLocalizations.of(context).okButtonLabel)),
      ],
    );
  }
}

// ---- Revenue ----

class _RevenueTab extends StatefulWidget {
  const _RevenueTab({required this.billing});

  final BillingRepository billing;

  @override
  State<_RevenueTab> createState() => _RevenueTabState();
}

class _RevenueTabState extends State<_RevenueTab> {
  PaymentCheck? _check;
  bool _checking = false;
  List<BillingOrder>? _orders;
  bool _failed = false;
  late final StreamSubscription<List<BillingOrder>> _sub =
      widget.billing.watchAllOrders(status: OrderStatus.paid).listen(
            (o) => mounted ? setState(() => _orders = o) : null,
            onError: (_) => mounted ? setState(() => _failed = true) : null,
          );

  @override
  void initState() {
    super.initState();
    // Starts listening.
    _sub;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Future<void> _runCheck() async {
    setState(() => _checking = true);
    try {
      final r = await widget.billing.paymentCheck();
      if (mounted) setState(() => _check = r);
    } on AppFailure catch (e) {
      if (mounted) {
        showToast(context, failureText(context.l10n, e), ToastType.error);
      }
    } catch (_) {
      if (mounted) {
        showToast(context, context.l10n.failureSomethingWrong, ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  List<Widget> _checkView(PaymentCheck r, String Function(String, String) t) {
    String what(PaymentIssue i) => switch (i.what) {
          'unpaid' =>
            t('Money taken, order not paid', 'تم الدفع والطلب غير مدفوع'),
          'missing' => t('Order paid, no payment found', 'طلب مدفوع بلا دفعة'),
          'amount' =>
            t('Amount differs from the order', 'المبلغ يختلف عن الطلب'),
          'amount_mismatch' =>
            t('Wrong amount, not applied', 'مبلغ خاطئ ولم يطبق'),
          'already_paid' => t('Paid twice', 'دفع مرتين'),
          'unknown_order' => t('No such order', 'طلب غير موجود'),
          final other => other,
        };
    return [
      const SizedBox(height: 8),
      Text(
        '${t('Matched', 'مطابق')}: ${r.matched} · ${formatEgp(r.paidEgp)}',
        key: const ValueKey('checkSummary'),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      if (r.clean)
        Text(t('Everything adds up.', 'كل شيء مطابق.'),
            key: const ValueKey('checkClean'))
      else
        for (final i in r.issues)
          ListTile(
            dense: true,
            leading:
                const Icon(Icons.warning_amber_rounded, color: Colors.orange),
            title: Text('${what(i)} · ${formatEgp(i.amountEgp)}'),
            subtitle: Text(
                '${t('Order', 'الطلب')} ${i.orderId}${i.transactionId.isEmpty ? '' : ' · ${i.transactionId}'}'),
          ),
      if (r.truncated)
        Text(t('Only the newest records were checked.',
            'تم فحص أحدث السجلات فقط.')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    if (_failed) return Center(child: Text(context.l10n.failureSomethingWrong));
    if (_orders == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final r = revenueOf(_orders!, DateTime.now().millisecondsSinceEpoch);
    Widget figure(String label, String value, Key key) => SizedBox(
          width: 200,
          child: SurfaceCard(
            key: key,
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label),
              Text(value,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w900)),
            ]),
          ),
        );
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        figure(t('Today', 'اليوم'), formatEgp(r.today),
            const ValueKey('rev-today')),
        figure(t('Last 7 days', 'آخر 7 أيام'), formatEgp(r.last7Days),
            const ValueKey('rev-7')),
        figure(t('Last 30 days', 'آخر 30 يوم'), formatEgp(r.last30Days),
            const ValueKey('rev-30')),
        figure(
            t('Given away by offers and gifts (30 days)',
                'ما قدمته العروض والهدايا (30 يوم)'),
            formatEgp(r.givenAway),
            const ValueKey('rev-gift')),
      ]),
      const SizedBox(height: 16),
      Text(t('By item (30 days)', 'حسب الخدمة (30 يوم)'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      if (r.byItem.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t('No payments yet.', 'لا توجد مدفوعات بعد.'))),
      for (final e in r.byItem)
        ListTile(title: Text(e.key), trailing: Text(formatEgp(e.value))),
      const SizedBox(height: 8),
      Text(
          t('Based on the newest 100 paid orders.',
              'بناء على أحدث 100 طلب مدفوع.'),
          style: TextStyle(color: context.palette.textSecondary)),
      const SizedBox(height: 16),
      Text(t('Online payments', 'المدفوعات أونلاين'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      Text(t(
          'Compares what Paymob took in the last 30 days with the orders marked paid.',
          'يقارن ما حصلته Paymob في آخر 30 يوم بالطلبات المدفوعة.')),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          key: const ValueKey('checkPayments'),
          onPressed: _checking ? null : _runCheck,
          child: Text(t('Check payments', 'افحص المدفوعات')),
        ),
      ),
      if (_check != null) ..._checkView(_check!, t),
    ]);
  }
}

// ---- Gift ----

class _GiftTab extends StatefulWidget {
  const _GiftTab({required this.billing});

  final BillingRepository billing;

  @override
  State<_GiftTab> createState() => _GiftTabState();
}

class _GiftTabState extends State<_GiftTab> {
  final _landlord = TextEditingController();
  final _listing = TextEditingController();
  final _note = TextEditingController();
  String? _item;
  bool _busy = false;
  List<BillingItem> _items = const [];
  late final StreamSubscription<BillingCatalog> _sub = widget.billing
      .watchCatalog()
      .listen(
        (c) => mounted
            ? setState(() => _items = c.items.where((i) => i.active).toList())
            : null,
        onError: (_) {},
      );

  @override
  void initState() {
    super.initState();
    // Starts listening.
    _sub;
  }

  @override
  void dispose() {
    _sub.cancel();
    _landlord.dispose();
    _listing.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _give(BillingItem? chosen) async {
    final ar = _arabic(context);
    setState(() => _busy = true);
    await _guard(
      context,
      () => widget.billing.grant(
        landlordId: _landlord.text.trim(),
        itemId: _item!,
        propertyId:
            chosen?.kind == BillingKind.boost ? _listing.text.trim() : null,
        note: _note.text.trim(),
      ),
      done: ar ? 'تم المنح' : 'Given',
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    String t(String en, String a) => ar ? a : en;
    final items = _items;
    final chosen = items.where((i) => i.id == _item).firstOrNull;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(t(
          'Give a plan or a boost free of charge. It is logged with your note.',
          'امنح باقة أو تمييزا مجانا. يتم تسجيله مع ملاحظتك.')),
      TextField(
        key: const ValueKey('giftLandlord'),
        controller: _landlord,
        decoration: InputDecoration(
            labelText: t('Landlord account id', 'معرف حساب المالك')),
        onChanged: (_) => setState(() {}),
      ),
      DropdownButtonFormField<String>(
        key: const ValueKey('giftItem'),
        initialValue: _item,
        decoration: InputDecoration(labelText: t('Item', 'الخدمة')),
        items: [
          for (final i in items)
            DropdownMenuItem(
                value: i.id, child: Text('${i.nameEn} (${i.kind.name})'))
        ],
        onChanged: (v) => setState(() => _item = v),
      ),
      if (chosen?.kind == BillingKind.boost)
        TextField(
            key: const ValueKey('giftListing'),
            controller: _listing,
            decoration:
                InputDecoration(labelText: t('Listing id', 'معرف الإعلان'))),
      TextField(
          key: const ValueKey('giftNote'),
          controller: _note,
          maxLength: 200,
          decoration:
              InputDecoration(labelText: t('Note (why)', 'ملاحظة (السبب)'))),
      const SizedBox(height: 8),
      PrimaryButton(
        key: const ValueKey('giftSend'),
        label: t('Give', 'امنح'),
        loading: _busy,
        onPressed: _item == null || _landlord.text.trim().isEmpty
            ? null
            : () => _give(chosen),
      ),
    ]);
  }
}
