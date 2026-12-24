import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import uuid


ROOT = Path(__file__).resolve().parents[1]
LIMIT = 2400
DIAGNOSTIC = re.compile(r"\b(error|warning):", re.IGNORECASE)
SETTINGS = (
    "PRODUCT_BUNDLE_IDENTIFIER", "IPHONEOS_DEPLOYMENT_TARGET", "SWIFT_VERSION",
    "SWIFT_DEFAULT_ACTOR_ISOLATION", "CURRENT_PROJECT_VERSION", "MARKETING_VERSION",
    "GENERATE_INFOPLIST_FILE", "ENABLE_TESTABILITY", "CODE_SIGN_STYLE",
)


def capture(command, log, separate=False):
    with log.open("wb") as output, log.with_suffix(".stderr").open("wb") as errors:
        result = subprocess.run(
            command, cwd=ROOT, stdout=output,
            stderr=errors if separate else subprocess.STDOUT,
        )
    return result.returncode if result.returncode >= 0 else 128 - result.returncode


def diagnostics(log, failed):
    unique = {"error": {}, "warning": {}}
    with log.open(errors="replace") as stream:
        for line in stream:
            match = DIAGNOSTIC.search(line)
            if match and not line.lstrip().startswith("|"):
                kind = match[1].lower()
                unique[kind][line.strip().replace(str(ROOT) + "/", "")] = None
    lines = [f"Уникальные строки: errors={len(unique['error'])} warnings={len(unique['warning'])}"]
    for messages in unique.values():
        lines.extend(message[:280] for message in list(messages)[:4])
    if failed and not unique["error"]:
        lines.append("Причина не определена по диагностике, проверь конец лога.")
    return lines


def report(bundle, folder, required, lines):
    lines.append(f"xcresult: {bundle}")
    for kind in ("summary", "tests"):
        path = folder / f"{kind}.json"
        code = capture(["xcrun", "xcresulttool", "get", "test-results", kind,
                        "--path", str(bundle)], path, separate=True)
        if code:
            lines.append(f"Нет данных {kind}: {path.with_suffix('.stderr')}")
            return code
    summary = json.loads((folder / "summary.json").read_text())
    counts = {key: summary[key] for key in
              ("totalTestCount", "passedTests", "failedTests", "skippedTests", "expectedFailures")}
    lines.append(" ".join(f"{key}={value}" for key, value in counts.items()))
    nodes = json.loads((folder / "tests.json").read_text())["testNodes"]
    cases = {}
    while nodes:
        node = nodes.pop()
        nodes.extend(node.get("children", []))
        if node["nodeType"] == "Test Case":
            identifier = node["nodeIdentifier"].removesuffix("()")
            cases.setdefault(identifier, []).append(node["result"])
    with (folder / "cases.tsv").open("w") as output:
        for name, results in sorted(cases.items()):
            output.write(f"{name}\t{','.join(results)}\n")
    invalid = []
    for name in dict.fromkeys(required):
        results = cases.get(name.removesuffix("()"), [])
        if not results or any(r != "Passed" for r in results):
            invalid.append(f"{name}: {','.join(results) or 'NOT_RUN'}")
    lines.append(f"Методы: {len(cases)} (cases.tsv). Обязательных: {len(set(required))}, проблем: {len(invalid)}")
    lines.extend(invalid[:5])
    lines.extend(f"{name}: {','.join(states)}" for name, states in
                 [(n, r) for n, r in cases.items() if any(s != 'Passed' for s in r)][:5])
    if not cases or not counts["totalTestCount"]:
        lines.append("Пустой прогон.")
        return 2
    if summary["result"] != "Passed" or counts["failedTests"] or invalid:
        return 2
    return 0


