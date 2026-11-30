import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/app_info.dart';
import 'package:travelplanner/core/legal_links.dart';

/// Which imprint and privacy policy *About* links: the publisher's pages in an
/// installed build, in the app's language where the site has it, and on the
/// web whatever the serving page names in its `<meta>` tags.
void main() {
  group('the publisher\'s pages', () {
    test('are German under /de/ and English at the root', () {
      expect(appWebsiteUrl('de'), 'https://calyptra-software.org/de/pappus/');
      expect(appWebsiteUrl('en'), 'https://calyptra-software.org/pappus/');
      final de = calyptraLegalLinks('de');
      expect(de.imprint, 'https://calyptra-software.org/de/imprint/');
      expect(de.privacy, 'https://calyptra-software.org/de/privacy/');
    });

    test('fall back to English for a language the site lacks', () {
      final zh = calyptraLegalLinks('zh');
      expect(zh.imprint, 'https://calyptra-software.org/imprint/');
      expect(zh.privacy, 'https://calyptra-software.org/privacy/');
    });

    test('are what an installed build links', () {
      final links = appLegalLinks('de');
      expect(links.imprint, calyptraLegalLinks('de').imprint);
      expect(links.privacy, calyptraLegalLinks('de').privacy);
    });
  });

  group('pickLink', () {
    const en = (lang: 'en', content: 'https://example.org/imprint');
    const de = (lang: 'de-DE', content: 'https://example.org/de/impressum');
    const any = (lang: null, content: 'https://example.org/legal');

    test('takes the tag in the app\'s language', () {
      expect(pickLink([en, de, any], 'de'), 'https://example.org/de/impressum');
      expect(pickLink([en, de, any], 'en'), 'https://example.org/imprint');
    });

    test('falls back to the tag without a language', () {
      expect(pickLink([en, de, any], 'zh'), 'https://example.org/legal');
      expect(pickLink([en, de], 'zh'), isNull);
    });

    test('is absent without tags', () {
      expect(pickLink(const [], 'en'), isNull);
    });

    test('treats an empty or non-http content as no link', () {
      expect(pickLink([(lang: 'de', content: ''), any], 'de'), isNull);
      expect(
        pickLink([(lang: null, content: 'javascript:alert(1)')], 'en'),
        isNull,
      );
      expect(pickLink([(lang: null, content: 'mailto:a@b.c')], 'en'), isNull);
    });

    test('trims what it returns', () {
      expect(
        pickLink([(lang: null, content: '  https://example.org/x \n')], 'en'),
        'https://example.org/x',
      );
    });
  });
}
