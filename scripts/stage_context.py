import argparse
from pathlib import Path
import re


STAGES = Path(__file__).resolve().parents[1] / "stages"
COMMON = ("Краткое задание", "Стратегия выполнения", "Ограничения")
CONTRACT = ("Контракт реализации", "Ревизия и владельцы", "API и поведение", "Матрица ID")
CHECKS = ("Критерии приёмки", "Сборка", "Автотесты", "Ревью", "UI на симуляторе")
MANUAL = ("Критерии приёмки", "Ручные испытания", "Оформление")
ROUTES = {
    "stage-executor": {"initial": CONTRACT + ("Реализация",), "recheck": CONTRACT + ("Исправление", "Реализация"), "manual": MANUAL},
    "stage-test-writer": {"initial": CONTRACT, "recheck": CONTRACT + ("Исправление",)},
    "stage-tester": {"initial": CONTRACT + CHECKS, "recheck": CONTRACT + CHECKS + ("Исправление",), "manual": MANUAL + ("Ревизия и владельцы",)},
    "ios-ui-tester": {"initial": ("UI на симуляторе",), "recheck": ("UI на симуляторе",)},
}


def headings(lines):
    fence = None
    for number, line in enumerate(lines, 1):
        if fence:
            if re.fullmatch(r" {0,3}" + fence[0] + "{" + str(len(fence)) + r",}\s*", line):
                fence = None
            continue
        marker = re.match(r" {0,3}(`{3,}|~{3,})", line)
        if marker:
            fence = marker[1]
            continue
        match = re.match(r"^(#{2,6})\s+(.+)$", line)
        if match:
            yield number, len(match[1]), match[2].strip()


def ranges(lines, role, phase):
    prefixes = ROUTES[role][phase]
    if role != "ios-ui-tester":
        prefixes += COMMON
    sections = list(headings(lines))
    selected = False
    for index, (start, depth, title) in enumerate(sections):
        if depth == 2 and title.startswith("Результаты и доказательства"):
            break
        owner = title.partition(" ")[0].strip("`")
        if owner in ROUTES or owner == "stage-planner":
            phases = set(re.findall(r"\b(initial|recheck|manual)\b", title))
            selected = owner == role and (not phases or phase in phases)
            if selected and not phases and role == "stage-executor":
                terms = {"initial": "реализац", "recheck": "исправлен", "manual": "ручн"}
                selected = terms[phase] in title.lower()
        elif depth <= 3:
            selected = title.startswith(prefixes)
        if selected:
            stop = sections[index + 1][0] if index + 1 < len(sections) else len(lines) + 1
            yield start, stop - start, title


def main():
    parser = argparse.ArgumentParser(description="Диапазоны read для плана этапа")
    parser.add_argument("stage", type=int)
    parser.add_argument("role", choices=ROUTES)
    parser.add_argument("phase", choices=("initial", "recheck", "manual"), default="initial", nargs="?")
    args = parser.parse_args()
    if args.phase not in ROUTES[args.role]:
        parser.error("Фаза не предусмотрена для этой роли")
    path = STAGES / f"stage-{args.stage:02d}.md"
    try:
        lines = path.read_text().splitlines()
    except OSError as error:
        parser.error(str(error))
    items = list(ranges(lines, args.role, args.phase))
    print(f"{path.name}: offset limit заголовок; журнал — отдельно по evidence")
    if not items:
        parser.error("Нет подходящих заголовков, используй grep по файлу этапа")
    for start, count, title in items[:25]:
        print(start, count, title[:72])
    if len(items) > 25:
        print("Индекс сокращён, уточни остальные заголовки через grep")


if __name__ == "__main__":
    main()