def xcode(args, folder, lines):
    device = args.device
    destination = "generic/platform=iOS" if device else "generic/platform=iOS Simulator"
    if args.sim:
        destination = f"platform=iOS Simulator,id={str(args.sim).upper()}"
    derived = folder / "DerivedData"
    command = ["xcodebuild", "-project", "FinancePOC.xcodeproj", "-scheme", "FinancePOC",
               "-configuration", args.configuration, "-destination", destination,
               "-derivedDataPath", str(derived)]
    if args.action == "settings":
        path = folder / "settings.json"
        code = capture(command + ["-showBuildSettings", "-json"], path, separate=True)
        if code:
            lines.extend(diagnostics(path.with_suffix(".stderr"), True))
            return code
        targets = json.loads(path.read_text())
        if not targets:
            return 2
        for target in targets:
            values = target["buildSettings"]
            lines.append(f"{target['target']}: " + " ".join(
                f"{key}={values[key]}" for key in SETTINGS if key in values))
        return 0

    log = folder / "xcodebuild.log"
    bundle = folder / "Tests.xcresult"
    if args.action == "test":
        command.extend(["-resultBundlePath", str(bundle)])
        command.extend(f"-only-testing:FinancePOCTests/{name}" for name in args.only)
    lines.append(f"Лог: {log}")
    code = capture(command + [args.action], log)
    build_failed = code != 0
    lines.append(f"xcodebuild exit={code} destination={destination} configuration={args.configuration}")
    platform = "iphoneos" if device else "iphonesimulator"
    app = derived / "Build/Products" / f"{args.configuration}-{platform}" / "FinancePOC.app"
    if args.action in ("build", "build-for-testing", "test") and not code:
        if not (app / "Info.plist").is_file():
            lines.append("Не найден ожидаемый FinancePOC.app/Info.plist")
            code = 2
        else:
            lines.append(f"App: {app}")
    if args.action == "test" and (not code or bundle.exists()):
        try:
            summary_code = report(bundle, folder, args.require, lines)
            code = code or summary_code
        except (OSError, ValueError, KeyError, TypeError) as error:
            lines.append(f"Не удалось разобрать xcresult: {str(error)[:200]}")
            code = code or 2
    lines.extend(diagnostics(log, build_failed))
    return code


def parse():
    parser = argparse.ArgumentParser(description="Сборка и проверка FinancePOC с кратким выводом")
    actions = parser.add_subparsers(dest="action", required=True)
    for name in ("build", "build-for-testing", "test", "analyze", "settings"):
        action = actions.add_parser(name)
        action.add_argument("--configuration", choices=["Debug", "Release"], default="Debug")
        destination = action.add_mutually_exclusive_group(required=name == "test")
        destination.add_argument("--sim", type=uuid.UUID)
        if name != "test":
            destination.add_argument("--device", action="store_true")
        else:
            action.set_defaults(device=False)
            action.add_argument("--only", action="append", default=[], metavar="SUITE[/METHOD]")
    summary = actions.add_parser("summary")
    summary.add_argument("bundle", type=Path)
    for action in (actions.choices["test"], summary):
        action.add_argument("--require", action="append", default=[], metavar="SUITE/METHOD")
    return parser.parse_args()


def main():
    args = parse()
    folder = Path(tempfile.mkdtemp(prefix="finance-ios-"))
    lines = [f"Артефакты: {folder}"]
    start = time.monotonic()
    try:
        if args.action == "summary":
            code = report(args.bundle.resolve(), folder, args.require, lines)
        else:
            code = xcode(args, folder, lines)
    except (OSError, ValueError, KeyError, TypeError) as error:
        lines.append(str(error)[:240])
        code = 2
    status = "FAIL" if code else "PASS"
    text = "\n".join([f"{args.action}: {status} exit={code} {time.monotonic() - start:.1f}s", *lines])
    (folder / "report.txt").write_text(text + "\n")
    print(text if len(text) <= LIMIT else text[:LIMIT - 30] + "\n… см. report.txt")
    return code


if __name__ == "__main__":
    sys.exit(main())
