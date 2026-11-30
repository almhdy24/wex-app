import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/design/typography.dart';
import '../../core/errors/failure.dart';
import '../../core/format/money.dart';
import '../../core/format/plural.dart';
import '../../core/logging/app_log.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/app_config.dart';
import '../../core/strings.dart';
import '../../core/utils/arabic_duration.dart';
import '../../core/utils/ascii_digits.dart';
import '../../core/utils/product_name.dart';
import '../../core/utils/sudan_phone.dart';
import '../../data/models/cart_quote.dart';
import '../../data/models/catalog_meta.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/app_toast.dart';
import '../../ui/app_top_bar.dart';
import '../../ui/buttons.dart';
import '../../ui/form_kit.dart';
import '../../ui/icons.dart';
import '../../ui/money_text.dart';
import '../../ui/states.dart';
import '../../ui/tag.dart';
import '../cart/cart_controller.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});
  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String _type = 'pickup';
  ShippingZone? _zone;
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  final _phoneFocus = FocusNode();
  final _addressFocus = FocusNode();
  final _notesFocus = FocusNode();
  bool _busy = false;
  String? _phoneError, _addressError, _zoneError;
  bool _summaryOpen = false;

  /// One idempotency nonce per checkout visit: retrying the SAME payload (e.g. after a timeout)
  /// replays the first order instead of creating a duplicate.
  final _idemNonce = newReference();

  @override
  void dispose() {
    _phoneFocus.dispose();
    _addressFocus.dispose();
    _notesFocus.dispose();
    _phone.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _placeOrder() async {
    if (!ref.read(authControllerProvider).isAuthenticated) {
      // Login is only asked for here; it pops back to this screen with the form intact.
      await context.push<void>('/login');
      if (!mounted || !ref.read(authControllerProvider).isAuthenticated) return;
    }
    final phone = normalizeSudanPhone(_phone.text);
    final delivery = _type == 'delivery';
    final phoneBad = !isValidSudanPhone(phone);
    final zoneBad = delivery && _zone == null;
    final addressBad = delivery && _address.text.trim().length < 5;
    if (phoneBad || zoneBad || addressBad) {
      setState(() {
        _phoneError = phoneBad ? Ar.invalidPhone : null;
        _zoneError = zoneBad ? Ar.pickZone : null;
        _addressError = addressBad ? Ar.addressNeeded : null;
      });
      // Focus the first invalid field: the keyboard-aware scroll brings it into view.
      if (addressBad) {
        _addressFocus.requestFocus();
      } else if (phoneBad) {
        _phoneFocus.requestFocus();
      }
      return;
    }
    final items = ref
        .read(cartControllerProvider)
        .map((e) => (productId: e.productId, quantity: e.quantity))
        .toList();
    if (items.isEmpty) return;

    setState(() {
      _busy = true;
      _phoneError = _addressError = _zoneError = null;
    });
    try {
      final order = await ref.read(orderRepositoryProvider).create(
          orderType: _type,
          items: items,
          contactPhone: phone,
          shippingZoneId: _zone?.id,
          deliveryAddress: _type == 'delivery' ? _address.text.trim() : null,
          customerNotes: _notes.text.trim(),
          idempotencyNonce: _idemNonce);
      ref.read(cartControllerProvider.notifier).clear();
      final number = (order['order_number'] ?? '').toString();
      unawaited(HapticFeedback.mediumImpact());
      if (mounted) context.go('/orders/$number', extra: {'justCreated': true});
    } on ApiException catch (e) {
      if (!mounted) return;
      final f = e.failure;
      final phoneErr = f.fieldError('contact_phone');
      final addrErr = f.fieldError('delivery_address');
      final zoneErr = f.fieldError('shipping_zone_id');
      if (phoneErr != null || addrErr != null || zoneErr != null) {
        setState(() {
          _phoneError = phoneErr;
          _addressError = addrErr;
          _zoneError = zoneErr;
        });
        if (addrErr != null) {
          _addressFocus.requestFocus();
        } else if (phoneErr != null) {
          _phoneFocus.requestFocus();
        }
      } else {
        AppToast.failure(context, f, onRetry: _placeOrder);
      }
    } catch (e, st) {
      AppLog.e('create order failed', e, st);
      if (mounted) {
        AppToast.failure(context, UnknownFailure(newReference()),
            onRetry: _placeOrder);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(shopProvider).valueOrNull;
    final zones = ref.watch(zonesProvider);
    final cart = ref.watch(cartControllerProvider);
    final pct = shop?.appDiscountPercent ?? 0;
    final lockHours = shop?.lockHours ?? AppConfig.defaults.priceLockHours;
    final quote = ref
        .watch(cartQuoteProvider(QuoteArgs(
          [
            for (final i in cart) (productId: i.productId, quantity: i.quantity)
          ],
          deliveryType: _type,
          zoneId: _type == 'delivery' ? _zone?.id : null,
        )))
        .valueOrNull;
    final t = CartTotals.resolve(
        localSubtotal: cart.fold<int>(0, (s, i) => s + i.lineTotal),
        discountPercent: pct,
        localFee: _type == 'delivery' ? (_zone?.feeSdg ?? 0) : 0,
        quote: quote);
    final subtotal = t.subtotal;
    final discount = t.discount;
    final fee = t.deliveryFee;
    final total = t.total;

    if (shop != null && !shop.ordersEnabled) {
      return AppScaffold(
        appBar: const AppTopBar(title: 'إتمام الطلب'),
        body: EmptyState(
          icon: LucideIcons.circlePause,
          title: 'استقبال الطلبات متوقف مؤقتًا',
          body: shop.ordersDisabledMessage.isEmpty
              ? 'حاول مرة أخرى لاحقًا.'
              : shop.ordersDisabledMessage,
        ),
      );
    }

    return AppScaffold(
      appBar: const AppTopBar(title: 'إتمام الطلب'),
      bottomBar: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Text('الإجمالي', style: context.wex.bodyS),
          const Spacer(),
          MoneyText.large(total),
        ]),
        const SizedBox(height: 12),
        PrimaryButton(
          _type == 'delivery' ? 'تأكيد الطلب والتوصيل' : 'تأكيد الطلب',
          icon: LucideIcons.check,
          loading: _busy,
          onPressed: _busy ? null : _placeOrder,
        ),
      ]),
      // Not a lazy ListView: every field must exist so focus + scroll-into-view always work.
      body: SingleChildScrollView(
        padding: AppScaffold.listPadding(context, top: 4),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _Title(1, 'طريقة الاستلام'),
          const SizedBox(height: 12),
          _Choice(
              selected: _type == 'pickup',
              icon: LucideIcons.store,
              title: 'استلام من المحل',
              note: 'مجانًا',
              onTap: () => setState(() => _type = 'pickup')),
          const SizedBox(height: 8),
          _Choice(
              selected: _type == 'delivery',
              icon: LucideIcons.truck,
              title: 'توصيل',
              note: 'حسب المنطقة',
              onTap: () => setState(() => _type = 'delivery')),
          AnimatedSize(
            duration: Motion.base,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _type == 'delivery'
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(children: [
                      zones.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (_, __) => Text(
                            'تعذّر تحميل مناطق التوصيل. حاول مرة أخرى.',
                            style: context.wex.bodyS),
                        data: (list) => InputDecorator(
                          decoration: InputDecoration(
                              labelText: 'منطقة التوصيل',
                              errorText: _zoneError),
                          child: DropdownButton<ShippingZone>(
                            value: _zone,
                            isExpanded: true,
                            underline: const SizedBox.shrink(),
                            hint: const Text('اختر المنطقة'),
                            items: [
                              for (final z in list)
                                DropdownMenuItem(
                                    value: z,
                                    child: Text(
                                        '${z.name}، ${z.feeSdg == 0 ? 'مجانًا' : formatMoney(z.feeSdg)}')),
                            ],
                            onChanged: (z) => setState(() {
                              _zone = z;
                              _zoneError = null;
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _address,
                        focusNode: _addressFocus,
                        maxLines: 2,
                        keyboardType: TextInputType.streetAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.fullStreetAddress],
                        scrollPadding: fieldScrollPadding(context),
                        onChanged: (_) {
                          if (_addressError != null) {
                            setState(() => _addressError = null);
                          }
                        },
                        onSubmitted: (_) => _phoneFocus.requestFocus(),
                        decoration: InputDecoration(
                            labelText: 'عنوان التوصيل بالتفصيل',
                            errorText: _addressError),
                      ),
                    ]),
                  )
                : (shop != null && shop.address.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(LucideIcons.mapPin,
                                  size: 20, color: context.wex.muted),
                              const SizedBox(width: 8),
                              Expanded(
                                  child:
                                      Text(shop.address, style: WexText.body)),
                            ]),
                      )
                    : const SizedBox(width: double.infinity)),
          ),
          const SizedBox(height: 24),
          const _Title(2, 'وسيلة الدفع'),
          const SizedBox(height: 12),
          // Bank transfer is the only payment method the shop supports.
          _Choice(
            selected: true,
            icon: LucideIcons.landmark,
            title: 'تحويل بنكي',
            note: 'ارفع إشعار التحويل بعد تأكيد الطلب',
            badge: 'تثبيت السعر ${formatHoursAr(lockHours)}',
            onTap: () {},
          ),
          const SizedBox(height: 24),
          const _Title(3, 'التواصل'),
          const SizedBox(height: 16),
          TextField(
            controller: _phone,
            focusNode: _phoneFocus,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            scrollPadding: fieldScrollPadding(context),
            onSubmitted: (_) => _notesFocus.requestFocus(),
            textDirection: TextDirection.ltr,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹\s-]'))
            ],
            onChanged: (v) {
              if (_phoneError != null) setState(() => _phoneError = null);
              final a = toAsciiDigits(v);
              if (a != v) {
                _phone.value = TextEditingValue(
                    text: a,
                    selection: TextSelection.collapsed(offset: a.length));
              }
            },
            decoration: InputDecoration(
              labelText: 'رقم الهاتف (واتساب)',
              hintText: '09XXXXXXXX',
              errorText: _phoneError,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixIcon: const Icon(LucideIcons.phone, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _notes,
              focusNode: _notesFocus,
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.text,
              scrollPadding: fieldScrollPadding(context),
              onSubmitted: (_) => _placeOrder(),
              decoration:
                  const InputDecoration(labelText: 'ملاحظات (اختياري)')),
          const SizedBox(height: 24),
          // Collapsible order summary
          InkWell(
            onTap: () => setState(() => _summaryOpen = !_summaryOpen),
            child: SizedBox(
              height: 48,
              child: Row(children: [
                Expanded(
                    child: Text(
                        'ملخص الطلب · ${itemsLabel(cart.fold<int>(0, (s, i) => s + i.quantity))}',
                        style: WexText.titleM)),
                AnimatedRotation(
                    turns: _summaryOpen ? 0.5 : 0,
                    duration: Motion.base,
                    child: const Icon(LucideIcons.chevronDown, size: 22)),
              ]),
            ),
          ),
          AnimatedSize(
            duration: Motion.base,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_summaryOpen
                ? const SizedBox(width: double.infinity)
                : Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: context.wex.surface,
                        borderRadius: BorderRadius.circular(Radii.card),
                        border: Border.all(color: context.wex.line)),
                    child: Column(children: [
                      for (final i in cart)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            Expanded(
                                child: Text(
                                    '${normalizeProductName(i.name).full} × ${i.quantity}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.wex.bodyS)),
                            MoneyText(i.lineTotal,
                                style: WexText.bodyS.copyWith(
                                    color: context.wex.text,
                                    fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      const Divider(height: 20),
                      _line(
                          'المجموع الفرعي',
                          MoneyText(subtotal,
                              style: WexText.bodyS.copyWith(
                                  color: context.wex.text,
                                  fontWeight: FontWeight.w600))),
                      if (discount > 0)
                        _line(
                            'خصم التطبيق ${isolate('$pct%')}',
                            MoneyText(-discount,
                                style: context.wex.bodyS
                                    .copyWith(fontWeight: FontWeight.w600),
                                color: context.wex.success)),
                      if (_type == 'delivery')
                        _line(
                            'رسوم التوصيل',
                            MoneyText(fee,
                                style: WexText.bodyS.copyWith(
                                    color: context.wex.text,
                                    fontWeight: FontWeight.w600))),
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _line(String l, Widget v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
            children: [Expanded(child: Text(l, style: context.wex.bodyS)), v]),
      );
}

class _Title extends StatelessWidget {
  final int n;
  final String text;
  const _Title(this.n, this.text);
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: context.wex.text)),
          child: Text('$n', style: WexText.numeric.copyWith(fontSize: 12)),
        ),
        const SizedBox(width: 12),
        Text(text, style: WexText.titleM),
      ]);
}

class _Choice extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String note;
  final String? badge;
  final VoidCallback onTap;
  const _Choice(
      {required this.selected,
      required this.icon,
      required this.title,
      required this.note,
      this.badge,
      required this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: title,
        child: AnimatedContainer(
          duration: Motion.base,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? context.wex.primarySoft : context.wex.surface,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(
                color: selected ? context.wex.primary : context.wex.line,
                width: selected ? 2 : 1),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.card),
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Icon(icon, size: 24, color: context.wex.text),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: WexText.body
                                  .copyWith(fontWeight: FontWeight.w600)),
                          Text(note, style: context.wex.bodyS),
                          if (badge != null) ...[
                            const SizedBox(height: 8),
                            AppTag(badge!, kind: TagKind.success)
                          ],
                        ]),
                  ),
                  Icon(selected ? LucideIcons.circleCheck : LucideIcons.circle,
                      size: 22,
                      color: selected
                          ? context.wex.primary
                          : context.wex.disabled),
                ]),
              ),
            ),
          ),
        ),
      );
}
