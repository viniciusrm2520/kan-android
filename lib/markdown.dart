import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

// O Kan aceita descrição e comentários em texto, Markdown ou HTML. O editor
// do site (Tiptap + tiptap-markdown) grava HTML; a API e o MCP costumam gravar
// Markdown. O app exibe tudo como Markdown e salva em Markdown, que o site
// também entende.

final _htmlTag = RegExp(
  r'</?(p|br|div|strong|b|em|i|s|del|u|code|pre|a|ul|ol|li|h[1-6]|blockquote|hr|span|label|input)\b[^>]*>',
  caseSensitive: false,
);

/// Devolve o conteúdo em Markdown: converte se vier em HTML.
String toMarkdown(String? text) {
  if (text == null || text.trim().isEmpty) return '';
  if (!_htmlTag.hasMatch(text)) return text.trim();
  return htmlToMarkdown(text);
}

RegExp _re(String p) => RegExp(p, caseSensitive: false, dotAll: true);

String _decode(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&amp;', '&');

/// Conversão simples de HTML (o que o editor do Kan produz) para Markdown.
String htmlToMarkdown(String html) {
  // Blocos de código: guardados à parte para preservar quebras de linha.
  final pres = <String>[];
  var t = html.replaceAllMapped(
      _re(r'<pre[^>]*>\s*(?:<code[^>]*>)?(.*?)(?:</code>)?\s*</pre>'), (m) {
    pres.add(_decode(m[1]!.replaceAll(_re(r'<[^>]+>'), '')));
    return '\u0000${pres.length - 1}\u0000';
  });

  // Fora de <pre>, quebras de linha do HTML não têm significado.
  t = t.replaceAll(RegExp(r'\r?\n'), ' ');

  // Menções (@nome) e links.
  t = t.replaceAllMapped(
      _re(r'<span[^>]*data-label="([^"]*)"[^>]*>.*?</span>'), (m) => '@${m[1]}');
  t = t.replaceAllMapped(_re(r'<a\s[^>]*href="([^"]*)"[^>]*>(.*?)</a>'),
      (m) => '[${m[2]}](${m[1]})');

  // Listas de tarefas do Tiptap: <li data-checked="true"><label>…</label>…
  t = t.replaceAll(_re(r'<label[^>]*>.*?</label>'), '');
  t = t.replaceAllMapped(_re(r'<li[^>]*data-checked="(true|false)"[^>]*>'),
      (m) => '\n- [${m[1] == 'true' ? 'x' : ' '}] ');

  // Listas numeradas (numera cada <li> dentro do <ol>).
  t = t.replaceAllMapped(_re(r'<ol[^>]*>(.*?)</ol>'), (m) {
    var n = 0;
    final inner = m[1]!.replaceAllMapped(
        _re(r'<li(?:\s[^>]*)?>'), (_) => '\n${++n}. ');
    return '\n$inner\n';
  });
  t = t.replaceAll(_re(r'<li(?:\s[^>]*)?>'), '\n- ');
  t = t.replaceAll(_re(r'</li>|</?ul[^>]*>|</?ol[^>]*>'), '\n');

  // Títulos, citações, separadores e parágrafos.
  t = t.replaceAllMapped(_re(r'<h([1-6])[^>]*>(.*?)</h\1>'),
      (m) => '\n\n${'#' * int.parse(m[1]!)} ${m[2]}\n\n');
  t = t.replaceAll(_re(r'<blockquote[^>]*>\s*(?:<p[^>]*>)?'), '\n\n> ');
  t = t.replaceAll(_re(r'</blockquote>'), '\n\n');
  t = t.replaceAll(_re(r'<hr[^>]*>'), '\n\n---\n\n');
  t = t.replaceAll(_re(r'<br\s*/?>'), '  \n');
  t = t.replaceAll(_re(r'</p>|</div>'), '\n\n');

  // Formatação inline.
  t = t.replaceAll(_re(r'</?(strong|b)(\s[^>]*)?>'), '**');
  t = t.replaceAll(_re(r'</?(em|i)(\s[^>]*)?>'), '*');
  t = t.replaceAll(_re(r'</?(s|del)(\s[^>]*)?>'), '~~');
  t = t.replaceAll(_re(r'</?code[^>]*>'), '`');

  // Remove o resto das tags e decodifica entidades.
  t = _decode(t.replaceAll(_re(r'<[^>]+>'), ''));

  // Limpa espaços: linhas com só espaços, item de lista seguido de linha em
  // branco (vira lista "solta") e excesso de linhas vazias.
  t = t
      .split('\n')
      .map((l) => l.trimRight().isEmpty ? '' : l.replaceAll(RegExp(r'^ +'), ''))
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .replaceAllMapped(
          RegExp(r'^(\s*(?:[-*]|\d+\.) (?:\[[ x]\] )?.*)\n\n(?=\s*(?:[-*]|\d+\.) )',
              multiLine: true),
          (m) => '${m[1]}\n');

  // Devolve os blocos de código.
  t = t.replaceAllMapped(RegExp('\u0000(\\d+)\u0000'),
      (m) => '\n\n```\n${pres[int.parse(m[1]!)].trimRight()}\n```\n\n');
  return t.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Texto curto sem marcação, para prévias de uma linha (busca etc.).
String markdownPreview(String? text) => toMarkdown(text)
    .replaceAll(RegExp(r'```.*?```', dotAll: true), ' ')
    .replaceAll(RegExp(r'\[([^\]]*)\]\([^)]*\)'), r'$1')
    .replaceAll(RegExp(r'^\s*(#+|>|[-*]|\d+\.)\s+(\[[ x]\]\s+)?', multiLine: true), '')
    .replaceAll(RegExp(r'[*_~`]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Exibe texto do Kan (Markdown ou HTML) formatado.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.text, {super.key, this.fontSize = 14});
  final String? text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final base = theme.textTheme.bodyMedium?.copyWith(fontSize: fontSize);
    return MarkdownBody(
      data: toMarkdown(text),
      // Uma quebra de linha simples vira quebra de linha (como no editor).
      softLineBreak: true,
      onTapLink: (_, href, _) async {
        final uri = href == null ? null : Uri.tryParse(href);
        if (uri == null) return;
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      checkboxBuilder: (checked) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Icon(
          checked ? Icons.check_box : Icons.check_box_outline_blank,
          size: fontSize + 4,
          color: checked ? cs.primary : cs.onSurfaceVariant,
        ),
      ),
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: base,
        listBullet: base,
        a: base?.copyWith(
            color: cs.primary, decoration: TextDecoration.underline),
        code: base?.copyWith(
          fontFamily: 'monospace',
          fontSize: fontSize - 1,
          backgroundColor: cs.surfaceContainerHighest,
        ),
        codeblockDecoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: cs.outline, width: 3)),
        ),
        blockquotePadding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
        h1: theme.textTheme.titleLarge,
        h2: theme.textTheme.titleMedium,
        h3: theme.textTheme.titleSmall,
      ),
    );
  }
}
