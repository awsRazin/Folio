import 'dart:io';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:folio/main.dart';
import 'package:folio/model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Pencil-only ink, Command+A, nudge, laser and portrait layout',
    (tester) async {
      home = Directory.systemTemp.createTempSync('folio-ipad').path;
      addTearDown(() => Directory(home).deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1194, 834);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draw'));
      await tester.pumpAndSettle();
      final d = tester.state<DeskState>(find.byType(Desk));
      d.stylus = true;
      const start = Offset(510, 330);
      await tester.dragFrom(start, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(d.marks, isEmpty);
      final pen = await tester.startGesture(
        start,
        kind: PointerDeviceKind.stylus,
      );
      for (int i = 1; i <= 12; i++) {
        await pen.moveTo(start + Offset(i * 16, 0));
        await tester.pump(const Duration(milliseconds: 15));
      }
      await pen.up();
      await tester.pumpAndSettle();
      expect(d.marks.single.type, 'Line');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(d.selected.length, 1);
      final x = d.marks.first.points.first.dx;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(d.marks.first.points.first.dx, x + 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      expect(d.tool, 'Laser');
      tester.view.physicalSize = const Size(834, 1194);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Long-press a note to move it into a folder',
    (tester) async {
      home = Directory.systemTemp.createTempSync('folio-folders').path;
      addTearDown(() => Directory(home).deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1194, 834);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(LongPressDraggable<Note>).first),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(find.text('Drop in a folder'), findsOneWidget);
      await drag.moveTo(tester.getCenter(find.text('Lessons')));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.text('Moved to Lessons'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
