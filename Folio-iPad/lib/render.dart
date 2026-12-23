part of 'main.dart';

const files = MethodChannel('folio/files');
late String home;
String asset(String name) => 'assets/$name.png';
Future<ui.Image> decodeImage(Uint8List data) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(data);
  final info = await ui.ImageDescriptor.encoded(buffer);
  final scale = math.min(1.0, 2400 / math.max(info.width, info.height));
  final codec = await info.instantiateCodec(
    targetWidth: math.max(1, (info.width * scale).round()),
    targetHeight: math.max(1, (info.height * scale).round()),
  );
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  info.dispose();
  buffer.dispose();
  return image;
}

Future<Uint8List> pictureBytes(String name) async {
  if (stickers.contains(name)) {
    return (await rootBundle.load(asset(name))).buffer.asUint8List();
  }
  return File('$home/$name').readAsBytes();
}

Future<Map<String, ui.Image>> imagesFor(Sheet page) async {
  final images = <String, ui.Image>{};
  if (page.pdf.isNotEmpty) {
    final bytes = await files.invokeMethod<Uint8List>('render', {
      'name': page.pdf,
      'page': page.index,
    });
    images['pdf'] = await decodeImage(bytes!);
  }
  for (final m in page.marks) {
    if (m.type == 'Image' && !images.containsKey(m.value)) {
      images[m.value] = await decodeImage(await pictureBytes(m.value));
    }
  }
  return images;
}

Path shapePath(Mark m) {
  final path = Path(), r = m.box, c = r.center;
  final a = m.points.first, b = m.points.last;
  void polygon(List<Offset> p) => path.addPolygon(p, true);
  switch (m.type) {
    case 'Line':
    case 'Arrow':
      path.moveTo(a.dx, a.dy);
      path.lineTo(b.dx, b.dy);
      if (m.type == 'Arrow') {
        final v = a - b;
        for (final angle in [-.48, .48]) {
          final tip =
              b +
              Offset.fromDirection(
                v.direction + angle,
                math.min(v.distance * .45, 14 + m.width * 2),
              );
          path.moveTo(b.dx, b.dy);
          path.lineTo(tip.dx, tip.dy);
        }
      }
    case 'Circle':
    case 'Ellipse':
      path.addOval(r);
    case 'Triangle':
      polygon(
        m.points.length == 3
            ? m.points
            : [r.topCenter, r.bottomRight, r.bottomLeft],
      );
    case 'Diamond':
      polygon([r.topCenter, r.centerRight, r.bottomCenter, r.centerLeft]);
    case 'Star':
      polygon([
        for (int i = 0; i < 10; i++)
          c +
              Offset(
                    math.sin(i * math.pi / 5) * r.width,
                    -math.cos(i * math.pi / 5) * r.height,
                  ) *
                  (i.isEven ? 0.5 : .23),
      ]);
    case 'Sine':
      final n = (m.cycles * 64).ceil();
      path.addPolygon([
        for (int i = 0; i <= n; i++)
          Offset(
            r.left + r.width * i / n,
            c.dy +
                r.height *
                    .5 *
                    math.sin(2 * math.pi * m.cycles * i / n + m.phase),
          ),
      ], false);
    default:
      path.addRect(r);
  }
  return path;
}

TextPainter textFor(
  String s,
  double size,
  int color,
  bool bold,
  double maxWidth,
) {
  return TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        color: Color(color),
        fontSize: size,
        fontFamily: 'Roboto',
        height: 1.24,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);
}

