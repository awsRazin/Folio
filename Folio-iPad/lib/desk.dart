part of 'main.dart';

class Desk extends StatefulWidget {
  final Note note;
  final VoidCallback save;
  const Desk({super.key, required this.note, required this.save});
  @override
  State<Desk> createState() => DeskState();
}

class DeskState extends State<Desk> {
  Note get note => widget.note;
  Sheet get sheet => note.pages[note.current];
  List<Mark> get marks => sheet.marks;
  final selected = <Mark>{};
  final undo = <List<Mark>>[], redo = <List<Mark>>[];
  List<Mark>? prior;
  final zoom = TransformationController(), keys = FocusNode();
  String tool = 'Pen', previous = 'Pen', shape = 'Rectangle';
  int ink = inks.first, highlight = inks[6], laser = 0xfff32343, life = 900;
  double pen = 4, wide = 26, font = 34, cycles = 2, fit = 1, viewWidth = 1;
  bool auto = true,
      fill = false,
      bold = false,
      stylus = false,
      additive = false,
      loading = true;
  Map<String, ui.Image> images = {};
  final repaint = ValueNotifier(0);
  final trail = <({Offset p, int time, bool start})>[];
  Timer? fade;
  final clock = Stopwatch()..start();
  Offset? head, start, last, anchor;
  int? pointer;
  Rect? marquee;
  Mark? draft, original, snapped, resizing;
  int epoch = 0;
  bool get selecting => tool == 'Select';
  int get color => tool == 'Highlight'
      ? highlight
      : tool == 'Laser'
      ? laser
      : ink;
  double get weight => tool == 'Highlight'
      ? wide
      : tool == 'Text'
      ? font
      : pen;
  double get scale => fit * zoom.value.getMaxScaleOnAxis();
  Rect get group => bounds(selected.expand((m) => m.points));
  void refresh() {
    if (mounted) repaint.value++;
  }

  @override
  void initState() {
    super.initState();
    zoom.addListener(refresh);
    loadPage();
  }

