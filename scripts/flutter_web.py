"""Run a Flutter web build or development session after checking the WHO tables."""

from pathlib import Path
import shutil
import subprocess
import sys


def main():
    commands = {"build": ["build", "web"], "run": ["run", "-d", "chrome"]}
    if len(sys.argv) < 2 or sys.argv[1] not in commands:
        sys.exit("Usage: python3 scripts/flutter_web.py {build|run} [Flutter options]")
    flutter = shutil.which("flutter")
    if not flutter:
        sys.exit("Flutter SDK not found on PATH.")
    dart = shutil.which("dart")
    if not dart:
        sys.exit("Dart SDK not found on PATH.")
    checker = Path(__file__).with_name("check_who_growth.dart")
    subprocess.run([dart, str(checker)], check=True)
    return subprocess.run([flutter, *commands[sys.argv[1]], *sys.argv[2:]]).returncode


if __name__ == "__main__":
    sys.exit(main())
