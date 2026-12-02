import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/env.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/strings.dart';
import '../../../l10n/tr.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/chip_button.dart';
import '../../../ui/icons.dart';
import '../../../ui/states.dart';
import '../../account/presentation/developer_credit.dart'
    show externalLinkOpenerProvider;
import '../domain/policy_document.dart';
import 'policy_controller.dart';

/// Where a guest asks for deletion in the browser.
String get guestDeletionUrl => '${Env.origin}/delete-account/request';

/// In-app reader for a stored page (policies, FAQ, contact...). The text comes from the API;
/// the last good copy is kept on the device.
class PolicyScreen extends ConsumerWidget {
  final String slug;
  const PolicyScreen({super.key, required this.slug});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(policyControllerProvider(slug));
    final ctl = ref.read(policyControllerProvider(slug).notifier);
    final Widget body;
    if (s.unavailable) {
      body = EmptyState(
        icon: LucideIcons.fileText,
        title: tr('page.unavailable'),
        actionLabel: Ar.back,
        onAction: () => context.canPop() ? context.pop() : context.go('/'),
      );
    } else if (s.page == null && s.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (s.page == null) {
      body = ErrorState(
          error: s.error,
          message: Ar.policyLoadFailed,
          onRetry: () => unawaited(ctl.retry()));
    } else {
      body =
          _Page(slug: slug, state: s, onLang: (l) => unawaited(ctl.setLang(l)));
    }
    return AppScaffold(
      appBar: AppTopBar(title: s.page?.title ?? Ar.policyFallbackTitle),
      body: body,
    );
  }
}

class _Page extends ConsumerWidget {
  final String slug;
  final PolicyViewState state;
  final void Function(String lang) onLang;
  const _Page({required this.slug, required this.state, required this.onLang});

  /// Server dates are UTC; a bare date or time without a zone is read as UTC.
  static String _date(String raw) {
    final d = DateTime.tryParse(raw);
    if (d == null) return '';
    return formatDateAr(
        d.isUtc ? d : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = state.page!;
    final blocks = page.blocks;
    final english = state.lang == 'en';
    final meta = [
      if (_date(page.effectiveDate).isNotEmpty)
        '${Ar.pageEffectiveFrom} ${_date(page.effectiveDate)}',
      if (_date(page.updatedAt).isNotEmpty)
        '${Ar.pageLastUpdated} ${_date(page.updatedAt)}',
    ];
    return SelectionArea(
      child: Directionality(
        textDirection: english ? TextDirection.ltr : TextDirection.rtl,
        child: ListView(
          key: const ValueKey('policy-body'),
          padding: AppScaffold.listPadding(context, top: 8),
          children: [
            if (state.englishAvailable)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(children: [
                    Expanded(
                        child: ChipButton(
                            label: Ar.pageLangArabic,
                            icon: LucideIcons.languages,
                            selected: !english,
                            onPressed: () => onLang('ar'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: ChipButton(
                            label: Ar.pageLangEnglish,
                            icon: LucideIcons.languages,
                            selected: english,
                            onPressed: () => onLang('en'))),
                  ]),
                ),
              ),
            if (state.fromCache)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(tr('page.cached'),
                    key: const ValueKey('page-cached'),
                    style:
                        context.wex.bodyS.copyWith(color: context.wex.muted)),
              ),
            if (meta.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(meta.join(' · '), style: context.wex.bodyS),
              ),
            ...(slug == 'faq'
                ? _faq(context, blocks)
                : [
                    for (final b in blocks) _Block(b),
                  ]),
          ],
        ),
      ),
    );
  }

  /// FAQ: each `###` question is an expandable tile holding what follows it until the next one.
  List<Widget> _faq(BuildContext context, List<PolicyBlock> blocks) {
    final out = <Widget>[];
    String? q;
    var answer = <PolicyBlock>[];
    void close() {
      if (q == null) return;
      out.add(_FaqTile(question: q!, answer: answer));
      q = null;
      answer = [];
    }

    for (final b in blocks) {
      if (b is PolicySubheading) {
        close();
        q = b.text;
      } else if (q != null && b is! PolicyHeading) {
        answer.add(b);
      } else {
        close();
        out.add(_Block(b));
      }
    }
    close();
    return out;
  }
}

class _FaqTile extends StatelessWidget {
  final String question;
  final List<PolicyBlock> answer;
  const _FaqTile({required this.question, required this.answer});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(question,
              style: WexText.body.copyWith(fontWeight: FontWeight.w600)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final b in answer) _Block(b)],
        ),
      );
}

class _Block extends ConsumerWidget {
  final PolicyBlock block;
  const _Block(this.block);

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (block) {
        PolicyHeading(:final text) => Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(text, style: WexText.titleM)),
        PolicySubheading(:final text) => Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(text,
                style: WexText.body.copyWith(fontWeight: FontWeight.w600))),
        PolicyParagraph(:final text) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(text, style: WexText.body.copyWith(height: 1.8))),
        PolicyList(:final items) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(children: [
              for (final i in items)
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
        PolicyDeleteForm() => _DeleteEntry(
            signedIn: ref
                .watch(authControllerProvider.select((a) => a.isAuthenticated)),
          ),
      };
}

/// The deletion entry: the in-app screen when signed in, the web request page for guests.
class _DeleteEntry extends ConsumerWidget {
  final bool signedIn;
  const _DeleteEntry({required this.signedIn});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: PrimaryButton(
          Ar.pageDeleteMyAccount,
          icon: LucideIcons.userX,
          onPressed: () => signedIn
              ? unawaited(context.push('/account/delete'))
              : unawaited(
                  ref.read(externalLinkOpenerProvider)(guestDeletionUrl)),
        ),
      );
}
