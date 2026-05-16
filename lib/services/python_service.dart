// lib/services/python_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/constants.dart';

enum WatcherState { idle, running, error }

class PythonService extends ChangeNotifier {
  Process? _process;
  Process? _schedulerProcess;
  WatcherState _state = WatcherState.idle;
  String? _lastError;

  final StreamController<String> _logController =
      StreamController<String>.broadcast();

  // Store last used folder
  String? _lastFolder;

  WatcherState get state => _state;
  bool get isRunning => _state == WatcherState.running;
  String? get lastError => _lastError;
  Stream<String> get logStream => _logController.stream;
  List<String> get logs => _cachedLogs;
  final List<String> _cachedLogs = [];

  /// Resolves the path to the Python executable.
  String _pythonExecutable() {
    if (Platform.isWindows) return 'python';
    return 'python3';
  }

  /// Resolves the path to the bundled Python script.
  String _scriptPath(String scriptName) {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = [
      // Release: bundled next to executable.
      '$execDir${Platform.pathSeparator}python'
          '${Platform.pathSeparator}$scriptName',
      // Development: relative to project root.
      '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
          '${Platform.pathSeparator}python'
          '${Platform.pathSeparator}$scriptName',
      // Direct fallback for debugging
      'python/$scriptName',
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    return candidates.last;
  }

  /// Get rules.json path
  Future<String> _getRulesPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/rules.json';
  }

  /// Save last used folder
  Future<void> saveLastFolder(String folder) async {
    _lastFolder = folder;
    final prefsDir = await getApplicationDocumentsDirectory();
    final file = File('${prefsDir.path}/last_folder.txt');
    await file.writeAsString(folder);
  }

  /// Load last used folder
  Future<String> getLastFolder() async {
    if (_lastFolder != null) return _lastFolder!;
    try {
      final prefsDir = await getApplicationDocumentsDirectory();
      final file = File('${prefsDir.path}/last_folder.txt');
      if (await file.exists()) {
        _lastFolder = await file.readAsString();
        return _lastFolder!;
      }
    } catch (e) {
      // ignore
    }
    return '';
  }

  void _addLog(String message) {
    final timestamp = DateTime.now().toLocal().toString().substring(11, 19);
    final formatted = '[$timestamp] $message';
    _cachedLogs.add(formatted);
    if (_cachedLogs.length > 500) {
      _cachedLogs.removeAt(0);
    }
    _logController.add(formatted);
  }

  // ----------------------------------------------------------------------
  // Watcher (main file organizer)
  // ----------------------------------------------------------------------
  Future<bool> startWatching(String folderPath) async {
    return startWatchingWithRules(folderPath, await _getRulesPath());
  }

  Future<bool> startWatchingWithRules(
      String folderPath, String rulesFilePath) async {
    if (_state == WatcherState.running) {
      _addLog('${AppConstants.logWarning} Watcher already running.');
      return true;
    }

    _lastError = null;

    // Validate folder.
    if (!Directory(folderPath).existsSync()) {
      _setError(AppConstants.errorFolderNotAccessible);
      return false;
    }

    // Validate Python.
    final pythonExe = _pythonExecutable();
    try {
      final check = await Process.run(pythonExe, ['--version']);
      if (check.exitCode != 0) throw Exception();
    } catch (_) {
      _setError(AppConstants.errorPythonNotFound);
      return false;
    }

    final scriptPath = _scriptPath(AppConstants.pythonScriptName);
    if (!File(scriptPath).existsSync()) {
      _setError('Python script not found at $scriptPath. '
          'Ensure python/${AppConstants.pythonScriptName} exists.');
      return false;
    }

    try {
      _process = await Process.start(
        pythonExe,
        [scriptPath, folderPath, rulesFilePath],
        runInShell: Platform.isWindows,
      );

      _state = WatcherState.running;
      notifyListeners();

      // Stream stdout.
      _process!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _addLog(line);
      });

