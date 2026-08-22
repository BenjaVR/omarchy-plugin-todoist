#!/usr/bin/env python3

import json
import os
import subprocess
import sys
import tempfile
import time
from datetime import date, datetime, timedelta
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

API_URL = "https://api.todoist.com/api/v1/tasks/filter"
USER_API_URL = "https://api.todoist.com/api/v1/user"
TODOIST_URL = "https://app.todoist.com"


def token_paths():
    config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    return [config_home / "todoist" / "api-token", config_home / "todoist" / "token"]


def load_token():
    environment_token = os.environ.get("TODOIST_API_TOKEN", "").strip()
    if environment_token:
        return environment_token
    for path in token_paths():
        try:
            token = path.read_text(encoding="utf-8").strip()
        except OSError:
            continue
        if token:
            return token
    return ""


def save_token(token, path=None):
    value = str(token).strip()
    if not value:
        raise ValueError("API token is empty")
    target = path or token_paths()[0]
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    target.parent.chmod(0o700)
    temporary_path = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=target.parent,
            prefix=".api-token.",
            delete=False,
        ) as temporary:
            temporary_path = Path(temporary.name)
            temporary.write(value + "\n")
        temporary_path.chmod(0o600)
        temporary_path.replace(target)
        target.chmod(0o600)
    finally:
        if temporary_path and temporary_path.exists():
            temporary_path.unlink()


def request_tasks(token, opener=urlopen):
    tasks = []
    cursor = None
    while True:
        parameters = {"query": "8 days", "limit": 200}
        if cursor:
            parameters["cursor"] = cursor
        request = Request(
            f"{API_URL}?{urlencode(parameters)}",
            headers={"Authorization": f"Bearer {token}", "User-Agent": "omarchy-plugin-todoist/0.1"},
        )
        with opener(request, timeout=10) as response:
            payload = json.load(response)
        tasks.extend(payload.get("results", []))
        cursor = payload.get("next_cursor")
        if not cursor:
            return tasks


def request_user(token, opener=urlopen):
    request = Request(
        USER_API_URL,
        headers={"Authorization": f"Bearer {token}", "User-Agent": "omarchy-plugin-todoist/0.1"},
    )
    with opener(request, timeout=10) as response:
        payload = json.load(response)
    return {
        "name": str(payload.get("full_name", "")),
        "email": str(payload.get("email", "")),
    }


def due_parts(due):
    value = str((due or {}).get("date", ""))
    if "T" not in value:
        return value[:10], "", value
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if parsed.tzinfo:
            parsed = parsed.astimezone()
        return parsed.date().isoformat(), parsed.strftime("%H:%M"), parsed.isoformat()
    except ValueError:
        return value[:10], "", value


def build_days(tasks, today=None):
    start = today or date.today()
    days = []
    tasks_by_date = {}
    for task in tasks:
        due = task.get("due") or {}
        date_key, time_label, sort_value = due_parts(due)
        normalized_task = dict(task)
        normalized_task["_time_label"] = time_label
        normalized_task["_sort_value"] = sort_value
        tasks_by_date.setdefault(date_key, []).append(normalized_task)

    index = 0
    for offset in range(8):
        current = start + timedelta(days=offset)
        date_key = current.isoformat()
        day_tasks = []
        sorted_tasks = sorted(
            tasks_by_date.get(date_key, []),
            key=lambda task: (
                int(task.get("day_order", 2**31 - 1)),
                str(task.get("_sort_value", "")),
                int(task.get("child_order", 0)),
            ),
        )
        for task in sorted_tasks:
            day_tasks.append(
                {
                    "index": index,
                    "id": str(task.get("id", "")),
                    "content": str(task.get("content", "Untitled task")),
                    "description": str(task.get("description", "")),
                    "priority": int(task.get("priority", 1)),
                    "time": str(task.get("_time_label", "")),
                }
            )
            index += 1
        if offset == 0:
            label = f"Today · {current.strftime('%A')}"
        elif offset == 1:
            label = f"Tomorrow · {current.strftime('%A')}"
        else:
            label = current.strftime("%A · %b %-d")
        days.append({"date": date_key, "label": label, "tasks": day_tasks})
    return {"ok": True, "days": days, "taskCount": index}


