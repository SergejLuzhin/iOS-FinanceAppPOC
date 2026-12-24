import shutil
import sys
import tempfile


def main():
    with tempfile.NamedTemporaryFile(prefix="finance-shell-", suffix=".log", delete=False) as log:
        shutil.copyfileobj(sys.stdin.buffer, log)
        size = log.tell()
        log.seek(0)
        print(f"Лог: {log.name} ({size} байт)")
        if size <= 2000:
            data = log.read()
        else:
            data = log.read(900)
            log.seek(-1100, 2)
            data += b"\n...\n" + log.read()
        print(data.decode(errors="replace"))


if __name__ == "__main__":
    main()