      // Stream stderr.
      _process!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _addLog('[STDERR] $line');
      });

      // React when process exits.
      _process!.exitCode.then((code) {
        if (_state == WatcherState.running) {
          _addLog(
              '${AppConstants.logWarning} Watcher process exited with code $code.');
          _state = WatcherState.idle;
          notifyListeners();
        }
      });
      return true;
    } catch (e) {
      _setError('Failed to start watcher: $e');
      return false;
    }
  }

  Future<void> stopWatching() async {
    if (_process == null || _state != WatcherState.running) return;
    _process!.kill();
    _process = null;
    _state = WatcherState.idle;
    _addLog('${AppConstants.logInfo} Watcher stopped by user.');
    notifyListeners();
  }

  // ----------------------------------------------------------------------
  // Scheduler
  // ----------------------------------------------------------------------
  Future<bool> startScheduler(String watchFolder) async {
    if (_schedulerProcess != null) {
      await stopScheduler();
    }

    final rulesPath = await _getRulesPath();
    final scriptPath = _scriptPath('scheduler.py');

    if (!File(scriptPath).existsSync()) {
      _setError('Scheduler script not found at $scriptPath');
      return false;
    }

    try {
      _schedulerProcess = await Process.start(
        _pythonExecutable(),
        [scriptPath, watchFolder, rulesPath],
        runInShell: Platform.isWindows,
      );

      _schedulerProcess!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _addLog('[SCHEDULER] $line');
      });

      _schedulerProcess!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _addLog('[SCHEDULER ERROR] $line');
      });

      _schedulerProcess!.exitCode.then((code) {
        if (code != 0) {
          _addLog('[SCHEDULER] Process exited with code $code');
        }
        _schedulerProcess = null;
      });

      _addLog(
          '${AppConstants.logInfo} Scheduler started for folder: $watchFolder');
      return true;
    } catch (e) {
      _setError('Failed to start scheduler: $e');
      return false;
    }
  }

  Future<void> stopScheduler() async {
    if (_schedulerProcess != null) {
      _schedulerProcess!.kill();
      _schedulerProcess = null;
      _addLog('${AppConstants.logInfo} Scheduler stopped.');
    }
  }

  // ----------------------------------------------------------------------
  // Undo last action
  // ----------------------------------------------------------------------
  Future<String> undoLast() async {
    final scriptContent = '''
import sys
import os
import json
import shutil
from datetime import datetime

UNDO_LOG = os.path.join(os.path.expanduser("~"), "Documents", "file_organizer_undo.json")

def undo_last():
    if not os.path.exists(UNDO_LOG):
        return "No actions to undo"
    with open(UNDO_LOG, 'r') as f:
        logs = json.load(f)
    if not logs:
        return "No actions recorded"
    last = logs.pop()
    try:
        if last['action'] == 'move':
            if os.path.exists(last['destination']):
                os.makedirs(os.path.dirname(last['source']), exist_ok=True)
                shutil.move(last['destination'], last['source'])
                return f"Undid move of {os.path.basename(last['source'])}"
            else:
                return f"Cannot undo: destination file not found"
        elif last['action'] == 'copy':
            if os.path.exists(last['destination']):
                os.remove(last['destination'])
                return f"Undid copy of {os.path.basename(last['source'])}"
            else:
                return "Copy undo: destination already gone"
        elif last['action'] == 'delete':
            return "Cannot undo permanent delete"
        else:
            return "Unknown action"
    except Exception as e:
        return f"Undo failed: {e}"
    finally:
        with open(UNDO_LOG, 'w') as f:
            json.dump(logs, f, indent=2)

print(undo_last())
''';
    try {
      final result = await Process.run(
        _pythonExecutable(),
        ['-c', scriptContent],
        runInShell: Platform.isWindows,
      );
      if (result.stderr.toString().isNotEmpty) {
        _addLog('[UNDO ERROR] ${result.stderr}');
      }
      final out = result.stdout.toString().trim();
      _addLog('[UNDO] $out');
      return out;
    } catch (e) {
      _addLog('[UNDO] Failed: $e');
      return 'Failed to undo: $e';
    }
  }

  // ----------------------------------------------------------------------
  // Helpers
  // ----------------------------------------------------------------------
  void _setError(String message) {
    _lastError = message;
    _state = WatcherState.error;
    _addLog('${AppConstants.logError} $message');
    notifyListeners();
  }

  void clearLogs() {
    _cachedLogs.clear();
    _logController.add('--- Logs cleared ---');
  }

  @override
  void dispose() {
    _process?.kill();
    _schedulerProcess?.kill();
    _logController.close();
    super.dispose();
  }
}
