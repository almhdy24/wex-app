import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/errors/failure.dart';
import '../../../core/format/dates.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/strings.dart';
import '../../../data/models/order.dart';
import '../../../l10n/tr.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/date_text.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';
import '../../../ui/motion_widgets.dart';
import '../../../ui/skeleton.dart';
import '../../../ui/states.dart';
import '../../../ui/tag.dart';
import '../../checkout/presentation/checkout_controller.dart'
    show whatsAppOpenerProvider;
import '../../product/presentation/product_providers.dart'
    show shareServiceProvider;
import '../../push/push_permission.dart';
import '../../review/presentation/review_prompt.dart';
import '../domain/order_summary.dart';
import '../domain/order_timeline.dart';
import '../domain/proof_upload.dart';
import 'order_actions.dart';
import 'orders_screen.dart' show statusKind;
import 'upload_status.dart';

/// Someone else's order, or one that no longer exists (an old notification): a short message
/// instead of the error page.
bool _isUnavailable(Object e) {
  final f = failureOf(e);
  return f is ForbiddenFailure || f is NotFoundFailure;
}

class OrderDetailScreen extends ConsumerStatefulWidget {
  final String orderNumber;
  final bool justCreated;
  const OrderDetailScreen(
      {super.key, required this.orderNumber, this.justCreated = false});
  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.justCreated) {
      // First order: explain notifications once, before the system dialog.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final svc = ref.read(pushServiceProvider);
        if (await svc.alreadyAsked() || !mounted) return;
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (mounted) await explainAndRequestPush(context, ref);
      });
    }
  }

  Future<void> _upload() async {
    final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: ProofImagePolicy.quality,
        maxWidth: ProofImagePolicy.maxSide.toDouble(),
        maxHeight: ProofImagePolicy.maxSide.toDouble());
    if (picked == null) return;
    final ok = await ref
        .read(proofUploadProvider(widget.orderNumber).notifier)
        .start(picked.path);
    _afterUpload(ok);
  }

  /// Same photo, same Idempotency-Key.
  Future<void> _retryUpload() async {
    final ok = await ref
        .read(proofUploadProvider(widget.orderNumber).notifier)
        .retry();
    _afterUpload(ok);
  }

  void _afterUpload(bool ok) {
    if (!ok) return; // the failure is shown inline, with its retry
    ref.invalidate(orderDetailProvider(widget.orderNumber));
    if (mounted) AppToast.success(context, Ar.proofUploaded);
  }

  /// The shop's number from the saved shop settings (app-config value as the fallback).
  String _whatsappNumber() {
    final shop = ref.read(shopProvider).valueOrNull?.whatsapp.trim() ?? '';
    return shop.isNotEmpty
        ? shop
        : ref.read(appConfigProvider).config.whatsappNumber.trim();
  }

  Future<void> _reorder() async {
    final r =
        await ref.read(reorderControllerProvider).reorder(widget.orderNumber);
    if (!mounted) return;
    if (r.orderNumber != null) {
      ref.invalidate(ordersListProvider);
      context.go('/orders/${r.orderNumber}');
    } else if (r.failure is IdempotencyKeyReusedFailure) {
      AppToast.warning(context, Ar.reorderUsed,
          action: ToastAction(Ar.goToOrders, () => context.go('/orders')));
    } else if (r.failure != null) {
      AppToast.failure(context, r.failure!, onRetry: _reorder);
    }
  }

  Future<void> _share(OrderDetail o) async {
    final shared = await ref
        .read(shareServiceProvider)
        .shareText(orderSummaryText(o), subject: Ar.shareOrderHeading);
    if (!shared && mounted) {
      await Clipboard.setData(ClipboardData(text: orderSummaryText(o)));
      if (mounted) AppToast.success(context, Ar.copied);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orderDetailProvider(widget.orderNumber));
    final loaded = async.valueOrNull;
    final upload = ref.watch(proofUploadProvider(widget.orderNumber));
    return AppScaffold(
      appBar: AppTopBar(title: Ar.orderDetails, actions: [
        if (loaded != null)
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: Ar.shareOrder,
              icon: const Icon(LucideIcons.share2, size: 22),
              onPressed: () => unawaited(_share(loaded)),
            ),
          ),
      ]),
      body: async.when(
        loading: () => SkeletonScope(
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: AppScaffold.listPadding(context),
            children: const [
              SkeletonBox(height: 88, radius: Radii.card),
              SizedBox(height: 12),
              SkeletonBox(height: 140, radius: Radii.card),
              SizedBox(height: 12),
              SkeletonBox(height: 120, radius: Radii.card),
            ],
          ),
        ),
        error: (e, _) => _isUnavailable(e)
            ? EmptyState(
                icon: LucideIcons.packageX,
                title: Ar.orderUnavailable,
                actionLabel: Ar.navOrders,
                onAction: () => context.go('/orders'))
            : ErrorState(
                error: e,
                message: 'تعذّر تحميل الطلب.',
                onRetry: () =>
                    ref.invalidate(orderDetailProvider(widget.orderNumber))),
        data: (o) {
          if (o.status == OrderStatus.completed) _askForReviewOnce();
          return RefreshIndicator(
            color: context.wex.primary,
            onRefresh: () async =>
                ref.invalidate(orderDetailProvider(widget.orderNumber)),
            child: ListView(
              padding: AppScaffold.listPadding(context, top: 4),
              children: [
                _Header(order: o, justCreated: widget.justCreated),
                const SizedBox(height: 12),
                if (o.isPending && o.secondsRemaining > 0) ...[
                  _LockCard(order: o),
                  const SizedBox(height: 12),
                ],
                if (o.isExpired) ...[
                  _ExpiredBanner(
                      onReorder:
                          ref.watch(appConfigProvider).config.flag('reorder')
                              ? _reorder
                              : null),
                  const SizedBox(height: 12),
                ],
                if (o.payment.canUpload) ...[
                  _Accounts(order: o),
                  PrimaryButton(
                    o.payment.state == PaymentState.rejected
                        ? 'إعادة رفع الإشعار'
                        : 'ارفع إشعار التحويل',
                    icon: LucideIcons.upload,
                    loading: upload.busy,
                    onPressed: _upload,
                  ),
                  UploadStatus(
                      state: upload,
                      onRetry: _retryUpload,
                      onWhatsApp: _whatsappNumber().isEmpty
                          ? null
                          : () => unawaited(ref.read(whatsAppOpenerProvider)(
                              _whatsappNumber(),
                              text: tr('receipt.whatsappText',
                                  {'orderNo': widget.orderNumber})))),
                  const SizedBox(height: 12),
                ],
                if (o.payment.state == PaymentState.underReview)
                  const _Note(
                      'إشعارك قيد المراجعة. يتأكد طلبك بعد التحقق منه.'),
                if (o.payment.state == PaymentState.approved ||
                    o.status == OrderStatus.completed)
                  const _Note('تم تأكيد طلبك.', good: true),
                _Summary(order: o),
                const SizedBox(height: 12),
                _Timeline(order: o),
                const SizedBox(height: 12),
                const _ReturnPolicy(),
              ],
            ),
          );
        },
      ),
    );
  }

  bool _askedForReview = false;

  /// A delivered order is on screen: the review sheet (at most once per 90 days, see
  /// [maybeAskForReview]) comes after the first frame.
  void _askForReviewOnce() {
    if (_askedForReview) return;
    _askedForReview = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(maybeAskForReview(context, ref));
    });
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: child,
      );
}

