import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_hydroponics/assistant_chat.dart';
import 'package:smart_hydroponics/session.dart';

void main() {
  testWidgets(
    'restores a conversation and sends a follow-up in the same session',
    (tester) async {
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          expect(request.url.path, '/api/systems/1/ai/chat');
          return http.Response(
            jsonEncode({
              'data': {
                'sessionId': '12',
                'mode': 'mock',
                'messages': [
                  {'role': 'ASSISTANT', 'content': 'The sample is simulated.'},
                ],
              },
            }),
            200,
          );
        }
        expect(request.url.path, '/api/ai/chat');
        final payload = jsonDecode(request.body);
        expect(payload['systemId'], '1');
        expect(payload['sessionId'], '12');
        expect(payload['message'], 'What is the TDS?');
        return http.Response(
          jsonEncode({
            'data': {
              'sessionId': '12',
              'mode': 'mock',
              'reply': 'Simulated TDS: 750 ppm.',
            },
          }),
          200,
        );
      });
      final session = SessionController(
        ApiClient(client, Uri.parse('http://localhost')),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AssistantChat(session: session, id: '1'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The sample is simulated.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'What is the TDS?');
      await tester.ensureVisible(find.text('Send'));
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('What is the TDS?'), findsOneWidget);
      expect(find.text('Simulated TDS: 750 ppm.'), findsOneWidget);
    },
  );
}
