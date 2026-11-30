/// The imprint and privacy policy of whoever offers this app, linked from
/// *About*.
///
/// An installed build is published from one place, so it links that
/// publisher's pages ([calyptraLegalLinks]). A web build is different: the
/// release's `pappus-<version>-web.zip` is hosted by anyone who wants to, and
/// the operator of a site is whoever serves it, so the links come from the
/// page that serves it. `legal_links_web.dart` reads them from `<meta>` tags in
/// `index.html`, which the zip ships without: a host who adds none shows none,
/// rather than naming somebody else as the operator of their site
/// (`docs/self-hosting.md`, `docs/design/web.md`).
library;

import 'app_info.dart';

export 'legal_links_io.dart'
    if (dart.library.js_interop) 'legal_links_web.dart';

/// Links to an imprint and a privacy policy; either may be absent.
class LegalLinks {
  const LegalLinks({this.imprint, this.privacy});

  final String? imprint;
  final String? privacy;
}

/// The publisher's own pages, in [languageCode] where the site has it.
LegalLinks calyptraLegalLinks(String languageCode) => LegalLinks(
  imprint: calyptraSitePage('imprint', languageCode),
  privacy: calyptraSitePage('privacy', languageCode),
);

/// One `<meta>` tag naming a link: its `lang` attribute, if any, and its
/// `content`.
typedef LinkTag = ({String? lang, String content});

/// The link among [tags] for [languageCode]: the tag in that language, else the
/// one without a language, else none. A tag whose content is not an http(s)
/// URL counts as absent, so an empty one switches a link off.
///
/// Pure, so the choice is testable without a browser.
String? pickLink(Iterable<LinkTag> tags, String languageCode) {
  bool usable(LinkTag tag) {
    final uri = Uri.tryParse(tag.content.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String? languageOf(LinkTag tag) {
    final lang = tag.lang?.trim().toLowerCase();
    if (lang == null || lang.isEmpty) return null;
    return lang.split('-').first;
  }

  final wanted = languageCode.toLowerCase();
  final tag =
      tags.where((tag) => languageOf(tag) == wanted).firstOrNull ??
      tags.where((tag) => languageOf(tag) == null).firstOrNull;
  return tag != null && usable(tag) ? tag.content.trim() : null;
}
