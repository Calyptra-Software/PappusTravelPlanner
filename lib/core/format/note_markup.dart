/// Reading a note as the part of Markdown this app knows: bold, italic, struck
/// out, links, headings and lists. Anything else stays as it was typed.
///
/// Pure, and shared by the two ways a note is shown: formatted (`NoteText`) and
/// as plain text where nothing can be formatted ([notePlainText]).
library;

import 'package:markdown/markdown.dart' as md;

/// A stretch of text in one style.
typedef NoteSpan = ({
  String text,
  bool bold,
  bool italic,
  bool struck,

  /// Where a tap leads; its scheme is one of [_linkSchemes].
  Uri? link,
});

/// A paragraph, a heading or an entry of a list.
sealed class NoteBlock {
  const NoteBlock(this.spans, {required this.gapBefore});

  final List<NoteSpan> spans;

  /// Whether a blank line stands between this block and the one before it.
  final bool gapBefore;
}

class NoteParagraph extends NoteBlock {
  const NoteParagraph(super.spans, {required super.gapBefore});
}

class NoteHeading extends NoteBlock {
  const NoteHeading(
    super.spans, {
    required this.level,
    required super.gapBefore,
  });

  /// 1 to 6, the number of `#` before it.
  final int level;
}

class NoteListItem extends NoteBlock {
  const NoteListItem(
    super.spans, {
    required this.marker,
    required this.depth,
    required super.gapBefore,
  });

  /// "•", or the number as it was typed ("12.").
  final String marker;

  /// 0 for an entry of the outermost list.
  final int depth;
}

/// What a link in a note may open. A note can come from somebody else's `.tpt`,
/// so a link reaches a web page, a mail or a phone number and nothing on the
/// device.
const _linkSchemes = {'http', 'https', 'mailto', 'tel'};

/// The longest block whose inline markup is read. The parser's worst cases grow
/// faster than the text, and a note in a foreign `.tpt` can be of any length; a
/// longer block is shown as it was typed.
const _maxInlineLength = 2000;

final _lineBreak = RegExp(r'\r\n?|\n');
final _heading = RegExp(r'^ {0,3}(#{1,6}) +(.+)$');

// No `+`: it marks the good half of a list of pros and cons, which a bullet
// would take away.
final _listItem = RegExp(r'^( *)([-*]|\d{1,9}[.)]) +(.+)$');

/// Reads [note] line by line.
///
/// Not by CommonMark's block rules, because most notes are typed as plain text:
/// every line break stays one, an indented line is no code block, a line under a
/// list ends it unless it is indented, and a numbered entry keeps its number
/// ("12. July" and "14. July" are dates, which CommonMark would count 12, 13).
List<NoteBlock> parseNote(String note) {
  final blocks = <NoteBlock>[];
  // The block being read: its lines, and what makes a block of them.
  final lines = <String>[];
  NoteBlock Function(List<NoteSpan> spans)? build;
  // How far each list around the current entry is indented.
  final indents = <int>[];
  var gap = false;

  void finish() {
    if (build case final build?) blocks.add(build(_spans(lines.join('\n'))));
    build = null;
    lines.clear();
  }

  for (final raw in note.split(_lineBreak)) {
    final line = raw.replaceAll('\t', '    ').trimRight();
    if (line.isEmpty) {
      finish();
      gap = blocks.isNotEmpty;
      continue;
    }
    final gapBefore = gap;
    gap = false;
    if (_heading.firstMatch(line) case final match?) {
      finish();
      indents.clear();
      final level = match[1]!.length;
      lines.add(match[2]!);
      build = (spans) => NoteHeading(spans, level: level, gapBefore: gapBefore);
      finish();
    } else if (_listItem.firstMatch(line) case final match?) {
      finish();
      final indent = match[1]!.length;
      while (indents.isNotEmpty && indent < indents.last + 2) {
        indents.removeLast();
      }
      final depth = indents.length;
      indents.add(indent);
      final marker = match[2]!;
      lines.add(match[3]!);
      build = (spans) => NoteListItem(
        spans,
        marker: marker == '-' || marker == '*' ? '•' : marker,
        depth: depth,
        gapBefore: gapBefore,
      );
    } else if (build != null && indents.isEmpty) {
      lines.add(line);
    } else if (build != null && line.startsWith('  ')) {
      lines.add(line.trimLeft());
    } else {
      finish();
      indents.clear();
      lines.add(line);
      build = (spans) => NoteParagraph(spans, gapBefore: gapBefore);
    }
  }
  finish();
  return blocks;
}

