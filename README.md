# File Organizer

A Flutter desktop app (Windows / macOS / Linux) that monitors a folder and automatically organizes files according to user-defined rules.

---

## Architecture

```
file_organizer/
├── lib/
│   ├── main.dart                  # App entry point & providers
│   ├── screens/
│   │   ├── home_screen.dart       # Main UI
│   │   └── rules_editor_screen.dart
│   ├── widgets/
│   │   ├── log_viewer.dart        # Real-time log terminal
│   │   └── rule_card.dart
│   ├── services/
│   │   ├── python_service.dart    # Process management & log streaming
│   │   └── rule_service.dart      # JSON persistence
│   ├── models/
│   │   └── rule.dart
│   └── utils/
│       └── constants.dart
├── python/
│   ├── file_watcher.py            # Watchdog backend
│   └── requirements.txt
└── pubspec.yaml
```

---

## Prerequisites

| Tool | Version |
|------|---------|
| Flutter | ≥ 3.19 |
| Dart | ≥ 3.0 |
| Python | ≥ 3.10 |

---

## Setup

### 1. Install Flutter dependencies

```bash
flutter pub get
```

### 2. Enable desktop support (first time only)

```bash
# Windows
flutter config --enable-windows-desktop

# macOS
flutter config --enable-macos-desktop

# Linux
flutter config --enable-linux-desktop
```

### 3. Install Python dependencies

```bash
cd python
pip install -r requirements.txt
# or with pip3
pip3 install -r requirements.txt
```

---

## Running in Development

```bash
# Windows
flutter run -d windows

# macOS
flutter run -d macos

# Linux
flutter run -d linux
```

> **Important**: The app looks for `python/file_watcher.py` relative to the Flutter project root. In development, this resolves automatically via the `_scriptPath()` logic in `PythonService`.

---

## Building for Release

### Flutter

```bash
# Windows
flutter build windows

# macOS
flutter build macos

# Linux
flutter build linux
```

### Bundling the Python Script (PyInstaller)

For distribution you can bundle `file_watcher.py` into a single executable so end users don't need Python installed:

```bash
cd python
pip install pyinstaller
pyinstaller --onefile file_watcher.py
```

Copy the resulting `dist/file_watcher` (or `dist/file_watcher.exe` on Windows) next to your Flutter app executable in the `python/` subdirectory.

Then update `_scriptPath()` in `PythonService` to look for the binary instead of the `.py` file, and change `_pythonExecutable()` to return the binary path directly.

---


https://github.com/user-attachments/assets/1ac41660-d210-41a2-a4c5-c6327edfab20



## How Rules Work

Each rule contains:

| Field | Description |
|-------|-------------|
| `name` | Human-readable label |
| `extensions` | List of file extensions, e.g. `[".jpg", ".png"]` |
| `maxSizeMB` | Size threshold in megabytes |
| `destination` | Subfolder name (created if needed) |
| `largeDestination` | Optional subfolder for files exceeding `maxSizeMB` |

Rules are evaluated **in order** – first match wins.

Rules are stored as JSON in your OS application documents directory:
- **Windows**: `%USERPROFILE%\Documents\rules.json`
- **macOS**: `~/Library/Application Support/rules.json`
- **Linux**: `~/.local/share/rules.json`

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| "Python 3 not found" | Ensure `python3` (macOS/Linux) or `python` (Windows) is on your PATH |
| Script not found | Verify `python/file_watcher.py` exists relative to the project root |
| Files not moved | Check that the watch folder is not read-only and rules are configured |
| Log shows `[STDERR]` lines | A Python error occurred – inspect the message for details |
