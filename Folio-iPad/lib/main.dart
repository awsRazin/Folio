import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'model.dart';
part 'render.dart';
part 'desk.dart';

const clay = Color(0xffba4d29);
const headline = TextStyle(
  fontFamily: 'serif',
  fontWeight: FontWeight.w700,
  letterSpacing: -.6,
);
final messenger = GlobalKey<ScaffoldMessengerState>();
void toast(String text) {
  messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  home = (await files.invokeMethod<String>('root'))!;
  runApp(const Folio());
  if (await files.invokeMethod<bool>('smoke') == true) {
    await WidgetsBinding.instance.endOfFrame;
    await testSlides();
  }
}

// Only the simulator host can request this integration check.
Future<void> testSlides() async {
  final report = File('$home/simulator.log');
  try {
    final source = File('$home/Teaching.pdf');
    final lesson = Note('Lesson');
    lesson.pages.first.marks.add(
      Mark('Line', [const Offset(100, 100), const Offset(700, 400)]),
    );
    lesson.pages.add(Sheet(height: 680));
    await source.writeAsBytes(await exportPdf(lesson));
    final info = (await files.invokeMapMethod<String, dynamic>('import', {
      'path': source.path,
    }))!;
    final pages = await importSlides((_) {}, info);
    if (pages == null || pages.length != 2 || pages.last.height >= 800) {
      throw StateError('PDF import or sizing failed.');
    }
    pages.first.marks.add(
      Mark(
        'Pen',
        [const Offset(80, 190), const Offset(370, 260)],
        pressure: [.4, .8],
      ),
    );
    pages.last.marks.add(
      Mark('Image', [
        const Offset(220, 110),
        const Offset(380, 270),
      ], value: 'sun'),
    );
    final copy = Note('Class', draw: true)..pages = pages;
    final annotated = await exportPdf(copy);
    if (ascii.decode(annotated.take(4).toList()) != '%PDF') {
      throw StateError('Invalid export');
    }
    await File('$home/Annotated.pdf').writeAsBytes(annotated);
    report.writeAsStringSync(
      'PASS Two pages, landscape sizing, ink and sticker export',
    );
  } catch (error, stack) {
    report.writeAsStringSync('$error\n$stack');
  }
}

Widget action(
  String name,
  IconData icon,
  VoidCallback? tap, {
  bool on = false,
}) => IconButton(
  tooltip: name,
  isSelected: on,
  icon: Icon(icon, size: 21),
  onPressed: tap,
  style: IconButton.styleFrom(
    backgroundColor: on ? clay.withValues(alpha: .17) : null,
    foregroundColor: on ? clay : null,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
);
Widget strip(List<Widget> tools) => SingleChildScrollView(
  scrollDirection: Axis.horizontal,
  child: Row(mainAxisSize: MainAxisSize.min, children: tools),
);
Widget menu(
  String name,
  IconData icon,
  List<String> options,
  ValueChanged<String> pick,
) => PopupMenuButton<String>(
  tooltip: name,
  icon: Icon(icon, size: 21),
  onSelected: pick,
  itemBuilder: (_) => [
    for (final v in options) PopupMenuItem(value: v, child: Text(v)),
  ],
);

Future<String?> prompt(
  BuildContext context,
  String title, {
  String value = '',
  bool lines = false,
}) async {
  String input = value;
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 410,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): () =>
                Navigator.pop(c, input.trim()),
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.pop(c),
          },
          child: TextFormField(
            autofocus: true,
            initialValue: value,
            onChanged: (v) => input = v,
            maxLines: lines ? 5 : 1,
            onFieldSubmitted: (v) => Navigator.pop(c, v.trim()),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, input.trim()),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

Future<String?> picker(BuildContext context, String type) async {
  if (type == 'Sticker') {
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stickers'),
        content: SizedBox(
          width: 360,
          child: GridView.count(
            shrinkWrap: true,
            crossAxisCount: 4,
            children: [
              for (final name in stickers)
                InkWell(
                  onTap: () => Navigator.pop(c, name),
                  child: Image.asset(asset(name), semanticLabel: name),
                ),
            ],
          ),
        ),
      ),
    );
  }
  try {
    final data = await files.invokeMapMethod<String, dynamic>(
      type == 'Paste image'
          ? 'paste'
          : type == 'Photos'
          ? 'photos'
          : 'pick',
      {'type': 'image/*'},
    );
    if (type == 'Paste image' && data == null) toast('Copy an image first.');
    return data?['name'];
  } catch (e) {
    toast('Unable to import image. $e');
    return null;
  }
}

