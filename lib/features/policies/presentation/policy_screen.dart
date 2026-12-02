import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';
import '../../../core/utils/launchers.dart';
import '../../../data/models/shop.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/states.dart';
import '../data/policy_repository.dart';
import '../domain/policy_document.dart';

final policyProvider = FutureProvider.autoDispose
    .family<PolicyDocument, String>(
        (ref, slug) => ref.read(policyRepositoryProvider).load(slug));

/// In-app reader for a policy page. Works offline once the page has been opened (or
/// refreshed in the background) on this device.
class PolicyScreen extends ConsumerWidget {
  final String slug;
  const PolicyScreen({super.key, required this.slug});

  static Map<String, String> tokens(Shop? s) => s == null
      ? const {}
      : {
          'shop_address': s.address,
          'shop_phone': s.phone,
          'shop_whatsapp': s.whatsapp,
          'working_hours': s.workingHours,
          if (s.lockHours > 0) 'lock_hours': '${s.lockHours}',
        };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(policyProvider(slug));
    final shop = ref.watch(shopProvider).valueOrNull;
    return AppScaffold(
      appBar:
          AppTopBar(title: async.valueOrNull?.title ?? Ar.policyFallbackTitle),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            error: e,
            message: Ar.policyLoadFailed,
            onRetry: () => ref.invalidate(policyProvider(slug))),
        data: (doc) => _Body(doc: doc.resolve(tokens(shop)), shop: shop),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final PolicyDocument doc;
  final Shop? shop;
  const _Body({required this.doc, required this.shop});

  @override
  Widget build(BuildContext context) => ListView(
        key: const ValueKey('policy-body'),
        padding: AppScaffold.listPadding(context, top: 8),
        children: [
          if (doc.intro.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child:
                    Text(doc.intro, style: WexText.body.copyWith(height: 1.8))),
          for (final s in doc.sections) ...[
            if (s.heading.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  child: Text(s.heading, style: WexText.titleM)),
            for (final b in s.blocks) _block(context, b),
          ],
        ],
      );

  Widget _block(BuildContext context, PolicyBlock b) => switch (b) {
        PolicyParagraph() => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(b.text, style: WexText.body.copyWith(height: 1.8))),
        PolicyList() => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(children: [
              for (final i in b.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                            padding: const EdgeInsetsDirectional.only(
                                top: 2, end: 8),
                            child: Text('•', style: context.wex.bodyS)),
                        Expanded(
                            child: Text(i,
                                style: WexText.body.copyWith(height: 1.8))),
                      ]),
                ),
            ])),
        PolicyContact() => _Contact(shop: shop),
      };
}

class _Contact extends StatelessWidget {
  final Shop? shop;
  const _Contact({required this.shop});

  @override
  Widget build(BuildContext context) {
    final s = shop;
    if (s == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (s.address.isNotEmpty) Text(s.address, style: WexText.body),
        if (s.workingHours.isNotEmpty)
          Text(s.workingHours, style: context.wex.bodyS),
        if (s.whatsapp.isNotEmpty) ...[
          const SizedBox(height: 8),
          SecondaryButton(Ar.policyWhatsapp,
              expand: false, onPressed: () => openWhatsApp(s.whatsapp)),
        ],
      ]),
    );
  }
}
