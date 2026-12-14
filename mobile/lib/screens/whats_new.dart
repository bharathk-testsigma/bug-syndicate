// What's new: release notes for testers. Works signed in or out.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../content_releases.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

const _repo = 'https://github.com/bharathk-testsigma/bug-syndicate';

class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return BsScaffold(
      title: 'What’s new',
      testId: 'whats-new-page',
      body: ScreenBody(
        band: const Band(title: 'What’s new', subtitle: 'Changes to Bug Syndicate, written for testers: what changed, and what to re-run.'),
        children: [
          for (var i = 0; i < releases.length; i++) _release(context, p, i, releases[i]),
          Align(alignment: Alignment.centerLeft, child: LinkBtn('Back', testId: 'whats-new-back', onTap: () => Navigator.of(context).maybePop())),
        ],
      ),
    );
  }

  Widget _release(BuildContext context, Palette p, int i, Release r) {
    final slug = r.version.replaceAll('.', '-').replaceAll(' ', '-');
    final web = !r.version.startsWith('mobile');
    return Panel(
      hard: i == 0,
      testId: 'whats-new-release-$slug',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Tid('whats-new-version-$slug', child: Text(web ? 'v${r.version}' : r.version, style: ts(14, FontWeight.w800, p.text, features: tabular))),
          Text(isoToUs(r.date), style: ts(13, FontWeight.w600, p.text2)),
          if (i == 0)
            Tid(
              'whats-new-latest',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(color: p.mint, borderRadius: BorderRadius.circular(999), border: Border.all(color: p.dark ? Colors.black : p.ink)),
                child: Text('Latest', style: ts(12.5, FontWeight.w700, const Color(0xFF0E1B33))),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        Semantics(header: true, child: Text(r.title, style: ts(19, FontWeight.w800, p.text, height: 1.25))),
        const SizedBox(height: 4),
        Text(r.summary, style: ts(14.5, FontWeight.w500, p.text2, height: 1.45)),
        for (final s in r.sections)
          Tid.box(
            'whats-new-$slug-${s.kind}',
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(sectionTitles[s.kind] ?? s.kind, style: ts(15, FontWeight.w800, s.kind == 'retest' ? p.warning : p.text)),
                const SizedBox(height: 4),
                for (final item in s.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('•  ', style: ts(14, FontWeight.w800, p.text)),
                      Expanded(child: Text(item, style: ts(14, FontWeight.w500, p.text, height: 1.4))),
                    ]),
                  ),
              ]),
            ),
          ),
        if (web)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LinkBtn('Copy the v${r.version} release link', small: true, testId: 'whats-new-github-$slug', onTap: () {
              Clipboard.setData(ClipboardData(text: '$_repo/releases/tag/v${r.version}'));
              context.toast.success('Link copied', '$_repo/releases/tag/v${r.version}');
            }),
          ),
      ]),
    );
  }
}
