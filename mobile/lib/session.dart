import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiError implements Exception {
  const ApiError(this.status);
  final int status;
}

class ApiClient {
  ApiClient(this._client, this._origin);
  final http.Client _client;
  final Uri _origin;

  Uri get origin => _origin;

  Future<Map<String, dynamic>> patch(String path) => _request('PATCH', path);

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) =>
      _request('PUT', path, body);

  Future<Map<String, dynamic>> get(String path) => _request('GET', path);

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, dynamic>? body,
  ]) => _request('POST', path, body);

  Future<Map<String, dynamic>> postChat(Map<String, dynamic> body) =>
      _request('POST', 'ai/chat', body, const Duration(seconds: 20));

  Future<Map<String, dynamic>> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
    Duration deadline = const Duration(seconds: 10),
  ]) async {
    final request = http.Request(method, _origin.resolve('/api/$path'));
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await (() async {
      final stream = await _client.send(request);
      return http.Response.fromStream(stream);
    })().timeout(deadline);
    if (response.statusCode >= 400) throw ApiError(response.statusCode);
    if (response.statusCode == 204) return {};
    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}

class SessionController extends ChangeNotifier {
  SessionController(this._api);
  final ApiClient _api;
  bool restoring = true;
  bool restoreFailed = false;
  String? username;
  int plantSelectionVersion = 0;

  Future<void> restore() async {
    restoring = true;
    restoreFailed = false;
    notifyListeners();
    try {
      final result = await _api.get('auth/me');
      username = result['user']['username'] as String;
    } on ApiError catch (error) {
      if (error.status != 401) {
        restoreFailed = true;
      } else {
        username = null;
      }
    } catch (_) {
      restoreFailed = true;
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  Future<void> register(String username, String password) async {
    await _api.post('auth/register', {
      'username': username.trim(),
      'password': password,
    });
  }

  Future<void> signIn(String username, String password) async {
    final result = await _api.post('auth/login', {
      'username': username.trim(),
      'password': password,
    });
    this.username = result['user']['username'] as String;
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await _api.post('auth/logout');
    } on ApiError catch (error) {
      if (error.status != 401) rethrow;
    }
    username = null;
    notifyListeners();
  }

  Uri get apiOrigin => _api.origin;

  Future<Map<String, dynamic>> get(String path) =>
      _withSession(() => _api.get(path));

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) =>
      _withSession(() => _api.put(path, body));

  Future<Map<String, dynamic>> patch(String path) =>
      _withSession(() => _api.patch(path));

  Future<Map<String, dynamic>> chat(
    String systemId,
    String message,
    String? sessionId,
  ) => _withSession(
    () => _api.postChat({
      'systemId': systemId,
      'message': message,
      'sessionId': ?sessionId,
    }),
  );

  Future<Map<String, dynamic>> savePlants(
    String systemId,
    List<String> plantIds,
  ) async {
    final result = await put('systems/$systemId/plants', {
      'plantIds': plantIds,
    });
    plantSelectionVersion++;
    notifyListeners();
    return result;
  }

  Future<T> _withSession<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on ApiError catch (error) {
      if (error.status == 401 && username != null) {
        username = null;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<List<Greenhouse>> systems() async {
    final data = (await get('systems'))['data'] as List<dynamic>;
    return data
        .map(
          (row) => Greenhouse(
            id: row['id'] as String,
            name: row['name'] as String,
            role: row['role'] as String,
          ),
        )
        .toList();
  }
}

class Greenhouse {
  const Greenhouse({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final String role;
}
