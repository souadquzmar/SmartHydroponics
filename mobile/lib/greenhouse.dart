import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'session.dart';

typedef Json = Map<String, dynamic>;
typedef Metric = ({String key, String label, String unit, IconData icon});

const metrics = <Metric>[
  (key: 'ph', label: 'pH', unit: '', icon: Icons.science_outlined),
  (key: 'tdsPpm', label: 'TDS', unit: 'ppm', icon: Icons.bubble_chart_outlined),
  (
    key: 'waterTemperatureC',
    label: 'Water temperature',
    unit: '°C',
    icon: Icons.water_outlined,
  ),
  (
    key: 'airTemperatureC',
    label: 'Air temperature',
    unit: '°C',
    icon: Icons.thermostat_outlined,
  ),
  (
    key: 'humidityPct',
    label: 'Humidity',
    unit: '%',
    icon: Icons.water_drop_outlined,
  ),
  (key: 'waterLevelPct', label: 'Water level', unit: '%', icon: Icons.waves),
  (
    key: 'lightAdc',
    label: 'Light intensity',
    unit: 'ADC',
    icon: Icons.light_mode_outlined,
  ),
  (
    key: 'flowLpm',
    label: 'Water flow',
    unit: 'L/min',
    icon: Icons.air_outlined,
  ),
];

List<Json> list(Object? data) => (data as List).cast<Json>();
String number(num value) => value % 1 == 0
    ? value.toInt().toString()
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
String metricLabel(String key) => key == 'lightingHours'
    ? 'Lighting duration'
    : metrics
              .where((metric) => metric.key == key)
              .map((metric) => metric.label)
              .firstOrNull ??
          key;

