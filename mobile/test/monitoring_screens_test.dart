import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_hydroponics/app.dart';
import 'package:smart_hydroponics/session.dart';

http.Response response(Object? data) =>
    http.Response(jsonEncode({'data': data}), 200);

void main() {
  testWidgets(
    'browses history pages, reads actuator activity, acknowledges alerts and opens settings',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const observed = '2026-12-02T12:00:00.000Z';
      var acknowledged = false;
      var signedOut = false;
      final client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/me':
            return http.Response('{"user":{"username":"owner"}}', 200);
          case '/api/auth/logout':
            signedOut = true;
            return http.Response('', 204);
          case '/api/systems':
            return response([
              {'id': '1', 'name': 'Development Greenhouse', 'role': 'OWNER'},
            ]);
          case '/api/plants':
          case '/api/systems/1/status':
            return response([]);
          case '/api/systems/1/sensors/latest':
            return response({
              'tdsPpm': 750,
              'stale': false,
              'observedAt': observed,
            });
          case '/api/systems/1/plants':
            return response({
              'plantIds': [],
              'compatibility': {
                'status': 'unknown',
                'ranges': {},
                'warnings': [],
              },
            });
          case '/api/systems/1/sensors/history':
            final query = request.url.queryParameters;
            expect(query['range'], anyOf('24h', '1h'));
            final second = query['before'] == '2';
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'id': second ? '1' : '2',
                    'tdsPpm': second ? 700 : 750,
                    'observedAt': observed,
                    'deviceId': 'greenhouse-001',
                  },
                ],
                'nextCursor': second ? null : '2',
              }),
              200,
            );
          case '/api/systems/1/actuators':
            return response([
              {
                'actuatorKey': 'circulation_pump',
                'state': 'OFF',
                'mode': 'AUTO',
                'lastActivationReason': 'Simulated transition',
              },
            ]);
          case '/api/systems/1/actuators/history':
            return response([
              {
                'actuatorKey': 'circulation_pump',
                'state': 'ON',
                'observedAt': observed,
              },
            ]);
          case '/api/systems/1/alerts':
            return response([
              {
                'id': '5',
                'type': 'low_water',
                'severity': 'WARNING',
                'description': 'Water is low.',
                'openedAt': observed,
                'acknowledgedAt': acknowledged ? observed : null,
              },
            ]);
          case '/api/alerts/5/acknowledge':
            expect(request.method, 'PATCH');
            acknowledged = true;
            return response({'id': '5'});
          default:
            return http.Response('{}', 404);
        }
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

      await tester.tap(find.text('Sensor history'));
      await tester.pumpAndSettle();
      expect(find.text('Min 750 ppm · Max 750 ppm'), findsOneWidget);
      await tester.ensureVisible(find.text('Load more samples'));
      await tester.tap(find.text('Load more samples'));
      await tester.pumpAndSettle();
      expect(find.text('Min 700 ppm · Max 750 ppm'), findsOneWidget);
      await tester.ensureVisible(find.text('Last 24 hours'));
      await tester.tap(find.text('Last 24 hours'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last hour').last);
      await tester.pumpAndSettle();
      expect(find.text('Min 750 ppm · Max 750 ppm'), findsOneWidget);

      await tester.tap(find.byTooltip('Greenhouse dashboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Actuators'));
      await tester.pumpAndSettle();
      expect(find.text('Circulation Pump'), findsOneWidget);
      expect(find.text('Reason · Simulated transition'), findsOneWidget);
      expect(find.text('Circulation Pump · ON'), findsOneWidget);

      await tester.tap(find.byTooltip('Greenhouse dashboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alerts'));
      await tester.pumpAndSettle();
      expect(find.text('Water is low.'), findsOneWidget);
      await tester.tap(find.text('Acknowledge'));
      await tester.pumpAndSettle();
      expect(acknowledged, isTrue);
      expect(find.text('Acknowledge'), findsNothing);
      expect(find.textContaining('Acknowledged ·'), findsOneWidget);

      await tester.tap(find.byTooltip('Greenhouse dashboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Account settings'), findsOneWidget);
      expect(find.text('owner'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(signedOut, isTrue);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    },
  );

  testWidgets('registers an account and returns to sign-in', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/me') return http.Response('{}', 401);
      expect(request.url.path, '/api/auth/register');
      final body = jsonDecode(request.body);
      expect(body['username'], 'new-grower');
      expect(body['password'], 'test-new-password');
      return http.Response('{}', 201);
    });
    final session = SessionController(
      ApiClient(client, Uri.parse('http://localhost')),
    );
    await tester.pumpWidget(
      HydroponicsApp(session: session, connectLive: false),
    );
    await session.restore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'new-grower');
    await tester.enterText(find.byType(TextField).at(1), 'test-new-password');
    await tester.enterText(find.byType(TextField).at(2), 'different-password');
    final submit = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('The passwords do not match.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), 'test-new-password');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Account created'), findsOneWidget);
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });
}