/// The one returns policy (owner decision): inspect at receipt, refund only for a clear defect.
class _ReturnPolicy extends StatelessWidget {
  const _ReturnPolicy();
  @override
  Widget build(BuildContext context) => _Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(Ar.returns, style: WexText.titleM),
          const SizedBox(height: 8),
          Text(Ar.returnWindow, style: context.wex.bodyS),
          const SizedBox(height: 8),
          Text(Ar.refundMethod, style: context.wex.bodyS),
        ]),
      );
}

class _Header extends StatelessWidget {
  final OrderDetail order;
  final bool justCreated;
  const _Header({required this.order, required this.justCreated});
  @override
  Widget build(BuildContext context) {
    final date =
        order.timeline.isNotEmpty ? order.timeline.first.createdAt : null;
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (justCreated) ...[
          const Row(children: [
            SuccessCheck(size: 32),
            SizedBox(width: 12),
            Text('تم استلام طلبك', style: WexText.body),
          ]),
          const SizedBox(height: 12),
        ],
        Row(children: [
          Expanded(
            child: OrderNo(order.orderNumber,
                style: WexText.titleM.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: 'نسخ رقم الطلب',
              icon: const Icon(LucideIcons.copy, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: order.orderNumber));
                AppToast.success(context, 'تم نسخ رقم الطلب');
              },
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          StatusPill(resolveStatusLabel(order.statusLabel, order.status),
              kind: statusKind(order.status)),
          const SizedBox(width: 12),
          if (date != null) Flexible(child: DateText(date)),
        ]),
      ]),
    );
  }
}