String sampleTime(BuildContext context, Object? value) {
  final date = value is String ? DateTime.tryParse(value)?.toLocal() : null;
  if (date == null) return 'Unavailable';
  final format = MaterialLocalizations.of(context);
  return '${format.formatShortDate(date)} · ${format.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class GreenhousePage extends StatelessWidget {
  const GreenhousePage({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
  });
  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: const Color(0xFF103D31),
      foregroundColor: Colors.white,
      title: Text(title),
      leading: IconButton(
        tooltip: 'Greenhouse list',
        onPressed: () => context.go('/greenhouse'),
        icon: const Icon(Icons.home_outlined),
      ),
      actions: actions,
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class GreenhouseDashboard extends StatefulWidget {
  const GreenhouseDashboard({
    super.key,
    required this.session,
    required this.id,
    this.connectLive = true,
  });
  final SessionController session;
  final String id;
  final bool connectLive;

  @override
  State<GreenhouseDashboard> createState() => _GreenhouseDashboardState();
}

class _GreenhouseDashboardState extends State<GreenhouseDashboard> {
  late Future<List<Json>> snapshot;
  io.Socket? socket;
  Timer? pulse;
  Timer? pendingRefresh;
  bool refreshing = false;
  bool refreshAgain = false;
  late int selectionVersion;

  @override
  void initState() {
    super.initState();
    selectionVersion = widget.session.plantSelectionVersion;
    widget.session.addListener(onSessionChanged);
    snapshot = load();
    if (!widget.connectLive) return;
    pulse = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
    final connection = io.io(
      widget.session.apiOrigin.toString(),
      io.OptionBuilder()
          .setPath('/api/socket.io')
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .build(),
    );
    socket = connection;
    connection.onConnect((_) {
      connection.emitWithAck(
        'system:join',
        widget.id,
        ack: (response) {
          if (response is Map && response['ok'] == true) refresh();
        },
      );
    });
    connection.on('system:update', (data) {
      if (data is Map && data['systemId'] == widget.id) {
        pendingRefresh ??= Timer(const Duration(milliseconds: 500), () {
          pendingRefresh = null;
          refresh();
        });
      }
    });
    connection.connect();
  }

  void onSessionChanged() {
    final version = widget.session.plantSelectionVersion;
    if (version != selectionVersion) {
      selectionVersion = version;
      refresh();
    }
  }

  Future<List<Json>> load() {
    final path = 'systems/${widget.id}';
    return Future.wait([
      widget.session.get('systems'),
      widget.session.get('$path/status'),
      widget.session.get('$path/sensors/latest'),
      widget.session.get('$path/plants'),
      widget.session.get('plants'),
      widget.session.get('$path/alerts'),
    ]);
  }

  Future<void> refresh() async {
    if (!mounted) return;
    if (refreshing) {
      refreshAgain = true;
      return;
    }
    refreshing = true;
    final next = load();
    setState(() {
      snapshot = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder renders errors and offers retry.
    } finally {
      refreshing = false;
      if (refreshAgain) {
        refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(onSessionChanged);
    pulse?.cancel();
    pendingRefresh?.cancel();
    socket?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GreenhousePage(
    title: 'Greenhouse',
    actions: [
      IconButton(
        tooltip: 'Refresh readings',
        onPressed: refresh,
        icon: const Icon(Icons.refresh),
      ),
    ],
    child: FutureBuilder(
      future: snapshot,
      builder: (context, state) {
        if (state.hasError) {
          final error = state.error;
          final denied = error is ApiError && error.status == 404;
          return _Retry(
            message: denied
                ? 'This greenhouse is unavailable to your account.'
                : 'Could not load greenhouse readings.',
            retry: refresh,
          );
        }
        final data = state.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final greenhouse = list(data[0]['data'])
            .where((row) => row['id'] == widget.id)
            .firstOrNull;
        final devices = list(data[1]['data']);
        final reading = data[2]['data'] as Json?;
        final selection = data[3]['data'] as Json;
        final selected = (selection['plantIds'] as List).toSet();
        final plants = list(data[4]['data'])
            .where((p) => selected.contains(p['id']));
        final compatibility = selection['compatibility'] as Json;
        final ranges = compatibility['ranges'] as Json;
        final alerts = list(data[5]['data'])
            .where((alert) => alert['resolvedAt'] == null);
        final stale = reading?['stale'] != false;
        final device =
            devices
                .where((row) => row['deviceId'] == reading?['deviceId'])
                .firstOrNull ??
            devices.firstOrNull;
        final conditions =
            alerts.any((alert) => alert['severity'] == 'CRITICAL')
            ? 'Critical alert'
            : alerts.isNotEmpty
            ? 'Needs attention'
            : stale
            ? 'Conditions unavailable'
            : compatibility['status'] != 'compatible'
            ? 'Conditions partially assessed'
            : 'No active alerts';
        final gateway = switch (device?['state']) {
          'ONLINE' => 'Online',
          'OFFLINE' => 'Offline',
          _ => 'Unknown',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF185644),
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    greenhouse?['name'] as String? ?? 'Greenhouse',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    conditions,
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${device?['deviceId'] == 'greenhouse-001' ? 'Development simulator' : 'Gateway'} · $gateway',
                    style: const TextStyle(color: Colors.white),
                  ),
                  Text(
                    'Last sample · ${sampleTime(context, reading?['observedAt'])}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () =>
                        context.go('/greenhouse/${widget.id}/history'),
                    icon: const Icon(Icons.show_chart),
                    label: const Text('Sensor history'),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        context.go('/greenhouse/${widget.id}/actuators'),
                    icon: const Icon(Icons.power_outlined),
                    label: const Text('Actuators'),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        context.go('/greenhouse/${widget.id}/alerts'),
                    icon: const Icon(Icons.notifications_outlined),
                    label: const Text('Alerts'),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        context.go('/greenhouse/${widget.id}/assistant'),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Assistant'),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go('/account'),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Account'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 20,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Selected plants',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          plants.isEmpty
                              ? 'No plants selected'
                              : plants.map((p) => p['name']).join(', '),
                        ),
                      ],
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          context.go('/greenhouse/${widget.id}/plants'),
                      child: Text(
                        greenhouse?['role'] == 'VIEWER'
                            ? 'View plants'
                            : 'Manage plants',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Sensor readings',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (reading == null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Waiting for the first sample.'),
              )
            else if (stale)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Readings are stale. The last values are shown below.',
                ),
              ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1000
                    ? 4
                    : constraints.maxWidth >= 640
                    ? 3
                    : constraints.maxWidth >= 390
                    ? 2
                    : 1;
                final width =
                    (constraints.maxWidth - (columns - 1) * 12) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final metric in metrics)
                      SizedBox(
                        width: width,
                        child: _Reading(
                          metric: metric,
                          value: reading?[metric.key] as num?,
                          range: ranges[metric.key] as Json?,
                          observed: reading?['observedAt'],
                          stale: stale,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    ),
  );
}

class _Reading extends StatelessWidget {
  const _Reading({
    required this.metric,
    required this.value,
    required this.range,
    required this.observed,
    required this.stale,
  });
  final Metric metric;
  final num? value;
  final Json? range;
  final Object? observed;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final min = range?['min'] as num?;
    final max = range?['max'] as num?;
    final hasRange = min != null && max != null;
    final outside = hasRange && value != null && (value! < min || value! > max);
    final state = value == null
        ? 'Unavailable'
        : stale
        ? 'Stale'
        : !hasRange
        ? 'Range unavailable'
        : outside
        ? 'Outside range'
        : 'Within range';
    final color = outside && !stale
        ? const Color(0xFF9B451A)
        : const Color(0xFF265C4C);
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(metric.icon, color: color),
            const SizedBox(height: 8),
            Text(metric.label, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              value == null ? '—' : '${number(value!)} ${metric.unit}'.trim(),
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(state, style: TextStyle(color: color)),
            if (hasRange)
              Text(
                'Target ${number(min)}–${number(max)} ${metric.unit}'.trim(),
              ),
            Text(
              sampleTime(context, observed),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class PlantSelection extends StatefulWidget {
  const PlantSelection({super.key, required this.session, required this.id});
  final SessionController session;
  final String id;

  @override
  State<PlantSelection> createState() => _PlantSelectionState();
}

class _PlantSelectionState extends State<PlantSelection> {
  List<Json>? plants;
  bool editable = false;
  bool loading = true;
  bool saving = false;
  Set<String> saved = {};
  Set<String> selected = {};
  Json? report;
  String? error;
  String? notice;
  Map<String, Future<Json>> details = {};

  bool get dirty =>
      selected.length != saved.length || !selected.containsAll(saved);
  String get path => 'systems/${widget.id}/plants';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        widget.session.get('plants'),
        widget.session.get(path),
        widget.session.get('systems'),
      ]);
      if (!mounted) return;
      final role = list(results[2]['data'])
          .where((row) => row['id'] == widget.id)
          .firstOrNull?['role'];
      setState(() {
        plants = list(results[0]['data']);
        editable = role == 'OWNER' || role == 'OPERATOR';
        apply(results[1]['data'] as Json);
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = 'Could not load the plant catalog or greenhouse access.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void apply(Json data) {
    saved = (data['plantIds'] as List).cast<String>().toSet();
    selected = {...saved};
    report = data['compatibility'] as Json;
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
      notice = null;
    });
    try {
      final response = await widget.session.savePlants(
        widget.id,
        selected.toList(),
      );
      if (mounted) {
        setState(() {
          apply(response['data'] as Json);
          notice = 'Plant selection saved.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not save the selection. Try again.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => GreenhousePage(
    title: 'Plant selection',
    actions: [
      IconButton(
        tooltip: 'Greenhouse dashboard',
        onPressed: () => context.go('/greenhouse/${widget.id}'),
        icon: const Icon(Icons.dashboard_outlined),
      ),
    ],
    child: loading
        ? const Center(child: CircularProgressIndicator())
        : plants == null
        ? _Retry(message: error!, retry: load)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Plants and shared reservoir',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                editable
                    ? 'Choose the crops growing in this reservoir.'
                    : 'Your account can view this selection.',
              ),
              if (!dirty && saved.isNotEmpty && report != null)
                _Compatibility(report: report!),
              const SizedBox(height: 16),
              for (final plant in plants!)
                Card(
                  color: Colors.white,
                  child: Column(
                    children: [
                      CheckboxListTile(
                        secondary: plant['imageUrl'] is String
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  plant['imageUrl'] as String,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  webHtmlElementStrategy:
                                      WebHtmlElementStrategy.fallback,
                                  errorBuilder: (context, error, stack) =>
                                      const Icon(Icons.eco_outlined),
                                ),
                              )
                            : const Icon(Icons.eco_outlined),
                        value: selected.contains(plant['id']),
                        onChanged: !editable || saving
                            ? null
                            : (checked) => setState(() {
                                notice = null;
                                if (checked == true) {
                                  selected.add(plant['id'] as String);
                                } else {
                                  selected.remove(plant['id']);
                                }
                              }),
                        title: Text(plant['name'] as String),
                        subtitle: Text(plant['description'] as String? ?? ''),
                      ),
                      ExpansionTile(
                        title: const Text('Growing requirements'),
                        onExpansionChanged: (open) {
                          if (open) {
                            final id = plant['id'] as String;
                            if (!details.containsKey(id)) {
                              final request = widget.session.get('plants/$id');
                              setState(() {
                                details[id] = request;
                              });
                            }
                          }
                        },
                        children: [
                          if (details.containsKey(plant['id']))
                            FutureBuilder(
                              future: details[plant['id']],
                              builder: (context, state) {
                                if (state.hasError) {
                                  return const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text('Requirements unavailable.'),
                                  );
                                }
                                if (!state.hasData) {
                                  return const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: CircularProgressIndicator(),
                                  );
                                }
                                final requirements = list(
                                  state.data!['data']['requirements'],
                                );
                                if (requirements.isEmpty) {
                                  return const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text(
                                      'No validated requirements are available.',
                                    ),
                                  );
                                }
                                return Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (final requirement
                                          in requirements) ...[
                                        for (final entry
                                            in (requirement['ranges'] as Json)
                                                .entries)
                                          if (entry.value != null)
                                            Text(
                                              '${metricLabel(entry.key)} · ${entry.value['min']}–${entry.value['max']}',
                                            ),
                                        if (requirement['growthDays']
                                            case final Json growth)
                                          Text(
                                            'Growing duration · ${growth['min']}–${growth['max']} days',
                                          ),
                                        if (requirement['ranges']['tdsPpm'] ==
                                            null)
                                          const Text('TDS target unavailable'),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              if (error != null || notice != null)
                Semantics(liveRegion: true, child: Text(error ?? notice!)),
              if (editable)
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: dirty && !saving ? save : null,
                    child: Text(saving ? 'Saving…' : 'Save selection'),
                  ),
                ),
            ],
          ),
  );
}

class _Compatibility extends StatelessWidget {
  const _Compatibility({required this.report});
  final Json report;

  @override
  Widget build(BuildContext context) {
    final warnings = list(report['warnings']);
    final status = switch (report['status']) {
      'incompatible' => 'Selected plants have conflicting requirements.',
      'compatible' => 'Selected plants share compatible ranges.',
      _ => 'Some shared requirements are unverified.',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(status, style: Theme.of(context).textTheme.titleMedium),
            for (final warning in warnings)
              Text(
                '${metricLabel(warning['metric'] as String)}: ${warning['kind'] == 'no_overlap' ? 'ranges do not overlap' : 'validated range unavailable'}',
              ),
          ],
        ),
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(message),
      TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  );
}
