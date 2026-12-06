import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'assistant_chat.dart';
import 'greenhouse.dart';
import 'monitoring_screens.dart';
import 'session.dart';

class HydroponicsApp extends StatefulWidget {
  const HydroponicsApp({
    super.key,
    required this.session,
    this.connectLive = true,
  });
  final bool connectLive;
  final SessionController session;

  @override
  State<HydroponicsApp> createState() => _HydroponicsAppState();
}

class _HydroponicsAppState extends State<HydroponicsApp> {
  late final _router = GoRouter(
    refreshListenable: widget.session,
    redirect: (context, state) {
      final session = widget.session;
      if (session.restoring || session.restoreFailed) return null;
      final path = state.uri.path;
      final accountEntry = path == '/login' || path == '/register';
      if (session.username == null) return accountEntry ? null : '/login';
      return path == '/' || accountEntry ? '/greenhouse' : null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => _Startup(session: widget.session),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) =>
            startupOr(() => _Login(session: widget.session)),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) =>
            startupOr(() => _Register(session: widget.session)),
      ),
      GoRoute(
        path: '/account',
        builder: (context, state) =>
            startupOr(() => AccountSettings(session: widget.session)),
      ),
      GoRoute(
        path: '/greenhouse',
        builder: (context, state) =>
            startupOr(() => _Greenhouses(session: widget.session)),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => startupOr(
              () => GreenhouseDashboard(
                key: ValueKey(state.pathParameters['id']),
                session: widget.session,
                id: state.pathParameters['id']!,
                connectLive: widget.connectLive,
              ),
            ),
            routes: [
              GoRoute(
                path: 'history',
                builder: (context, state) => startupOr(
                  () => SensorHistory(
                    key: ValueKey(state.pathParameters['id']),
                    session: widget.session,
                    id: state.pathParameters['id']!,
                  ),
                ),
              ),
              GoRoute(
                path: 'actuators',
                builder: (context, state) => startupOr(
                  () => ActuatorActivity(
                    key: ValueKey(state.pathParameters['id']),
                    session: widget.session,
                    id: state.pathParameters['id']!,
                  ),
                ),
              ),
              GoRoute(
                path: 'alerts',
                builder: (context, state) => startupOr(
                  () => GreenhouseAlerts(
                    key: ValueKey(state.pathParameters['id']),
                    session: widget.session,
                    id: state.pathParameters['id']!,
                  ),
                ),
              ),
              GoRoute(
                path: 'assistant',
                builder: (context, state) => startupOr(
                  () => AssistantChat(
                    key: ValueKey(state.pathParameters['id']),
                    session: widget.session,
                    id: state.pathParameters['id']!,
                  ),
                ),
              ),
              GoRoute(
                path: 'plants',
                builder: (context, state) => startupOr(
                  () => PlantSelection(
                    key: ValueKey(state.pathParameters['id']),
                    session: widget.session,
                    id: state.pathParameters['id']!,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  Widget startupOr(Widget Function() child) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) =>
        widget.session.restoring || widget.session.restoreFailed
        ? _Startup(session: widget.session)
        : child(),
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Smart Hydroponics',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176950)),
      scaffoldBackgroundColor: const Color(0xFFF0F6F2),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    routerConfig: _router,
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.child, this.actions = const []});
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: const Color(0xFF103D31),
      foregroundColor: Colors.white,
      title: const Text('Smart Hydroponics'),
      actions: actions,
    ),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class _Startup extends StatelessWidget {
  const _Startup({required this.session});
  final SessionController session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, child) => _Page(
      child: session.restoreFailed
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not connect to the greenhouse server.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: session.restore,
                  child: const Text('Try again'),
                ),
              ],
            )
          : const Center(child: CircularProgressIndicator()),
    ),
  );
}

class _Login extends StatefulWidget {
  const _Login({required this.session});
  final SessionController session;

  @override
  State<_Login> createState() => _LoginState();
}

