// lib/widgets/rule_card.dart
import 'package:flutter/material.dart';
import '../models/rule.dart';

class RuleCard extends StatefulWidget {
  final Rule rule;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onEnabledChanged; // callback jab toggle ho

  const RuleCard({
    super.key,
    required this.rule,
    required this.onEdit,
    required this.onDelete,
    required this.onEnabledChanged,
  });

  @override
  State<RuleCard> createState() => _RuleCardState();
}

class _RuleCardState extends State<RuleCard> {
  late bool _isEnabled;

  @override
  void initState() {
    super.initState();
    _isEnabled = widget.rule.enabled;
  }

  String _getShortPath(String path) {
    if (path.length > 40) {
      return '...' + path.substring(path.length - 37);
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final extText = widget.rule.extensions.join(', ');
    final destText = _getShortPath(widget.rule.destinationPath);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Checkbox(
          value: _isEnabled,
          onChanged: (value) {
            setState(() {
              _isEnabled = value ?? false;
            });
            widget.onEnabledChanged(_isEnabled);
          },
          activeColor: Colors.green,
        ),
        title: Text(
          widget.rule.name,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            decoration: _isEnabled ? null : TextDecoration.lineThrough,
            color: _isEnabled ? Colors.black : Colors.grey,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            _chip(context, Icons.extension, extText, _isEnabled),
            const SizedBox(height: 2),
            _chip(context, Icons.folder_open, destText, _isEnabled),
            if (widget.rule.largeDestinationPath != null) ...[
              const SizedBox(height: 2),
              _chip(
                context,
                Icons.storage,
                '${widget.rule.maxSizeMB} MB → ${_getShortPath(widget.rule.largeDestinationPath!)}',
                _isEnabled,
              ),
            ],
            if (widget.rule.action != 'move') ...[
              const SizedBox(height: 2),
              _chip(
                context,
                widget.rule.action == 'copy' ? Icons.copy : Icons.delete,
                widget.rule.action == 'copy' ? 'Copy' : 'Delete',
                _isEnabled,
              ),
            ],
          ],
        ),
        isThreeLine: widget.rule.largeDestinationPath != null ||
            widget.rule.action != 'move',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit, color: Colors.orange),
              onPressed: widget.onEdit,
              tooltip: 'Edit Rule',
            ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: widget.onDelete,
              tooltip: 'Delete Rule',
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(
      BuildContext context, IconData icon, String label, bool isEnabled) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isEnabled ? Colors.grey.shade200 : Colors.grey.shade300,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 12, color: isEnabled ? Colors.grey.shade700 : Colors.grey),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isEnabled ? Colors.grey.shade800 : Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}
