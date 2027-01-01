import 'dart:convert';
import 'dart:typed_data';
import 'package:html/dom.dart';
import 'package:html/parser.dart';

String text(Object? v) => v is String ? v : '';
String requiredId(Object? v) {
  if (text(v).trim().isEmpty) throw const FormatException();
  return text(v);
}

int number(Object? v) => int.tryParse('$v') ?? 0;
DateTime? timestamp(Object? v) => number(v) > 0
    ? DateTime.fromMillisecondsSinceEpoch(number(v) * 1000)
    : null;
List<Map> rows(Map data, String key) {
  final list = data[key];
  if (list == null && data['total'] == 0 && number(data['count']) == 0) {
    return [];
  }
  if (list is! List ||
      list.isEmpty &&
          (number(data['total']) > number(data['offset']) ||
              number(data['count']) > 0)) {
    throw const FormatException();
  }
  return list.cast<Map>();
}

class Notebook {
  Notebook(Map m)
      : id = requiredId(m['object_id']),
        title = text(m['title']),
        stack = text(m['stack']),
        preset = m['preset'] == true,
        archive = m['archive'] == true,
        writable =
            m['archive'] != true && (m['perm'] == null || m['perm'] == 'owner');
  final String id, title, stack;
  final bool preset, archive, writable;
}

class NoteFile {
  NoteFile(this.key, Map m)
      : name = text(m['name']),
        image = m['type'] == 'image',
        ref = text(m['ref']),
        size = number(m['size']),
        hasSize = int.tryParse('${m['size']}') != null;
  final bool hasSize;
  final String key, name, ref;
  final int size;
  final bool image;
}

class PendingFile {
  PendingFile(this.name, this.bytes, bool image)
      : ref = image
            ? base64Encode(
                utf8.encode('${DateTime.now().microsecondsSinceEpoch}$name'))
            : null;
  final String name;
  final Uint8List bytes;
  final String? ref;
}

class Note {
  Note(Map m)
      : id = requiredId(m['object_id']),
        parent = text(m['parent_id']),
        version = text(m['ver'] ?? m['version']),
        title = text(m['title']),
        modified = timestamp(m['mtime']),
        created = timestamp(m['ctime']),
        locked = [true, 1, 'true', '1'].contains(m['encrypt']),
        shared =
            m['individual_shared'] == true || m['individual_joined'] == true,
        recycled = m['recycle'] == true,
        owner = m['perm'] == 'owner',
        archived = m['archive'] == true {
    if (locked) return;
    html = text(m['content']);
    brief = text(m['brief']);
    hasTags = m['tag'] is List;
    if (m['tag'] != null && !hasTags) throw const FormatException();
    tags = (m['tag'] as List? ?? []).map(requiredId).toList();
    if (m['attachment'] is Map) {
      for (final e in (m['attachment'] as Map).entries) {
        files.add(NoteFile(requiredId(e.key), e.value));
      }
    }
    final thumb = m['thumb'];
    if (thumb is Map) {
      hasThumb = thumb.isNotEmpty;
      final source = thumb['thumb_source'];
      cover = text(source is Map ? source['file_id'] : source);
    }
  }
  final String id, parent, version, title;
  final DateTime? modified, created;
  final bool locked, shared, recycled, owner, archived;
  bool get editable => !locked && owner && !archived && !recycled;
  String html = '', brief = '', cover = '';
  bool hasThumb = false, hasTags = false;
  List<String> tags = [];
  final files = <NoteFile>[];
}

class StationTodo {
  StationTodo(Map m)
      : id = requiredId(m['object_id']),
        title = text(m['title']),
        source = text(m['note_title']),
        note = text(m['note_id']),
        done = m['done'] == true,
        star = m['star'] == true,
        due = timestamp(m['due_date']);
  final String id, title, source, note;
  final bool done, star;
  final DateTime? due;
}

class NoteVersion {
  NoteVersion(Map m)
      : version = requiredId(m['version']),
        author = text(m['author']),
        date = timestamp(m['mtime']);
  final String version, author;
  final DateTime? date;
}

