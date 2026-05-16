// lib/services/rule_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/rule.dart';
import '../utils/constants.dart';

class RuleService extends ChangeNotifier {
  List<Rule> _rules = [];
  String? _rulesFilePath;

  List<Rule> get rules => List.unmodifiable(_rules);

  /// Initialises the service and loads rules from disk.
  Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    _rulesFilePath =
        '${dir.path}${Platform.pathSeparator}${AppConstants.rulesFileName}';
    await _loadRules();
  }

  Future<void> _loadRules() async {
    if (_rulesFilePath == null) return;
    final file = File(_rulesFilePath!);
    if (!await file.exists()) {
      _rules = [];
      notifyListeners();
      return;
    }
    try {
      final content = await file.readAsString();
      final decoded = jsonDecode(content) as List<dynamic>;
      _rules =
          decoded.map((e) => Rule.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      // Corrupted file – reset.
      debugPrint(AppConstants.errorRulesCorrupted);
      _rules = [];
      await _saveRules();
    }
    notifyListeners();
  }

  Future<void> _saveRules() async {
    if (_rulesFilePath == null) return;
    final file = File(_rulesFilePath!);
    final encoded = jsonEncode(_rules.map((r) => r.toJson()).toList());
    await file.writeAsString(encoded);
  }

  String get rulesFilePath => _rulesFilePath ?? '';

  Future<void> addRule(Rule rule) async {
    _rules.add(rule);
    await _saveRules();
    notifyListeners();
  }

  Future<void> updateRule(int index, Rule rule) async {
    if (index < 0 || index >= _rules.length) return;
    _rules[index] = rule;
    await _saveRules();
    notifyListeners();
  }

  Future<void> deleteRule(int index) async {
    if (index < 0 || index >= _rules.length) return;
    _rules.removeAt(index);
    await _saveRules();
    notifyListeners();
  }

  Future<void> getRules() async {
    await _loadRules();
  }
}
