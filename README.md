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
│   ├── scheduler.py               # Optional timed runs (daily / hourly / once)
│   ├── requirements.txt           # watchdog + schedule
│   └── tests/
│       └── test_file_watcher.py   # 27 stdlib unit tests, no watchdog needed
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

A bad rule never stops the watcher: each rule is validated before it
runs, so a rule with a non-numeric `maxSizeMB`, a wrong `extensions`
type, or an unknown `action` is logged as a warning and skipped while
the other rules keep working. A file that is still being written (or
has disappeared) is skipped instead of being moved half-finished. A rule whose destination is the watch folder itself is skipped with a warning, so a move or copy can never rename/duplicate a file in place and retrigger itself forever.

---

## Scheduler (optional)

`python/scheduler.py` runs the watcher on a timetable instead of
continuously — daily at a set time, every N hours, or once at a
specific date/time. It needs the `schedule` package, which is listed
in `python/requirements.txt`.

```bash
cd python
pip install -r requirements.txt
python scheduler.py <watch_folder> <rules_json>
```

Settings live in `python/schedule_config.json` (created on first run):

| Key | Default | Meaning |
|-----|---------|---------|
| `enabled` | `false` | Scheduler does nothing until this is `true` |
| `type` | `daily` | `daily`, `hourly`, or `once` |
| `daily_time` | `02:00` | Time for the daily run (`HH:MM`) |
| `hourly_interval` | `6` | Hours between runs for `hourly` |
| `once_datetime` | `2025-01-01 00:00` | Date/time for the one-off run |

While it runs, type `run` (start watcher now), `stop`, `reload`, or
`quit` and press Enter.

---

## Tests

Python backend tests (stdlib `unittest`, no watchdog install needed):

```bash
python3 -m unittest discover -s python/tests -v
```

27 checks: rule validation (bad size, wrong types, unknown action),
move / copy / delete, large-file destination, first-match-wins,
disabled rules, destination-is-the-watch-folder loop guard, name collisions, subfolder files ignored, files that
vanish mid-write, and the scheduler wiring (compiles, `schedule` is
in `requirements.txt`).

Flutter widget tests (`flutter test`, 5 checks in
`test/widget_test.dart`): the home screen renders with no rules,
starting the watcher with no folder asks for a folder first, adding a
rule shows its card and updates the count, disabling a rule from its
card updates the service, and Add Rule opens the rules editor. The
tests pump the app the same way `main()` does (providers included)
with `path_provider` pointed at a temp dir, so no real `rules.json`
is touched.

---

## Changelog

- **2026-12-27** — Watch-folder loop fixed: a rule whose destination
  (or large-file destination) is the watch folder itself is now
  skipped with a warning. Before, a move renamed `photo.jpg` to
  `photo_1.jpg` in place and a copy duplicated it — and each new file
  retriggered the rule, renaming/copying forever. Python tests
  24 → 27.

- **2026-12-10** — Widget test replaced: `test/widget_test.dart` was
  still the Flutter counter template — it pumped the app with no
  providers (`ProviderNotFoundException`) and expected a counter that
  does not exist. It is now 5 real smoke tests for the home screen
  (renders with no rules, no-folder prompt, rule card + count,
  disable toggle, editor navigation); `flutter test` 5/5 pass,
  `flutter analyze` clean.

- **2026-11-30** — Watcher hardened + scheduler fixed: bad rules in
  `rules.json` are now validated and skipped with a warning instead of
  crashing the watcher thread (`maxSizeMB: "abc"` used to kill it);
  unknown actions no longer silently fall through to move; files
  still being written or already removed are skipped instead of moved
  half-finished; `scheduler.py` fixed (it did not compile — misplaced
  `global` — and its `schedule` dependency was missing from
  `requirements.txt`); new `python/tests/test_file_watcher.py`
  (24 tests). See also the Scheduler section above.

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