class _LoginState extends State<_Login> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool submitting = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (submitting) return;
    if (username.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Enter your username and password.');
      return;
    }
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      await widget.session.signIn(username.text, password.text);
    } on ApiError catch (failure) {
      if (mounted) {
        setState(
          () => error = switch (failure.status) {
            400 || 401 => 'Check your username and password.',
            429 => 'Too many attempts. Try again later.',
            _ => 'Sign in is currently unavailable.',
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not connect to the greenhouse server.');
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Page(
    child: Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Sign in',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: username,
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: password,
                autofillHints: const [AutofillHints.password],
                obscureText: true,
                onSubmitted: (_) => submit(),
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: Text(submitting ? 'Signing in…' : 'Sign in'),
              ),
              TextButton(
                onPressed: submitting ? null : () => context.go('/register'),
                child: const Text('Create account'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Register extends StatefulWidget {
  const _Register({required this.session});
  final SessionController session;

  @override
  State<_Register> createState() => _RegisterState();
}

class _RegisterState extends State<_Register> {
  final username = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();
  bool saving = false;
  bool complete = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving) return;
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{2,79}$')
        .hasMatch(username.text.trim())) {
      setState(
        () => error = 'Enter a username with 3–80 letters, numbers, dots, dashes, or underscores.',
      );
      return;
    }
    if (password.text.length < 12 || utf8.encode(password.text).length > 72) {
      setState(
        () => error = 'Use at least 12 characters and at most 72 UTF-8 bytes for your password.',
      );
      return;
    }
    if (password.text != confirmation.text) {
      setState(() => error = 'The passwords do not match.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.session.register(username.text, password.text);
      if (mounted) setState(() => complete = true);
    } on ApiError catch (failure) {
      if (mounted) {
        setState(
          () => error = switch (failure.status) {
            409 => 'That username is already in use.',
            429 => 'Too many attempts. Try again later.',
            _ => 'Could not create your account. Check the form and try again.',
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not connect to the greenhouse server.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Page(
    child: Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                complete ? 'Account created' : 'Create account',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              if (complete)
                const Text(
                  'A greenhouse administrator can grant this account access.',
                )
              else ...[
                TextField(
                  controller: username,
                  autofillHints: const [AutofillHints.newUsername],
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    helperText: 'At least 12 characters',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmation,
                  obscureText: true,
                  onSubmitted: (_) => submit(),
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                  ),
                ),
                const SizedBox(height: 12),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(saving ? 'Creating account…' : 'Create account'),
                ),
              ],
              TextButton(
                onPressed: saving ? null : () => context.go('/login'),
                child: const Text('Back to sign in'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Greenhouses extends StatefulWidget {
  const _Greenhouses({required this.session});
  final SessionController session;

  @override
  State<_Greenhouses> createState() => _GreenhousesState();
}

class _GreenhousesState extends State<_Greenhouses> {
  late Future<List<Greenhouse>> systems = widget.session.systems();
  bool signingOut = false;

  Future<void> signOut() async {
    setState(() => signingOut = true);
    try {
      await widget.session.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sign out. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Page(
    actions: [
      TextButton(
        onPressed: signingOut ? null : signOut,
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        child: const Text('Sign out'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Your greenhouse',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        FutureBuilder(
          future: systems,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Column(
                children: [
                  const Text('Could not load greenhouse access.'),
                  TextButton(
                    onPressed: () {
                      final request = widget.session.systems();
                      setState(() {
                        systems = request;
                      });
                    },
                    child: const Text('Try again'),
                  ),
                ],
              );
            }
            if (snapshot.data!.isEmpty) {
              return const Text(
                'No greenhouse has been assigned to this account.',
              );
            }
            return Column(
              children: [
                for (final system in snapshot.data!)
                  Card(
                    color: Colors.white,
                    child: ListTile(
                      onTap: () => context.go('/greenhouse/${system.id}'),
                      trailing: const Icon(Icons.chevron_right),
                      leading: const Icon(Icons.eco_outlined),
                      title: Text(system.name),
                      subtitle: Text(system.role.toLowerCase()),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