void drawMark(Canvas canvas, Mark m, Map<String, ui.Image> images) {
  final paint = Paint()
    ..color = Color(m.color)
    ..strokeWidth = m.width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  if (m.ink) {
    final p = m.points;
    if (m.type == 'Highlight') {
      paint.color = paint.color.withValues(alpha: .37);
      paint.blendMode = BlendMode.multiply;
    }
    if (p.length == 1) {
      canvas.drawPoints(ui.PointMode.points, p, paint);
      return;
    }
    if (m.type == 'Highlight' || m.pressure.length != p.length) {
      canvas.drawPath(Path()..addPolygon(p, false), paint);
    } else {
      for (int i = 1; i < p.length; i++) {
        paint.strokeWidth = m.width * m.pressure[i];
        canvas.drawLine(p[i - 1], p[i], paint);
      }
    }
  } else if (m.type == 'Image') {
    final img = images[m.value];
    if (img != null) {
      canvas.drawImageRect(
        img,
        Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        m.box,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  } else if (m.type == 'Text') {
    final t = textFor(m.value, m.width, m.color, m.bold, m.box.width);
    t.paint(canvas, m.box.topLeft);
    t.dispose();
  } else {
    final path = shapePath(m);
    if (m.fill && !m.line && m.type != 'Sine') {
      canvas.drawPath(
        path,
        Paint()..color = paint.color.withValues(alpha: .25),
      );
    }
    canvas.drawPath(path, paint);
  }
}

void paintSheet(Canvas canvas, Sheet sheet, Map<String, ui.Image> images) {
  final frame = Offset.zero & sheet.size;
  canvas.save();
  canvas.clipRect(frame);
  canvas.drawRect(frame, Paint()..color = Colors.white);
  final bg = images['pdf'];
  if (bg != null) {
    canvas.drawImageRect(
      bg,
      Offset.zero & Size(bg.width.toDouble(), bg.height.toDouble()),
      frame,
      Paint()..filterQuality = FilterQuality.medium,
    );
  } else if (sheet.pdf.isEmpty && sheet.paper != 'Blank') {
    final p = Paint()
      ..color = const Color(0xffd6dfea)
      ..strokeWidth = 1.15;
    for (double y = 32; y < sheet.height; y += 32) {
      if (sheet.paper == 'Dotted') {
        for (double x = 22; x < 1100; x += 32) {
          canvas.drawCircle(Offset(x, y), 1.7, p);
        }
      } else {
        canvas.drawLine(Offset(0, y), Offset(1100, y), p);
      }
    }
    if (sheet.paper == 'Grid') {
      for (double x = 22; x < 1100; x += 32) {
        canvas.drawLine(Offset(x, 0), Offset(x, sheet.height), p);
      }
    }
  }
  for (final mark in sheet.marks) {
    drawMark(canvas, mark, images);
  }
  canvas.restore();
}

Future<Uint8List> raster(
  Size size,
  void Function(Canvas) draw, {
  double longest = 2000,
}) async {
  final rec = ui.PictureRecorder();
  final scale = longest / size.longestSide;
  final canvas = Canvas(rec)..scale(scale);
  draw(canvas);
  final pic = rec.endRecording();
  final image = await pic.toImage(
    math.max(1, (size.width * scale).ceil()),
    math.max(1, (size.height * scale).ceil()),
  );
  final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  pic.dispose();
  image.dispose();
  return data.buffer.asUint8List();
}

Future<Uint8List> exportPdf(Note note) async {
  final doc = pw.Document();
  for (final page in note.pages) {
    final images = await imagesFor(page);
    final data = await raster(
      page.size,
      (canvas) => paintSheet(canvas, page, images),
    );
    for (final image in images.values) {
      image.dispose();
    }
    final provider = pw.MemoryImage(data);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(792, 792 * page.height / 1100, marginAll: 0),
        build: (_) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Image(provider, fit: pw.BoxFit.fill),
        ),
      ),
    );
  }
  return doc.save();
}

String escaped(String input) => input.codeUnits.map((u) {
  if (u == 10) return '\\par\n';
  if (u == 92 || u == 123 || u == 125) return '\\${String.fromCharCode(u)}';
  if (u > 126) return '\\u${u > 32767 ? u - 65536 : u}?';
  return String.fromCharCode(u);
}).join();
Future<Uint8List> richFile(
  Note note, {
  List<Uint8List>? attachments,
  String token = "",
}) async {
  final out = StringBuffer(
    '{\\rtf1\\ansi\\uc1 {\\b\\fs36 ${escaped(note.label)}}\\par\n',
  );
  String line = '';
  for (final op in note.delta) {
    final attrs = op['attributes'] ?? {};
    final value = op['insert'];
    if (value is Map) {
      final img = await decodeImage(await pictureBytes(value['image']));
      final data = (await img.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      if (attachments != null) {
        line += '$token${attachments.length}_';
        attachments.add(data);
        img.dispose();
        continue;
      }
      final width = math.min(img.width * 15, 6400),
          height = (width * img.height / img.width).round();
      final hex = data.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
      line += '{\\pict\\pngblip\\picwgoal$width\\pichgoal$height $hex}';
      img.dispose();
      continue;
    }
    final pieces = (value as String).split('\n');
    final style = {
      'bold': '\\b',
      'italic': '\\i',
      'underline': '\\ul',
      'strike': '\\strike',
    }.entries.where((e) => attrs[e.key] == true).map((e) => e.value).join();
    for (int j = 0; j < pieces.length; j++) {
      if (j > 0) {
        final prefix = switch (attrs['list']) {
          'checked' => '[x] ',
          'unchecked' => '[ ] ',
          'bullet' => '• ',
          'ordered' => '1. ',
          _ => '',
        };
        final size = switch (attrs['header']) {
          1 => 36,
          2 => 30,
          3 => 26,
          _ => 22,
        };
        out.write(
          '{\\fs$size${size > 22 ? '\\b' : ''} ${escaped(prefix)}$line}\\par\n',
        );
        line = '';
      }
      if (pieces[j].isNotEmpty) line += '{$style ${escaped(pieces[j])}}';
    }
  }
  out.write('$line}');
  return Uint8List.fromList(utf8.encode(out.toString()));
}
