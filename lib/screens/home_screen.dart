// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_selector/file_selector.dart';
import '../services/python_service.dart';
import '../services/rule_service.dart';
import '../widgets/log_viewer.dart';
import '../widgets/rule_card.dart';
import 'rules_editor_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _watchedFolder = '';
  bool _isWatching = false;
  final List<String> _logs = [];

  @override
  void initState() {
    super.initState();
    _loadLastFolder();
    _listenToLogs();
  }

  void _listenToLogs() {
    final service = context.read<PythonService>();
    service.logStream.listen((log) {
      setState(() {
        _logs.add(log);
        if (_logs.length > 500) _logs.removeAt(0);
      });
    });
  }

  Future<void> _loadLastFolder() async {
    final service = context.read<PythonService>();
    final folder = await service.getLastFolder();
    setState(() => _watchedFolder = folder);
  }

  Future<void> _selectFolder() async {
    final String? selectedDirectory = await getDirectoryPath();
    if (selectedDirectory != null) {
      setState(() => _watchedFolder = selectedDirectory);
      final service = context.read<PythonService>();
      await service.saveLastFolder(selectedDirectory);
    }
  }

  Future<void> _startWatcher() async {
    if (_watchedFolder.isEmpty) {
      _showSnackBar('Please select a folder first');
      return;
    }
    final service = context.read<PythonService>();
    final success = await service.startWatching(_watchedFolder);
    if (success) {
      setState(() => _isWatching = true);
      _showSnackBar('Watcher started');
    } else {
      _showSnackBar('Failed to start watcher');
    }
  }

  Future<void> _stopWatcher() async {
    final service = context.read<PythonService>();
    await service.stopWatching();
    setState(() => _isWatching = false);
    _showSnackBar('Watcher stopped');
  }

  Future<void> _startScheduler() async {
    if (_watchedFolder.isEmpty) {
      _showSnackBar('Please select a folder first');
      return;
    }
    final service = context.read<PythonService>();
    final success = await service.startScheduler(_watchedFolder);
    if (success) {
      _showSnackBar('Scheduler started');
    } else {
      _showSnackBar('Failed to start scheduler');
    }
  }

  Future<void> _stopScheduler() async {
    final service = context.read<PythonService>();
    await service.stopScheduler();
    _showSnackBar('Scheduler stopped');
  }

  Future<void> _undoLastAction() async {
    final service = context.read<PythonService>();
    final result = await service.undoLast();
    _showSnackBar(result);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ruleService = context.watch<RuleService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('File Organizer'),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            onPressed: _undoLastAction,
            tooltip: 'Undo last action',
          ),
          IconButton(
            icon: const Icon(Icons.schedule),
            onPressed: _startScheduler,
            tooltip: 'Start Scheduler',
          ),
          IconButton(
            icon: const Icon(Icons.schedule_outlined),
            onPressed: _stopScheduler,
            tooltip: 'Stop Scheduler',
          ),
        ],
      ),
      body: Column(
        children: [
          // Folder selection card
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Watched Folder',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _watchedFolder.isEmpty
                              ? 'No folder selected'
                              : _watchedFolder,
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                          onPressed: _selectFolder,
                          child: const Text('Browse')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isWatching ? null : _startWatcher,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Start Watcher'),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isWatching ? _stopWatcher : null,
                          icon: const Icon(Icons.stop),
                          label: const Text('Stop Watcher'),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _isWatching
                          ? Colors.green.shade100
                          : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isWatching
                              ? Icons.fiber_manual_record
                              : Icons.stop_circle,
                          color: _isWatching ? Colors.green : Colors.grey,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isWatching
                              ? 'Watcher is ACTIVE'
                              : 'Watcher is INACTIVE',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _isWatching
                                ? Colors.green.shade900
                                : Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Rules header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Rules',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    Text('${ruleService.rules.length} rules'),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const RulesEditorScreen()),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Rule'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Rules list
          Expanded(
            flex: 2,
            child: ruleService.rules.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.rule, size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        const Text('No rules yet.'),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const RulesEditorScreen()),
                          ),
                          child: const Text('Add your first rule'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: ruleService.rules.length,
                    itemBuilder: (context, index) {
                      final rule = ruleService.rules[index];
                      return RuleCard(
                        rule: rule,
                        onEdit: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RulesEditorScreen(
                                existingRule: rule,
                                existingIndex: index,
                              ),
                            ),
                          );
                        },
                        onDelete: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Delete Rule'),
                              content: Text('Delete rule "${rule.name}"?'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await ruleService.deleteRule(index);
                            if (mounted) _showSnackBar('Rule deleted');
                          }
                        },
                        onEnabledChanged: (bool newValue) async {
                          final updatedRule = rule.copyWith(enabled: newValue);
                          await ruleService.updateRule(index, updatedRule);
                        },
                      );
                    },
                  ),
          ),

          // Log section
          const Divider(height: 1),
          Container(
            height: 200,
            margin: const EdgeInsets.all(8),
            child: LogViewer(
              logs: _logs,
              onClear: () => setState(() => _logs.clear()),
            ),
          ),
        ],
      ),
    );
  }
}
