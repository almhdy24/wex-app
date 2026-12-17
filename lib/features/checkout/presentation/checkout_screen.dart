import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/errors/failure.dart';
import '../../../core/format/money.dart';
import '../../../core/format/plural.dart';
import '../../../core/network/app_config.dart';
import '../../../core/strings.dart';
import '../../../core/utils/arabic_duration.dart';
import '../../../core/utils/ascii_digits.dart';
import '../../../core/utils/product_name.dart';
import '../../../core/utils/sudan_phone.dart';
import '../../../data/models/cart_item.dart';
import '../../../data/models/cart_quote.dart';
import '../../../data/models/catalog_meta.dart';
import '../../../data/models/shop.dart';
import '../../../l10n/tr.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/form_kit.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';
import '../../../ui/states.dart';
import '../../../ui/tag.dart';
import '../../cart/cart_controller.dart';
import '../domain/checkout_rules.dart';
import '../domain/whatsapp_order.dart';
import 'checkout_controller.dart';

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
  String? _phoneError, _addressError, _zoneError, _notesError;
  bool _summaryOpen = false;

  /// The last order attempt could not reach the API: offer the WhatsApp fallback.
  bool _unreachable = false;

  final _coupon = TextEditingController();
  final _couponFocus = FocusNode();

  @override
  void dispose() {
    _phoneFocus.dispose();
    _addressFocus.dispose();
    _notesFocus.dispose();
    _couponFocus.dispose();
    _coupon.dispose();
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
    // Login and toast retries can outlive the quote that enabled the button.
    final args = _quoteArgs(ref.read(cartControllerProvider),
        ref.read(checkoutControllerProvider).coupon?.code);
    final latestQuote = ref.read(cartQuoteProvider(args)).valueOrNull;
    if (latestQuote?.unavailableProductIds.isNotEmpty ?? false) return;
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
      _phoneError = _addressError = _zoneError = _notesError = null;
      _unreachable = false;
    });
    final ctrl = ref.read(checkoutControllerProvider.notifier);
    final result = await ctrl.submit(OrderRequest(
      orderType: _type,
      items: items,
      contactPhone: phone,
      shippingZoneId: delivery ? _zone?.id : null,
      deliveryAddress: delivery ? _address.text.trim() : null,
      customerNotes: normalizeNotes(_notes.text),
      couponCode: ref.read(checkoutControllerProvider).coupon?.code,
    ));
    if (!mounted) return;
    if (result.ok) {
      unawaited(HapticFeedback.mediumImpact());
      context.go('/orders/${result.orderNumber}', extra: {'justCreated': true});
      return;
    }
    final f = result.failure!;
    if (isUnreachable(f)) setState(() => _unreachable = true);
    final phoneErr = f.fieldError('contact_phone');
    final addrErr = f.fieldError('delivery_address');
    final zoneErr = f.fieldError('shipping_zone_id');
    final notesErr = f.fieldError('customer_notes');
    if (f.fieldError('coupon_code') != null) {
      _couponFocus.requestFocus();
    } else if (phoneErr != null ||
        addrErr != null ||
        zoneErr != null ||
        notesErr != null) {
      setState(() {
        _phoneError = phoneErr;
        _addressError = addrErr;
        _zoneError = zoneErr;
        _notesError = notesErr;
      });
      if (addrErr != null) {
        _addressFocus.requestFocus();
      } else if (phoneErr != null) {
        _phoneFocus.requestFocus();
      } else if (notesErr != null) {
        _notesFocus.requestFocus();
      }
    } else if (f is IdempotencyKeyReusedFailure || isOpenOrdersLimit(f)) {
      // Explained by the notice banner above the form (with the way out).
    } else if (isUnreachable(f)) {
      // Unknown outcome: the order may have arrived. The same Idempotency-Key is kept, so sending
      // again can never create a second order.
      AppToast.warning(context, tr('order.verifying'),
          action: ToastAction(Ar.retry, _placeOrder));
    } else {
      AppToast.failure(context, f, onRetry: _placeOrder);
    }
  }

  /// Opens WhatsApp with the order written out (shop number from the saved shop settings).
  Future<void> _orderViaWhatsApp(
      Shop shop, List<CartItem> cart, int total) async {
    final text = whatsAppOrderMessage(
        storeName: shop.name, items: cart, total: total, phone: _phone.text);
    await ref.read(whatsAppOpenerProvider)(shop.whatsapp, text: text);
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(shopProvider).valueOrNull;
    final zones = ref.watch(zonesProvider);
    final cart = ref.watch(cartControllerProvider);
    final co = ref.watch(checkoutControllerProvider);
    final pct = shop?.appDiscountPercent ?? 0;
    final lockHours = shop?.lockHours ?? AppConfig.defaults.priceLockHours;
    final args = _quoteArgs(cart, co.coupon?.code);
    final quote = ref.watch(cartQuoteProvider(args)).valueOrNull;
    // The server no longer accepts the coupon (delivery/zone/cart changed): drop it, say why.
    final q = quote?.coupon;
    if (co.coupon != null && q != null && !q.valid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(checkoutControllerProvider.notifier)
              .couponRejected(q.message);
        }
      });
    }
    final t = CartTotals.resolve(
        localSubtotal: cart.fold<int>(0, (s, i) => s + i.lineTotal),
        discountPercent: pct,
        priceRoundingStep: shop?.priceRoundingStep ?? 1,
        localFee: _type == 'delivery' ? (_zone?.feeSdg ?? 0) : 0,
        quote: quote);
    final busy = co.submitting;
    final unavailable = quote?.unavailableProductIds.isNotEmpty ?? false;

    if (shop != null && !shop.ordersEnabled) {
      return AppScaffold(
        appBar: const AppTopBar(title: Ar.checkout),
        body: EmptyState(
          icon: LucideIcons.circlePause,
          title: Ar.ordersClosed,
          body: shop.ordersDisabledMessage.isEmpty
              ? Ar.checkoutOrdersPausedBody
              : shop.ordersDisabledMessage,
        ),
      );
    }

    return AppScaffold(
      appBar: const AppTopBar(title: Ar.checkout),
      bottomBar: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Flexible(
              child: Text(t.fromServer ? Ar.total : Ar.estimatedTotal,
                  style: context.wex.bodyS)),
          const SizedBox(width: 12),
          MoneyText.large(t.total, flex: true),
        ]),
        const SizedBox(height: 12),
        if (!unavailable &&
            _unreachable &&
            shop != null &&
            shop.whatsapp.trim().isNotEmpty) ...[
          Text(Ar.whatsappHint,
              key: const Key('whatsapp-fallback-hint'),
              style: context.wex.bodyS),
          const SizedBox(height: 8),
          SecondaryButton(Ar.whatsappFallback,
              key: const Key('whatsapp-fallback'),
              icon: LucideIcons.messageCircle,
              onPressed: () =>
                  unawaited(_orderViaWhatsApp(shop, cart, t.total))),
          const SizedBox(height: 8),
        ],
        if (unavailable) ...[
          Semantics(
              liveRegion: true,
              child: Text(Ar.quantityUnavailable,
                  style: context.wex.bodyS
                      .copyWith(color: context.wex.dangerText))),
          PrimaryButton(Ar.reviewCart,
              onPressed: busy
                  ? null
                  : () {
                      ref.invalidate(cartQuoteProvider);
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/cart');
                      }
                    }),
        ] else
          PrimaryButton(
            _type == 'delivery' ? Ar.confirmDelivery : Ar.confirmOrder,
            icon: LucideIcons.check,
            loading: busy,
            onPressed: busy || cart.isEmpty ? null : _placeOrder,
          ),
      ]),
      // Not a lazy ListView: every field must exist so focus + scroll-into-view always work.
      body: SingleChildScrollView(
        padding: AppScaffold.listPadding(context, top: 4),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (co.notice != null) ...[
            _NoticeBanner(
                failure: co.notice!, onOrders: () => context.go('/orders')),
            const SizedBox(height: 16),
          ],
          const _Title(1, Ar.receiveMethod),
          const SizedBox(height: 12),
          _Choice(
              selected: _type == 'pickup',
              icon: LucideIcons.store,
              title: Ar.pickup,
              note: Ar.pickupFree,
              onTap: () => setState(() => _type = 'pickup')),
          const SizedBox(height: 8),
          _Choice(
              selected: _type == 'delivery',
              icon: LucideIcons.truck,
              title: Ar.delivery,
              note: Ar.deliveryByArea,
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
                        error: (_, __) => Text(Ar.zonesLoadErrorRetry,
                            style: context.wex.bodyS),
                        data: (list) => InputDecorator(
                          decoration: InputDecoration(
                              labelText: Ar.deliveryArea,
                              errorText: _zoneError),
                          child: DropdownButton<ShippingZone>(
                            value: _zone,
                            isExpanded: true,
                            underline: const SizedBox.shrink(),
                            hint: const Text(Ar.chooseArea),
                            items: [
                              for (final z in list)
                                DropdownMenuItem(
                                    value: z,
                                    child: Text(Ar.zoneOption(
                                        z.name,
                                        z.feeSdg == 0
                                            ? Ar.pickupFree
                                            : formatMoney(z.feeSdg)))),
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
                            labelText: Ar.deliveryAddress,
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
          const _Title(2, Ar.payMethod),
          const SizedBox(height: 12),
          // Bank transfer is the only payment method the shop supports.
          _Choice(
            selected: true,
            icon: LucideIcons.landmark,
            title: Ar.bankTransfer,
            note: Ar.bankTransferNote,
            badge: Ar.priceLockBadge(formatHoursAr(lockHours)),
            onTap: () {},
          ),
          const SizedBox(height: 24),
          const _Title(3, Ar.contactHeading),
          const SizedBox(height: 16),
          TextField(
            controller: _phone,
            focusNode: _phoneFocus,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            scrollPadding: fieldScrollPadding(context),
            onSubmitted: (_) => _couponFocus.requestFocus(),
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
              labelText: Ar.phoneLabel,
              hintText: Ar.phoneHint,
              errorText: _phoneError,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixIcon: const Icon(LucideIcons.phone, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          if (ref.watch(
              appConfigProvider.select((s) => s.config.flag('coupons')))) ...[
            _couponSection(co),
            const SizedBox(height: 12),
          ],
          TextField(
              controller: _notes,
              focusNode: _notesFocus,
              textInputAction: TextInputAction.newline,
              keyboardType: TextInputType.multiline,
              minLines: 2,
              maxLines: 4,
              maxLength: orderNotesMax,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              scrollPadding: fieldScrollPadding(context),
              onChanged: (_) {
                if (_notesError != null) setState(() => _notesError = null);
              },
              buildCounter: (context,
                      {required currentLength,
                      required isFocused,
                      required maxLength}) =>
                  Text(Ar.notesCounter(currentLength),
                      style: context.wex.label),
              decoration: InputDecoration(
                  labelText: Ar.notesOptional,
                  hintText: Ar.orderNotesHint,
                  errorText: _notesError)),
          const SizedBox(height: 24),
          // Collapsible order summary
          InkWell(
            onTap: () => setState(() => _summaryOpen = !_summaryOpen),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Expanded(
                    child: Text(
                        Ar.orderSummaryItems(itemsLabel(
                            cart.fold<int>(0, (s, i) => s + i.quantity))),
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
                            const SizedBox(width: 8),
                            MoneyText(i.lineTotal,
                                flex: true,
                                style: WexText.bodyS.copyWith(
                                    color: context.wex.text,
                                    fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      const Divider(height: 20),
                      _line(
                          Ar.subtotal,
                          MoneyText(t.subtotal,
                              style: WexText.bodyS.copyWith(
                                  color: context.wex.text,
                                  fontWeight: FontWeight.w600))),
                      if (t.discount > 0)
                        _line(
                            Ar.appDiscountLine(isolate('$pct%')),
                            MoneyText(-t.discount,
                                style: context.wex.bodyS
                                    .copyWith(fontWeight: FontWeight.w600),
                                color: context.wex.success)),
                      if (t.couponDiscount > 0 && co.coupon != null)
                        _line(
                            Ar.couponLine(co.coupon!.code),
                            MoneyText(-t.couponDiscount,
                                style: context.wex.bodyS
                                    .copyWith(fontWeight: FontWeight.w600),
                                color: context.wex.success)),
                      if (_type == 'delivery')
                        _line(
                            Ar.deliveryFee,
                            MoneyText(t.deliveryFee,
                                style: WexText.bodyS.copyWith(
                                    color: context.wex.text,
                                    fontWeight: FontWeight.w600))),
                    ]),
                  ),
          ),
          const SizedBox(height: 12),
          Text(Ar.returnNote, style: context.wex.bodyS),
        ]),
      ),
    );
  }

  QuoteArgs _quoteArgs(List<CartItem> cart, String? coupon) => QuoteArgs(
        [for (final i in cart) (productId: i.productId, quantity: i.quantity)],
        deliveryType: _type,
        zoneId: _type == 'delivery' ? _zone?.id : null,
        couponCode: coupon,
      );

  Widget _couponSection(CheckoutState co) {
    final applied = co.coupon;
    if (applied != null) {
      return Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
        decoration: BoxDecoration(
          color: context.wex.successBg,
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        child: Row(children: [
          Icon(LucideIcons.ticket, size: 20, color: context.wex.successText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(Ar.couponApplied(isolate(applied.code)),
                style: WexText.body.copyWith(color: context.wex.successText)),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: Ar.couponRemove,
              icon:
                  Icon(LucideIcons.x, size: 20, color: context.wex.successText),
              onPressed: () {
                _coupon.clear();
                ref.read(checkoutControllerProvider.notifier).removeCoupon();
              },
            ),
          ),
        ]),
      );
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: TextField(
          controller: _coupon,
          focusNode: _couponFocus,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.characters,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          scrollPadding: fieldScrollPadding(context),
          onChanged: (_) {
            if (co.couponError != null) {
              ref.read(checkoutControllerProvider.notifier).removeCoupon();
            }
          },
          onSubmitted: (_) => _applyCoupon(),
          decoration: InputDecoration(
            labelText: Ar.couponLabel,
            hintText: Ar.couponHint,
            errorText: co.couponError,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            prefixIcon: const Icon(LucideIcons.ticket, size: 20),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: SecondaryButton(Ar.couponApply,
            expand: false,
            onPressed: co.couponBusy ? null : () => _applyCoupon()),
      ),
    ]);
  }

  void _applyCoupon() {
    unawaited(ref.read(checkoutControllerProvider.notifier).applyCoupon(
        _coupon.text, _quoteArgs(ref.read(cartControllerProvider), null)));
  }

  Widget _line(String l, Widget v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: MoneyRow(label: l, labelStyle: context.wex.bodyS, value: v),
      );
}

/// Explains an attempt that cannot simply be retried, with the way out.
class _NoticeBanner extends StatelessWidget {
  final Failure failure;
  final VoidCallback onOrders;
  const _NoticeBanner({required this.failure, required this.onOrders});

  @override
  Widget build(BuildContext context) {
    final reused = failure is IdempotencyKeyReusedFailure;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: context.wex.dangerBg,
            borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(reused ? Ar.idempotencyTitle : Ar.openOrdersTitle,
              style: WexText.body.copyWith(
                  color: context.wex.dangerText, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(failure.message,
              style: WexText.bodyS.copyWith(color: context.wex.dangerText)),
          const SizedBox(height: 12),
          SecondaryButton(Ar.goToOrders, expand: false, onPressed: onOrders),
        ]),
      ),
    );
  }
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
