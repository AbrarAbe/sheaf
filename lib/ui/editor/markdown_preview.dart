import 'dart:io';

import 'package:markdown/markdown.dart' as md;
import 'package:markdown_widget/markdown_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../logic/markdown_preview_input.dart';
import '../../theme/quire_colors.dart';
import '../../theme/quire_theme.dart';

/// Inline syntax for `<u>text</u>` — the one raw-HTML tag Sheaf renders
/// (spec story 10's underline). Every other HTML tag stays literal text.
class _UnderlineSyntax extends md.InlineSyntax {
  _UnderlineSyntax() : super(r'<u>(.+?)</u>', caseSensitive: false);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('u', match[1]!));
    return true;
  }
}

/// Strips leading whitespace from any indented block so it renders as
/// prose, not `<pre>` code, and never shows a visible indent.
///
/// The markdown package's default `CodeBlockSyntax` (a *standard* block
/// syntax, not in any `ExtensionSet`) turns 4-space+ indentation into a
/// code block, and 1–3-space indents leak into the paragraph as visual
/// leading whitespace. We can't disable either via `extensionSet` — the
/// 4-space parser lives in `BlockParser.standardBlockSyntaxes`. This
/// custom syntax runs *before* the standards (document syntaxes are tried
/// first in `BlockParser.parseLines`) and strips *all* leading spaces and
/// tabs, so no indent shows unless it's part of a list marker. Fenced
/// ``` code still wins because the fences must open at column 0 and are
/// matched earlier by `CodeFenceSyntax`.
class _IndentedParagraphSyntax extends md.BlockSyntax {
  static final _pattern = RegExp(r'^[ \t]+');

  @override
  RegExp get pattern => _pattern;

  @override
  bool canEndBlock(md.BlockParser parser) => false;

  const _IndentedParagraphSyntax();

  static String _stripIndent(String line) {
    final m = _pattern.firstMatch(line);
    return m == null ? line : line.substring(m.end);
  }

  @override
  bool canParse(md.BlockParser parser) {
    // Never override a list/quote parent — list-item continuation and
    // nested-list indentation are the only place indent is *semantic*.
    if (parser.parentSyntax != null) return false;
    // Never touch a fence opener — must open at column 0.
    final line = parser.current.content;
    if (line.startsWith('```') || line.startsWith('~~~')) return false;
    return _pattern.hasMatch(line);
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final lines = <String>[_stripIndent(parser.current.content)];
    parser.advance();
    while (!parser.isDone && _pattern.hasMatch(parser.current.content)) {
      lines.add(_stripIndent(parser.current.content));
      parser.advance();
    }
    return md.Element('p', [md.UnparsedContent(lines.join('\n'))]);
  }
}

class _UnderlineNode extends SpanNode {
  _UnderlineNode(this._element);

  final md.Element _element;

  @override
  InlineSpan build() => TextSpan(
    text: _element.textContent,
    style: (parentStyle ?? const TextStyle()).copyWith(decoration: TextDecoration.underline),
  );
}

/// Rendered markdown for the read mode of the editor.
/// Paper prose: Hanken for reading, Bricolage for headings, mono for code.
/// Images resolve vault-relative paths against [vaultRoot]; the Obsidian
/// `![alt|400]` width syntax constrains display width.
class MarkdownPreview extends StatelessWidget {
  const MarkdownPreview({
    super.key,
    required this.body,
    required this.vaultRoot,
    required this.scrollController,
    this.previewPadding,
    this.baseFontSize = 16,
    this.showPreviewTags = true,
  });

  final String body;
  final Directory vaultRoot;
  final ScrollController scrollController;
  final EdgeInsetsGeometry? previewPadding;

  /// Base size from settings (story 16); all preview sizes scale by it/16.
  final double baseFontSize;

  /// Whether rendered inline `#tags` are shown (v0.3.9 task 5). When false
  /// prose tags are removed from the rendered text; tags inside inline code
  /// spans and fenced code blocks stay literal. Defaults to true (current
  /// behavior preserved).
  final bool showPreviewTags;

  double get _scale => baseFontSize / 16;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quire =
        theme.extension<QuireColors>() ??
        (theme.brightness == Brightness.dark ? quireColorsDark : quireColorsLight);
    final onSurface = theme.colorScheme.onSurface;
    final inset = theme.colorScheme.surfaceContainerHighest;

    final config = MarkdownConfig(
      configs: [
        ImgConfig(builder: _image),
        PConfig(
          textStyle: safeHanken(
            TextStyle(
              fontSize: 16 * _scale,
              height: 26 / 16,
              fontWeight: FontWeight.w400,
              color: onSurface,
            ),
          ),
        ),
        H1Config(
          style: safeBricolage(
            TextStyle(
              fontSize: 28,
              height: 34 / 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: onSurface,
            ),
          ),
        ),
        H2Config(
          style: safeBricolage(
            TextStyle(
              fontSize: 22,
              height: 28 / 22,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: onSurface,
            ),
          ),
        ),
        H3Config(
          style: safeHanken(
            TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: onSurface),
          ),
        ),
        CodeConfig(
          style: safeMono(
            TextStyle(fontSize: 13, height: 18 / 13, color: onSurface, backgroundColor: inset),
          ),
        ),
        PreConfig(
          textStyle: safeMono(TextStyle(fontSize: 13, height: 18 / 13, color: onSurface)),
          decoration: BoxDecoration(
            color: inset,
            borderRadius: BorderRadius.circular(QuireRadius.s),
            border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
          ),
          padding: const EdgeInsets.all(14),
          language: '',
        ),
        BlockquoteConfig(sideColor: theme.colorScheme.primary, textColor: onSurface),
        LinkConfig(
          style: safeHanken(
            TextStyle(
              color: theme.colorScheme.primary,
              decoration: TextDecoration.underline,
              decorationColor: theme.colorScheme.primary,
            ),
          ),
        ),
        TableConfig(
          headerStyle: safeHanken(
            TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: onSurface),
          ),
          bodyStyle: safeHanken(TextStyle(fontSize: 14, height: 20 / 14, color: onSurface)),
          wrapper: (child) => Container(
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(QuireRadius.s),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
        ListConfig(
          marker: (isOrdered, depth, index) => Container(
            margin: const EdgeInsets.only(top: 10, right: 8),
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
          ),
        ),
        CheckBoxConfig(builder: (checked) => _taskCheckbox(checked, theme, quire)),
      ],
    );

