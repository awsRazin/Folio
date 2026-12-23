import 'dart:io';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:folio/main.dart';

void main() {
  testWidgets(
    'Windows mouse ink, selection, keyboard laser and hover',
    (tester) async {
      home = Directory.systemTemp.createTempSync('folio-desktop').path;
      addTearDown(() => Directory(home).deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draw'));
      await tester.pumpAndSettle();
      final desk = tester.state<DeskState>(find.byType(Desk));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      const start = Offset(520, 350);
      await mouse.addPointer(location: start);
      await mouse.down(start);
      for (int i = 1; i <= 15; i++) {
        await mouse.moveTo(start + Offset(i * 12, 0));
        await tester.pump(const Duration(milliseconds: 12));
      }
      await mouse.up();
      await tester.pumpAndSettle();
      expect(desk.marks.single.type, 'Line');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pumpAndSettle();
      expect(desk.tool, 'Select');
      await mouse.down(start + const Offset(90, 0));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(desk.selected.length, 1);
      final point = desk.marks.single.points.first;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(desk.marks.single.points.first.dx, greaterThan(point.dx));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      expect(desk.tool, 'Laser');
      await mouse.moveTo(start + const Offset(30, 40));
      await tester.pump();
      expect(desk.head, isNotNull);
      expect(desk.marks.length, 1);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
