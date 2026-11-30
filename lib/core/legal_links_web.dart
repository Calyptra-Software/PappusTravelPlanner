import 'package:web/web.dart' as web;

import 'legal_links.dart';

/// The meta names a host sets in `index.html`, for example
/// `<meta name="pappus-imprint" lang="de" content="https://…">`.
const String _imprintName = 'pappus-imprint';
const String _privacyName = 'pappus-privacy';

/// A web build links what the page that serves it names, and nothing if it
/// names nothing; see `legal_links.dart`.
LegalLinks appLegalLinks(String languageCode) {
  final imprint = <LinkTag>[];
  final privacy = <LinkTag>[];
  final metas = web.document.getElementsByTagName('meta');
  for (var i = 0; i < metas.length; i++) {
    final meta = metas.item(i);
    if (meta == null) continue;
    final tag = (
      lang: meta.getAttribute('lang'),
      content: meta.getAttribute('content') ?? '',
    );
    switch (meta.getAttribute('name')) {
      case _imprintName:
        imprint.add(tag);
      case _privacyName:
        privacy.add(tag);
    }
  }
  return LegalLinks(
    imprint: pickLink(imprint, languageCode),
    privacy: pickLink(privacy, languageCode),
  );
}
