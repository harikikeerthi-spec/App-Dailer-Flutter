import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_client.dart';
import 'theme.dart';

class _AiMessage {
  final String role; // 'user' | 'assistant'
  final String content;
  final bool isError;

  _AiMessage({required this.role, required this.content, this.isError = false});
}

class AiAssistantTab extends StatefulWidget {
  final DialerApiClient api;
  final String companyLabel;
  final String? activeContactName;

  const AiAssistantTab({
    super.key,
    required this.api,
    required this.companyLabel,
    this.activeContactName,
  });

  @override
  State<AiAssistantTab> createState() => _AiAssistantTabState();
}

class _AiAssistantTabState extends State<AiAssistantTab> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_AiMessage> _messages = [];
  bool _sending = false;

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendPrompt(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _sending) return;
    _inputCtrl.clear();

    final history = _messages
        .where((m) => !m.isError)
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    setState(() {
      _messages.add(_AiMessage(role: 'user', content: trimmed));
      _sending = true;
    });
    _scrollToBottom();

    try {
      final res = await widget.api.aiChat(message: trimmed, history: history);
      final reply = res['reply']?.toString().trim() ?? 'No response received.';
      if (!mounted) return;
      setState(() => _messages.add(_AiMessage(role: 'assistant', content: reply)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(_AiMessage(role: 'assistant', content: e.toString(), isError: true)));
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  Future<void> _runCallScript({String language = 'English'}) async {
    if (_sending) return;
    final label = 'Generate a $language call script';
    setState(() {
      _messages.add(_AiMessage(role: 'user', content: label));
      _sending = true;
    });
    _scrollToBottom();

    try {
      final res = await widget.api.aiCallScript(
        contactName: widget.activeContactName,
        language: language,
      );
      final script = res['script']?.toString().trim() ?? 'No script returned.';
      if (!mounted) return;
      setState(() => _messages.add(_AiMessage(role: 'assistant', content: script)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(_AiMessage(role: 'assistant', content: e.toString(), isError: true)));
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  Future<void> _runHistoryInsights() async {
    if (_sending) return;
    setState(() {
      _messages.add(_AiMessage(role: 'user', content: 'Analyze my call history'));
      _sending = true;
    });
    _scrollToBottom();

    try {
      final res = await widget.api.aiHistoryInsights();
      final total = res['totalCalls'] ?? 0;
      final answered = res['answered'] ?? 0;
      final insights = res['insights']?.toString().trim() ?? '';
      if (!mounted) return;
      setState(() => _messages.add(_AiMessage(
            role: 'assistant',
            content: 'Calls: $total  •  Answered: $answered\n\n$insights',
          )));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(_AiMessage(role: 'assistant', content: e.toString(), isError: true)));
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied to clipboard'), duration: Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        // Quick action chips
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: scheme.outline, width: 1)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: Icon(Icons.description_outlined, size: 16, color: scheme.primary),
                  label: const Text('Call Script'),
                  onPressed: _sending ? null : () => _runCallScript(language: 'English'),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: Icon(Icons.translate_rounded, size: 16, color: scheme.primary),
                  label: const Text('Hinglish'),
                  onPressed: _sending ? null : () => _runCallScript(language: 'Hinglish'),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: Icon(Icons.insights_rounded, size: 16, color: scheme.primary),
                  label: const Text('History Insights'),
                  onPressed: _sending ? null : _runHistoryInsights,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: Icon(Icons.chat_outlined, size: 16, color: scheme.primary),
                  label: const Text('Follow-Up Msg'),
                  onPressed: _sending
                      ? null
                      : () => _sendPrompt(
                            'Write a short, polite WhatsApp follow-up message after an unanswered call from ${widget.companyLabel}.',
                          ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: Icon(Icons.shield_outlined, size: 16, color: scheme.primary),
                  label: const Text('Busy Reply'),
                  onPressed: _sending
                      ? null
                      : () => _sendPrompt(
                            'Give me a polite 2-line reply when a customer says they are busy right now.',
                          ),
                ),
                if (_messages.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Clear chat',
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    onPressed: _sending ? null : () => setState(() => _messages.clear()),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Messages area
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.auto_awesome_rounded, size: 28, color: scheme.primary),
                        ),
                        const SizedBox(height: 14),
                        Text('AI Calling Assistant', style: textTheme.titleMedium?.copyWith(fontSize: 16.5)),
                        const SizedBox(height: 6),
                        Text(
                          'Tap a quick action above or ask for call scripts, objection replies, follow-up messages, or call insights.',
                          textAlign: TextAlign.center,
                          style: textTheme.bodySmall?.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length + (_sending ? 1 : 0),
                  itemBuilder: (context, idx) {
                    if (idx == _messages.length) {
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: scheme.outline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
                              ),
                              const SizedBox(width: 10),
                              Text('Thinking...', style: textTheme.bodySmall),
                            ],
                          ),
                        ),
                      );
                    }

                    final msg = _messages[idx];
                    final isUser = msg.role == 'user';
                    return Align(
                      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
                        decoration: BoxDecoration(
                          color: isUser
                              ? scheme.primary
                              : (msg.isError
                                  ? AppColors.danger.withValues(alpha: 0.12)
                                  : scheme.surface),
                          borderRadius: BorderRadius.circular(16),
                          border: isUser
                              ? null
                              : Border.all(
                                  color: msg.isError
                                      ? AppColors.danger.withValues(alpha: 0.4)
                                      : scheme.outline,
                                ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              msg.content,
                              style: textTheme.bodyMedium?.copyWith(
                                fontSize: 13.5,
                                color: isUser
                                    ? Colors.white
                                    : (msg.isError ? AppColors.danger : scheme.onSurface),
                              ),
                            ),
                            if (!isUser && !msg.isError) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => _copy(msg.content),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.copy_rounded, size: 13, color: scheme.onSurfaceVariant),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Copy',
                                          style: textTheme.bodySmall?.copyWith(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),

        // Input bar
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(top: BorderSide(color: scheme.outline, width: 1)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _sendPrompt,
                  decoration: const InputDecoration(
                    hintText: 'Ask AI for scripts, replies, or notes...',
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _sendPrompt(_inputCtrl.text),
                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 44),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
