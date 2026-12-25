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
        WHERE directory=? ORDER BY time_created
    """, (str(ROOT),))
    sessions = {sid: (parent, role, title or "") for sid, parent, role, title in rows}
    stages = {}
    for sid, (_, role, title) in sessions.items():
        if role not in ROLES:
            stages[sid] = set()
            continue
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
    return sessions, stages


def trees(db, stage, branch):
    sessions, stages = identify(db)
    roots = {}
    groups = defaultdict(dict)
    evidence = defaultdict(set)
    for sid, (_, role, _) in sessions.items():
        root = sid
        while sessions[root][0] in sessions:
            root = sessions[root][0]
        roots[sid] = root
        evidence[root].update(stages[sid])
    ambiguous = 0
    for sid, root in roots.items():
        if stage not in evidence[root]:
            continue
        if len(evidence[root]) != 1:
            ambiguous += 1
            continue
        kind = "main" if sessions[root][1] == "stage-executor" else "related"
        if not branch or kind == branch:
            groups[kind, root][sid] = sessions[sid][1] or "?"
    return groups, ambiguous


def file_label(path):
    path = Path(path)
    if path.is_absolute():
        try:
            path = path.relative_to(ROOT)
        except ValueError:
            path = Path(path.name)
    return re.sub(r"[\x00-\x1f`]", "_", str(path))[-80:]


def usage(tokens):
    cache = tokens.get("cache") or {}
    return Counter(input=tokens.get("input", 0), output=tokens.get("output", 0),
                   reasoning=tokens.get("reasoning", 0), read=cache.get("read", 0),
                   write=cache.get("write", 0))


def context(stats):
    return stats["input"] + stats["read"] + stats["write"]


def collect(db, selected, kimi_only=False):
    totals = defaultdict(Counter)
    by_session = defaultdict(Counter)
    tools = Counter()
    files = defaultdict(Counter)
    peaks = []
    misses = []
    compactions = []
    runs = []
    requests = Counter()
    for sid, role in selected.items():
        seen = defaultdict(set)
        models = set()
        included = set()
        active = False
        previous = None
        completed = None
        trigger = "старт"
        pending = None
        run = 0
        run_stats = None
        messages = db.execute("""
            SELECT id,type,time_created,data FROM session_message
            WHERE session_id=? AND type IN ('assistant','synthetic','compaction','user') ORDER BY seq
        """, (sid,))
        for mid, kind, stamp, raw in messages:
            if kind == "user":
                run += 1
                trigger = "поручение"
                run_stats = None
                continue
            message = json.loads(raw)
            if kind == "synthetic":
                text = message.get("text", "")
                trigger = "системное сообщение"
                if (active or not kimi_only) and text.startswith("<background-result "):
                    source = "фон shell" if 'kind="shell"' in text[:100] else "фон агенты"
                    trigger = source
                    tools[source] += len(text)
                continue
            model = message.get("model") or {}
            matches = not kimi_only or model.get("providerID") == "kimi-code-plan-global"
            name = f"{model.get('providerID', '?')}/{model.get('id', '?')}#{model.get('variant') or '-'}"
            tokens = message.get("tokens")
            step = usage(tokens or {})
            if kind == "compaction":
                event = dict(sid=sid[-6:], role=role, model=name, status=message.get("status"),
                             reason=message.get("reason"), before=previous, after=None,
                             stats=step if tokens else None, stamp=stamp)
                if matches or (kimi_only and not model and active):
                    compactions.append(event)
                if event["status"] == "completed":
                    pending = event
                    trigger = "сжатие"
                if not matches or not tokens:
                    continue
            else:
                active = matches
                if tokens:
                    if (matches and previous is not None and step["input"] >= 50_000
                            and step["read"] * 5 < context(step)):
                        pause = max(0, stamp - completed) / 60_000
                        misses.append((step["input"], stamp, sid[-6:], role, run, name, pause,
                                       previous, trigger, pending is not None, step["read"] / context(step)))
                    completed = (message.get("time") or {}).get("completed") or stamp
                    trigger = "продолжение"
                    previous = context(step)
                    if pending is not None:
                        pending["after"] = step
                        pending = None
                if not active:
                    continue
                included.add(mid)
                if not tokens:
                    continue
                if role == "stage-tester":
                    if run_stats is None:
                        run_stats = Counter()
                        runs.append((sid[-6:], run, step, run_stats))
                    run_stats.update(step)
                    run_stats["steps"] += 1
            key = (message.get("agent") or role, name)
            stats = totals[key]
            if key not in models:
                stats["sessions"] += 1
                models.add(key)
            stats.update(step)
            by_session[sid].update(step)
            if kind == "compaction":
                stats["compactions"] += 1
            else:
                stats["steps"] += 1
                peaks.append((step["input"], stamp, sid[-6:], key[0], step["read"]))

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
            if role in ("stage-tester", "stage-test-writer") and name == "shell":
                command = state.get("input", {}).get("command", "")
                if re.fullmatch(r"\s*python3\s+scripts/compact_tester\.py\s*", command):
                    requests[role, "принято" if "Сжатие: запрос принят" in text else "не подтверждено"] += 1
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
    return totals, tools, files, peaks, compactions, runs, requests, by_session, misses


def describe(stats):
    denominator = context(stats)
    ratio = f"{100 * stats['read'] / denominator:.1f}%" if denominator else "—"
    return (f"{stats['input']:,} / {stats['read']:,} ({ratio}) / "
            f"{stats['output']:,} / {stats['reasoning']:,}")


def print_compactions(events, requests):
    print(f"Сжатия: записей {len(events)}")
    for role in ("stage-tester", "stage-test-writer"):
        print(f"Запросы {role}: принято {requests[role, 'принято']}, "
              f"не подтверждено {requests[role, 'не подтверждено']}")
    for event in events:
        when = datetime.fromtimestamp(event["stamp"] / 1000)
        stats = event["stats"]
        expense = describe(stats) + f" · запись {stats['write']:,}" if stats is not None else "нет данных о токенах"
        print(f"{when:%d.%m %H:%M:%S} {event['role']} …{event['sid']} {event['model']} "
              f"{event['reason']} {event['status']}: {expense}")
        if event["status"] != "completed":
            continue
        before, after = event["before"], event["after"]
        prior = f"{before:,}" if before is not None else "—"
        if after is None:
            print(f"  До: {prior} · нет следующего запроса со статистикой")
        else:
            size = context(after)
            change = f"{size / before - 1:+.1%}" if before else "—"
            print(f"  Вход соседних запросов: {prior} → {size:,} ({change}), "
                  f"после вне кэша {after['input']:,}")


def print_trees(db, groups, by_session, kimi_only):
    total = Counter()
    for (kind, root), members in groups.items():
        stats = Counter()
        stored = Counter()
        for sid in members:
            stats.update(by_session[sid])
            if not kimi_only:
                row = db.execute("""
                    SELECT tokens_input,tokens_cache_read,tokens_output,tokens_reasoning,tokens_cache_write
                    FROM session_v2 WHERE id=?
                """, (sid,)).fetchone()
                stored.update(dict(zip(("input", "read", "output", "reasoning", "write"), row)))
        print(f"{kind} · корень {members[root]} …{root[-6:]} · {len(members)} сес. по parent_id "
              f"· сообщения: {describe(stats)}")
        if not kimi_only:
            total.update(stored)
            summary = describe(stored)
            stored.subtract(stats)
            delta = ", ".join(f"{key} {value:+,}" for key, value in stored.items() if value)
            if delta:
                print(f"  Счётчики: {summary} · разница с сообщениями: {delta}")
    if not kimi_only:
        print(f"Счётчики деревьев: {describe(total)} · запись кэша: {total['write']:,}")


def audit(db, stage, kimi_only=False, branch=None):
    groups, ambiguous = trees(db, stage, branch)
    selected = {sid: role for members in groups.values() for sid, role in members.items()}
    print(f"Этап {stage} · {'Kimi' if kimi_only else 'все модели'} · исключено спорных сессий этапа: {ambiguous}")
    if not selected:
        print("Нет однозначно связанных с этапом сессий в этом каталоге.")
        return 1
    totals, tools, files, peaks, events, runs, requests, by_session, misses = collect(db, selected, kimi_only)
    print("Токены: вход вне кэша / чтение кэша (доля) / выход / рассуждения")
    print_trees(db, groups, by_session, kimi_only)
    if not totals:
        print_compactions(events, requests)
        print("Нет сообщений со статистикой токенов.")
        return 1
    overall = Counter()
    kimi = Counter()
    for (role, model), stats in sorted(totals.items(), key=lambda pair: -pair[1]["input"]):
        overall.update(stats)
        if model.startswith("kimi-code-plan-global/"):
            kimi.update(stats)
        extra = f", {stats['compactions']} сж." if stats["compactions"] else ""
        print(f"{role} {model} · {stats['sessions']} сес., {stats['steps']} шаг.{extra}: {describe(stats)}")
    print(f"Всего по сообщениям: {describe(overall)} · запись кэша: {overall['write']:,}")
    if kimi and not kimi_only:
        print(f"Kimi: {describe(kimi)}")
    if runs:
        print("Поручения stage-tester без сжатий · первый вход вне кэша / кэш · итог поручения")
        for sid, run, first, stats in runs:
            print(f"…{sid} №{run} ({stats['steps']} шаг.) · {first['input']:,} / {first['read']:,} · {describe(stats)}")
    print_compactions(events, requests)
    print(f"Вероятные промахи (продолжения ≥50 тыс. вне кэша, чтение <20%): {len(misses)}, "
          f"вход вне кэша {sum(item[0] for item in misses):,} · не оценка экономии")
    for size, stamp, sid, role, run, model, pause, prior, trigger, compacted, ratio in sorted(misses, reverse=True)[:5]:
        when = datetime.fromtimestamp(stamp / 1000)
        print(f"{when:%d.%m %H:%M} {role} …{sid} №{run} {model} · {size:,}, кэш {ratio:.1%} · "
              f"пауза {pause:.1f} мин, до {prior:,} · {trigger}, сжатие {'да' if compacted else 'нет'}")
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
    parser.add_argument("--branch", choices=("main", "related"), help="только выбранная ветка")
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
        return audit(db, stage, args.kimi, args.branch)
    finally:
        db.close()


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, sqlite3.Error, ValueError, KeyError, TypeError, AttributeError) as error:
        sys.exit(f"Проверь доступность state.md и формат локальной базы OpenCode V2: {error}")
