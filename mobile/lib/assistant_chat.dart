import 'package:material_ui/material_ui.dart';

import 'greenhouse.dart';
import 'monitoring_screens.dart';
import 'session.dart';

class AssistantChat extends StatefulWidget {
  const AssistantChat({super.key, required this.session, required this.id});
  final SessionController session;
  final String id;

  @override
  State<AssistantChat> createState() => _AssistantChatState();
}

class _AssistantChatState extends State<AssistantChat> {
  final input = TextEditingController();
  final composer = GlobalKey();
  List<Json> messages = [];
  String? sessionId;
  String? mode;
  String? error;
  bool loading = true;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await widget.session.get('systems/${widget.id}/ai/chat');
      final data = response['data'] as Json;
      if (!mounted) return;
      setState(() {
        sessionId = data['sessionId'] as String?;
        mode = data['mode'] as String?;
        messages = list(data['messages']);
      });
      if (messages.isNotEmpty) scrollToComposer();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load the chat.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void scrollToComposer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = composer.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 250),
          alignment: 1,
        );
      }
    });
  }

  Future<void> send() async {
    final message = input.text.trim();
    if (sending || message.isEmpty) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final response = await widget.session.chat(widget.id, message, sessionId);
      if (!mounted) return;
      final data = response['data'] as Json;
      setState(() {
        sessionId = data['sessionId'] as String;
        mode = data['mode'] as String;
        messages = [
          ...messages,
          {'role': 'USER', 'content': message},
          {'role': 'ASSISTANT', 'content': data['reply']},
        ];
        input.clear();
      });
      scrollToComposer();
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is ApiError && failure.status == 429
              ? 'Too many requests. Try again shortly.'
              : 'The assistant could not respond. Your message is still in the input.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => GreenhousePage(
    title: 'Greenhouse assistant',
    actions: [dashboardAction(context, widget.id)],
    child: loading
        ? const Center(child: CircularProgressIndicator())
        : mode == null
        ? Column(
            children: [
              Text(error ?? 'Chat unavailable.'),
              TextButton(onPressed: load, child: const Text('Try again')),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ask about your greenhouse',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                mode == 'mock'
                    ? 'Local demo. Replies summarize the available data and suggest checks.'
                    : 'Replies use your message and authorized greenhouse observations.',
              ),
              if (messages.isEmpty) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    label: const Text('Summarize my latest readings'),
                    onPressed: sending
                        ? null
                        : () => input.text =
                              'Can you summarize my latest readings?',
                  ),
                ),
              ],
              const SizedBox(height: 16),
              for (final message in messages)
                Align(
                  alignment: message['role'] == 'USER'
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Card(
                      color: message['role'] == 'USER'
                          ? const Color(0xFFDCEFE4)
                          : Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              message['role'] == 'USER' ? 'You' : 'Assistant',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 6),
                            SelectableText(message['content'] as String),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                key: composer,
                controller: input,
                readOnly: sending,
                minLines: 2,
                maxLines: 5,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'Message'),
              ),
              if (error != null)
                Semantics(liveRegion: true, child: Text(error!)),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: sending ? null : send,
                  child: Text(sending ? 'Sending…' : 'Send'),
                ),
              ),
            ],
          ),
  );
}
