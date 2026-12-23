import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:folio/main.dart';
import 'package:folio/model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Recognizes straight strokes, a reversed sine and closed shapes', () {
    final paths = <String, List<Offset>>{
      'Line': [for (int i = 0; i < 20; i++) Offset(i * 12, 12 + math.sin(i))],
      'Circle': [
        for (int i = 0; i <= 64; i++)
          Offset.fromDirection(i * math.pi / 32, 80),
      ],
      'Ellipse': [
        for (int i = 0; i <= 64; i++)
          Offset(
            math.cos(i * math.pi / 32) * 120,
            math.sin(i * math.pi / 32) * 50,
          ),
      ],
      'Sine': [
        for (int i = 100; i >= 0; i--)
          Offset(i * 4, 40 * math.sin(i * math.pi / 25)),
      ],
    };
    for (final entry in <String, List<Offset>>{
      'Square': [
        Offset.zero,
        const Offset(90, 0),
        const Offset(90, 90),
        const Offset(0, 90),
      ],
      'Rectangle': [
        Offset.zero,
        const Offset(180, 0),
        const Offset(180, 92),
        const Offset(0, 92),
      ],
      'Diamond': [
        const Offset(50, 0),
        const Offset(100, 50),
        const Offset(50, 100),
        const Offset(0, 50),
      ],
      'Triangle': [
        const Offset(100, 0),
        const Offset(200, 150),
        const Offset(0, 150),
      ],
    }.entries) {
      final v = entry.value;
      paths[entry.key] = [
        for (int i = 0; i < v.length; i++)
          for (int j = 0; j < 10; j++)
            Offset.lerp(v[i], v[(i + 1) % v.length], j / 10)!,
        v.first,
      ];
    }
    for (final e in paths.entries) {
      final r = recognize(Mark('Pen', e.value));
      expect(r?.type, e.key, reason: e.key);
      if (e.key == 'Sine') expect(r?.cycles, closeTo(2, .05));
    }
  });
  test(
    'Notes preserve ink pressure, slides, annotations and searchable text',
    () {
      final note = Note('School', text: 'One', folder: 'Work');
      note.pages.add(
        Sheet(pdf: 'sample.pdf', index: 2, height: 1000)
          ..marks.addAll([
            Mark('Text', [Offset.zero, const Offset(90, 60)], value: 'gravity'),
            Mark('Pen', [Offset.zero], pressure: [.45]),
          ]),
      );
      final other = Note.read(jsonDecode(jsonEncode(note)));
      expect(other.search, contains('gravity'));
      expect(other.pages.last.pdf, 'sample.pdf');
      expect(other.pages.last.marks.last.pressure, [.45]);
      expect(other.pages.last.height, 1000);
    },
  );
  testWidgets(
    'Draw a line, undo, add paper, point, switch pages, save and reopen',
    (tester) async {
      home = Directory.systemTemp.createTempSync('folio-test').path;
      addTearDown(() => Directory(home).deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draw'));
      await tester.pumpAndSettle();
      final d = tester.state<DeskState>(find.byType(Desk));
      expect(d.tool, 'Pen');
      await tester.timedDragFrom(
        const Offset(490, 350),
        const Offset(250, 0),
        const Duration(milliseconds: 250),
      );
      await tester.pumpAndSettle();
      expect(d.marks.single.type, 'Line');
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(d.marks, isEmpty);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      expect(d.marks.length, 1);
      await tester.tap(find.byTooltip('Add page'));
      await tester.pumpAndSettle();
      expect(d.note.current, 1);
      await tester.tap(find.byTooltip('Laser'));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(490, 350), const Offset(180, 72));
      await tester.pump();
      expect(d.trail, isNotEmpty);
      expect(d.marks, isEmpty);
      await tester.tap(find.byTooltip('Previous page'));
      await tester.pumpAndSettle();
      expect(d.tool, 'Laser');
      expect(d.trail, isEmpty);
      expect(d.marks.length, 1);
      tester.view.physicalSize = const Size(600, 900);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      final reopened = tester.state<DeskState>(find.byType(Desk));
      expect(reopened.note.pages.length, 2);
      expect(reopened.marks.single.type, 'Line');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Slide import, drawing, selecting and export leave the original page intact',
    (tester) async {
      home = Directory.systemTemp.createTempSync('folio-slides').path;
      addTearDown(() => Directory(home).deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final demo = (await rootBundle.load(
        'assets/sun.png',
      )).buffer.asUint8List();
      final channel =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      channel.setMockMethodCallHandler(files, (call) async {
        if (call.method == 'pick') {
          return {
            'name': 'lesson.pdf',
            'title': 'Lesson.pdf',
            'ratios': [.7, 1.4],
          };
        }
        if (call.method == 'render') return demo;
        return null;
      });
      addTearDown(() => channel.setMockMethodCallHandler(files, null));
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Import PDF'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 140));
      });
      await tester.pumpAndSettle();
      final d = tester.state<DeskState>(find.byType(Desk));
      expect(d.sheet.pdf, 'lesson.pdf');
      expect(d.note.pages.length, 2);
      d.addMark(
        Mark('Text', [
          const Offset(120, 100),
          const Offset(320, 155),
        ], value: 'Peak'),
      );
      d.addMark(
        Mark('Rectangle', [const Offset(160, 200), const Offset(240, 260)]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(d.selected.length, 2);
      d.edit(() => d.shift(const Offset(70, 20)));
      expect(d.marks.first.box.topLeft, const Offset(190, 120));
      expect(d.sheet.pdf, 'lesson.pdf');
      d.history(true);
      expect(d.marks.first.box.topLeft, const Offset(120, 100));
      final result = await tester.runAsync(() => exportPdf(d.note));
      expect(ascii.decode(result!.take(4).toList()), '%PDF');
      expect(d.note.pages[1].marks, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
