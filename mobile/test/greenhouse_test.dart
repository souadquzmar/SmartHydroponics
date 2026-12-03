import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_hydroponics/app.dart';
import 'package:smart_hydroponics/session.dart';

void main() {
  testWidgets(
    'opens greenhouse, saves plants, and shows compatibility on the dashboard',
    (tester) async {
      var selected = <String>[];
      final client = MockClient((request) async {
        final path = request.url.path;
        Object? data;
        switch (path) {
          case '/api/auth/me':
            return http.Response('{"user":{"username":"operator"}}', 200);
          case '/api/systems':
            data = [
              {'id': '1', 'name': 'Development Greenhouse', 'role': 'OWNER'},
            ];
          case '/api/systems/1/status':
            data = [
              {'deviceId': 'greenhouse-001', 'state': 'OFFLINE'},
            ];
          case '/api/systems/1/sensors/latest':
            data = {
              'tdsPpm': 750,
              'ph': 6.1,
              'deviceId': 'greenhouse-001',
              'stale': true,
              'observedAt': '2026-12-02T15:00:00.000Z',
            };
          case '/api/plants':
            data = [
              {'id': '2', 'name': 'Basil', 'description': 'Culinary herb'},
            ];
          case '/api/systems/1/alerts':
            data = [];
          case '/api/systems/1/plants':
            if (request.method == 'PUT') {
              selected = (jsonDecode(request.body)['plantIds'] as List)
                  .cast<String>();
            }
            data = {
              'plantIds': selected,
              'compatibility': {
                'status': 'unknown',
                'ranges': {},
                'warnings': [
                  if (selected.isNotEmpty)
                    {'metric': 'tdsPpm', 'kind': 'missing_validated_ranges'},
                ],
              },
            };
          default:
            return http.Response('{}', 404);
        }
        return http.Response(jsonEncode({'data': data}), 200);
      });
      final session = SessionController(
        ApiClient(client, Uri.parse('http://localhost')),
      );
      await tester.pumpWidget(
        HydroponicsApp(session: session, connectLive: false),
      );
      await session.restore();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Development Greenhouse'));
      await tester.pumpAndSettle();
      expect(find.text('750 ppm'), findsOneWidget);
      expect(
        find.text('Readings are stale. The last values are shown below.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Manage plants'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Basil'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save selection'));
      await tester.pumpAndSettle();
      expect(selected, ['2']);
      expect(find.text('Plant selection saved.'), findsOneWidget);
      expect(find.text('TDS: validated range unavailable'), findsOneWidget);
      await tester.tap(find.byTooltip('Greenhouse dashboard'));
      await tester.pumpAndSettle();
      expect(find.text('Basil'), findsOneWidget);
    },
  );
}
