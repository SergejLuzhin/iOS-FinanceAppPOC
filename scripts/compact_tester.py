import json
import os
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]


def api(method, path, payload=None):
    command = ["opencode", "api", method, path]
    if payload is not None:
        command.extend(["--data", json.dumps(payload)])
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=15, check=True)
    return json.loads(result.stdout)["data"]


def main():
    sid = os.environ.get("OPENCODE_SESSION_ID", "")
    if not re.fullmatch(r"ses_[A-Za-z0-9_-]+", sid):
        sys.exit("Сжатие пропущено: нет ID текущей сессии OpenCode.")
    path = f"/api/session/{sid}"
    session = api("get", path)
    if (session["id"] != sid or session["agent"] not in ("stage-tester", "stage-test-writer")
            or not session.get("parentID")
            or Path(session["location"]["directory"]).resolve() != ROOT):
        sys.exit("Сжатие доступно только дочерним stage-tester и stage-test-writer этого проекта.")
    messages = api("get", path + "/message?type=user&order=desc&limit=1")
    if not messages or messages[0]["type"] != "user":
        sys.exit("Сжатие пропущено: не найдено текущее поручение.")
    assignment = messages[0]["id"]
    payload = {"id": f"msg_finance_compact_{sid}_{assignment}", "delivery": "queue"}
    request = api("post", path + "/compact", payload)
    if request["sessionID"] != sid or request["type"] != "compaction" or request["delivery"] != "queue":
        sys.exit("Сжатие: ответ сервера не подтверждает постановку в очередь.")
    print("Сжатие: запрос принят, выполнение после отчёта. Не ждать и не повторять.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"Сжатие: OpenCode API вернул код {error.returncode}. Не повторять.")
    except (OSError, subprocess.TimeoutExpired, ValueError, TypeError, KeyError) as error:
        sys.exit(f"Сжатие не подтверждено ({type(error).__name__}). Не повторять.")
