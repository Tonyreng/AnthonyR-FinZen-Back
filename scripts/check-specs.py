import argparse
from pathlib import Path
import re
import subprocess


SPEC_ID = r"[A-Z][A-Z0-9]*-[0-9]{3,}"
SECTIONS = (
    "Objetivo", "Alcance y exclusiones", "Actores, permisos y precondiciones",
    "Flujos y errores", "Contratos, datos y compatibilidad", "Criterios de aceptación",
    "Plan de validación", "Evidencia y aceptación",
)
COMPONENTS = {"finzen-backend", "finzen-frontend"}


def git_paths(repo, *arguments):
    output = subprocess.check_output(["git", "-C", str(repo), *arguments])
    return set(output.decode().split("\0")) - {""}


def ids(section, pattern, path):
    result = []
    for line in section.splitlines():
        if line.startswith("- CA-"):
            match = re.fullmatch(pattern, line)
            if match is None:
                raise ValueError(f"{path}: criterio o evidencia mal formado: {line}")
            result.append(match[1])
    if len(set(result)) != len(result):
        raise ValueError(f"{path}: hay criterios repetidos en una sección")
    return set(result)


def load_spec(path, owner):
    name = re.fullmatch(rf"({SPEC_ID})(?:-[a-z0-9]+)*\.md", path.name)
    if not name:
        raise ValueError(f"{path}: nombre de spec inválido")
    header, *parts = re.split(r"^## (.+)$", path.read_text(), flags=re.MULTILINE)
    headings = parts[::2]
    sections = dict(zip(headings, parts[1::2]))
    if len(sections) != len(headings) or any(not sections.get(key, "").strip() for key in SECTIONS):
        raise ValueError(f"{path}: faltan secciones obligatorias o hay encabezados repetidos")

    fields = {}
    for key, value in re.findall(r"^([A-Za-z-]+):[ \t]*(\S[^\n]*)$", header, flags=re.MULTILINE):
        if key in fields:
            raise ValueError(f"{path}: metadato repetido: {key}")
        fields[key] = value.strip()

    affected = {item.strip() for item in fields.get("Affected", "").split(",")}
    status = fields.get("Status")
    if status not in {"draft", "active", "implemented", "superseded"}:
        raise ValueError(f"{path}: estado inválido")
    if fields.get("Owner") != owner or owner not in affected or not affected <= COMPONENTS:
        raise ValueError(f"{path}: dueño o repositorios impactados inválidos")
    if status in {"active", "implemented"} and fields.get("Approved-by") in {None, "pending", "-"}:
        raise ValueError(f"{path}: falta registrar la autorización de implementación")

    criteria = ids(sections[SECTIONS[5]], r"- (CA-\d{2,})\s+\S.+", path)
    plan = ids(sections[SECTIONS[6]], r"- (CA-\d{2,})\s*\|\s*([^|]+)\|\s*\S.*", path)
    if not criteria or criteria != plan:
        raise ValueError(f"{path}: cada criterio debe tener un plan y una condición de fallo")

    human = fields.get("Human-acceptance", "")
    if human != "pending" and not re.fullmatch(r"accepted by .+ \| .+", human):
        raise ValueError(f"{path}: aceptación humana ausente o sin referencia")
    evidence = ids(sections[SECTIONS[7]], r"- (CA-\d{2,})\s*\|\s*\S.*", path)
    if not evidence <= criteria:
        raise ValueError(f"{path}: evidencia con criterios desconocidos")
    if status == "implemented" and (human == "pending" or evidence != criteria):
        raise ValueError(f"{path}: implemented requiere evidencia por criterio y aceptación humana")

    replacement = fields.get("Superseded-by")
    if status == "superseded" and (not replacement or not re.fullmatch(SPEC_ID, replacement) or replacement == name[1]):
        raise ValueError(f"{path}: superseded requiere una spec sucesora distinta")
    return name[1], (status, affected, replacement)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--workspace", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--changed", action="store_true", help="considerar cambios locales en ambos repositorios")
    parser.add_argument("--spec", help="spec seleccionada para el cambio")
    parser.add_argument("--component", choices=sorted(COMPONENTS), help="repositorio revisado en CI")
    parser.add_argument("--base", help="revisión base para comprobar migraciones y detectar cambios")
    parser.add_argument("--pr", action="store_true", help="exigir una spec explícita para los cambios del PR")
    args = parser.parse_args()
    specs = {}
    changed = set()
    try:
        for component in sorted(COMPONENTS):
            repo = args.workspace / component
            if not (repo / "AGENTS.md").is_file():
                raise ValueError(f"falta el checkout con harness de {component}")
            for path in sorted((repo / "docs/specs").glob("*.md")):
                name, data = load_spec(path, component)
                if name in specs:
                    raise ValueError(f"ID repetido: {name}")
                specs[name] = data
            if args.changed:
                paths = git_paths(repo, "diff", "--name-only", "-z", "HEAD", "--")
                paths |= git_paths(repo, "ls-files", "--others", "--exclude-standard", "-z")
            elif args.pr and args.base and component == args.component:
                paths = git_paths(repo, "diff", "--name-only", "-z", args.base, "HEAD", "--")
            else:
                continue
            if any(not path.startswith("docs/") and not path.endswith(".md") for path in paths):
                changed.add(component)

        for name, (status, _, replacement) in specs.items():
            if status == "superseded" and replacement not in specs:
                raise ValueError(f"{name}: falta su sucesora {replacement}")
        if args.spec:
            chosen = specs.get(args.spec)
            if chosen is None or chosen[0] not in {"active", "implemented"} or not changed <= chosen[1]:
                raise ValueError(f"{args.spec}: la spec debe estar activa o implementada y cubrir los cambios")
        elif changed:
            candidates = [name for name, (status, affected, _) in specs.items()
                          if status == "active" and changed <= affected]
            if not args.changed or len(candidates) != 1:
                raise ValueError("indica una spec aprobada para el cambio (FINZEN_SPEC local o Spec: ID en el PR)")

        backend = args.workspace / "finzen-backend"
        base = "HEAD" if args.changed else args.base if args.component == "finzen-backend" else None
        if base:
            migrations = ["--", "src/main/resources/db/migration/"]
            refs = [base] if args.changed else [base, "HEAD"]
            modified = git_paths(backend, "diff", "--name-only", "--no-renames",
                                 "--diff-filter=DMT", "-z", *refs, *migrations)
            if modified:
                raise ValueError("agrega una migración nueva; se cambió historial versionado: " + ", ".join(sorted(modified)))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"SDD FAIL: {error}\n")

    print(f"SDD OK: {len(specs)} specs válidas.")


if __name__ == "__main__":
    main()