// Project untrusted markup onto a closed set of text styles and local image refs.
// No URL from the document is opened, rendered or requested.
typedef NoteRun = ({String value, bool bold, bool heading, String? image});
List<NoteRun> noteRuns(String html) {
  final out = <NoteRun>[];
  void visit(Node node, {bool bold = false, bool heading = false}) {
    if (node is Text) {
      out.add((value: node.data, bold: bold, heading: heading, image: null));
      return;
    }
    if (node is! Element) return;
    final tag = node.localName!;
    if (const {
      'script',
      'style',
      'iframe',
      'object',
      'svg',
      'template',
      'head',
      'embed',
      'noscript'
    }.contains(tag)) {
      return;
    }
    void add(String s, {String? image}) =>
        out.add((value: s, bold: bold, heading: heading, image: image));
    if (tag == 'img') {
      final ref = node.attributes['ref'];
      if (ref != null && ref.isNotEmpty) add('', image: ref);
      return;
    }
    if (tag == 'input' && node.attributes['type'] == 'checkbox') {
      add(node.attributes.containsKey('checked') ? '☑ ' : '☐ ');
    }
    if (tag == 'li') {
      final parent = node.parent;
      add(parent?.localName == 'ol'
          ? '${parent!.children.indexOf(node) + 1}. '
          : '• ');
    }
    final header = RegExp(r'^h[1-6]$').hasMatch(tag);
    for (final child in node.nodes) {
      visit(child,
          bold: bold || tag == 'strong' || tag == 'b',
          heading: heading || header);
    }
    if (tag == 'td' || tag == 'th') add('  ');
    if (header ||
        const {'br', 'p', 'div', 'li', 'tr', 'blockquote', 'pre'}
            .contains(tag)) {
      add('\n');
    }
  }

  for (final node in parseFragment(html).nodes) {
    visit(node);
  }
  return out;
}

// Remove only the matching tags. Serializing a parsed fragment can change
// unrelated web-editor markup, attribute quoting and whitespace.
String withoutNoteImages(String html, Set<String> refs) {
  if (refs.isEmpty) return html;
  final images = parseFragment(html, generateSpans: true)
      .querySelectorAll('img')
      .where((img) => refs.contains(img.attributes['ref']))
      .map((img) => img.sourceSpan ?? (throw const FormatException()))
      .toList()
    ..sort((a, b) => b.start.offset.compareTo(a.start.offset));
  for (final span in images) {
    if (!html.startsWith(span.text, span.start.offset)) {
      throw const FormatException();
    }
    html = html.replaceRange(span.start.offset, span.end.offset, '');
  }
  return html;
}

String noteText(String html) =>
    noteRuns(html).map((r) => r.value).join().trim();
bool complexHtml(String html) =>
    parseFragment(html).querySelectorAll('*').any((e) =>
        !const {'p', 'br', 'div', 'b', 'strong', 'h2', 'ol', 'ul', 'li'}
            .contains(e.localName) ||
        e.attributes.isNotEmpty);
String noteSource(String html) {
  final out = StringBuffer();
  bool heading = false;
  for (final r in noteRuns(html)) {
    if (r.heading && !heading) out.write('# ');
    heading = r.heading;
    out.write(r.bold ? '**${r.value}**' : r.value);
  }
  return out
      .toString()
      .trimRight()
      .replaceAll(RegExp(r'^• ', multiLine: true), '- ');
}

String noteHtml(String source) {
  final result = StringBuffer();
  String list = '';
  for (var line in source.split('\n')) {
    final prefix = RegExp(r'^(- |\d+\. |# )').firstMatch(line)?.group(0) ?? '';
    final type = prefix == '- '
        ? 'ul'
        : prefix.endsWith('. ')
            ? 'ol'
            : '';
    if (type != list) {
      if (list.isNotEmpty) result.write('</$list>');
      if (type.isNotEmpty) result.write('<$type>');
      list = type;
    }
    final tag = list.isNotEmpty
        ? 'li'
        : prefix == '# '
            ? 'h2'
            : 'p';
    line = const HtmlEscape()
        .convert(line.substring(prefix.length))
        .replaceAllMapped(
            RegExp(r'\*\*(.+?)\*\*'), (m) => '<strong>${m[1]}</strong>');
    result.write('<$tag>$line</$tag>');
  }
  if (list.isNotEmpty) result.write('</$list>');
  return result.toString();
}
