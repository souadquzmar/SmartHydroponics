import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'greenhouse.dart';
import 'session.dart';

class SensorHistory extends StatefulWidget {
  const SensorHistory({super.key, required this.session, required this.id});
  final SessionController session;
  final String id;

  @override
  State<SensorHistory> createState() => _SensorHistoryState();
}

class _SensorHistoryState extends State<SensorHistory> {
  final rows = <Json>[];
  Metric metric = metrics[1];
  String range = '24h';
  String? cursor;
  bool loading = false;
  bool failed = false;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    load(reset: true);
  }

  Future<void> load({required bool reset}) async {
    if (!reset && (loading || cursor == null)) return;
    final request = ++generation;
    setState(() {
      if (reset) {
        rows.clear();
        cursor = null;
      }
      loading = true;
      failed = false;
    });
    final query = Uri(
      queryParameters: {
        'range': range,
        'limit': '100',
        if (!reset) 'before': cursor!,
      },
    ).query;
    try {
      final result = await widget.session.get(
        'systems/${widget.id}/sensors/history?$query',
      );
      if (!mounted || request != generation) return;
      setState(() {
        rows.addAll(list(result['data']));
        cursor = result['nextCursor'] as String?;
      });
    } catch (_) {
      if (mounted && request == generation) setState(() => failed = true);
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GreenhousePage(
      title: 'Sensor history',
      actions: [dashboardAction(context, widget.id)],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 240,
                child: DropdownButtonFormField<Metric>(
                  isExpanded: true,
                  initialValue: metric,
                  decoration: const InputDecoration(labelText: 'Sensor'),
                  items: [
                    for (final item in metrics)
                      DropdownMenuItem(
                        value: item,
                        child: Text(
                          item.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => metric = value);
                  },
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: range,
                  decoration: const InputDecoration(labelText: 'Time range'),
                  items: const [
                    DropdownMenuItem(
                      value: '1h',
                      child: Text('Last hour', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: '24h',
                      child: Text(
                        'Last 24 hours',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: '7d',
                      child: Text(
                        'Last 7 days',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: '30d',
                      child: Text(
                        'Last 30 days',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null || value == range) return;
                    range = value;
                    load(reset: true);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (failed)
            _Retry(
              message: 'Could not load sensor history.',
              retry: () => load(reset: rows.isEmpty),
            ),
          if (rows.isNotEmpty) ...[
            _HistoryChart(rows: rows, metric: metric),
            const SizedBox(height: 16),
            Text('Samples', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final row in rows)
              Card(
                color: Colors.white,
                child: ListTile(
                  title: Text(
                    formatValue(row[metric.key] as num?, metric.unit),
                  ),
                  subtitle: Text(originName(row['deviceId'])),
                  trailing: Text(sampleTime(context, row['observedAt'])),
                ),
              ),
          ] else if (!loading && !failed)
            const Text('No samples in this time range.'),
          if (loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            ),
          if (cursor != null && !loading && !failed)
            OutlinedButton(
              onPressed: () => load(reset: false),
              child: const Text('Load more samples'),
            ),
        ],
      ),
    );
  }
}

String formatValue(num? value, String unit) =>
    value == null ? 'Unavailable' : '${number(value)} $unit'.trim();

String originName(Object? device) => device == 'greenhouse-001'
    ? 'Development simulator'
    : (device as String? ?? 'Unknown device');

String displayName(Object? value) {
  final words = (value as String? ?? '')
      .split(RegExp(r'[_-]+'))
      .where((word) => word.isNotEmpty);
  return words.isEmpty
      ? 'Unknown'
      : words
            .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
            .join(' ');
}

IconButton dashboardAction(BuildContext context, String id) => IconButton(
  tooltip: 'Greenhouse dashboard',
  onPressed: () => context.go('/greenhouse/$id'),
  icon: const Icon(Icons.dashboard_outlined),
);

typedef ChartSample = ({int time, double? value});

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({required this.rows, required this.metric});
  final List<Json> rows;
  final Metric metric;

  @override
  Widget build(BuildContext context) {
    final samples = <ChartSample>[];
    for (final row in rows) {
      final date = DateTime.tryParse(row['observedAt'] as String? ?? '');
      if (date == null) continue;
      samples.add((
        time: date.millisecondsSinceEpoch,
        value: (row[metric.key] as num?)?.toDouble(),
      ));
    }
    samples.sort((a, b) => a.time.compareTo(b.time));
    final measured = samples
        .map((sample) => sample.value)
        .whereType<double>()
        .toList();
    if (measured.isEmpty) {
      return Text('No ${metric.label} values in these samples.');
    }
    final min = measured.reduce(math.min);
    final max = measured.reduce(math.max);
    final color = Theme.of(context).colorScheme.primary;
    final start = DateTime.fromMillisecondsSinceEpoch(samples.first.time)
        .toIso8601String();
    final end = DateTime.fromMillisecondsSinceEpoch(samples.last.time)
        .toIso8601String();
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(metric.label, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Min ${formatValue(min, metric.unit)} · Max ${formatValue(max, metric.unit)}',
            ),
            const SizedBox(height: 12),
            Semantics(
              image: true,
              label:
                  '${metric.label} chart, ${measured.length} measured samples',
              child: CustomPaint(
                painter: _Plot(samples, color, min, max),
                size: const Size(double.infinity, 144),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(sampleTime(context, start)),
                Text(sampleTime(context, end)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Plot extends CustomPainter {
  const _Plot(this.samples, this.color, this.min, this.max);
  final List<ChartSample> samples;
  final Color color;
  final double min;
  final double max;

  @override
  void paint(Canvas canvas, Size size) {
    const padding = 5.0;
    final width = size.width - padding * 2;
    final height = size.height - padding * 2;
    if (width <= 0 || height <= 0) return;
    final grid = Paint()..color = const Color(0xFFE2EBE6);
    for (var i = 0; i <= 4; i++) {
      final y = padding + height * i / 4;
      canvas.drawLine(
        Offset(padding, y),
        Offset(size.width - padding, y),
        grid,
      );
    }
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    Offset? previous;
    final elapsed = samples.last.time - samples.first.time;
    for (final sample in samples) {
      final value = sample.value;
      if (value == null) {
        previous = null;
        continue;
      }
      final x = elapsed == 0
          ? width / 2
          : width * (sample.time - samples.first.time) / elapsed;
      final y = max == min ? height / 2 : height * (max - value) / (max - min);
      final point = Offset(x + padding, y + padding);
      if (previous != null) canvas.drawLine(previous, point, line);
      canvas.drawCircle(point, 3, line);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_Plot oldDelegate) =>
      oldDelegate.samples != samples || oldDelegate.color != color;
}

class ActuatorActivity extends StatefulWidget {
  const ActuatorActivity({super.key, required this.session, required this.id});
  final SessionController session;
  final String id;

  @override
  State<ActuatorActivity> createState() => _ActuatorActivityState();
}

class _ActuatorActivityState extends State<ActuatorActivity> {
  late Future<List<Json>> data = load();

  Future<List<Json>> load() => Future.wait([
    widget.session.get('systems/${widget.id}/actuators'),
    widget.session.get('systems/${widget.id}/actuators/history'),
  ]);

  void refresh() {
    final next = load();
    setState(() {
      data = next;
    });
  }

  @override
  Widget build(BuildContext context) => GreenhousePage(
    title: 'Actuators',
    actions: [
      IconButton(
        tooltip: 'Refresh actuator activity',
        onPressed: refresh,
        icon: const Icon(Icons.refresh),
      ),
      dashboardAction(context, widget.id),
    ],
    child: FutureBuilder(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _Retry(
            message: 'Could not load actuator activity.',
            retry: refresh,
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final actuators = list(snapshot.data![0]['data']);
        final history = list(snapshot.data![1]['data']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Heading('Reported states'),
            if (actuators.isEmpty)
              const Text('No actuator states have been reported.'),
            for (final actuator in actuators)
              _Details(
                icon: Icons.power_outlined,
                title: displayName(actuator['actuatorKey']),
                lines: [
                  originName(actuator['deviceId']),
                  'State · ${actuator['state'] ?? 'UNKNOWN'}',
                  'Mode · ${actuator['mode'] ?? 'Unknown'}',
                  if (actuator['fault'] != null) 'Fault · ${actuator['fault']}',
                  'Last activation · ${sampleTime(context, actuator['lastActivationAt'])}',
                  if (actuator['lastActivationReason'] != null)
                    'Reason · ${actuator['lastActivationReason']}',
                ],
              ),
            const SizedBox(height: 20),
            _Heading('Recent activity'),
            if (history.isEmpty)
              const Text('No actuator activity has been reported.'),
            for (final event in history)
              _Details(
                icon: Icons.history,
                title:
                    '${displayName(event['actuatorKey'])} · ${event['state']}',
                lines: [
                  '${originName(event['deviceId'])} · ${sampleTime(context, event['observedAt'])}',
                  if (event['reason'] != null) 'Reason · ${event['reason']}',
                  if (event['fault'] != null) 'Fault · ${event['fault']}',
                ],
              ),
          ],
        );
      },
    ),
  );
}

class GreenhouseAlerts extends StatefulWidget {
  const GreenhouseAlerts({super.key, required this.session, required this.id});
  final SessionController session;
  final String id;

  @override
  State<GreenhouseAlerts> createState() => _GreenhouseAlertsState();
}

class _GreenhouseAlertsState extends State<GreenhouseAlerts> {
  late Future<List<Json>> data = load();
  Set<String> pending = {};
  bool activeOnly = true;

  Future<List<Json>> load() => Future.wait([
    widget.session.get('systems/${widget.id}/alerts'),
    widget.session.get('systems'),
  ]);

  void refresh() {
    final next = load();
    setState(() {
      data = next;
    });
  }

  Future<void> acknowledge(String id) async {
    setState(() {
      pending.add(id);
    });
    try {
      await widget.session.patch('alerts/$id/acknowledge');
      if (mounted) refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not acknowledge the alert. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          pending.remove(id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => GreenhousePage(
    title: 'Alerts',
    actions: [
      IconButton(
        tooltip: 'Refresh alerts',
        onPressed: refresh,
        icon: const Icon(Icons.refresh),
      ),
      dashboardAction(context, widget.id),
    ],
    child: FutureBuilder(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _Retry(message: 'Could not load alerts.', retry: refresh);
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final role = list(snapshot.data![1]['data'])
            .where((item) => item['id'] == widget.id)
            .firstOrNull?['role'];
        final canAcknowledge = role == 'OWNER' || role == 'OPERATOR';
        final alerts = list(snapshot.data![0]['data'])
            .where((alert) => !activeOnly || alert['resolvedAt'] == null)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Active')),
                  ButtonSegment(value: false, label: Text('All alerts')),
                ],
                selected: {activeOnly},
                onSelectionChanged: (value) =>
                    setState(() => activeOnly = value.single),
              ),
            ),
            const SizedBox(height: 12),
            if (alerts.isEmpty)
              Text(
                activeOnly
                    ? 'No active alerts.'
                    : 'No alerts have been recorded.',
              ),
            for (final alert in alerts)
              _Details(
                icon: alert['severity'] == 'CRITICAL'
                    ? Icons.error_outline
                    : Icons.warning_amber,
                title: displayName(alert['type']),
                lines: [
                  '${displayName(alert['severity'])} · ${originName(alert['subject'])}',
                  if (alert['description'] != null)
                    alert['description'] as String,
                  if (alert['suggestedAction'] != null)
                    alert['suggestedAction'] as String,
                  'Opened · ${sampleTime(context, alert['openedAt'])}',
                  if (alert['resolvedAt'] != null)
                    'Resolved · ${sampleTime(context, alert['resolvedAt'])}',
                  if (alert['acknowledgedAt'] != null)
                    'Acknowledged · ${sampleTime(context, alert['acknowledgedAt'])}',
                ],
                action: canAcknowledge && alert['acknowledgedAt'] == null
                    ? OutlinedButton(
                        onPressed: pending.contains(alert['id'])
                            ? null
                            : () => acknowledge(alert['id'] as String),
                        child: const Text('Acknowledge'),
                      )
                    : null,
              ),
          ],
        );
      },
    ),
  );
}

class AccountSettings extends StatefulWidget {
  const AccountSettings({super.key, required this.session});
  final SessionController session;

  @override
  State<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<AccountSettings> {
  late final Future<List<Greenhouse>> systems = widget.session.systems();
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
  Widget build(BuildContext context) => GreenhousePage(
    title: 'Account settings',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading('Account'),
        _Details(
          icon: Icons.person_outline,
          title: widget.session.username ?? 'Signed out',
          lines: const [],
        ),
        const SizedBox(height: 20),
        _Heading('Greenhouse access'),
        FutureBuilder(
          future: systems,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('Could not load greenhouse access.');
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.data!.isEmpty) {
              return const Text(
                'No greenhouse has been assigned to this account.',
              );
            }
            return Column(
              children: [
                for (final item in snapshot.data!)
                  _Details(
                    icon: Icons.eco_outlined,
                    title: item.name,
                    lines: [displayName(item.role.toLowerCase())],
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: signingOut ? null : signOut,
            child: Text(signingOut ? 'Signing out…' : 'Sign out'),
          ),
        ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
}

class _Details extends StatelessWidget {
  const _Details({
    required this.icon,
    required this.title,
    required this.lines,
    this.action,
  });
  final IconData icon;
  final String title;
  final List<String> lines;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(line),
                  ),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: action!,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(message),
      TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  );
}
