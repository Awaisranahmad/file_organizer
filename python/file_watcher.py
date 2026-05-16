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

# ----------------------------------------------------------------------
def load_rules(rules_path):
    try:
        with open(rules_path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:
        log_warning(f"Rules load error: {e}")
        return []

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
    """Much faster: wait 0.2 sec, retry twice"""
    prev = -1
    for _ in range(retries):
        try:
            cur = os.path.getsize(file_path)
            if cur == prev:
                return True
            prev = cur
        except:
            pass
        time.sleep(delay)
    return True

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
            wait_for_file_ready(src_path)

            rules = load_rules(self.rules_path)
            for rule in rules:
                # ONLY PROCESS IF ENABLED (default True if missing)
                if not rule.get("enabled", True):
                    continue   # skip disabled rule

                extensions = [e.lower() for e in rule.get("extensions", [])]
                if not match_extension(src_path, extensions):
                    continue

                action = rule.get("action", "move")
                if action == "delete":
                    delete_file(src_path)
                    break

                max_mb = float(rule.get("maxSizeMB", 0))
                large_dest = rule.get("largeDestinationPath")
                normal_dest = rule.get("destinationPath")
                if not normal_dest:
                    log_warning(f"No destination for rule '{rule.get('name')}'")
                    break

                if large_dest and max_mb > 0 and get_file_size_mb(src_path) > max_mb:
                    dest_dir = large_dest
                else:
                    dest_dir = normal_dest

                if action == "move":
                    move_file(src_path, dest_dir)
                elif action == "copy":
                    copy_file(src_path, dest_dir)
                else:
                    move_file(src_path, dest_dir)
                break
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