    // Empty body placeholder inside preview
    if (body.trim().isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Nothing written yet.\nSwitch to Normal or Markdown to start.',
            textAlign: TextAlign.center,
            style: safeHanken(TextStyle(fontSize: 14, height: 20 / 14, color: quire.textTertiary)),
          ),
        ),
      );
    }

    return SelectionArea(
      child: SingleChildScrollView(
        controller: scrollController,
        padding: previewPadding,
        // padding: const EdgeInsets.only(top: 2, right: 24, bottom: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _generator().buildWidgets(
            prepareMarkdownForPreview(body, showTags: showPreviewTags),
            config: config,
          ),
        ),
      ),
    );
  }

  MarkdownGenerator _generator() => MarkdownGenerator(
    linesMargin: const EdgeInsets.symmetric(vertical: 7),
    blockSyntaxList: const [_IndentedParagraphSyntax()],
    inlineSyntaxList: [_UnderlineSyntax()],
    generators: [
      SpanNodeGeneratorWithTag(tag: 'u', generator: (e, config, visitor) => _UnderlineNode(e)),
    ],
  );

  /// Task-list checkbox marker, centered in the marker column and aligned
  /// with the first line of its item text.
  ///
  /// markdown_widget wraps the widget returned by [CheckBoxConfig.builder] in
  /// a [WidgetSpan] whose default [PlaceholderSpan.alignment] is `bottom` —
  /// the child's bottom edge sits on the marker column's line bottom. A bare
  /// icon is therefore pinned to the top-left of the 32px marker column
  /// (`ListConfig.marginLeft` default) and floats above the first text line.
  ///
  /// We wrap the icon in a box exactly as tall as the first text line (the
  /// paragraph line height) and as wide as the marker column, centering the
  /// icon both ways. The box's bottom is aligned to the line bottom and its
  /// height equals the line height, so the box spans the first line exactly
  /// and the icon's center lands on the first line's vertical center.
  Widget _taskCheckbox(bool checked, ThemeData theme, QuireColors quire) {
    // First line height of item text: fontSize(16 * _scale) * height(26/16).
    final lineHeight = 26 * _scale;
    return SizedBox(
      width: 32, // ListConfig.marginLeft default — marker column width.
      height: lineHeight,
      child: Center(
        child: Icon(
          checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
          size: 18,
          color: checked ? theme.colorScheme.primary : quire.textTertiary,
        ),
      ),
    );
  }

  Widget _image(String url, Map<String, String> attributes) {
    final rawAlt = attributes['alt'] ?? '';

    // Obsidian width syntax rides at the end of alt text: `pic|300`.
    String alt = rawAlt;
    int? width;
    final pipe = rawAlt.lastIndexOf('|');
    if (pipe != -1 && pipe < rawAlt.length - 1) {
      final parsed = int.tryParse(rawAlt.substring(pipe + 1).trim());
      if (parsed != null && parsed > 0) {
        alt = rawAlt.substring(0, pipe).trim();
        width = parsed;
      }
    }

    // v0.3.4 renamed the attachments directory from `attachments/` to
    // `.attachments/`. Existing notes still reference the old path in
    // their markdown (`![x](attachments/foo.png)`); the directory-level
    // migration moved the files but did not rewrite the note text.
    //
    // Filenames with whitespace are stored on disk verbatim (e.g.
    // `My Photo.png`) but appear in markdown as URL-encoded sequences
    // (`My%20Photo.png`) because spaces aren't valid in markdown URLs.
    // Decode before lookup; fall back to the legacy directory when the
    // canonical path is missing.
    final decodedUrl = Uri.decodeFull(url);
    var file = File(p.join(vaultRoot.path, decodedUrl));
    if (!file.existsSync() && !decodedUrl.startsWith('.attachments/')) {
      final legacyUrl = decodedUrl.replaceFirst('attachments/', '.attachments/');
      final legacyFile = File(p.join(vaultRoot.path, legacyUrl));
      if (legacyFile.existsSync()) file = legacyFile;
    }

    Widget image;
    if (!file.existsSync()) {
      image = Builder(
        builder: (context) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(QuireRadius.s),
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image, size: 16, color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 8),
              Text(
                alt.isEmpty ? url : alt,
                style: safeMono(
                  TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      image = ClipRRect(
        borderRadius: BorderRadius.circular(QuireRadius.s),
        child: Image.file(
          file,
          width: width?.toDouble(),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
        ),
      );
    }

    return KeyedSubtree(key: Key(width == null ? 'md-img-natural' : 'md-img-$width'), child: image);
  }
}
