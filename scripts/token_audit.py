import argparse
from collections import Counter, defaultdict
from datetime import datetime
import json
import os
from pathlib import Path
import re
import sqlite3
import sys


ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
DATABASE = DATA / "opencode/opencode.db"
ROLES = ("stage-executor", "stage-planner", "stage-test-writer", "stage-tester", "ios-ui-tester")
STAGE = re.compile(r"(?im)^\s*stage:\s*(\d{1,4})\s*$")
PLAN = re.compile(r"\bstage-(\d{1,4})\.md\b", re.I)
MENTION = re.compile(r"\b(?:этап(?:а|у|е|ом)?\s*[:№]?\s*|stage-)(\d{1,4})\b(?!-)|\bD(\d{1,4})-\d+\b", re.I)


def identify(db):
    rows = db.execute("""
        SELECT id, parent_id, agent, title FROM session_v2
        WHERE directory=? AND agent IN (?,?,?,?,?) ORDER BY time_created
    """, (str(ROOT), *ROLES))
    sessions = {sid: (parent, role, title or "") for sid, parent, role, title in rows}
    stages = {}
    for sid, (_, role, title) in sessions.items():
        texts = [row[0] or "" for row in db.execute("""
            SELECT json_extract(data,'$.text') FROM session_message
            WHERE session_id=? AND type='user'
        """, (sid,))]
        if role == "stage-planner":
            texts.extend(row[0] for row in db.execute("""
                SELECT json_extract(data,'$.text') FROM session_part
                WHERE session_id=? AND type='text' AND json_extract(data,'$.text') LIKE '%STATUS:%'
            """, (sid,)))
        explicit = {int(n) for text in texts for n in STAGE.findall(text)}
        plans = {int(n) for text in texts for n in PLAN.findall(text)}
        mentions = {int(a or b) for a, b in MENTION.findall(title)}
        if not mentions and role != "stage-executor":
            mentions = {int(a or b) for text in texts for a, b in MENTION.findall(text)}
        stages[sid] = explicit or plans or mentions
    for sid, (parent, _, _) in reversed(sessions.items()):
        if parent in sessions and sessions[parent][1] == "stage-executor":
            stages[parent].update(stages[sid])
    for sid, (parent, _, _) in sessions.items():
        if not stages[sid] and parent in stages:
            stages[sid] = stages[parent].copy()
    return sessions, stages


def file_label(path):
    path = Path(path)
    if path.is_absolute():
        try:
            path = path.relative_to(ROOT)
        except ValueError:
            path = Path(path.name)
    return re.sub(r"[\x00-\x1f`]", "_", str(path))[-80:]


def collect(db, selected, kimi_only=False):
    totals = defaultdict(Counter)
    tools = Counter()
    files = defaultdict(Counter)
    peaks = []
    for sid, role in selected.items():
        seen = defaultdict(set)
        models = set()
        included = set()
        active = False
        messages = db.execute("""
            SELECT id,type,time_created,data FROM session_message
            WHERE session_id=? AND type IN ('assistant','synthetic') ORDER BY seq
        """, (sid,))
        for mid, kind, stamp, raw in messages:
            message = json.loads(raw)
            if kind == "synthetic":
                text = message.get("text", "")
                if (active or not kimi_only) and text.startswith("<background-result "):
                    source = "фон shell" if 'kind="shell"' in text[:100] else "фон агенты"
                    tools[source] += len(text)
                continue
            model = message.get("model", {})
            active = not kimi_only or model.get("providerID") == "kimi-code-plan-global"
            if not active:
                continue
            included.add(mid)
            tokens = message.get("tokens")
            if not tokens:
                continue
            name = f"{model.get('providerID', '?')}/{model.get('id', '?')}#{model.get('variant') or '-'}"
            key = (message.get("agent") or role, name)
            stats = totals[key]
            if key not in models:
                stats["sessions"] += 1
                models.add(key)
            stats["steps"] += 1
            for field in ("input", "output", "reasoning"):
                stats[field] += tokens.get(field, 0)
            cache = tokens.get("cache", {})
            stats["read"] += cache.get("read", 0)
            stats["write"] += cache.get("write", 0)
            peaks.append((tokens.get("input", 0), stamp, sid[-6:], key[0], cache.get("read", 0)))

        if not included:
            continue
        for mid, raw in db.execute("""
            SELECT message_id,data FROM session_part WHERE session_id=? AND type='tool'
            ORDER BY time_created,ordinal
        """, (sid,)):
            if mid not in included:
                continue
            part = json.loads(raw)
            state = part.get("state", {})
            name = part["name"]
            text = "".join(item.get("text", "") for item in state.get("content", []))
            tools[name] += len(text)
            if name != "read" or not text:
                continue
            path = state.get("input", {}).get("path")
            if not path:
                continue
            path = os.path.normpath(ROOT / path)
            item = files[path]
            item["calls"] += 1
            item["chars"] += len(text)
            numbers = set(re.findall(r"(?m)^(\d+): ", text))
            item["overlap"] += len(numbers & seen[path])
            seen[path].update(numbers)
    return totals, tools, files, peaks


