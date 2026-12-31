import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/services/translation_service.dart';
import 'package:gitget/utils/readme_translator.dart';

void main() {
  test('protects code, commands, links and html, and restores verbatim', () {
    const markdown = '''
# Hello World

Install with `npm install -g foo` and run it.

```bash
git clone https://github.com/acme/demo.git
cd demo
```

Visit [our site](https://example.com/docs) or <b>bold</b> &amp; more.

| Feature | Description |
| --- | --- |
| Speed | Fast |
''';

    final protected = ReadmeTranslator.protect(markdown);
    final encoded = protected.encoded;

    // Prose stays translatable.
    expect(encoded, contains('Hello World'));
    expect(encoded, contains('Install with'));
    expect(encoded, contains('Feature'));
    expect(encoded, contains('Description'));

    // Code, commands, links, html, entities and structure are shielded.
    expect(encoded, isNot(contains('npm install')));
    expect(encoded, isNot(contains('git clone')));
    expect(encoded, isNot(contains('https://example.com/docs')));
    expect(encoded, isNot(contains('[our site]')));
    expect(encoded, isNot(contains('<b>')));
    expect(encoded, isNot(contains('&amp;')));
    expect(encoded, isNot(contains('|')));

    // Round-trip without translation is lossless.
    expect(ReadmeTranslator.restore(encoded, protected.tokens), markdown);
  });

  test('keeps already-Chinese and symbol-only spans untouched', () {
    const markdown = '''
# 中文标题

English intro paragraph.

纯中文段落不应该被再次翻译。
''';
    final protected = ReadmeTranslator.protect(markdown);
    expect(protected.encoded, contains('English intro paragraph.'));
    expect(protected.encoded, isNot(contains('纯中文段落')));
    expect(ReadmeTranslator.restore(protected.encoded, protected.tokens),
        markdown);
  });

  test('returns null when the translator drops a placeholder', () {
    const markdown = 'Use `flutter run` to start.';
    final protected = ReadmeTranslator.protect(markdown);
    expect(ReadmeTranslator.restore('使用它来启动。', protected.tokens), isNull);
  });

  test('splitIntoChunks respects the size limit and keeps text intact', () {
    final text =
        List.generate(20, (i) => 'Paragraph $i ${'word ' * 20}').join('\n\n');
    final chunks = TranslationService.splitIntoChunks(text, 300);
    expect(chunks.length, greaterThan(1));
    expect(chunks.every((c) => c.length <= 300), isTrue);
    expect(chunks.join('\n\n'), text);
  });
}