Future<List<Sheet>?> importSlides(
  void Function(String) title, [
  Json? drop,
]) async {
  try {
    final data =
        drop ??
        await files.invokeMapMethod<String, dynamic>('pick', {
          'type': 'application/pdf',
        });
    if (data == null) return null;
    final ratios = data['ratios'] as List;
    title(
      (data['title'] ?? 'Slides').toString().replaceFirst(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      ),
    );
    return [
      for (int i = 0; i < ratios.length; i++)
        Sheet(pdf: data['name'], index: i, height: 1100.0 * ratios[i]),
    ];
  } catch (e) {
    toast('PDF import failed. $e');
    return null;
  }
}

class InlinePicture extends q.EmbedBuilder {
  @override
  String get key => 'image';
  @override
  Widget build(BuildContext context, q.EmbedContext embedContext) {
    final name = embedContext.node.value.data.toString();
    return Align(
      alignment: Alignment.centerLeft,
      child: stickers.contains(name)
          ? Image.asset(asset(name), width: 104)
          : Image.file(
              File('$home/$name'),
              cacheWidth: 1100,
              height: 220,
              fit: BoxFit.contain,
              errorBuilder: (_, e, s) =>
                  const Icon(Icons.broken_image_outlined),
            ),
    );
  }
}

class Folio extends StatefulWidget {
  const Folio({super.key});
  @override
  State<Folio> createState() => _FolioState();
}