  @override
  void didUpdateWidget(Desk oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.note != note) loadPage();
  }

  void free(Map<String, ui.Image> data) {
    for (final i in data.values) {
      i.dispose();
    }
  }

  @override
  void dispose() {
    epoch++;
    fade?.cancel();
    free(images);
    keys.dispose();
    repaint.dispose();
    zoom.dispose();
    super.dispose();
  }

  void cancel() {
    if (prior != null) {
      sheet.marks = prior!;
      selected.clear();
    }
    prior = null;
    start = null;
    pointer = null;
    marquee = null;
    draft = null;
    resizing = null;
    anchor = null;
    head = null;
  }

  void clearLaser() {
    fade?.cancel();
    trail.clear();
    head = null;
    refresh();
  }

  Future<void> loadPage() async {
    final id = ++epoch;
    prior = null;
    cancel();
    undo.clear();
    redo.clear();
    selected.clear();
    snapped = null;
    clearLaser();
    zoom.value = Matrix4.identity();
    loading = true;
    free(images);
    images = {};
    try {
      final cache = await imagesFor(sheet);
      if (!mounted || epoch != id) {
        free(cache);
        return;
      }
      images = cache;
    } catch (e) {
      if (mounted && epoch == id) toast('Unable to display an attachment. $e');
    }
    if (mounted && id == epoch) setState(() => loading = false);
  }

  void turn(int index) {
    if (index < 0 || index >= note.pages.length) return;
    cancel();
    note.current = index;
    loadPage();
    widget.save();
  }

  Future<void> insertPdf([Json? drop]) async {
    final dest = sheet;
    final newPages = await importSlides((_) {}, drop);
    if (newPages == null || !mounted || sheet != dest) return;
    int index = note.current + 1;
    if (note.pages.length == 1 && sheet.pdf.isEmpty && marks.isEmpty) {
      note.pages.clear();
      index = 0;
    }
    note.pages.insertAll(index, newPages);
    turn(index);
  }

  void choose(String next) {
    setState(() {
      cancel();
      clearLaser();
      if (tool != 'Laser') previous = tool;
      tool = next;
      if (!selecting) selected.clear();
      additive = false;
    });
    keys.requestFocus();
  }

  List<Mark> snapshot() => marks.map((m) => m.copy()).toList();
  void checkpoint() {
    prior ??= snapshot();
  }

  void commit() {
    if (prior != null) {
      undo.add(prior!);
      if (undo.length > 35) undo.removeAt(0);
      redo.clear();
      prior = null;
      snapped = null;
      widget.save();
    }
    refresh();
  }

  void edit(VoidCallback change) {
    checkpoint();
    change();
    commit();
  }

  void history(bool back) {
    final src = back ? undo : redo, dst = back ? redo : undo;
    if (src.isEmpty) return;
    cancel();
    dst.add(snapshot());
    sheet.marks = src.removeLast();
    selected.clear();
    snapped = null;
    widget.save();
  }

  Offset clamp(Offset p) =>
      Offset(p.dx.clamp(0, 1100), p.dy.clamp(0, sheet.height));
  void shift(Offset delta) {
    if (selected.isEmpty) return;
    final r = group;
    final move = Offset(
      delta.dx.clamp(-r.left, math.max(-r.left, 1100 - r.right)),
      delta.dy.clamp(-r.top, math.max(-r.top, sheet.height - r.bottom)),
    );
    for (final m in selected) {
      m.move(move);
    }
  }

  void duplicate() {
    final copies = selected.map((m) => m.copy()).toList();
    edit(() {
      marks.addAll(copies);
      selected
        ..clear()
        ..addAll(copies);
      shift(const Offset(25, 25));
    });
  }

  void remove() {
    if (selected.isNotEmpty) {
      edit(() {
        marks.removeWhere(selected.contains);
        selected.clear();
      });
    }
  }

  bool hits(Mark m, Offset p, double radius) {
    final d = radius + (m.ink || m.line ? m.width / 2 : 0);
    if (!m.box.inflate(d).contains(p)) return false;
    if (!m.ink && !m.line) return true;
    if (m.points.length == 1) return (p - m.points.first).distance < d;
    for (int i = 1; i < m.points.length; i++) {
      if (distanceToSegment(p, m.points[i - 1], m.points[i]) < d) return true;
    }
    return false;
  }

  void erase(Offset p) {
    final targets = marks
        .where((m) => m.ink && hits(m, p, 13 / scale))
        .toList();
    if (targets.isEmpty) return;
    checkpoint();
    marks.removeWhere(targets.contains);
  }

  void addMark(Mark m) {
    edit(() => marks.add(m));
    choose('Select');
    setState(() {
      selected
        ..clear()
        ..add(m);
    });
  }

  Future<void> image(String kind, [String? drop]) async {
    final dest = sheet;
    final name = drop ?? await picker(context, kind);
    if (name == null || !mounted || sheet != dest) return;
    try {
      final img = await decodeImage(await pictureBytes(name));
      if (!mounted || sheet != dest) {
        img.dispose();
        return;
      }
      images[name]?.dispose();
      images[name] = img;
      final factor =
          math.min(kind == 'Sticker' ? 156.0 : 430.0, sheet.height * .7) /
          math.max(img.width, img.height);
      final size = Size(img.width * factor, img.height * factor);
      final center = sheet.size.center(Offset.zero);
      addMark(
        Mark('Image', [
          center - size.center(Offset.zero),
          center + size.center(Offset.zero),
        ], value: name),
      );
    } catch (e) {
      toast('Unable to load image. $e');
    }
  }

  Future<void> label(Offset at, [Mark? old]) async {
    final text = await prompt(
      context,
      'Text box',
      value: old?.value ?? '',
      lines: true,
    );
    if (!mounted || text == null || text.isEmpty) return;
    final m = Mark(
      'Text',
      [at, at],
      color: old?.color ?? ink,
      width: old?.width ?? font,
      value: text,
      bold: old?.bold ?? bold,
    );
    fitLabel(m, old?.box.width ?? math.max(260, math.min(720.0, 1100 - at.dx)));
    if (old != null) {
      edit(() {
        marks.remove(old);
        marks.add(m);
        selected
          ..clear()
          ..add(m);
      });
    } else {
      addMark(m);
    }
  }

  void fitLabel(Mark m, double maxWidth) {
    final t = textFor(m.value, m.width, m.color, m.bold, maxWidth);
    final w = math.min(1100.0, t.width + 4),
        h = math.min(sheet.height, t.height + 3);
    final pos = m.box.topLeft;
    final a = Offset(
      pos.dx.clamp(0, 1100 - w),
      pos.dy.clamp(0, sheet.height - h),
    );
    m.points = [a, a + Offset(w, h)];
    t.dispose();
  }

  void point(Offset p, bool first) {
    head = p;
    trail.add((p: p, time: clock.elapsedMilliseconds, start: first));
    if (fade?.isActive != true) {
      fade = Timer.periodic(const Duration(milliseconds: 16), (t) {
        trail.removeWhere((v) => clock.elapsedMilliseconds - v.time > life);
        if (trail.isEmpty) t.cancel();
        refresh();
      });
    }
    refresh();
  }

  double pressure(PointerEvent e) => e.kind == ui.PointerDeviceKind.stylus
      ? 0.48 + (e.pressure / math.max(1.0, e.pressureMax)).clamp(0, 1) * .9
      : 1;
  List<Offset> handles(Mark m) => m.line
      ? m.points
      : [m.box.topLeft, m.box.topRight, m.box.bottomRight, m.box.bottomLeft];
  DateTime lastTap = DateTime(1990);
  Mark? lastHit;
  void down(PointerDownEvent e) {
    if (loading || tool == 'Pan' || pointer != null) return;
    if (stylus &&
        e.kind == ui.PointerDeviceKind.touch &&
        ['Pen', 'Highlight', 'Eraser'].contains(tool)) {
      return;
    }
    keys.requestFocus();
    final p = clamp(e.localPosition / fit);
    start = last = p;
    pointer = e.pointer;
    switch (tool) {
      case 'Laser':
        point(p, true);
      case 'Text':
        pointer = null;
        label(p);
      case 'Eraser':
        erase(p);
      case 'Select':
        if (selected.length == 1) {
          final m = selected.single, hs = handles(m);
          final i = hs.indexWhere((v) => (v - p).distance < 14 / scale);
          if (i >= 0) {
            resizing = m;
            anchor = hs[(i + hs.length ~/ 2) % hs.length];
            return;
          }
        }
        final hit = marks.reversed
            .where((m) => hits(m, p, 7 / scale))
            .firstOrNull;
        final now = DateTime.now();
        if (hit != null &&
            hit == lastHit &&
            hit.type == 'Text' &&
            now.difference(lastTap).inMilliseconds < 360) {
          lastHit = null;
          pointer = null;
          label(hit.box.topLeft, hit);
          return;
        }
        lastTap = now;
        lastHit = hit;
        final multi = additive || HardwareKeyboard.instance.isShiftPressed;
        if (hit != null &&
            !(hit.type == 'Image' && HardwareKeyboard.instance.isAltPressed)) {
          if (multi) {
            if (!selected.add(hit)) selected.remove(hit);
          } else if (!selected.contains(hit)) {
            selected
              ..clear()
              ..add(hit);
          }
        } else if (multi || selected.isEmpty || !group.contains(p)) {
          if (!multi) selected.clear();
          marquee = Rect.fromPoints(p, p);
        }
        setState(() {});
      case 'Shapes':
        draft = Mark(
          shape,
          [p, p],
          color: ink,
          width: pen,
          fill: fill,
          cycles: cycles,
        );
      default:
        draft = Mark(
          tool,
          [p],
          color: color,
          width: weight,
          pressure: [pressure(e)],
        );
    }
    refresh();
  }

  Offset endFor(Offset a, Offset p, String type) {
    if (type == 'Square' || type == 'Circle') {
      final v = p - a;
      final d = math.min(
        math.max(v.dx.abs(), v.dy.abs()),
        math.min(
          v.dx < 0 ? a.dx : 1100 - a.dx,
          v.dy < 0 ? a.dy : sheet.height - a.dy,
        ),
      );
      return a + Offset(v.dx < 0 ? -d : d, v.dy < 0 ? -d : d);
    }
    if ((type == 'Line' || type == 'Arrow') &&
        HardwareKeyboard.instance.isShiftPressed) {
      return (a.dx - p.dx).abs() > (a.dy - p.dy).abs()
          ? Offset(p.dx, a.dy)
          : Offset(a.dx, p.dy);
    }
    return p;
  }

  void resize(Mark m, Offset p) {
    final a = anchor!;
    if (m.line) {
      m.points[m.points.first == a ? 1 : 0] = p;
      return;
    }
    final old = m.box;
    if (m.type == 'Image' && old.height > 0) {
      final v = p - a, ratio = old.width / old.height;
      final h = math.min(v.dy.abs(), v.dx.abs() / ratio);
      p = a + Offset(v.dx.sign * h * ratio, v.dy.sign * h);
    }
    final r = Rect.fromPoints(a, endFor(a, p, m.type));
    if (r.width < 10 || r.height < 10 || old.isEmpty) return;
    m.points = m.points
        .map(
          (q) => Offset(
            r.left + (q.dx - old.left) * r.width / old.width,
            r.top + (q.dy - old.top) * r.height / old.height,
          ),
        )
        .toList();
    if (m.type == 'Text') {
      m.width = (m.width * r.height / old.height).clamp(8, 130);
      fitLabel(m, r.width);
    }
  }

  void move(PointerMoveEvent e) {
    if (pointer != e.pointer) return;
    final p = clamp(e.localPosition / fit);
    switch (tool) {
      case 'Laser':
        point(p, false);
      case 'Eraser':
        erase(p);
      case 'Select':
        if (marquee != null) {
          marquee = Rect.fromPoints(start!, p);
        } else if (selected.isNotEmpty) {
          checkpoint();
          if (resizing != null) {
            resize(resizing!, p);
          } else {
            shift(p - last!);
          }
        }
      case 'Shapes':
        draft!.points.last = endFor(start!, p, shape);
      default:
        if (draft != null && (p - last!).distance > .15) {
          draft!.points.add(p);
          draft!.pressure.add(pressure(e));
        }
    }
    last = p;
    refresh();
  }

  void up(PointerUpEvent e) {
    if (pointer != e.pointer) return;
    pointer = null;
    head = null;
    if (marquee != null) {
      final area = marquee!.inflate(1);
      selected.addAll(
        marks.where(
          (m) =>
              area.contains(m.box.topLeft) && area.contains(m.box.bottomRight),
        ),
      );
      marquee = null;
    }
    final m = draft;
    draft = null;
    if (m != null) {
      if (!m.ink && (m.points.first - m.points.last).distance < 4) {
        final a = Offset(
          math.min(start!.dx, 900.0),
          math.min(start!.dy, math.max(0.0, sheet.height - 150)),
        );
        m.points = [
          a,
          endFor(a, clamp(a + Offset(190, m.line ? 0 : 130)), m.type),
        ];
      }
      final fixed = auto && tool == 'Pen' ? recognize(m) : null;
      edit(() => marks.add(fixed ?? m));
      original = m;
      snapped = fixed;
    } else {
      commit();
    }
    resizing = null;
    anchor = null;
    setState(() {});
  }

  void setColor(int c) {
    setState(() {
      if (tool == 'Highlight') {
        highlight = c;
      } else if (tool == 'Laser') {
        laser = c;
      } else {
        ink = c;
      }
      if (selected.isNotEmpty) {
        edit(() {
          for (final m in selected) {
            m.color = c;
          }
        });
      }
    });
  }

  void changeSize(double v) {
    if (selected.isNotEmpty) {
      edit(() {
        for (final m in selected) {
          if (m.type == 'Text') {
            m.width = v;
            fitLabel(m, m.box.width);
          } else if (m.type != 'Image') {
            m.width = v;
          }
        }
      });
    } else {
      setState(() {
        if (tool == 'Highlight') {
          wide = v;
        } else if (tool == 'Text') {
          font = v;
        } else {
          pen = v;
        }
      });
    }
  }

  void setZoom(double factor) {
    final f = factor.clamp(1.0, 8.0);
    final matrix = Matrix4.diagonal3Values(f, f, 1);
    matrix.setEntry(0, 3, (1 - f) * viewWidth / 2);
    zoom.value = matrix;
    if (f > 1 && tool != 'Laser') choose('Pan');
  }

  Widget buttons() {
    const tools = {
      'Select': Icons.near_me_outlined,
      'Pan': Icons.pan_tool_outlined,
      'Pen': Icons.edit_outlined,
      'Highlight': Icons.border_color,
      'Eraser': Icons.auto_fix_normal,
      'Text': Icons.text_fields,
      'Laser': Icons.gps_fixed,
    };
    return Row(
      children: [
        Expanded(
          child: strip([
            for (final entry in tools.entries)
              action(
                entry.key,
                entry.value,
                () => choose(
                  tool == 'Laser' && entry.key == 'Laser'
                      ? previous
                      : entry.key,
                ),
                on: tool == entry.key,
              ),
            menu('Shapes', Icons.category_outlined, shapes, (name) {
              shape = name;
              choose('Shapes');
            }),
            action('Add photo', Icons.image_outlined, () => image('Photos')),
            action('Image from Files', Icons.folder_open, () => image('Image')),
            action(
              'Stickers',
              Icons.sentiment_satisfied_alt,
              () => image('Sticker'),
            ),
            action(
              'Paste image',
              Icons.content_paste,
              () => image('Paste image'),
            ),
            action(
              'Auto Shapes',
              Icons.auto_fix_high,
              () => setState(() => auto = !auto),
              on: auto,
            ),
            action(
              'Apple Pencil only for ink',
              Icons.gesture,
              () => setState(() => stylus = !stylus),
              on: stylus,
            ),
          ]),
        ),
        action('Undo', Icons.undo, undo.isEmpty ? null : () => history(true)),
        action('Redo', Icons.redo, redo.isEmpty ? null : () => history(false)),
      ],
    );
  }

  Widget properties() {
    final one = selected.length == 1 ? selected.single : null;
    final text = tool == 'Text' || one?.type == 'Text';
    final wave = tool == 'Shapes' && shape == 'Sine' || one?.type == 'Sine';
    final isShape = tool == 'Shapes' || shapes.contains(one?.type);
    final sizes = text
        ? [16, 22, 28, 34, 42, 54, 68, 84]
        : tool == 'Highlight'
        ? [10, 16, 22, 26, 32, 44, 60]
        : [1, 2, 3, 4, 6, 9, 12, 18, 28];
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 46,
        child: Row(
          children: [
            Expanded(
              child: strip([
                const SizedBox(width: 12),
                Text(
                  tool == 'Shapes' ? shape : tool,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (snapped != null)
                  TextButton.icon(
                    icon: const Icon(Icons.gesture),
                    label: const Text('Keep sketch'),
                    onPressed: () => edit(() {
                      marks[marks.indexOf(snapped!)] = original!;
                    }),
                  ),
                if (selecting) ...[
                  action(
                    'Select several',
                    Icons.playlist_add_check,
                    () => setState(() => additive = !additive),
                    on: additive,
                  ),
                  action(
                    'Select all',
                    Icons.select_all,
                    () => setState(() => selected.addAll(marks)),
                  ),
                  if (selected.isNotEmpty) ...[
                    Text('${selected.length} selected'),
                    action('Duplicate', Icons.copy, duplicate),
                    action('Delete', Icons.delete_outline, remove),
                    if (one?.type == 'Text')
                      action(
                        'Edit text',
                        Icons.edit,
                        () => label(one!.box.topLeft, one),
                      ),
                  ] else
                    const Text('   Tap or drag around objects'),
                ],
                if (tool == 'Pan')
                  const Text('   Pinch to zoom • Drag to move the paper'),
                if (tool == 'Eraser') const Text('   Drag across ink to erase'),
                if (tool == 'Laser')
                  menu(
                    'Trail length',
                    Icons.timer_outlined,
                    ['Short', 'Medium', 'Long'],
                    (name) => setState(
                      () => life = {
                        'Short': 420,
                        'Medium': 900,
                        'Long': 1800,
                      }[name]!,
                    ),
                  ),
                if (text)
                  action('Bold', Icons.format_bold, () {
                    if (one != null) {
                      edit(() {
                        one.bold = !one.bold;
                        fitLabel(one, one.box.width);
                      });
                    } else {
                      setState(() => bold = !bold);
                    }
                  }, on: one?.bold ?? bold),
                if (isShape && !wave)
                  action('Fill', Icons.format_color_fill, () {
                    if (one != null) {
                      edit(() => one.fill = !one.fill);
                    } else {
                      setState(() => fill = !fill);
                    }
                  }, on: one?.fill ?? fill),
                if (wave)
                  TextButton(
                    onPressed: () async {
                      final s = await prompt(
                        context,
                        'Wave cycles (1–16)',
                        value: (one?.cycles ?? cycles).toString(),
                      );
                      final v = double.tryParse(s ?? '');
                      if (!mounted ||
                          v == null ||
                          !v.isFinite ||
                          v < 1 ||
                          v > 16) {
                        return;
                      }
                      if (one == null) {
                        setState(() => cycles = v);
                      } else {
                        edit(() => one.cycles = v);
                      }
                    },
                    child: Text('Cycles  ${one?.cycles ?? cycles}'),
                  ),
                if (!['Pan', 'Eraser'].contains(tool) &&
                    (!selecting || selected.isNotEmpty) &&
                    one?.type != 'Image') ...[
                  if (tool != 'Laser')
                    PopupMenuButton<int>(
                      tooltip: 'Thickness or text size',
                      onSelected: (n) => changeSize(n.toDouble()),
                      itemBuilder: (_) => [
                        for (final size in sizes)
                          PopupMenuItem(value: size, child: Text('$size pt')),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text('${(one?.width ?? weight).round()} pt'),
                      ),
                    ),
                  for (final c in [if (tool == 'Laser') 0xfff32343, ...inks])
                    InkWell(
                      onTap: () => setColor(c),
                      child: Container(
                        width: 29,
                        height: 29,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: 2,
                            color: (one?.color ?? color) == c
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                          ),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(c),
                            border: Border.all(color: Colors.black12),
                          ),
                        ),
                      ),
                    ),
                ],
                if (tool == 'Pen')
                  TextButton.icon(
                    onPressed: () => setState(() => auto = !auto),
                    icon: Icon(
                      auto ? Icons.check_circle : Icons.circle_outlined,
                      size: 17,
                    ),
                    label: const Text('Auto Shapes'),
                  ),
                if (stylus) const Text('  Pencil only  '),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget pages() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        action(
          'Previous page',
          Icons.chevron_left,
          note.current > 0 ? () => turn(note.current - 1) : null,
        ),
        TextButton(
          onPressed: () async {
            final s = await prompt(
              context,
              'Jump to page',
              value: '${note.current + 1}',
            );
            if (mounted) turn((int.tryParse(s ?? '') ?? 0) - 1);
          },
          child: Text('${note.current + 1} / ${note.pages.length}'),
        ),
        action(
          'Next page',
          Icons.chevron_right,
          note.current < note.pages.length - 1
              ? () => turn(note.current + 1)
              : null,
        ),
        action('Add page', Icons.note_add_outlined, () {
          note.pages.insert(note.current + 1, Sheet(paper: sheet.paper));
          turn(note.current + 1);
        }),
        if (sheet.pdf.isEmpty)
          menu('Paper', Icons.grid_on, papers, (p) {
            sheet.paper = p;
            widget.save();
          }),
        action('Insert PDF', Icons.picture_as_pdf_outlined, insertPdf),
        action('Fit page', Icons.fit_screen, () => setZoom(1)),
        action(
          'Fit width',
          Icons.width_full,
          () => setZoom(viewWidth / (1100 * fit)),
        ),
        action(
          'Zoom in',
          Icons.zoom_in,
          () => setZoom(zoom.value.getMaxScaleOnAxis() * 1.25),
        ),
        action(
          'Zoom out',
          Icons.zoom_out,
          () => setZoom(zoom.value.getMaxScaleOnAxis() / 1.25),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        for (final e in {
          LogicalKeyboardKey.keyL: 'Laser',
          LogicalKeyboardKey.keyV: 'Select',
          LogicalKeyboardKey.keyT: 'Text',
          LogicalKeyboardKey.escape: 'Pen',
        }.entries)
          SingleActivator(e.key): () => choose(
            tool == 'Laser' && ['Laser', 'Pen'].contains(e.value)
                ? previous
                : e.value,
          ),
        const SingleActivator(LogicalKeyboardKey.pageUp): () =>
            turn(note.current - 1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () =>
            turn(note.current + 1),
        const SingleActivator(LogicalKeyboardKey.delete): remove,
        const SingleActivator(LogicalKeyboardKey.backspace): remove,
        const SingleActivator(LogicalKeyboardKey.keyA, meta: true): () {
          choose('Select');
          setState(() => selected.addAll(marks));
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): () =>
            history(true),
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          meta: true,
          shift: true,
        ): () =>
            history(false),
        const SingleActivator(LogicalKeyboardKey.keyV, meta: true): () =>
            image('Paste image'),
        for (final e in {
          LogicalKeyboardKey.arrowLeft: const Offset(-1, 0),
          LogicalKeyboardKey.arrowRight: const Offset(1, 0),
          LogicalKeyboardKey.arrowUp: const Offset(0, -1),
          LogicalKeyboardKey.arrowDown: const Offset(0, 1),
        }.entries)
          for (final fast in [false, true])
            SingleActivator(e.key, shift: fast): () {
              if (selected.isEmpty) {
                turn(note.current + (e.value.dx + e.value.dy).toInt());
              } else {
                edit(() => shift(e.value * (fast ? 10 : 1)));
              }
            },
      },
      child: Focus(
        autofocus: true,
        focusNode: keys,
        child: Column(
          children: [
            buttons(),
            properties(),
            Expanded(
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      viewWidth = box.maxWidth;
                      fit = math.max(
                        .001,
                        math.min(
                          viewWidth / 1100,
                          box.maxHeight / sheet.height,
                        ),
                      );
                      if (loading) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return InteractiveViewer(
                        transformationController: zoom,
                        panEnabled: tool == 'Pan',
                        scaleEnabled: tool == 'Pan',
                        maxScale: 8,
                        child: Center(
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              boxShadow: [
                                BoxShadow(blurRadius: 7, color: Colors.black12),
                              ],
                            ),
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: down,
                              onPointerMove: move,
                              onPointerUp: up,
                              onPointerCancel: (e) {
                                if (pointer == e.pointer) {
                                  cancel();
                                  refresh();
                                }
                              },
                              onPointerHover: (e) {
                                if (tool == 'Laser') {
                                  head = e.localPosition / fit;
                                  refresh();
                                }
                              },
                              child: MouseRegion(
                                onExit: (_) {
                                  head = null;
                                  refresh();
                                },
                                child: CustomPaint(
                                  size: sheet.size * fit,
                                  painter: PaperPainter(this),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            strip([pages()]),
          ],
        ),
      ),
    );
  }
}

class PaperPainter extends CustomPainter {
  final DeskState desk;
  PaperPainter(this.desk) : super(repaint: desk.repaint);
  @override
  bool shouldRepaint(PaperPainter old) => true;
  @override
  void paint(Canvas canvas, Size size) {
    final d = desk;
    canvas.scale(d.fit);
    paintSheet(canvas, d.sheet, d.images);
    if (d.draft != null) drawMark(canvas, d.draft!, d.images);
    final stroke = Paint()
      ..color = const Color(0xff2873df)
      ..strokeWidth = 1.6 / d.scale
      ..style = PaintingStyle.stroke;
    for (final m in d.selected) {
      canvas.drawRect(m.box.inflate(3 / d.scale), stroke);
    }
    if (d.selected.length == 1) {
      for (final p in d.handles(d.selected.single)) {
        canvas.drawCircle(p, 6 / d.scale, Paint()..color = Colors.white);
        canvas.drawCircle(p, 6 / d.scale, stroke);
      }
    }
    if (d.marquee != null) {
      canvas.drawRect(d.marquee!, Paint()..color = const Color(0x252873df));
      canvas.drawRect(d.marquee!, stroke);
    }
    if (d.tool == 'Laser') {
      final now = d.clock.elapsedMilliseconds;
      final pen = Paint()..strokeCap = StrokeCap.round;
      for (int i = 1; i < d.trail.length; i++) {
        final v = d.trail[i];
        if (v.start) continue;
        final a = (1 - (now - v.time) / d.life).clamp(0.0, 1.0);
        pen.color = Color(d.laser).withValues(alpha: a);
        pen.strokeWidth = (2 + 3 * a) / d.scale;
        canvas.drawLine(d.trail[i - 1].p, v.p, pen);
      }
      if (d.head != null) {
        canvas.drawCircle(
          d.head!,
          12 / d.scale,
          Paint()..color = Color(d.laser).withValues(alpha: .25),
        );
        canvas.drawCircle(
          d.head!,
          6 / d.scale,
          Paint()..color = Color(d.laser),
        );
        canvas.drawCircle(d.head!, 2 / d.scale, Paint()..color = Colors.white);
      }
    }
  }
}
