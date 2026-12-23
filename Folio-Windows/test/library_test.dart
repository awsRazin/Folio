import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:folio/main.dart';
import 'package:folio/model.dart';

void main() {
  test('Rich export keeps styles, paragraph breaks and unicode', () async {
    final n = Note('Notes')
      ..delta = [
        {
          'insert': 'Frequency α',
          'attributes': {'bold': true},
        },
        {
          'insert': '\n',
          'attributes': {'header': 1},
        },
        {'insert': 'Demo'},
        {
          'insert': '\n',
          'attributes': {'list': 'checked'},
        },
      ];
    final text = utf8.decode(await richFile(n));
    expect(text, contains(r'\b Frequency \u945?'));
    expect(text, contains(r'\fs36'));
    expect(text, contains('[x]'));
  });
  testWidgets(
    'Create, type, favorite, duplicate, trash, recover and reopen a note',
    (tester) async {
      home = Directory.systemTemp.createTempSync('folio-notes').path;
      addTearDown(() => Directory(home).deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1220, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Untitled'),
        'Physics',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Favorite'));
      await tester.pumpAndSettle();
      Future<void> more(String name) async {
        await tester.tap(find.byTooltip('Note options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name).last);
        await tester.pumpAndSettle();
      }

      await more('Duplicate');
      expect(find.text('Physics copy'), findsWidgets);
      await more('Move to Trash');
      expect(find.text('Physics copy'), findsNothing);
      await tester.tap(find.text('All notes').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trash').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Physics copy').first);
      await tester.pumpAndSettle();
      await more('Restore');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      final data = jsonDecode(File('$home/folio.json').readAsStringSync());
      final note = data['notes'][data['selected']];
      expect(note['title'], 'Physics copy');
      expect(note['trash'], false);
      expect(note['star'], true);
      await tester.pumpWidget(const Folio());
      await tester.pumpAndSettle();
      expect(find.text('Physics copy'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
