"""Where the .NET SDK is, and how to run it. Shared by build.py and check.py."""
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def find_dotnet():
    """DOTNET_ROOT when that is set, and PATH otherwise."""
    root = os.environ.get("DOTNET_ROOT")
    if root:
        path = shutil.which("dotnet", path=root)
        if not path:
            sys.exit(f"DOTNET_ROOT is set to {root}, but dotnet is not there.")
        return path
    return shutil.which("dotnet") or sys.exit("Install the .NET 10 SDK, or set DOTNET_ROOT to its folder.")


def run(title, *command):
    print(f"\n== {title}", flush=True)
    code = subprocess.run([str(part) for part in command], cwd=HERE).returncode
    if code:
        sys.exit(f"\nFAILED: {title} (exit code {code})")