/// Price-lock countdown driven by the server clock (not the device).
class _LockCard extends ConsumerStatefulWidget {
  final OrderDetail order;
  const _LockCard({required this.order});
  @override
  ConsumerState<_LockCard> createState() => _LockCardState();
}

class _LockCardState extends ConsumerState<_LockCard> {
  late int _remaining = widget.order.secondsRemaining;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final st = ref.read(serverTimeApiProvider).serverTime;
      final exp = widget.order.lockExpiresAt;
      final next = exp != null ? st.secondsUntil(exp) : _remaining - 1;
      if (!mounted) return;
      setState(() => _remaining = next < 0 ? 0 : next);
      if (_remaining == 0) _timer?.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.wex.accentSoft,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.accentLine),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('السعر مثبّت، أكمل التحويل خلال', style: context.wex.bodyS),
          const SizedBox(height: 4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
                formatCountdown(Duration(seconds: _remaining),
                    alwaysHours: true),
                style: WexText.display.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          const SizedBox(height: 4),
          Row(children: [
            Text('المبلغ المطلوب ', style: context.wex.bodyS),
            MoneyText(widget.order.totalSdg, flex: true),
          ]),
        ]),
      );
}

class _ExpiredBanner extends StatelessWidget {
  final VoidCallback? onReorder;
  const _ExpiredBanner({required this.onReorder});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: context.wex.dangerBg,
            borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('انتهت مهلة تثبيت السعر لهذا الطلب.',
              style: WexText.body.copyWith(
                  color: context.wex.dangerText, fontWeight: FontWeight.w600)),
          if (onReorder != null) ...[
            const SizedBox(height: 12),
            SecondaryButton('أعد الطلب بالسعر الحالي', onPressed: onReorder),
          ],
        ]),
      );
}

class _Note extends StatelessWidget {
  final String text;
  final bool good;
  const _Note(this.text, {this.good = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: good ? context.wex.successBg : context.wex.primarySoft,
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: Text(text,
              style: WexText.body.copyWith(
                  color: good
                      ? context.wex.successText
                      : context.wex.onPrimarySoft)),
        ),
      );
}