class _FolioState extends State<Folio> with WidgetsBindingObserver {
  List<Note> notes = [];
  List<String> folders = ['Lessons', 'Templates'];
  late Note active;
  late q.QuillController editor;
  final scaffold = GlobalKey<ScaffoldState>(),
      searchNode = FocusNode(),
      bodyNode = FocusNode();
  final scroll = ScrollController(),
      title = TextEditingController(),
      search = TextEditingController();
  final deskKey = GlobalKey<DeskState>();
  int theme = 0;
  String collection = 'All notes';
  bool focus = false, busy = false, failed = false, movingNote = false;
  Timer? timer;
  File get library => File('$home/folio.json');
  File get backup => File('$home/folio.previous.json');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    files.setMethodCallHandler((call) async {
      if (!mounted || busy) return;
      if (call.method == 'dropError') {
        toast('Could not import the file.');
        return;
      }
      if (call.method != 'drop') return;
      final data = Map<String, dynamic>.from(call.arguments as Map);
      final desk = deskKey.currentState;
      if (data.containsKey('ratios')) {
        if (desk != null) {
          await desk.insertPdf(data);
        } else {
          await pdfNote(data);
        }
      } else if (desk != null) {
        await desk.image('Image', data['name']);
      } else if (scaffold.currentContext != null) {
        await inline(scaffold.currentContext!, 'Image', data['name']);
      }
    });
    bool damaged = false;
    int selectedIndex = 0;
    for (final f in [library, backup]) {
      if (!f.existsSync()) continue;
      try {
        final j = jsonDecode(f.readAsStringSync());
        final parsed = [for (final n in j['notes']) Note.read(n)];
        folders = List<String>.from(j['folders']);
        theme = j['theme'];
        notes = parsed;
        selectedIndex = j['selected'] ?? 0;
        if (f.path == backup.path && library.existsSync()) {
          library.renameSync(
            '$home/folio.damaged-${DateTime.now().millisecondsSinceEpoch}',
          );
        }
        damaged = false;
        break;
      } catch (e) {
        damaged = true;
      }
    }
    failed = damaged;
    if (notes.isEmpty) {
      notes = [
        Note('Welcome to Folio')
          ..pin = true
          ..delta = [
            {'insert': 'Your first lesson'},
            {
              'insert': '\n',
              'attributes': {'header': 1},
            },
            {
              'insert':
                  '\nKeep your writing and sketches in one note. Everything saves on this iPad, even when you’re offline.\n\n',
            },
            {
              'insert': 'Try these tools',
              'attributes': {'bold': true},
            },
            {'insert': '\n'},
            for (final task in [
              'Tap Draw to sketch a circle or a sine wave.',
              'Use the plus button to add a picture or sticker.',
              'Tap the PDF icon in the library to open a slide deck.',
            ]) ...[
              {'insert': task},
              {
                'insert': '\n',
                'attributes': {'list': 'unchecked'},
              },
            ],
            {
              'insert': '\nTeaching from a PDF',
              'attributes': {'bold': true},
            },
            {
              'insert':
                  '\nWrite on a slide and use the laser to point. Your ink stays on the page as the laser fades. Tap Share to export your annotated slides.\n\n',
            },
            {
              'insert': 'Templates',
              'attributes': {'bold': true},
            },
            {
              'insert':
                  '\nOpen a template and choose Duplicate from the note menu to make it yours.\n',
            },
          ],
        for (final entry in {
          'Weekly plan': [
            'Priorities',
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
            'Weekend',
          ],
          'Project ideas': ['The idea', 'Why it matters', 'Next steps'],
          'Meeting notes': ['Attendees', 'Agenda', 'Decisions', 'Action items'],
        }.entries)
          Note(entry.key, folder: 'Templates')
            ..delta = [
              for (final label in entry.value) ...[
                {'insert': label},
                {
                  'insert': '\n',
                  'attributes': {'header': 2},
                },
                {'insert': '\n'},
              ],
            ],
      ];
    }
    bind(
      selectedIndex >= 0 &&
              selectedIndex < notes.length &&
              !notes[selectedIndex].trash
          ? notes[selectedIndex]
          : notes.firstWhere((n) => !n.trash, orElse: () => notes.first),
    );
    if (!failed && !library.existsSync()) save();
  }

  void bind(Note n) {
    active = n;
    title.text = n.title;
    editor = q.QuillController(
      document: q.Document.fromJson(n.delta),
      selection: const TextSelection.collapsed(offset: 0),
    )..addListener(onText);
  }

  void onText() {
    final delta = editor.document.toDelta().toJson();
    if (jsonEncode(active.delta) == jsonEncode(delta)) return;
    active.delta = delta;
    changed();
  }

  void open(Note n) {
    if (scaffold.currentState?.isDrawerOpen == true) {
      scaffold.currentState!.closeDrawer();
    }
    if (n == active) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final old = editor..removeListener(onText);
    setState(() => bind(n));
    changed(touch: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.dispose();
      if (scroll.hasClients) scroll.jumpTo(0);
    });
  }

  void changed({bool touch = true}) {
    if (!mounted) return;
    if (touch) active.edited = DateTime.now().millisecondsSinceEpoch;
    setState(() {});
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 350), save);
  }

  bool save() {
    timer?.cancel();
    if (failed) return false;
    try {
      final temp = File('$home/folio.next');
      temp.writeAsStringSync(
        jsonEncode({
          'selected': notes.indexOf(active),
          'notes': notes,
          'folders': folders,
          'theme': theme,
        }),
        flush: true,
      );
      if (library.existsSync()) library.renameSync(backup.path);
      temp.renameSync(library.path);
      return true;
    } catch (e) {
      toast('Unable to save changes. Check available storage.');
      return false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) save();
  }

  @override
  void dispose() {
    files.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    save();
    editor.dispose();
    title.dispose();
    scroll.dispose();
    search.dispose();
    bodyNode.dispose();
    searchNode.dispose();
    super.dispose();
  }

  void add(Note note) {
    if (folders.contains(collection)) {
      note.folder = collection;
    } else if (collection == 'Favorites') {
      note.star = true;
    } else {
      collection = 'All notes';
    }
    search.clear();
    notes.insert(0, note);
    open(note);
    changed();
  }

  void newNote() => add(Note(''));
  Future<void> pdfNote([Json? drop]) async {
    String name = 'Slides';
    final pages = await importSlides((s) => name = s, drop);
    if (pages != null && mounted) add(Note(name, draw: true)..pages = pages);
  }

  Future<void> newFolder(BuildContext c) async {
    final name = await prompt(c, 'New folder');
    if (name == null || name.isEmpty) return;
    if ([...folders, 'All notes', 'Favorites', 'Trash'].contains(name)) {
      toast('That name is in use.');
      return;
    }
    folders.add(name);
    collection = name;
    changed(touch: false);
  }

  void trash() {
    active.trash = !active.trash;
    if (active.trash) {
      final next = notes.where((n) => !n.trash).firstOrNull;
      if (next != null) {
        open(next);
      } else {
        newNote();
      }
    } else {
      collection = 'All notes';
    }
    changed(touch: false);
  }

  Future<void> export(String kind) async {
    if (busy) return;
    if (kind == 'Back up library') {
      if (!save()) return;
      setState(() => busy = true);
      try {
        if (await files.invokeMethod<bool>('save', {
              'title': 'Folio Backup',
              'path': home,
            }) ==
            true) {
          toast('Library backup saved.');
        }
      } catch (e) {
        toast('Backup failed. $e');
      } finally {
        if (mounted) setState(() => busy = false);
      }
      return;
    }
    final note = Note.read(jsonDecode(jsonEncode(active)));
    final path = '$home/out-${DateTime.now().microsecondsSinceEpoch}';
    final file = File(path);
    setState(() => busy = true);
    try {
      final ext = kind == 'Annotated PDF'
          ? 'pdf'
          : kind == 'Plain text'
          ? 'txt'
          : 'rtf';
      final type = ext == 'pdf'
          ? 'application/pdf'
          : ext == 'txt'
          ? 'text/plain'
          : 'application/rtf';
      final attachments = <Uint8List>[];
      final token = 'FolioImage${DateTime.now().microsecondsSinceEpoch}_';
      final result = ext == 'pdf'
          ? await exportPdf(note)
          : ext == 'txt'
          ? utf8.encode('${note.label}\n\n${note.plain}')
          : await richFile(note, attachments: attachments, token: token);
      await file.writeAsBytes(result);
      final name = note.label.replaceAll(RegExp(r'[^\w .-]'), '_');
      if (await files.invokeMethod<bool>('save', {
            'type': type,
            'title': attachments.isEmpty ? '$name.$ext' : '$name.rtfd',
            'token': token,
            'attachments': attachments,
            'path': path,
          }) ==
          true) {
        toast('Export saved.');
      }
    } catch (e) {
      toast('Export failed. $e');
    } finally {
      if (file.existsSync()) file.deleteSync();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> inline(BuildContext c, String kind, [String? drop]) async {
    final note = active;
    String? name;
    if (shapes.contains(kind)) {
      name = 'shape-${DateTime.now().microsecondsSinceEpoch}.png';
      final size = ['Circle', 'Square', 'Star'].contains(kind)
          ? const Size(160, 160)
          : const Size(260, 150);
      final mark = Mark(kind, [
        const Offset(14, 14),
        Offset(size.width - 14, size.height - 14),
      ], color: inks[1]);
      await File('$home/$name').writeAsBytes(
        await raster(
          size,
          (canvas) => drawMark(canvas, mark, {}),
          longest: 600,
        ),
      );
    } else {
      name = drop ?? await picker(c, kind);
    }
    if (name == null || active != note || !mounted) return;
    final pos = editor.selection.start.clamp(0, editor.document.length - 1);
    editor.replaceText(
      pos,
      0,
      q.BlockEmbed.image(name),
      TextSelection.collapsed(offset: pos + 1),
    );
  }

  Widget folderTargets() => Material(
    color: Theme.of(context).colorScheme.surface,
    child: ListView(
      padding: const EdgeInsets.all(8),
      children: [
        const ListTile(title: Text('Drop in a folder')),
        for (final folder in ['All notes', ...folders])
          DragTarget<Note>(
            onAcceptWithDetails: (details) {
              details.data.folder = folder == 'All notes' ? '' : folder;
              changed(touch: false);
              toast('Moved to $folder');
            },
            builder: (context, hovering, rejected) => ListTile(
              selected: hovering.isNotEmpty,
              selectedTileColor: clay.withValues(alpha: .18),
              leading: const Icon(Icons.folder_outlined),
              title: Text(folder),
            ),
          ),
      ],
    ),
  );

  Widget drawer(BuildContext context) {
    final filtered =
        notes
            .where(
              (n) =>
                  (collection == 'Trash'
                      ? n.trash
                      : !n.trash &&
                            (collection == 'All notes' ||
                                collection == 'Favorites' && n.star ||
                                collection == n.folder)) &&
                  n.search.contains(search.text.toLowerCase()),
            )
            .toList()
          ..sort(
            (a, b) => a.pin == b.pin
                ? b.edited.compareTo(a.edited)
                : a.pin
                ? -1
                : 1,
          );
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 6, 8),
            child: Row(
              children: [
                Image.asset(asset('Folio'), width: 42),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Folio',
                        style: headline.copyWith(fontSize: 28),
                      ),
                    ),
                  ),
                ),
                action('Import PDF', Icons.picture_as_pdf_outlined, pdfNote),
                action('New note', Icons.edit_square, newNote),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: search,
              focusNode: searchNode,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search notes',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: search.text.isEmpty
                    ? null
                    : action('Clear', Icons.close, () {
                        search.clear();
                        setState(() {});
                      }),
                filled: true,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: collection,
                      isExpanded: true,
                      items: [
                        for (final f in [
                          'All notes',
                          'Favorites',
                          ...folders,
                          'Trash',
                        ])
                          DropdownMenuItem(
                            value: f,
                            child: Row(
                              children: [
                                Icon(
                                  f == 'All notes'
                                      ? Icons.library_books_outlined
                                      : f == 'Favorites'
                                      ? Icons.star_outline
                                      : f == 'Trash'
                                      ? Icons.delete_outline
                                      : Icons.folder_outlined,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    f,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() {
                        collection = v!;
                        search.clear();
                      }),
                    ),
                  ),
                ),
              ),
              action(
                'New folder',
                Icons.create_new_folder_outlined,
                () => newFolder(context),
              ),
              if (folders.contains(collection))
                action(
                  'Remove folder and keep notes',
                  Icons.folder_delete_outlined,
                  () {
                    for (final n in notes) {
                      if (n.folder == collection) n.folder = '';
                    }
                    folders.remove(collection);
                    collection = 'All notes';
                    changed(touch: false);
                  },
                ),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                filtered.isEmpty
                    ? const Center(child: Text('No notes here'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(9),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final n = filtered[i];
                          final preview = n.plain.replaceAll('\n', ' ').trim();
                          final tile = ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 3,
                            ),
                            selected: n == active,
                            selectedTileColor: clay.withValues(alpha: .13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            onTap: () => open(n),
                            title: Text(
                              n.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              preview.isEmpty
                                  ? '${n.pages.length} drawing page(s)'
                                  : preview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: n.star || n.pin
                                ? Icon(
                                    n.pin ? Icons.push_pin : Icons.star,
                                    size: 17,
                                    color: clay,
                                  )
                                : null,
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: n.trash
                                ? tile
                                : LongPressDraggable<Note>(
                                    data: n,
                                    maxSimultaneousDrags: 1,
                                    onDragStarted: () =>
                                        setState(() => movingNote = true),
                                    onDragEnd: (_) {
                                      if (mounted) {
                                        setState(() => movingNote = false);
                                      }
                                    },
                                    feedback: Material(
                                      elevation: 5,
                                      borderRadius: BorderRadius.circular(14),
                                      child: SizedBox(
                                        width: 195,
                                        child: ListTile(
                                          leading: const Icon(
                                            Icons.description_outlined,
                                          ),
                                          title: Text(
                                            n.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ),
                                    child: tile,
                                  ),
                          );
                        },
                      ),
                if (movingNote) folderTargets(),
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).height > 650 &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            Image.asset(
              asset('Landscape'),
              width: double.infinity,
              height: 110,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          Row(
            children: [
              const SizedBox(width: 16),
              Text('${filtered.length} notes'),
              const Spacer(),
              menu(
                'Appearance',
                Icons.brightness_6_outlined,
                ['System', 'Light', 'Dark'],
                (v) {
                  theme = ['System', 'Light', 'Dark'].indexOf(v);
                  changed(touch: false);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget writing(BuildContext c) => Column(
    children: [
      Row(
        children: [
          menu('Insert', Icons.add_circle_outline, [
            'Photos',
            'Image from Files',
            'Paste image',
            'Sticker',
            ...shapes,
          ], (kind) => inline(c, kind)),
          Expanded(
            child: q.QuillSimpleToolbar(
              controller: editor,
              config: const q.QuillSimpleToolbarConfig(
                multiRowsDisplay: false,
                showFontFamily: false,
                showFontSize: false,
                showInlineCode: false,
                showCodeBlock: false,
                showSubscript: false,
                showSuperscript: false,
                showLink: false,
                showQuote: false,
                showIndent: false,
              ),
            ),
          ),
        ],
      ),
      const Divider(height: 1),
      Expanded(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: q.QuillEditor(
              key: ObjectKey(active),
              controller: editor,
              scrollController: scroll,
              focusNode: bodyNode,
              config: q.QuillEditorConfig(
                expands: true,
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 28,
                ),
                placeholder: 'Start writing…',
                embedBuilders: [InlinePicture()],
              ),
            ),
          ),
        ),
      ),
    ],
  );
  void more(String s) {
    switch (s) {
      case 'Duplicate':
        add(
          Note.read(jsonDecode(jsonEncode(active)))
            ..title = '${active.label} copy'
            ..trash = false,
        );
        return;
      case 'Move to Trash':
      case 'Restore':
        trash();
        return;
      case 'Pin':
      case 'Unpin':
        active.pin = !active.pin;
      case 'Favorite':
      case 'Remove favorite':
        active.star = !active.star;
      default:
        active.folder = s == 'Move to All notes' ? '' : s.substring(8);
    }
    changed(touch: false);
  }

  Widget view(BuildContext c) {
    final wide = MediaQuery.sizeOf(c).width >= 1000 && !focus;
    final tiny = MediaQuery.sizeOf(c).width < 580;
    if (failed) {
      return const Scaffold(
        body: Center(
          child: Text(
            'Library unavailable. Your saved files have been preserved.',
          ),
        ),
      );
    }
    return Scaffold(
      key: scaffold,
      drawer: wide ? null : Drawer(child: drawer(c)),
      body: SafeArea(
        child: Row(
          children: [
            if (wide) ...[
              SizedBox(width: 282, child: drawer(c)),
              const VerticalDivider(width: 1),
            ],
            Expanded(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        if (!wide && !focus)
                          action(
                            'Library',
                            Icons.menu,
                            () => scaffold.currentState?.openDrawer(),
                          ),
                        if (!focus)
                          Expanded(
                            child: TextField(
                              controller: title,
                              style: headline.copyWith(
                                fontSize: tiny ? 18 : 23,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Untitled',
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onSubmitted: (_) {
                                if (!active.draw) bodyNode.requestFocus();
                              },
                              onChanged: (s) {
                                active.title = s;
                                changed();
                              },
                            ),
                          )
                        else
                          Expanded(
                            child: Text(
                              active.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: headline.copyWith(fontSize: 18),
                            ),
                          ),
                        if (!focus) ...[
                          if (!tiny)
                            action(
                              'Pin note',
                              active.pin
                                  ? Icons.push_pin
                                  : Icons.push_pin_outlined,
                              () => more('Pin'),
                              on: active.pin,
                            ),
                          if (!tiny)
                            action(
                              'Favorite',
                              active.star ? Icons.star : Icons.star_outline,
                              () => more('Favorite'),
                              on: active.star,
                            ),
                          TextButton.icon(
                            icon: Icon(
                              active.draw ? Icons.notes : Icons.draw_outlined,
                            ),
                            label: Text(active.draw ? 'Text' : 'Draw'),
                            onPressed: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              active.draw = !active.draw;
                              changed(touch: false);
                            },
                          ),
                          menu('Export', Icons.ios_share, [
                            'Annotated PDF',
                            'Plain text',
                            'Rich text',
                            'Back up library',
                          ], export),
                          menu('Note options', Icons.more_horiz, [
                            active.pin ? 'Unpin' : 'Pin',
                            active.star ? 'Remove favorite' : 'Favorite',
                            'Duplicate',
                            'Move to All notes',
                            for (final f in folders) 'Move to $f',
                            active.trash ? 'Restore' : 'Move to Trash',
                          ], more),
                        ],
                        action(
                          'Focus mode',
                          focus ? Icons.fullscreen_exit : Icons.fullscreen,
                          () {
                            setState(() => focus = !focus);
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (busy) const LinearProgressIndicator(),
                  Expanded(
                    child: AbsorbPointer(
                      absorbing: busy,
                      child: active.draw
                          ? Desk(
                              key: deskKey,
                              note: active,
                              save: () => changed(),
                            )
                          : writing(c),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ThemeData style(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: clay,
        brightness: b,
        primary: b == Brightness.dark ? const Color(0xffffaf90) : clay,
        surface: b == Brightness.light
            ? const Color(0xfffffdf9)
            : const Color(0xff232327),
      ),
      scaffoldBackgroundColor: b == Brightness.light
          ? const Color(0xfffffdf9)
          : const Color(0xff232327),
    );
    return MaterialApp(
      scaffoldMessengerKey: messenger,
      debugShowCheckedModeBanner: false,
      title: 'Folio',
      theme: style(Brightness.light),
      darkTheme: style(Brightness.dark),
      themeMode: ThemeMode.values[theme],
      localizationsDelegates:
          q.FlutterQuillLocalizations.localizationsDelegates,
      home: Builder(
        builder: (c) => CallbackShortcuts(
          bindings: {
            const SingleActivator(
              LogicalKeyboardKey.keyN,
              meta: true,
              shift: true,
            ): () =>
                newFolder(c),
            const SingleActivator(
              LogicalKeyboardKey.keyP,
              meta: true,
              shift: true,
            ): () =>
                more('Pin'),
            const SingleActivator(
              LogicalKeyboardKey.keyD,
              meta: true,
              shift: true,
            ): () =>
                more('Favorite'),
            const SingleActivator(
              LogicalKeyboardKey.keyE,
              meta: true,
              shift: true,
            ): () =>
                export('Rich text'),
            const SingleActivator(LogicalKeyboardKey.backspace, meta: true):
                trash,
            if (!active.draw) ...{
              for (final item in <LogicalKeyboardKey, q.Attribute>{
                LogicalKeyboardKey.digit0: q.Attribute.header,
                LogicalKeyboardKey.digit1: q.Attribute.h1,
                LogicalKeyboardKey.digit2: q.Attribute.h2,
              }.entries)
                SingleActivator(item.key, meta: true): () =>
                    editor.formatSelection(item.value),
              for (final item in <LogicalKeyboardKey, q.Attribute>{
                LogicalKeyboardKey.keyL: q.Attribute.unchecked,
                LogicalKeyboardKey.keyX: q.Attribute.strikeThrough,
              }.entries)
                SingleActivator(item.key, meta: true, shift: true): () {
                  final attr = item.value;
                  final current = editor
                      .getSelectionStyle()
                      .attributes[attr.key];
                  editor.formatSelection(
                    current?.value == attr.value
                        ? q.Attribute.clone(attr, null)
                        : attr,
                  );
                },
            },
            const SingleActivator(LogicalKeyboardKey.keyN, meta: true): newNote,
            const SingleActivator(LogicalKeyboardKey.keyO, meta: true): pdfNote,
            const SingleActivator(LogicalKeyboardKey.keyD, meta: true): () =>
                more('Duplicate'),
            const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () {
              scaffold.currentState?.openDrawer();
              searchNode.requestFocus();
            },
            const SingleActivator(
              LogicalKeyboardKey.keyF,
              meta: true,
              shift: true,
            ): () =>
                setState(() => focus = !focus),
            const SingleActivator(
              LogicalKeyboardKey.keyK,
              meta: true,
              shift: true,
            ): () {
              active.draw = !active.draw;
              changed(touch: false);
            },
          },
          child: view(c),
        ),
      ),
    );
  }
}
