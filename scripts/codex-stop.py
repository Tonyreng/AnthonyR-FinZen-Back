import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile


backend = Path(__file__).resolve().parents[1]
workspace = backend.parent


def verify(command, log):
    try:
        process = subprocess.Popen(command, cwd=workspace, stdout=log,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        try:
            return process.wait(timeout=820) == 0
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=40)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait()
                print("Comprueba la limpieza del proyecto indicado en el registro.", file=log)
            print("Tiempo de espera del hook agotado.", file=log)
            return False
    except OSError as error:
        print(error, file=log)
        return False


def changed_code():
    for component in ("finzen-backend", "finzen-frontend"):
        repo = workspace / component
        for args in (("diff", "--name-only", "-z", "HEAD"),
                     ("ls-files", "--others", "--exclude-standard", "-z")):
            paths = subprocess.check_output(["git", "-C", str(repo), *args]).decode().split("\0")
            if any(path and not path.startswith("docs/") and not path.endswith(".md") for path in paths):
                return True
    return False


def main():
    event = json.load(sys.stdin)
    with tempfile.NamedTemporaryFile(mode="w", prefix="finzen-codex-stop-", suffix=".log", delete=False) as log:
        log_path = Path(log.name)
        command = [sys.executable, str(backend / "scripts/check-specs.py"), "--changed"]
        if selected := os.environ.get("FINZEN_SPEC"):
            command.extend(["--spec", selected])
        success = verify(command, log)
        try:
            if success and changed_code():
                success = verify([str(backend / "scripts/verify.sh"), "--smoke"], log)
        except (OSError, subprocess.CalledProcessError) as error:
            print(error, file=log)
            success = False

    if success:
        log_path.unlink()
        print(json.dumps({"systemMessage": "FinZen: controles de cierre ejecutados correctamente."}))
        return

    tail = "\n".join(log_path.read_text(errors="replace").splitlines()[-6:])
    reason = f"FinZen: hay un control de cierre pendiente o fallido. Registro: {log_path}\n{tail}"
    if event.get("stop_hook_active"):
        print(json.dumps({"systemMessage": reason}))
    else:
        print(json.dumps({"decision": "block", "reason": reason}))


if __name__ == "__main__":
    main()
