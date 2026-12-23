import 'dart:math' as math;
import 'dart:ui';

typedef Json = Map<String, dynamic>;
const shapes = [
  'Line',
  'Arrow',
  'Circle',
  'Ellipse',
  'Square',
  'Rectangle',
  'Triangle',
  'Diamond',
  'Star',
  'Sine',
];
const stickers = [
  'sun',
  'flower',
  'heart',
  'shootingStar',
  'coffee',
  'sprout',
  'peach',
  'rainbow',
  'moon',
  'lightning',
  'smiley',
  'checkmark',
  'pencil',
  'camera',
  'bow',
  'book',
];
const papers = ['Blank', 'Lined', 'Grid', 'Dotted'];
const inks = [
  0xff26272c,
  0xff2557bb,
  0xff068366,
  0xffd94334,
  0xff813dab,
  0xffeb8c26,
  0xffffd537,
  0xff8edceb,
  0xffffffff,
];

class Mark {
  Mark(
    this.type,
    this.points, {
    this.color = 0xff26272c,
    this.width = 4,
    this.value = '',
    this.fill = false,
    this.bold = false,
    this.cycles = 2,
    this.phase = 0,
    this.pressure = const [],
  });
  String type, value;
  List<Offset> points;
  List<double> pressure;
  double width, cycles, phase;
  int color;
  bool fill, bold;
  bool get ink => type == 'Pen' || type == 'Highlight';
  bool get line => type == 'Arrow' || type == 'Line';
  Rect get box => bounds(points);
  Mark copy() => Mark(
    type,
    List.of(points),
    color: color,
    width: width,
    value: value,
    fill: fill,
    bold: bold,
    cycles: cycles,
    phase: phase,
    pressure: List.of(pressure),
  );
  void move(Offset by) {
    points = points.map((p) => p + by).toList();
  }

  Json toJson() => {
    'type': type,
    'v': value,
    'p': [
      for (final p in points) [p.dx, p.dy],
    ],
    'c': color,
    'w': width,
    'f': fill,
    'b': bold,
    'n': cycles,
    'a': phase,
    'z': pressure,
  };
  factory Mark.read(Json j) => Mark(
    j['type'],
    [for (final p in j['p']) Offset(p[0] + 0.0, p[1] + 0.0)],
    color: j['c'],
    width: j['w'] + 0.0,
    value: j['v'],
    fill: j['f'],
    bold: j['b'],
    cycles: j['n'] + 0.0,
    phase: j['a'] + 0.0,
    pressure: List<double>.from(j['z']),
  );
}

Rect bounds(Iterable<Offset> points) {
  Rect r = Rect.fromPoints(points.first, points.first);
  for (final p in points) {
    r = r.expandToInclude(Rect.fromPoints(p, p));
  }
  return r;
}

class Sheet {
  Sheet({
    this.paper = 'Blank',
    this.pdf = '',
    this.index = 0,
    this.height = 800,
  });
  String paper, pdf;
  int index;
  double height;
  Size get size => Size(1100, height);
  List<Mark> marks = [];
  Json toJson() => {
    'paper': paper,
    'pdf': pdf,
    'i': index,
    'h': height,
    'm': marks,
  };
  factory Sheet.read(Json j) => Sheet(
    paper: j['paper'],
    pdf: j['pdf'],
    index: j['i'],
    height: j['h'] + 0.0,
  )..marks = [for (final m in j['m']) Mark.read(m)];
}

class Note {
  Note(this.title, {String text = '', this.folder = '', this.draw = false})
    : delta = [
        {'insert': '$text\n'},
      ];
  String title, folder;
  List delta;
  List<Sheet> pages = [Sheet()];
  int current = 0, edited = DateTime.now().millisecondsSinceEpoch;
  bool draw, pin = false, star = false, trash = false;
  String get plain =>
      delta.map((e) => e['insert'] is String ? e['insert'] : '').join().trim();
  String get label => title.trim().isNotEmpty
      ? title.trim()
      : (plain.isEmpty ? 'Untitled' : plain.split('\n').first);
  String get search => [
    title,
    plain,
    for (final p in pages)
      for (final m in p.marks)
        if (m.type == 'Text') m.value,
  ].join(' ').toLowerCase();
  Json toJson() => {
    'title': title,
    'folder': folder,
    'delta': delta,
    'pages': pages,
    'current': current,
    'edited': edited,
    'draw': draw,
    'pin': pin,
    'star': star,
    'trash': trash,
  };
  factory Note.read(Json j) =>
      Note(j['title'], folder: j['folder'], draw: j['draw'])
        ..current = j['current']
        ..delta = j['delta']
        ..pages = [for (final p in j['pages']) Sheet.read(p)]
        ..edited = j['edited']
        ..pin = j['pin']
        ..star = j['star']
        ..trash = j['trash'];
}

