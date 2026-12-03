import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_hydroponics/app.dart';
import 'package:smart_hydroponics/session.dart';

void main() {
  testWidgets('restores sign-out, signs in, loads assignments, and signs out', (
    tester,
  ) async {
    var signedIn = false;
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/api/auth/me':
          return http.Response('{}', 401);
        case '/api/auth/login':
          final credentials = jsonDecode(request.body);
          expect(credentials['username'], 'operator');
          expect(credentials['password'], 'test-password');
          signedIn = true;
          return http.Response('{"user":{"username":"operator"}}', 200);
        case '/api/systems':
          expect(signedIn, isTrue);
          return http.Response(
            '{"data":[{"id":"1","name":"Development Greenhouse","role":"OWNER"}]}',
            200,
          );
        case '/api/auth/logout':
          signedIn = false;
          return http.Response('', 204);
        default:
          return http.Response('{}', 404);
      }
    });
    final session = SessionController(
      ApiClient(client, Uri.parse('http://localhost')),
    );
    await tester.pumpWidget(HydroponicsApp(session: session));
    await session.restore();
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).at(0), 'operator');
    await tester.enterText(find.byType(TextField).at(1), 'test-password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Development Greenhouse'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsNWidgets(2));
    expect(signedIn, isFalse);
  });

  test('restores an existing cookie session through auth/me', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/auth/me');
      return http.Response('{"user":{"username":"operator"}}', 200);
    });
    final session = SessionController(
      ApiClient(client, Uri.parse('http://localhost')),
    );
    await session.restore();
    expect(session.username, 'operator');
    expect(session.restoring, isFalse);
  });
}
