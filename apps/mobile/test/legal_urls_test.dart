import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halisaha/core/config/app_config.dart';

void main() {
  const pages = <String>[
    AppConfig.legalAbout,
    AppConfig.legalPrivacy,
    AppConfig.legalTerms,
    AppConfig.legalKvkk,
    AppConfig.legalDistanceSales,
  ];

  test('every legal link points at a page that exists in site/legal', () {
    for (final page in pages) {
      expect(File('../../site/legal/$page').existsSync(), isTrue, reason: page);
    }
  });

  test('legal links are absolute https URLs even without LEGAL_BASE_URL', () {
    for (final page in pages) {
      final url = Uri.parse(AppConfig.legalUrl(page));
      expect(url.scheme, 'https', reason: page);
      expect(url.path.endsWith('/$page'), isTrue, reason: page);
    }
  });
}
