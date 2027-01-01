part of 'notes_page.dart';

Future<PendingFile?> _pick(BuildContext context, bool image) async {
  try {
    final result = await FilePicker.platform
        .pickFiles(type: image ? FileType.image : FileType.any, withData: true);
    if (result == null || !context.mounted) return null;
    final file = result.files.single;
    return PendingFile(file.name, file.bytes!, image);
  } catch (_) {
    if (context.mounted) {
      context.message(context.t('文件读取失败，请重试', 'Cannot read file. Try again.'));
    }
    return null;
  }
}

class _Photo extends StatefulWidget {
  const _Photo(this.note, this.id, {this.thumb = false, this.smart, super.key});
  final Note note;
  final String id;
  final bool thumb;
  final String? smart;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late Future<Uint8List> bytes = load();
  MemoryImage? image;
  Future<Uint8List> load() =>
      context.station.repo.download(widget.note, widget.id,
          thumb: widget.thumb, smart: widget.smart);
  @override
  void dispose() {
    image?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fail = widget.thumb
        ? const Icon(Icons.image_outlined)
        : _button(
            context.retry,
            Icons.refresh,
            () => setState(() {
                  image?.evict();
                  image = null;
                  bytes = load();
                }));
    return SizedBox(
        width: widget.thumb ? 54 : null,
        height: widget.thumb ? 54 : null,
        child: widget.id.isEmpty
            ? fail
            : FutureBuilder<Uint8List>(
                future: bytes,
                builder: (c, s) {
                  if (s.hasError) return fail;
                  if (!s.hasData) return const LinearProgressIndicator();
                  return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image(
                          image: image ??= MemoryImage(s.data!),
                          fit: widget.thumb ? BoxFit.cover : BoxFit.contain,
                          errorBuilder: (_, __, ___) => fail));
                }));
  }
}

class _Attachment extends StatefulWidget {
  const _Attachment(this.note, this.file, this.smart, {this.remove});
  final Note note;
  final NoteFile file;
  final String? smart;
  final VoidCallback? remove;
  @override
  State<_Attachment> createState() => _AttachmentState();
}

class _AttachmentState extends State<_Attachment> {
  bool busy = false, failed = false;
  Future<void> preview() async {
    final file = widget.file;
    final repo = context.station.repo;
    setState(() => busy = true);
    try {
      final bytes = await repo.download(widget.note, file.key,
          filename: file.name, smart: widget.smart);
      if (!mounted || repo.closed) return;
      final value =
          utf8.decode(bytes.take(65536).toList(), allowMalformed: true);
      setState(() => busy = false);
      await context.sheet((d) =>
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(file.name, style: Theme.of(d).textTheme.titleLarge),
            if (bytes.length > 65536)
              Text(d.t('仅预览前 64 KB', 'First 64 KB only')),
            SelectableText(value)
          ]));
    } catch (e) {
      if (mounted && repo.closed == false) context.message(context.problem(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    final file = widget.file;
    final repo = context.station.repo;
    try {
      final bytes = await repo.download(widget.note, file.key,
          filename: file.name, smart: widget.smart);
      if (!mounted || repo.closed) return;
      final name = file.name
          .split(RegExp(r'[/\\]'))
          .last
          .replaceAll(RegExp(r'[\x00-\x1f:]'), '_');
      await FilePicker.platform.saveFile(
          fileName:
              name.isEmpty || name == '.' || name == '..' ? 'attachment' : name,
          bytes: bytes);
      failed = false;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
          child: Row(children: [
        const Padding(
            padding: EdgeInsets.all(10), child: Icon(Icons.attach_file)),
        Expanded(child: Text('${widget.file.name}\n${widget.file.size} B')),
        if (!busy &&
            RegExp(r'\.(txt|md|json|csv|log|xml)$', caseSensitive: false)
                .hasMatch(widget.file.name))
          _button(
              context.t('预览', 'Preview'), Icons.visibility_outlined, preview),
        if (busy)
          const SizedBox.square(
              dimension: 22, child: CircularProgressIndicator())
        else
          _button(failed ? context.retry : context.t('下载', 'Download'),
              failed ? Icons.refresh : Icons.download_outlined, save),
        if (widget.remove != null)
          _button(context.t('移除附件', 'Remove attachment'), Icons.close,
              widget.remove)
      ]));
}