def error_payload(message):
    payload = build_days([])
    payload["ok"] = False
    payload["error"] = message
    return payload


def print_tasks():
    token = load_token()
    if not token:
        print(json.dumps(error_payload("Enter your Todoist API token below")))
        return 2
    try:
        user = request_user(token)
        payload = build_days(request_tasks(token))
        payload["user"] = user
    except HTTPError as error:
        message = "Todoist rejected the API token" if error.code in (401, 403) else f"Todoist request failed ({error.code})"
        payload = error_payload(message)
    except (URLError, TimeoutError, OSError):
        payload = error_payload("Could not connect to Todoist")
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
    return 0 if payload["ok"] else 1


def todoist_windows(clients):
    matches = []
    for client in clients:
        fields = [client.get("class", ""), client.get("initialClass", ""), client.get("initialTitle", "")]
        if any("app.todoist.com" in str(value).lower() for value in fields):
            matches.append(client)
    return matches


def read_clients():
    try:
        result = subprocess.run(["hyprctl", "clients", "-j"], check=True, capture_output=True, text=True)
        return json.loads(result.stdout)
    except (FileNotFoundError, subprocess.CalledProcessError, json.JSONDecodeError):
        return []


def read_monitors():
    try:
        result = subprocess.run(["hyprctl", "monitors", "-j"], check=True, capture_output=True, text=True)
        return json.loads(result.stdout)
    except (FileNotFoundError, subprocess.CalledProcessError, json.JSONDecodeError):
        return []


def launch_web_app(url):
    subprocess.Popen(
        ["omarchy-launch-webapp", url],
        start_new_session=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def special_workspace_name(window):
    name = str((window.get("workspace") or {}).get("name", ""))
    return name.removeprefix("special:") if name.startswith("special:") else ""


def special_workspace_visible(name):
    expected = f"special:{name}"
    return any(
        str((monitor.get("specialWorkspace") or {}).get("name", "")) == expected
        for monitor in read_monitors()
    )


def reveal_special_workspace(window, attempts=20, interval=0.05):
    name = special_workspace_name(window)
    if not name or special_workspace_visible(name):
        return True
    result = subprocess.run(
        ["hyprctl", "dispatch", f'hl.dsp.workspace.toggle_special("{name}")'],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if result.returncode != 0:
        return False
    for _attempt in range(attempts):
        if special_workspace_visible(name):
            return True
        time.sleep(interval)
    return False


def focus_window(window):
    address = str(window.get("address", ""))
    if not address or not reveal_special_workspace(window):
        return False
    result = subprocess.run(
        ["hyprctl", "dispatch", f'hl.dsp.focus({{ window = "address:{address}" }})'],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if result.returncode != 0:
        subprocess.run(
            ["hyprctl", "dispatch", "focuswindow", f"address:{address}"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    return wait_for_active_window(address)


def wait_for_active_window(address, attempts=20, interval=0.05):
    for _attempt in range(attempts):
        try:
            result = subprocess.run(
                ["hyprctl", "activewindow", "-j"],
                check=True,
                capture_output=True,
                text=True,
            )
            if str(json.loads(result.stdout).get("address", "")) == address:
                return True
        except (FileNotFoundError, subprocess.CalledProcessError, json.JSONDecodeError):
            return False
        time.sleep(interval)
    return False


def open_todoist(task_id=""):
    url = f"{TODOIST_URL}/app/task/{task_id}" if task_id else TODOIST_URL
    if task_id:
        launch_web_app(url)
        return 0
    windows = todoist_windows(read_clients())
    if not windows:
        launch_web_app(url)
        return 0
    if not focus_window(windows[0]):
        launch_web_app(url)
        return 0
    return 0


def main(arguments):
    command = arguments[1] if len(arguments) > 1 else "tasks"
    if command == "tasks":
        return print_tasks()
    if command == "set-token":
        try:
            save_token(sys.stdin.readline())
        except (OSError, ValueError):
            print(json.dumps({"ok": False}))
            return 1
        print(json.dumps({"ok": True}))
        return 0
    if command == "open":
        return open_todoist()
    if command == "open-task" and len(arguments) == 3 and arguments[2]:
        return open_todoist(arguments[2])
    print("Usage: todoist.py tasks|set-token|open|open-task <task-id>", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
