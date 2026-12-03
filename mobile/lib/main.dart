import 'package:flutter/widgets.dart';
import 'package:http/browser_client.dart';

import 'app.dart';
import 'session.dart';

void main() {
  final client = BrowserClient()..withCredentials = true;
  const configured = String.fromEnvironment('API_BASE_URL');
  final origin = configured.isEmpty ? Uri.base.origin : configured;
  final session = SessionController(ApiClient(client, Uri.parse(origin)));
  runApp(HydroponicsApp(session: session));
  session.restore();
}