def describe(stats):
    denominator = stats["input"] + stats["read"] + stats["write"]
    ratio = f"{100 * stats['read'] / denominator:.1f}%" if denominator else "—"
    return (f"{stats['input']:,} / {stats['read']:,} ({ratio}) / "
            f"{stats['output']:,} / {stats['reasoning']:,}")


def audit(db, stage, kimi_only=False):
    sessions, stages = identify(db)
    selected = {sid: sessions[sid][1] for sid, values in stages.items() if values == {stage}}
    ambiguous = sum(stage in values and len(values) > 1 for values in stages.values())
    print(f"Этап {stage} · {'Kimi' if kimi_only else 'все модели'} · исключено спорных сессий этапа: {ambiguous}")
    if not selected:
        print("Нет однозначно связанных с этапом сессий в этом каталоге.")
        return 1
    totals, tools, files, peaks = collect(db, selected, kimi_only)
    if not totals:
        print("Нет сообщений со статистикой токенов.")
        return 1
    print("Токены: вход вне кэша / чтение кэша (доля) / выход / рассуждения")
    overall = Counter()
    kimi = Counter()
    for (role, model), stats in sorted(totals.items(), key=lambda pair: -pair[1]["input"]):
        overall.update(stats)
        if model.startswith("kimi-code-plan-global/"):
            kimi.update(stats)
        print(f"{role} {model} · {stats['sessions']} сес., {stats['steps']} шаг.: {describe(stats)}")
    print(f"Всего: {describe(overall)} · запись кэша: {overall['write']:,}")
    if kimi and not kimi_only:
        print(f"Kimi: {describe(kimi)}")
    print("Текст результатов, символы:", " · ".join(f"{k} {v:,}" for k, v in tools.most_common(10)))
    print("Файлы: вызовы read / символы / повторно полученные строки внутри сессии")
    for path, stats in sorted(files.items(), key=lambda pair: -pair[1]["chars"])[:5]:
        print(f"{file_label(path)}: {stats['calls']} / {stats['chars']:,} / {stats['overlap']:,}")
    print("Крупнейшие запросы: местное время · роль · конец ID · вход вне кэша / кэш")
    for size, stamp, sid, role, cached in sorted(peaks, reverse=True)[:5]:
        when = datetime.fromtimestamp(stamp / 1000)
        print(f"{when:%d.%m.%Y %H:%M:%S} {role} …{sid} {size:,} / {cached:,}")
    print("Привязка по поручениям и сессиям приблизительна. Это не расход лимита подписки.")
    return 0


def main():
    parser = argparse.ArgumentParser(description="Аудит токенов OpenCode по этапу FinancePOC")
    parser.add_argument("stage", type=int, nargs="?", help="номер этапа, по умолчанию из state.md")
    parser.add_argument("--kimi", action="store_true", help="только провайдер kimi-code-plan-global")
    args = parser.parse_args()
    stage = args.stage
    if stage is None:
        match = STAGE.search((ROOT / "state.md").read_text())
        if not match:
            parser.error("Укажи номер этапа: python3 scripts/token_audit.py 20")
        stage = int(match[1])
    if not 1 <= stage <= 9999:
        parser.error("Номер этапа должен быть от 1 до 9999")
    db = sqlite3.connect(DATABASE.resolve().as_uri() + "?mode=ro", uri=True)
    try:
        db.execute("BEGIN")
        return audit(db, stage, args.kimi)
    finally:
        db.close()


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, sqlite3.Error, ValueError, KeyError, TypeError, AttributeError) as error:
        sys.exit(f"Проверь доступность state.md и формат локальной базы OpenCode V2: {error}")
