import io
import json
import os
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import todoist


class TodoistTests(unittest.TestCase):
    def test_build_days_includes_today_and_next_seven_days(self):
        tasks = [
            {
                "id": "123",
                "content": "Ship plugin",
                "description": "Run checks",
                "priority": 4,
                "child_order": 1,
                "due": {"date": "2026-08-22T09:30:00+02:00"},
            }
        ]

        payload = todoist.build_days(tasks, date(2026, 8, 21))

        self.assertEqual(len(payload["days"]), 8)
        self.assertEqual(payload["days"][0]["date"], "2026-08-21")
        self.assertEqual(payload["days"][-1]["date"], "2026-08-28")
        self.assertEqual(payload["days"][1]["tasks"][0]["content"], "Ship plugin")
        self.assertEqual(payload["taskCount"], 1)

    def test_fixed_timezone_task_uses_the_local_date_and_time(self):
        tasks = [
            {
                "id": "123",
                "content": "Late task",
                "due": {"date": "2026-08-21T23:30:00Z"},
            }
        ]

        class LocalDateTime:
            def date(self):
                return date(2026, 8, 22)

            def strftime(self, _format):
                return "01:30"

            def isoformat(self):
                return "2026-08-22T01:30:00+02:00"

        class ParsedDateTime:
            tzinfo = True

            def astimezone(self):
                return LocalDateTime()

        class DateTimeFactory:
            @staticmethod
            def fromisoformat(_value):
                return ParsedDateTime()

        with patch("todoist.datetime", DateTimeFactory):
            payload = todoist.build_days(tasks, date(2026, 8, 21))

        self.assertEqual(payload["days"][1]["tasks"][0]["time"], "01:30")

    def test_load_token_prefers_environment(self):
        with patch.dict(os.environ, {"TODOIST_API_TOKEN": "from-environment"}):
            self.assertEqual(todoist.load_token(), "from-environment")

    def test_save_token_uses_private_permissions(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "todoist" / "api-token"

            todoist.save_token("secret-token", target)

            self.assertEqual(target.read_text(encoding="utf-8"), "secret-token\n")
            self.assertEqual(target.stat().st_mode & 0o777, 0o600)
            self.assertEqual(target.parent.stat().st_mode & 0o777, 0o700)

    def test_todoist_windows_matches_the_web_app_origin(self):
        clients = [
            {"class": "foot", "title": "omarchy-plugin-todoist"},
            {"class": "brave-app.todoist.com__-Default", "address": "0x123"},
        ]

        self.assertEqual(todoist.todoist_windows(clients), [clients[1]])

    def test_open_task_launches_its_web_app_url(self):
        with patch("todoist.launch_web_app") as launch_web_app, patch("todoist.read_clients") as read_clients:
            self.assertEqual(todoist.open_todoist("6gwCQfJ4Qg85CV8M"), 0)

        launch_web_app.assert_called_once_with(
            "https://app.todoist.com/app/task/6gwCQfJ4Qg85CV8M"
        )
        read_clients.assert_not_called()

    def test_focus_window_reveals_its_special_workspace(self):
        window = {
            "address": "0x123",
            "workspace": {"name": "special:scratchpad"},
        }
        visible = [{"specialWorkspace": {"name": "special:scratchpad"}}]
        with patch("todoist.read_monitors", side_effect=[[], visible]), patch(
            "todoist.subprocess.run"
        ) as run, patch("todoist.wait_for_active_window", return_value=True):
            run.return_value.returncode = 0

            self.assertTrue(todoist.focus_window(window))

        run.assert_any_call(
            ["hyprctl", "dispatch", 'hl.dsp.workspace.toggle_special("scratchpad")'],
            stdout=todoist.subprocess.DEVNULL,
            stderr=todoist.subprocess.DEVNULL,
        )

    def test_request_tasks_follows_cursors(self):
        responses = [
            {"results": [{"id": "1"}], "next_cursor": "next"},
            {"results": [{"id": "2"}], "next_cursor": None},
        ]

        class Response:
            def __init__(self, payload):
                self.payload = payload

            def __enter__(self):
                return io.StringIO(json.dumps(self.payload))

            def __exit__(self, *_args):
                return False

        def opener(_request, timeout):
            self.assertEqual(timeout, 10)
            return Response(responses.pop(0))

        self.assertEqual([task["id"] for task in todoist.request_tasks("token", opener)], ["1", "2"])

    def test_request_user_returns_safe_identity_fields(self):
        payload = {
            "id": "123",
            "full_name": "Maria Garcia",
            "email": "maria@example.com",
            "token": "must-not-be-returned",
        }

        class Response:
            def __enter__(self):
                return io.StringIO(json.dumps(payload))

            def __exit__(self, *_args):
                return False

        def opener(request, timeout):
            self.assertEqual(request.full_url, todoist.USER_API_URL)
            self.assertEqual(timeout, 10)
            return Response()

        self.assertEqual(
            todoist.request_user("token", opener),
            {"name": "Maria Garcia", "email": "maria@example.com"},
        )


if __name__ == "__main__":
    unittest.main()
