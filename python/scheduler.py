# python/scheduler.py
"""
Schedule Manager for File Organizer
Usage: python scheduler.py <watch_folder> <rules_json>

Features:
- Start watcher at specific time (e.g., 2:00 AM daily)
- Start watcher every N hours
- Run once at specific datetime
"""

import sys
import os
import json
import time
import subprocess
import threading
from datetime import datetime, time as dt_time
import schedule

# Global flag to control the scheduler thread
_running = True
_current_process = None


def log(msg: str) -> None:
    print(f"[SCHEDULER] {msg}", flush=True)


def run_watcher(watch_folder: str, rules_path: str) -> None:
    """Run the file_watcher.py script"""
    global _current_process
    
    script_dir = os.path.dirname(os.path.abspath(__file__))
    watcher_script = os.path.join(script_dir, "file_watcher.py")
    
    if not os.path.exists(watcher_script):
        log(f"ERROR: file_watcher.py not found at {watcher_script}")
        return
    
    log(f"Starting watcher on: {watch_folder}")
    
    try:
        _current_process = subprocess.Popen(
            [sys.executable, watcher_script, watch_folder, rules_path],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1
        )
        
        # Read output line by line and print
        for line in _current_process.stdout:
            print(line.strip())
            
        _current_process.wait()
        log("Watcher stopped.")
    except Exception as e:
        log(f"ERROR running watcher: {e}")
    finally:
        _current_process = None


def stop_current_watcher() -> None:
    """Stop the currently running watcher process"""
    global _current_process
    if _current_process and _current_process.poll() is None:
        log("Stopping current watcher...")
        _current_process.terminate()
        try:
            _current_process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            _current_process.kill()
        _current_process = None
        log("Watcher stopped.")
    else:
        log("No running watcher found.")


def load_schedule_config(config_path: str = "schedule_config.json") -> dict:
    """Load schedule configuration from JSON file"""
    default_config = {
        "enabled": False,
        "type": "daily",  # daily, hourly, once
        "daily_time": "02:00",  # HH:MM format
        "hourly_interval": 6,  # hours
        "once_datetime": "2025-01-01 00:00",
        "watch_folder": "",
        "rules_path": ""
    }
    
    try:
        with open(config_path, "r") as f:
            config = json.load(f)
            # Merge with defaults
            for key in default_config:
                if key not in config:
                    config[key] = default_config[key]
            return config
    except FileNotFoundError:
        log(f"Config not found, using defaults. Create {config_path} to customize.")
        return default_config
    except json.JSONDecodeError:
        log("Invalid config JSON, using defaults.")
        return default_config


def save_schedule_config(config: dict, config_path: str = "schedule_config.json") -> None:
    """Save schedule configuration to JSON file"""
    try:
        with open(config_path, "w") as f:
            json.dump(config, f, indent=2)
        log(f"Configuration saved to {config_path}")
    except Exception as e:
        log(f"Failed to save config: {e}")


def setup_schedule(watch_folder: str, rules_path: str) -> None:
    """Setup scheduled jobs based on config"""
    config = load_schedule_config()
    
    if not config.get("enabled", False):
        log("Scheduler is disabled. Set 'enabled': true in schedule_config.json")
        return
    
    # Set current paths in config (can be overridden)
    config["watch_folder"] = watch_folder
    config["rules_path"] = rules_path
    save_schedule_config(config)
    
    schedule_type = config.get("type", "daily")
    
    # Clear any existing jobs
    schedule.clear()
    
    if schedule_type == "daily":
        time_str = config.get("daily_time", "02:00")
        schedule.every().day.at(time_str).do(run_watcher, watch_folder, rules_path)
        log(f"Scheduled to run daily at {time_str}")
        
    elif schedule_type == "hourly":
        interval = config.get("hourly_interval", 6)
        schedule.every(interval).hours.do(run_watcher, watch_folder, rules_path)
        log(f"Scheduled to run every {interval} hours")
        
    elif schedule_type == "once":
        datetime_str = config.get("once_datetime", "2025-01-01 00:00")
        try:
            run_once = datetime.strptime(datetime_str, "%Y-%m-%d %H:%M")
            delay = (run_once - datetime.now()).total_seconds()
            if delay > 0:
                threading.Timer(delay, run_watcher, [watch_folder, rules_path]).start()
                log(f"Scheduled to run once at {datetime_str}")
            else:
                log(f"Scheduled time {datetime_str} has already passed")
        except ValueError:
            log(f"Invalid datetime format: {datetime_str}. Use YYYY-MM-DD HH:MM")
    
    # Also schedule a status check every minute
    schedule.every(1).minutes.do(lambda: None)  # Just to keep scheduler alive


def run_scheduler(watch_folder: str, rules_path: str) -> None:
    """Main scheduler loop"""
    global _running
    
    log(f"=== File Organizer Scheduler ===")
    log(f"Watch folder: {watch_folder}")
    log(f"Rules file: {rules_path}")
    
    # Setup initial schedule
    setup_schedule(watch_folder, rules_path)
    
    log("Scheduler is running. Press Ctrl+C to stop.")
    log("Commands: 'run' - start watcher now, 'stop' - stop current watcher, 'quit' - exit scheduler")
    
    # Start input thread for commands
    def command_listener():
        while _running:
            try:
                cmd = input().strip().lower()
                if cmd == "run":
                    run_watcher(watch_folder, rules_path)
                elif cmd == "stop":
                    stop_current_watcher()
                elif cmd == "quit":
                    global _running
                    _running = False
                    break
                elif cmd == "reload":
                    setup_schedule(watch_folder, rules_path)
                    log("Schedule reloaded")
                else:
                    if cmd:
                        log(f"Unknown command: {cmd}. Available: run, stop, reload, quit")
            except EOFError:
                break
            except Exception as e:
                log(f"Command error: {e}")
    
    input_thread = threading.Thread(target=command_listener, daemon=True)
    input_thread.start()
    
    # Main loop
    try:
        while _running:
            schedule.run_pending()
            time.sleep(1)
    except KeyboardInterrupt:
        log("Scheduler interrupted by user.")
    finally:
        _running = False
        stop_current_watcher()
        log("Scheduler stopped.")


def main():
    if len(sys.argv) < 3:
        print("Usage: python scheduler.py <watch_folder> <rules_json>")
        print("\nExample: python scheduler.py D:/MyFolder rules.json")
        sys.exit(1)
    
    watch_folder = sys.argv[1]
    rules_path = sys.argv[2]
    
    if not os.path.isdir(watch_folder):
        print(f"ERROR: Watch folder does not exist: {watch_folder}")
        sys.exit(1)
    
    run_scheduler(watch_folder, rules_path)


if __name__ == "__main__":
    main()