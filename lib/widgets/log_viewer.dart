// lib/widgets/log_viewer.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class LogViewer extends StatefulWidget {
  final List<String> logs;
  final VoidCallback? onClear; // optional callback for clearing logs

  const LogViewer({
    super.key,
    required this.logs,
    this.onClear,
  });

  @override
  State<LogViewer> createState() => _LogViewerState();
}

class _LogViewerState extends State<LogViewer> {
  final ScrollController _scrollController = ScrollController();

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant LogViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.logs.length != oldWidget.logs.length) {
      _scrollToBottom();
    }
  }

  void _copyLogs() {
    final text = widget.logs.join('\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Logs copied to clipboard')),
    );
  }

  void _clearLogs() {
    if (widget.onClear != null) {
      widget.onClear!();
    } else {
      // Fallback: if no callback, just show message
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Clear not implemented. Use onClear callback.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                const Icon(Icons.terminal, color: Colors.white70, size: 18),
                const SizedBox(width: 8),
                const Text(
                  'Activity Log',
                  style: TextStyle(
                      color: Colors.white70, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy, color: Colors.white70, size: 18),
                  onPressed: _copyLogs,
                  tooltip: 'Copy',
                ),
                IconButton(
                  icon:
                      const Icon(Icons.clear, color: Colors.white70, size: 18),
                  onPressed: _clearLogs,
                  tooltip: 'Clear',
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.grey),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(8),
              itemCount: widget.logs.length,
              itemBuilder: (context, index) {
                final log = widget.logs[index];
                Color textColor;
                if (log.contains('[ERROR]')) {
                  textColor = Colors.redAccent;
                } else if (log.contains('[WARNING]')) {
                  textColor = Colors.orange;
                } else if (log.contains('[INFO]')) {
                  textColor = Colors.lightGreen;
                } else {
                  textColor = Colors.white70;
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    log,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: textColor,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
