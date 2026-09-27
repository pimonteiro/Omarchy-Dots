#!/usr/bin/env python3
"""
backup-helper.py - Backend helper for the Omarchy lazypad.hetzner-backup plugin.
Provides JSON status, triggers backups/dry-runs, inspects logs, and monitors timers.
"""

import sys
import os
import json
import re
import socket
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path

HOME = Path.home()
CONFIG_FILE = HOME / ".config" / "hetzner-backup" / "laptop.env"
SCRIPT_PATH = HOME / ".local" / "bin" / "sync_laptop_hetzner.sh"
LOG_FILE = HOME / ".local" / "state" / "hetzner-backup" / "laptop-sync.log"
LOCK_FILE = Path("/tmp/hetzner-laptop-sync.lock")
SYSTEMD_SERVICE = "hetzner-laptop-sync.service"
SYSTEMD_TIMER = "hetzner-laptop-sync.timer"


def parse_env_file(path: Path) -> dict:
    env = {}
    if not path.is_file():
        return env
    try:
        with open(path, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                if "=" in line:
                    k, v = line.split("=", 1)
                    k = k.strip()
                    v = v.strip().strip('"').strip("'")
                    env[k] = v
    except Exception:
        pass
    return env


def is_process_running(pid: int) -> bool:
    try:
        os.kill(pid, 0)
        return True
    except (OSError, ProcessLookupError):
        return False


def check_running_status() -> tuple[bool, int | None, bool]:
    """Returns (is_running, pid, is_dry_run)."""
    # 1. Check systemd service status
    try:
        res = subprocess.run(
            ["systemctl", "--user", "is-active", SYSTEMD_SERVICE],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if res.stdout.strip() in ("active", "activating"):
            # Fetch PID
            pid_res = subprocess.run(
                ["systemctl", "--user", "show", SYSTEMD_SERVICE, "--property=MainPID"],
                capture_output=True,
                text=True,
                timeout=2,
            )
            pid = None
            for line in pid_res.stdout.splitlines():
                if line.startswith("MainPID="):
                    try:
                        pid = int(line.split("=")[1])
                    except ValueError:
                        pass
            return True, pid, False
    except Exception:
        pass

    # 2. Check lock file
    if LOCK_FILE.is_file():
        try:
            pid_str = LOCK_FILE.read_text().strip()
            pid = int(pid_str)
            if is_process_running(pid):
                # Check if dry run
                is_dry = False
                try:
                    cmdline_path = Path(f"/proc/{pid}/cmdline")
                    if cmdline_path.is_file():
                        cmd = cmdline_path.read_text().replace("\x00", " ")
                        if "--dry-run" in cmd or "-d" in cmd:
                            is_dry = True
                except Exception:
                    pass
                return True, pid, is_dry
            else:
                # Stale lock
                try:
                    LOCK_FILE.unlink()
                except OSError:
                    pass
        except Exception:
            pass

    # 3. Check pgrep
    try:
        res = subprocess.run(
            ["pgrep", "-f", "sync_laptop_hetzner.sh"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        pids = [int(p) for p in res.stdout.strip().split() if p.isdigit()]
        if pids:
            return True, pids[0], False
    except Exception:
        pass

    return False, None, False


def format_relative_time(dt: datetime) -> str:
    now = datetime.now(timezone.utc)
    diff = now - dt
    total_seconds = int(diff.total_seconds())

    if total_seconds < 0:
        return "just now"
    if total_seconds < 60:
        return f"{total_seconds}s ago"
    minutes = total_seconds // 60
    if minutes < 60:
        return f"{minutes}m ago"
    hours = minutes // 60
    if hours < 24:
        return f"{hours}h ago"
    days = hours // 24
    if days < 7:
        return f"{days}d ago"
    weeks = days // 7
    if weeks < 4:
        return f"{weeks}w ago"
    return dt.strftime("%Y-%m-%d")


def parse_log_summary() -> dict:
    res = {
        "last_run_timestamp": None,
        "last_run_human": "Never",
        "last_run_ago": "Never",
        "last_status": "never",
        "last_duration": "",
        "last_summary": "",
        "is_outdated": True,
    }
    if not LOG_FILE.is_file():
        return res

    try:
        lines = LOG_FILE.read_text(encoding="utf-8", errors="replace").splitlines()
    except Exception:
        return res

    if not lines:
        return res

    last_time = None
    summary_line = ""
    duration_str = ""
    has_errors = False
    completed = False

    for line in reversed(lines[-200:]):
        ts_match = re.search(r"\[(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z)\]", line)
        if ts_match and not last_time:
            try:
                last_time = datetime.strptime(ts_match.group(1), "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            except ValueError:
                pass

        if "Summary:" in line and not summary_line:
            summary_match = re.search(r"Summary:\s*(.*)", line)
            if summary_match:
                summary_line = summary_match.group(1).strip()
                if "Failed" in summary_line:
                    failed_match = re.search(r"(\d+)\s*Failed", summary_line)
                    if failed_match and int(failed_match.group(1)) > 0:
                        has_errors = True

        if "Backup run finished in" in line and not duration_str:
            dur_match = re.search(r"finished in\s*(\d+s)", line)
            if dur_match:
                duration_str = dur_match.group(1)
                completed = True

        if "[ERROR]" in line:
            has_errors = True

    if not last_time:
        mtime = LOG_FILE.stat().st_mtime
        last_time = datetime.fromtimestamp(mtime, tz=timezone.utc)

    res["last_run_timestamp"] = last_time.isoformat()
    res["last_run_human"] = last_time.astimezone().strftime("%Y-%m-%d %H:%M")
    res["last_run_ago"] = format_relative_time(last_time)
    res["last_duration"] = duration_str
    res["last_summary"] = summary_line or ("Completed successfully" if completed else "Unknown")

    now = datetime.now(timezone.utc)
    days_old = (now - last_time).total_seconds() / 86400
    res["is_outdated"] = days_old > 3.0

    if has_errors:
        res["last_status"] = "failure"
    elif completed or summary_line:
        res["last_status"] = "success"
    else:
        res["last_status"] = "success"

    return res


def get_systemd_timer_info() -> dict:
    info = {
        "enabled": False,
        "active": False,
        "next": "",
        "left": "",
    }
    try:
        res = subprocess.run(
            ["systemctl", "--user", "is-enabled", SYSTEMD_TIMER],
            capture_output=True,
            text=True,
            timeout=2,
        )
        info["enabled"] = res.stdout.strip() == "enabled"

        res_active = subprocess.run(
            ["systemctl", "--user", "is-active", SYSTEMD_TIMER],
            capture_output=True,
            text=True,
            timeout=2,
        )
        info["active"] = res_active.stdout.strip() == "active"

        # List timer details
        res_list = subprocess.run(
            ["systemctl", "--user", "list-timers", SYSTEMD_TIMER, "--no-legend"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        parts = res_list.stdout.strip().split()
        if len(parts) >= 5:
            # NEXT LEFT ...
            # Format: Day YYYY-MM-DD HH:MM:SS TZ LEFT ...
            info["next"] = f"{parts[0]} {parts[1]} {parts[2]}"
            info["left"] = parts[4] if len(parts) > 4 else ""
    except Exception:
        pass
    return info


def get_backup_paths() -> list:
    paths = [
        HOME / "Documents" / "Obsidian",
        HOME / "Documents" / "repos",
        HOME / ".ssh",
        HOME / ".gnupg",
        HOME / ".config",
        HOME / "Omarchy-Dots",
    ]
    out = []
    for p in paths:
        exists = p.exists()
        size_str = ""
        if exists:
            try:
                res = subprocess.run(
                    ["du", "-sh", str(p)],
                    capture_output=True,
                    text=True,
                    timeout=2,
                )
                if res.returncode == 0:
                    size_str = res.stdout.split()[0]
            except Exception:
                size_str = "OK"
        out.append({
            "path": str(p),
            "name": p.name,
            "exists": exists,
            "size": size_str,
        })
    return out


def check_storage_box_connectivity(host: str, port: int) -> dict:
    try:
        s = socket.create_connection((host, port), timeout=2.0)
        s.close()
        return {"reachable": True, "host": host, "port": port}
    except Exception as e:
        return {"reachable": False, "host": host, "port": port, "error": str(e)}


def cmd_status() -> dict:
    is_running, pid, is_dry_run = check_running_status()
    log_info = parse_log_summary()
    timer_info = get_systemd_timer_info()
    paths = get_backup_paths()
    env = parse_env_file(CONFIG_FILE)

    remote_host = env.get("HETZNER_HOST", "u648679.your-storagebox.de")
    remote_port = int(env.get("HETZNER_PORT", "23"))
    remote_user = env.get("HETZNER_USER", "u648679")
    remote_dir = env.get("REMOTE_BASE_DIR", "backups/personal/laptop")

    status_badge = "idle"
    if is_running:
        status_badge = "dry_running" if is_dry_run else "running"
    elif log_info["last_status"] == "failure":
        status_badge = "error"
    elif log_info["is_outdated"]:
        status_badge = "warning"
    else:
        status_badge = "healthy"

    return {
        "status_badge": status_badge,
        "is_running": is_running,
        "is_dry_run": is_dry_run,
        "pid": pid,
        "last_run": log_info["last_run_human"],
        "last_run_ago": log_info["last_run_ago"],
        "last_status": log_info["last_status"],
        "last_duration": log_info["last_duration"],
        "last_summary": log_info["last_summary"],
        "is_outdated": log_info["is_outdated"],
        "timer": timer_info,
        "paths": paths,
        "remote": {
            "user": remote_user,
            "host": remote_host,
            "port": remote_port,
            "dir": remote_dir,
        },
        "log_file": str(LOG_FILE),
    }


def cmd_backup(dry_run: bool = False) -> dict:
    is_running, pid, _ = check_running_status()
    if is_running:
        return {"success": False, "error": f"Backup already running (PID {pid})"}

    if not dry_run:
        # Prefer systemd service if available
        try:
            res = subprocess.run(
                ["systemctl", "--user", "start", SYSTEMD_SERVICE, "--no-block"],
                capture_output=True,
                text=True,
                timeout=5,
            )
            if res.returncode == 0:
                return {"success": True, "message": "Backup started via systemd service"}
        except Exception:
            pass

    # Fallback / Dry-run via detached process
    if not SCRIPT_PATH.is_file():
        return {"success": False, "error": f"Script not found at {SCRIPT_PATH}"}

    cmd = [str(SCRIPT_PATH), "--no-progress"]
    if dry_run:
        cmd.append("--dry-run")

    LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
    with open(LOG_FILE, "a", encoding="utf-8") as out:
        proc = subprocess.Popen(
            cmd,
            stdout=out,
            stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )

    mode_label = "Dry-run" if dry_run else "Backup"
    return {"success": True, "message": f"{mode_label} started (PID {proc.pid})", "pid": proc.pid}


def cmd_cancel() -> dict:
    is_running, pid, _ = check_running_status()
    if not is_running and not pid:
        return {"success": True, "message": "No backup was running"}

    # 1. Try systemd service stop
    try:
        subprocess.run(
            ["systemctl", "--user", "stop", SYSTEMD_SERVICE],
            capture_output=True,
            timeout=5,
        )
    except Exception:
        pass

    # 2. Terminate PID if still active
    if pid and is_process_running(pid):
        try:
            subprocess.run(["pkill", "-P", str(pid)], timeout=2)
            os.kill(pid, 15)  # SIGTERM
            time.sleep(0.5)
            if is_process_running(pid):
                os.kill(pid, 9)  # SIGKILL
        except Exception:
            pass

    if LOCK_FILE.is_file():
        try:
            LOCK_FILE.unlink()
        except OSError:
            pass

    return {"success": True, "message": "Backup stopped successfully"}


def cmd_logs(lines: int = 30) -> dict:
    if not LOG_FILE.is_file():
        return {"success": True, "logs": ["(No log file found yet)"]}

    try:
        content = LOG_FILE.read_text(encoding="utf-8", errors="replace").splitlines()
        tail = content[-lines:]
        # Clean ANSI codes
        ansi_regex = re.compile(r"\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])")
        cleaned = [ansi_regex.sub("", l).strip("\r") for l in tail]
        return {"success": True, "logs": cleaned}
    except Exception as e:
        return {"success": False, "error": str(e), "logs": []}


def cmd_ping() -> dict:
    env = parse_env_file(CONFIG_FILE)
    host = env.get("HETZNER_HOST", "u648679.your-storagebox.de")
    port = int(env.get("HETZNER_PORT", "23"))
    return check_storage_box_connectivity(host, port)


def main():
    if len(sys.argv) < 2:
        action = "status"
    else:
        action = sys.argv[1].lower()

    if action == "status":
        print(json.dumps(cmd_status(), indent=2))
    elif action in ("backup", "start"):
        print(json.dumps(cmd_backup(dry_run=False), indent=2))
    elif action in ("dry-run", "dry_run"):
        print(json.dumps(cmd_backup(dry_run=True), indent=2))
    elif action in ("cancel", "stop"):
        print(json.dumps(cmd_cancel(), indent=2))
    elif action == "logs":
        limit = 30
        if len(sys.argv) > 2 and sys.argv[2].isdigit():
            limit = int(sys.argv[2])
        print(json.dumps(cmd_logs(limit), indent=2))
    elif action == "ping":
        print(json.dumps(cmd_ping(), indent=2))
    else:
        print(json.dumps({"error": f"Unknown action '{action}'"}))
        sys.exit(1)


if __name__ == "__main__":
    main()