/// [note] without its markup, for the exports and the home-screen widget: a
/// list keeps its markers, and a link with a text of its own is followed by the
/// address it leads to.
String notePlainText(String note) {
  final out = StringBuffer();
  for (final (index, block) in parseNote(note).indexed) {
    if (index > 0) out.write(block.gapBefore ? '\n\n' : '\n');
    final text = _plainText(block.spans);
    if (block case NoteListItem(:final marker, :final depth)) {
      final indent = '  ' * depth;
      out.write('$indent$marker ${text.replaceAll('\n', '\n$indent  ')}');
    } else {
      out.write(text);
    }
  }
  return out.toString().trim();
}

String _plainText(List<NoteSpan> spans) {
  final out = StringBuffer();
  // A link's text can be several spans, one per style.
  final label = StringBuffer();
  for (final (index, span) in spans.indexed) {
    out.write(span.text);
    final link = span.link;
    if (link == null) continue;
    label.write(span.text);
    if (index + 1 < spans.length && spans[index + 1].link == link) continue;
    if (!_isAddress('$label', link)) out.write(' ($link)');
    label.clear();
  }
  return out.toString();
}

/// Whether [label] already says where [link] leads.
bool _isAddress(String label, Uri link) => const [
  '',
  'http://',
  'https://',
  'mailto:',
  'tel:',
].any((prefix) => Uri.tryParse('$prefix$label') == link);

List<NoteSpan> _spans(String text) {
  if (text.length > _maxInlineLength) {
    return [
      (text: text, bold: false, italic: false, struck: false, link: null),
    ];
  }
  final spans = <NoteSpan>[];
  void walk(
    List<md.Node> nodes, {
    bool bold = false,
    bool italic = false,
    bool struck = false,
    Uri? link,
  }) {
    void add(String text) => spans.add((
      text: text,
      bold: bold,
      italic: italic,
      struck: struck,
      link: link,
    ));
    for (final node in nodes) {
      if (node is! md.Element) {
        add(node.textContent);
        continue;
      }
      final href = node.tag == 'a' ? _address(node) : null;
      final target = href == null ? null : _allowedLink(href);
      walk(
        node.children ?? const [],
        bold: bold || node.tag == 'strong',
        italic: italic || node.tag == 'em',
        struck: struck || node.tag == 'del',
        link: link ?? target,
      );
      // Not a link the app opens, so the address is shown rather than lost.
      if (href != null && target == null && href != node.textContent) {
        add(' ($href)');
      }
    }
  }

  walk(_inline.parseInline(text));
  return spans;
}

/// The address of the link [node]. The parser percent-encodes one that was
/// typed without brackets even where it already is ("Z%C3%BCrich"), so that one
/// is taken from its text instead.
String _address(md.Element node) {
  final href = node.attributes['href'] ?? '';
  final text = node.textContent;
  for (final typed in [text, 'http://$text']) {
    if (Uri.encodeFull(typed) == href) return typed;
  }
  return href;
}

Uri? _allowedLink(String address) {
  final uri = Uri.tryParse(address);
  return uri != null && _linkSchemes.contains(uri.scheme) ? uri : null;
}

/// The inline markup a note may have. Images are left out on purpose: nothing a
/// note says may make the app contact a server by itself.
final _inline = md.Document(
  encodeHtml: false,
  withDefaultBlockSyntaxes: false,
  withDefaultInlineSyntaxes: false,
  inlineSyntaxes: [
    md.EscapeSyntax(),
    md.AutolinkSyntax(),
    // Before the words, since an address begins with one.
    _BareLinkSyntax(),
    _WordSyntax(),
    md.LinkSyntax(),
    md.EmphasisSyntax.asterisk(),
    md.EmphasisSyntax.underscore(),
    // Two tildes only: one is a range ("10~12") more often than markup.
    md.DelimiterSyntax(
      '~+',
      requiresDelimiterRun: true,
      allowIntraWord: true,
      tags: [md.DelimiterTag('del', 2)],
    ),
  ],
);

/// An address typed as it is, looked for where one can begin and not after every
/// sign inside one ("a.a.a."), which takes quadratic time.
class _BareLinkSyntax extends md.AutolinkExtensionSyntax {
  static final _inside = RegExp(r'[A-Za-z0-9.+-]_?$');

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final pos = startMatchPos ?? parser.pos;
    final before = parser.source.substring(pos < 2 ? 0 : pos - 2, pos);
    if (_inside.hasMatch(before)) return false;
    return super.tryMatch(parser, startMatchPos);
  }
}

/// Takes a word in one step. The package tries every letter of it, which takes
/// quadratic time on a long one.
class _WordSyntax extends md.InlineSyntax {
  _WordSyntax() : super('[A-Za-z0-9]+');

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final match = pattern.matchAsPrefix(parser.source, parser.pos);
    return match != null && onMatch(parser, match);
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    // Left unwritten: the parser adds it with the text around it.
    parser.advanceBy(match.end - match.start);
    return true;
  }
}