class _Accounts extends StatelessWidget {
  final OrderDetail order;
  const _Accounts({required this.order});
  @override
  Widget build(BuildContext context) {
    if (order.paymentAccounts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('حساب التحويل', style: WexText.titleM),
          for (final a in order.paymentAccounts) ...[
            const SizedBox(height: 12),
            Text(a.bankName,
                style: WexText.body.copyWith(fontWeight: FontWeight.w600)),
            Text(a.accountName, style: context.wex.bodyS),
            Row(children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(a.accountNumber,
                        style: WexText.numeric.copyWith(fontSize: 16)),
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  tooltip: 'نسخ رقم الحساب',
                  icon: const Icon(LucideIcons.copy, size: 20),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: a.accountNumber));
                    AppToast.success(context, 'تم نسخ رقم الحساب');
                  },
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final OrderDetail order;
  const _Summary({required this.order});
  Widget _row(String l, Widget v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: MoneyRow(label: l, value: v),
      );
  @override
  Widget build(BuildContext context) => _Card(
        child: Column(children: [
          _row(
              'المجموع الفرعي',
              MoneyText(order.subtotalSdg,
                  style: WexText.body.copyWith(fontWeight: FontWeight.w600))),
          if (order.couponCode != null && order.couponDiscountSdg > 0)
            _row(
                Ar.couponLine(order.couponCode!),
                MoneyText(-order.couponDiscountSdg,
                    style: WexText.body.copyWith(fontWeight: FontWeight.w600),
                    color: context.wex.success)),
          if (order.discountSdg > 0)
            _row(
                'الخصم',
                MoneyText(-order.discountSdg,
                    style: WexText.body.copyWith(fontWeight: FontWeight.w600),
                    color: context.wex.success)),
          if (order.deliveryType == 'delivery')
            _row(
                'رسوم التوصيل',
                MoneyText(order.deliveryFeeSdg,
                    style: WexText.body.copyWith(fontWeight: FontWeight.w600))),
          const Divider(height: 24),
          Row(children: [
            const Text('الإجمالي', style: WexText.titleM),
            const SizedBox(width: 12),
            MoneyText.large(order.totalSdg, flex: true),
          ]),
        ]),
      );
}

class _Timeline extends StatelessWidget {
  final OrderDetail order;
  const _Timeline({required this.order});

  @override
  Widget build(BuildContext context) {
    final steps = buildOrderTimeline(
      status: order.status,
      deliveryType: order.deliveryType,
      paymentState: order.payment.state,
      events: order.timeline,
      statusLabel: order.statusLabel,
    );
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(Ar.timelineHeading, style: WexText.titleM),
        const SizedBox(height: 16),
        for (var i = 0; i < steps.length; i++)
          _Step(step: steps[i], last: i == steps.length - 1, index: i),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  final TimelineStep step;
  final bool last;
  final int index;
  const _Step({required this.step, required this.last, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final Widget dot = switch (step.state) {
      TimelineState.done => Container(
          width: 24,
          height: 24,
          decoration:
              BoxDecoration(color: context.wex.primary, shape: BoxShape.circle),
          child:
              Icon(LucideIcons.check, size: 14, color: context.wex.onPrimary)),
      TimelineState.current => Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: context.wex.primary, width: 2)),
          child: Center(
              child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: context.wex.primary, shape: BoxShape.circle)))),
      TimelineState.upcoming => Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: context.wex.line, width: 2))),
      TimelineState.failed => Container(
          width: 24,
          height: 24,
          decoration:
              BoxDecoration(color: context.wex.danger, shape: BoxShape.circle),
          child: Icon(LucideIcons.x, size: 14, color: context.wex.onPrimary)),
    };
    final muted = step.state == TimelineState.upcoming;
    return Semantics(
      container: true,
      label: Ar.timelineStepLabel(
          step.label,
          switch (step.state) {
            TimelineState.done => Ar.timelineDone,
            TimelineState.current => Ar.timelineCurrent,
            TimelineState.upcoming => Ar.timelineUpcoming,
            TimelineState.failed => Ar.timelineFailed,
          }),
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 24,
            child: Column(children: [
              NodeReveal(
                  index: index,
                  pulse: step.state == TimelineState.current,
                  child: dot),
              if (!last)
                const Expanded(child: VerticalDivider(width: 2, thickness: 2))
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(step.label,
                        style: WexText.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: step.state == TimelineState.failed
                                ? context.wex.danger
                                : (muted
                                    ? context.wex.muted
                                    : context.wex.text))),
                    if (step.at != null) DateText(step.at!),
                    if ((step.note ?? '').isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(step.note!, style: context.wex.bodyS)),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }
}
