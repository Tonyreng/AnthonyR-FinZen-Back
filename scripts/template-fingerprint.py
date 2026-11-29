import hashlib
from pathlib import Path


backend = Path(__file__).resolve().parents[1]
paths = [backend / name for name in ("Dockerfile", "pom.xml", "mvnw", "deploy/local/init-db.sql")]
for directory in (".mvn", "deploy/harness", "scripts", "src/main"):
    paths.extend(path for path in (backend / directory).rglob("*")
                 if path.is_file() and "__pycache__" not in path.parts and path.suffix != ".pyc")

fingerprint = hashlib.sha256()
for path in sorted(paths):
    fingerprint.update(path.relative_to(backend).as_posix().encode())
    fingerprint.update(b"\0")
    fingerprint.update(hashlib.sha256(path.read_bytes()).digest())
print(fingerprint.hexdigest())
