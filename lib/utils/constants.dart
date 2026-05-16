// lib/utils/constants.dart

class AppConstants {
  AppConstants._();

  static const String appName = 'File Organizer';
  static const String pythonScriptName = 'file_watcher.py';
  static const String rulesFileName = 'rules.json';
  static const String lastFolderKey = 'last_watched_folder';

  static const String errorPythonNotFound =
      'Python 3 not found. Please install Python 3 and ensure it is in your PATH.';
  static const String errorNoFolderSelected =
      'Please select a folder to watch first.';
  static const String errorFolderNotAccessible =
      'The selected folder is not accessible.';
  static const String errorRulesCorrupted =
      'Rules file was corrupted and has been reset.';

  static const int fileRetryCount = 3;
  static const int fileRetryDelaySeconds = 1;

  static const double defaultMaxSizeMB = 10.0;

  // Log tag prefixes (must match Python script output)
  static const String logInfo = '[INFO]';
  static const String logError = '[ERROR]';
  static const String logWarning = '[WARNING]';
}
