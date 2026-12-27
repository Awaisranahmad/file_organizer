# python/file_watcher.py
"""
File Organizer – watchdog backend with enable/disable support
Usage: python file_watcher.py <watch_folder_path> <rules_json_path>
"""
import sys
import os
import json
import shutil
import time
import logging

logging.basicConfig(stream=sys.stdout, level=logging.INFO, format="%(message)s")
def log_info(msg): print(f"[INFO] {msg}", flush=True)
def log_warning(msg): print(f"[WARNING] {msg}", flush=True)
def log_error(msg): print(f"[ERROR] {msg}", flush=True)

# Actions a rule may request. Anything else used to fall through to a
# move, which could move files the user never asked to move.
VALID_ACTIONS = ("move", "copy", "delete")

# ----------------------------------------------------------------------
def load_rules(rules_path):
    try:
        with open(rules_path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception as e:
        log_warning(f"Rules load error: {e}")
        return []
    if not isinstance(data, list):
        log_warning("Rules load error: expected a JSON list of rules")
        return []
    return data

def normalize_rule(rule):
    """Validate one raw rule dict from rules.json.

    Returns a cleaned rule dict, or None when the rule is unusable
    (with a warning logged). One bad rule must never break the watcher
    for all the other rules.
    """
    if not isinstance(rule, dict):
        log_warning(
            f"Skipping rule: expected an object, got {type(rule).__name__}"
        )
        return None

    name = rule.get("name") or "Unnamed Rule"

    extensions = rule.get("extensions", [])
    if isinstance(extensions, str):
        # Be lenient: a single ".jpg" string means one extension.
        extensions = [extensions]
    if not isinstance(extensions, list) or not all(
        isinstance(e, str) for e in extensions
    ):
        log_warning(
            f"Skipping rule '{name}': 'extensions' must be a list of strings"
        )
        return None
    extensions = [e.strip().lower() for e in extensions if e.strip()]

    try:
        max_mb = float(rule.get("maxSizeMB", 0))
    except (TypeError, ValueError):
        log_warning(
            f"Skipping rule '{name}': 'maxSizeMB' is not a number: "
            f"{rule.get('maxSizeMB')!r}"
        )
        return None
    if max_mb < 0:
        max_mb = 0.0

    action = str(rule.get("action", "move")).lower()
    if action not in VALID_ACTIONS:
        log_warning(f"Skipping rule '{name}': unknown action '{action}'")
        return None

    enabled = rule.get("enabled", True)
    if not isinstance(enabled, bool):
        log_warning(
            f"Rule '{name}': 'enabled' must be true/false, assuming enabled"
        )
        enabled = True

    return {
        "name": name,
        "extensions": extensions,
        "maxSizeMB": max_mb,
        "destinationPath": rule.get("destinationPath") or "",
        "largeDestinationPath": rule.get("largeDestinationPath") or None,
        "action": action,
        "enabled": enabled,
    }

def match_extension(file_path, extensions):
    _, ext = os.path.splitext(file_path)
    ext = ext.lower()
    return ext in extensions

def get_file_size_mb(file_path):
    try:
        return os.path.getsize(file_path) / (1024 * 1024)
    except:
        return 0.0

def wait_for_file_ready(file_path, retries=2, delay=0.2):
    """Wait until the file size stops changing (still being written).

    Returns False when the file disappears or its size never settles
    within `retries` checks, so the caller can skip it instead of
    moving a half-written download. Previously this always returned
    True, even for a file that had vanished.
    """
    prev = None
    for _ in range(retries):
        try:
            cur = os.path.getsize(file_path)
        except OSError:
            return False
        if cur == prev:
            return True
        prev = cur
        time.sleep(delay)
    return False

def get_unique_path(dest_dir, filename):
    dest_path = os.path.join(dest_dir, filename)
    if not os.path.exists(dest_path):
        return dest_path
    base, ext = os.path.splitext(filename)
    counter = 1
    while os.path.exists(dest_path):
        dest_path = os.path.join(dest_dir, f"{base}_{counter}{ext}")
        counter += 1
    return dest_path

def move_file(src, dest_dir):
    os.makedirs(dest_dir, exist_ok=True)
    dest_path = get_unique_path(dest_dir, os.path.basename(src))
    try:
        shutil.move(src, dest_path)
        log_info(f"Moved {os.path.basename(src)} -> {os.path.basename(dest_dir)}/")
        return True
    except Exception as e:
        log_error(f"Move failed: {e}")
        return False

def copy_file(src, dest_dir):
    os.makedirs(dest_dir, exist_ok=True)
    dest_path = get_unique_path(dest_dir, os.path.basename(src))
    try:
        shutil.copy2(src, dest_path)
        log_info(f"Copied {os.path.basename(src)} -> {os.path.basename(dest_dir)}/")
        return True
    except Exception as e:
        log_error(f"Copy failed: {e}")
        return False

def delete_file(src):
    try:
        os.remove(src)
        log_info(f"Deleted {os.path.basename(src)}")
        return True
    except Exception as e:
        log_error(f"Delete failed: {e}")
        return False

# ----------------------------------------------------------------------
try:
    from watchdog.events import FileSystemEventHandler
    from watchdog.observers import Observer
except ImportError:
    log_error("watchdog not installed. Run: pip install watchdog")
    sys.exit(1)

class OrganizerHandler(FileSystemEventHandler):
    def __init__(self, watch_folder, rules_path):
        super().__init__()
        self.watch_folder = os.path.abspath(watch_folder)
        self.rules_path = rules_path
        self._processing = set()

    def _handle(self, event):
        if event.is_directory:
            return
        src_path = os.path.abspath(event.src_path)
        if os.path.dirname(src_path) != self.watch_folder:
            return
        if src_path in self._processing:
            return
        self._processing.add(src_path)
        try:
            if not os.path.isfile(src_path):
                return
            if not wait_for_file_ready(src_path):
                log_warning(
                    f"Skipping {os.path.basename(src_path)}: "
                    "still changing or removed"
                )
                return

            rules = load_rules(self.rules_path)
            for raw_rule in rules:
                try:
                    rule = normalize_rule(raw_rule)
                    if rule is None:
                        continue
                    # ONLY PROCESS IF ENABLED (default True if missing)
                    if not rule["enabled"]:
                        continue

                    if not match_extension(src_path, rule["extensions"]):
                        continue

                    action = rule["action"]
                    if action == "delete":
                        delete_file(src_path)
                        break

                    normal_dest = rule["destinationPath"]
                    if not normal_dest:
                        log_warning(f"No destination for rule '{rule['name']}'")
                        break

                    max_mb = rule["maxSizeMB"]
                    large_dest = rule["largeDestinationPath"]
                    if large_dest and max_mb > 0 and get_file_size_mb(src_path) > max_mb:
                        dest_dir = large_dest
                    else:
                        dest_dir = normal_dest

                    if os.path.normcase(os.path.realpath(dest_dir)) == os.path.normcase(
                        os.path.realpath(self.watch_folder)
                    ):
                        # Destination IS the watch folder: a move would
                        # rename photo.jpg -> photo_1.jpg in place and a
                        # copy would duplicate it, and each new file
                        # would retrigger the rule forever.
                        log_warning(
                            f"Skipping rule '{rule['name']}': destination "
                            "is the watch folder itself"
                        )
                        break
                    if action == "move":
                        move_file(src_path, dest_dir)
                    elif action == "copy":
                        copy_file(src_path, dest_dir)
                    break
                except Exception as e:
                    # One bad rule must never take the watcher down.
                    log_warning(f"Skipping rule after error: {e}")
                    continue
        except Exception as e:
            # Safety net: one file must never kill the observer thread.
            log_error(f"Error handling {os.path.basename(src_path)}: {e}")
        finally:
            self._processing.discard(src_path)

    def on_created(self, event): self._handle(event)
    def on_modified(self, event): self._handle(event)

def main():
    if len(sys.argv) < 3:
        log_error("Usage: file_watcher.py <watch_folder> <rules_json>")
        sys.exit(1)
    watch_folder = sys.argv[1]
    rules_path = sys.argv[2]
    if not os.path.isdir(watch_folder):
        log_error(f"Watch folder missing: {watch_folder}")
        sys.exit(1)

    log_info(f"Starting watcher on: {watch_folder}")
    log_info(f"Rules file: {rules_path}")

    handler = OrganizerHandler(watch_folder, rules_path)
    observer = Observer()
    observer.schedule(handler, watch_folder, recursive=False)
    observer.start()
    log_info("Watcher active (fast mode - 0.2s delay)")

    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        observer.stop()
    observer.join()
    log_info("Watcher stopped.")

if __name__ == "__main__":
    main()
