import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/ui/plugin_manager.dart';

void main() {
  testWidgets('declarative plugin view renders schema and emits UI events', (tester) async {
    final events = <Map<String, dynamic>>[];
    final schema = jsonEncode(<String, dynamic>{
      'type': 'column',
      'children': <dynamic>[
        <String, dynamic>{'type': 'heading', 'text': 'Demo panel'},
        <String, dynamic>{'type': 'text', 'text': 'Hello from plugin'},
        <String, dynamic>{
          'type': 'table',
          'columns': <String>['Path'],
          'rows': <List<String>>[
            <String>['A.md'],
            <String>['B.md'],
          ],
        },
        <String, dynamic>{
          'type': 'input',
          'id': 'name',
          'label': 'Name',
          'value': 'initial',
        },
        <String, dynamic>{'type': 'toggle', 'id': 'flag', 'label': 'Flag'},
        <String, dynamic>{'type': 'button', 'id': 'go', 'text': 'Run'},
      ],
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PluginViewPanel(
            pluginId: 'demo',
            viewId: 'panel',
            schemaJson: schema,
            onEvent: (event) async => events.add(event),
          ),
        ),
      ),
    ));
    expect(find.text('Demo panel'), findsOneWidget);
    expect(find.text('Hello from plugin'), findsOneWidget);
    expect(find.text('A.md'), findsOneWidget);
    expect(find.text('B.md'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.text('Run'));
    await tester.pump();
    expect(events.any((e) => e['type'] == 'change'), isTrue);
    final click = events.firstWhere((e) => e['type'] == 'click');
    expect(click['id'], 'go');
    expect((click['values'] as Map)['name'], 'changed');
    expect((click['values'] as Map)['flag'], isTrue);
  });
}