double distanceToSegment(Offset p, Offset a, Offset b) {
  final v = b - a;
  if (v.distanceSquared == 0) return (p - a).distance;
  final t = ((p.dx - a.dx) * v.dx + (p.dy - a.dy) * v.dy) / v.distanceSquared;
  return (p - (a + v * t.clamp(0, 1))).distance;
}

List<Offset> simplify(List<Offset> pts, double tolerance) {
  if (pts.length <= 2) return pts;
  double error = tolerance;
  int split = 0;
  for (int i = 1; i < pts.length - 1; i++) {
    final d = distanceToSegment(pts[i], pts.first, pts.last);
    if (d > error) {
      error = d;
      split = i;
    }
  }
  if (split == 0) return [pts.first, pts.last];
  return [
    ...simplify(pts.sublist(0, split + 1), tolerance)..removeLast(),
    ...simplify(pts.sublist(split), tolerance),
  ];
}

Mark? recognize(Mark stroke) {
  final ps = stroke.points;
  if (ps.length < 3) return null;
  final r = bounds(ps), w = r.width, h = r.height;
  final length = (ps.first - ps.last).distance;
  Mark result(String type, [List<Offset>? points]) => Mark(
    type,
    points ?? [r.topLeft, r.bottomRight],
    color: stroke.color,
    width: stroke.width,
  );
  if (length > 48 &&
      ps.every(
        (p) =>
            distanceToSegment(p, ps.first, ps.last) <
            math.max(3.5, length * .04),
      )) {
    var a = ps.first, b = ps.last;
    if (w < length * .06) {
      a = Offset(r.center.dx, a.dy);
      b = Offset(a.dx, b.dy);
    }
    if (h < length * .06) {
      a = Offset(a.dx, r.center.dy);
      b = Offset(b.dx, a.dy);
    }
    return result('Line', [a, b]);
  }
  if (w < 25 || h < 19) return null;
  if (w > 85 && ps.length >= 12 && (ps.first.dx - ps.last.dx).abs() > w * .90) {
    final ordered = ps.first.dx < ps.last.dx ? ps : ps.reversed.toList();
    final values = <double>[];
    int j = 1;
    for (int i = 0; i <= 64; i++) {
      final x =
          ordered.first.dx + (ordered.last.dx - ordered.first.dx) * i / 64;
      while (j < ordered.length - 1 && ordered[j].dx < x) {
        j++;
      }
      final a = ordered[j - 1], b = ordered[j];
      final t = ((x - a.dx) / math.max(.0001, b.dx - a.dx)).clamp(0, 1);
      values.add((a.dy + t * (b.dy - a.dy) - r.center.dy) * 2 / h);
    }
    double best = .045, cycles = 0, phase = 0;
    for (int n = 18; n <= math.min(160, w / 2); n++) {
      final step = n * math.pi / 640;
      double s = 0, c = 0, error = 0;
      for (int i = 0; i < values.length; i++) {
        s += values[i] * math.sin(step * i);
        c += values[i] * math.cos(step * i);
      }
      final angle = math.atan2(c, s);
      for (int i = 0; i < values.length; i++) {
        final d = values[i] - math.sin(step * i + angle);
        error += d * d;
      }
      if (error / 65 < best) {
        best = error / 65;
        cycles = n / 20;
        phase = angle;
      }
    }
    if (cycles > 0) {
      return result('Sine')
        ..cycles = cycles
        ..phase = phase;
    }
  }
  if (length > math.max(w, h) * .28 || ps.length < 5) return null;
  final norm = ps
      .map((p) => Offset((p.dx - r.left) / w, (p.dy - r.top) / h))
      .toList();
  final origin = norm.reduce(
    (a, b) =>
        (a - const Offset(.5, .5)).distanceSquared >
            (b - const Offset(.5, .5)).distanceSquared
        ? a
        : b,
  );
  final start = norm.indexOf(origin);
  final ring = [...norm.skip(start), ...norm.take(start), origin];
  final corners = simplify(ring, .095)..removeLast();
  if (corners.length == 3) {
    return result('Triangle', [
      for (final p in corners) Offset(r.left + p.dx * w, r.top + p.dy * h),
    ]);
  }
  final regular = (w / h - 1).abs() < .16;
  if (corners.length == 4) {
    final diamond = corners.every(
      (p) => (p.dx - .5).abs() < .22 || (p.dy - .5).abs() < .22,
    );
    if (diamond) return result('Diamond');
    if (corners.every(
      (p) => (p.dx - .5).abs() > .24 && (p.dy - .5).abs() > .24,
    )) {
      return regular
          ? result('Square', [r.topLeft, r.topLeft + Offset(w, w)])
          : result('Rectangle');
    }
  }
  final radial =
      norm
          .map((p) => ((p - const Offset(.5, .5)).distance - .5).abs())
          .reduce((a, b) => a + b) /
      norm.length;
  if (radial < .074) {
    final side = math.min(w, h);
    return regular
        ? result('Circle', [r.topLeft, r.topLeft + Offset(side, side)])
        : result('Ellipse');
  }
  return null;
}
