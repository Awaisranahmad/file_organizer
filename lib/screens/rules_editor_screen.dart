// lib/screens/rules_editor_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_selector/file_selector.dart';
import '../models/rule.dart';
import '../services/rule_service.dart';

class RulesEditorScreen extends StatefulWidget {
  final Rule? existingRule;
  final int? existingIndex;

  const RulesEditorScreen({
    super.key,
    this.existingRule,
    this.existingIndex,
  });

  @override
  State<RulesEditorScreen> createState() => _RulesEditorScreenState();
}

class _RulesEditorScreenState extends State<RulesEditorScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _extensionsCtrl;
  late final TextEditingController _maxSizeCtrl;
  String _destinationPath = '';
  String? _largeDestinationPath;
  String _selectedAction = 'move';
  bool _hasLargeDestination = false;

  bool get _isEditing => widget.existingRule != null;

  @override
  void initState() {
    super.initState();
    final r = widget.existingRule;
    _nameCtrl = TextEditingController(text: r?.name ?? '');
    _extensionsCtrl =
        TextEditingController(text: r?.extensions.join(', ') ?? '');
    _maxSizeCtrl =
        TextEditingController(text: r?.maxSizeMB.toString() ?? '10.0');
    _destinationPath = r?.destinationPath ?? '';
    _largeDestinationPath = r?.largeDestinationPath;
    _selectedAction = r?.action ?? 'move';
    _hasLargeDestination = r?.largeDestinationPath != null;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _extensionsCtrl.dispose();
    _maxSizeCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDestinationFolder() async {
    final String? selected = await getDirectoryPath();
    if (selected != null) {
      setState(() => _destinationPath = selected);
    }
  }

  Future<void> _selectLargeDestinationFolder() async {
    final String? selected = await getDirectoryPath();
    if (selected != null) {
      setState(() => _largeDestinationPath = selected);
    }
  }

  List<String> _parseExtensions(String raw) {
    return raw
        .split(',')
        .map((e) {
          var trimmed = e.trim().toLowerCase();
          if (trimmed.isNotEmpty && !trimmed.startsWith('.')) {
            trimmed = '.$trimmed';
          }
          return trimmed;
        })
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_destinationPath.isEmpty) {
      _showSnackBar('Please select a destination folder');
      return;
    }

    final rule = Rule(
      id: widget.existingRule?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameCtrl.text.trim(),
      extensions: _parseExtensions(_extensionsCtrl.text),
      maxSizeMB: double.tryParse(_maxSizeCtrl.text.trim()) ?? 10.0,
      destinationPath: _destinationPath,
      largeDestinationPath: _hasLargeDestination ? _largeDestinationPath : null,
      action: _selectedAction,
    );

    final service = context.read<RuleService>();
    if (_isEditing) {
      await service.updateRule(widget.existingIndex!, rule);
    } else {
      await service.addRule(rule);
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _showSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Rule' : 'New Rule'),
        actions: [
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('Save'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Basic Info'),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Rule Name *',
                    hintText: 'e.g. Images, Documents',
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Name required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _extensionsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'File Extensions *',
                    hintText: '.jpg, .png, .gif',
                    helperText:
                        'Comma-separated. Leading dot is added automatically.',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'At least one extension'
                      : null,
                ),
                const SizedBox(height: 32),
                _sectionHeader('Action'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedAction,
                  decoration: const InputDecoration(
                    labelText: 'Action *',
                    prefixIcon: Icon(Icons.play_arrow_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'move',
                        child: Text('Move (cut) – removes original')),
                    DropdownMenuItem(
                        value: 'copy', child: Text('Copy – keeps original')),
                    DropdownMenuItem(
                        value: 'delete',
                        child: Text('Delete permanently – cannot undo')),
                  ],
                  onChanged: (value) =>
                      setState(() => _selectedAction = value!),
                ),
                const SizedBox(height: 32),
                _sectionHeader('Destination'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Destination Folder *',
                          hintText: 'Select a folder',
                          suffixIcon: Icon(Icons.folder_open),
                        ),
                        controller:
                            TextEditingController(text: _destinationPath),
                        onTap: _selectDestinationFolder,
                        validator: (_) => _destinationPath.isEmpty
                            ? 'Select destination'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _selectDestinationFolder,
                      icon: const Icon(Icons.browse_gallery),
                      label: const Text('Browse'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _maxSizeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Max Size (MB)',
                    helperText:
                        'Files larger than this go to large destination (if set).',
                  ),
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('Route large files to separate folder'),
                  subtitle: const Text(
                      'Files exceeding max size go to a different destination.'),
                  value: _hasLargeDestination,
                  onChanged: (v) => setState(() => _hasLargeDestination = v),
                  contentPadding: EdgeInsets.zero,
                ),
                if (_hasLargeDestination) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          readOnly: true,
                          decoration: const InputDecoration(
                            labelText: 'Large Files Destination Folder',
                            suffixIcon: Icon(Icons.folder_special),
                          ),
                          controller: TextEditingController(
                              text: _largeDestinationPath ?? ''),
                          onTap: _selectLargeDestinationFolder,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: _selectLargeDestinationFolder,
                        icon: const Icon(Icons.browse_gallery),
                        label: const Text('Browse'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 40),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _save,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(_isEditing ? 'Update Rule' : 'Add Rule'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String text) {
    return Text(text,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 0.5));
  }
}
