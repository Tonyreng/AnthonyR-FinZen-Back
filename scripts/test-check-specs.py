from pathlib import Path
import runpy
import tempfile
import unittest


load_spec = runpy.run_path(str(Path(__file__).with_name("check-specs.py")))["load_spec"]
SPEC = """# TEST-001 · Spec de ejemplo

Status: active
Owner: finzen-backend
Affected: finzen-backend
Approved-by: desarrollador
Human-acceptance: pending

## Objetivo
Comprobar la trazabilidad.
## Alcance y exclusiones
Una prueba.
## Actores, permisos y precondiciones
Un visitante.
## Flujos y errores
Debe responder 200.
## Contratos, datos y compatibilidad
El contrato de disponibilidad.
## Criterios de aceptación
- CA-01 Se recibe una respuesta 200.
## Plan de validación
- CA-01 | Ejecutar smoke | Falla si se recibe otra respuesta.
## Evidencia y aceptación
Pendiente.
"""


class SpecGateTest(unittest.TestCase):
    def read_spec(self, content):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "TEST-001-ejemplo.md"
            path.write_text(content)
            return load_spec(path, "finzen-backend")

    def test_active_spec_is_valid(self):
        self.assertEqual(self.read_spec(SPEC), ("TEST-001", ("active", {"finzen-backend"}, None)))

    def test_missing_criterion_mapping_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "cada criterio debe tener un plan"):
            self.read_spec(SPEC.replace("- CA-01 | Ejecutar smoke", "- CA-02 | Ejecutar smoke"))

    def test_implementation_requires_human_acceptance_and_evidence(self):
        implemented = SPEC.replace("Status: active", "Status: implemented")
        with self.assertRaisesRegex(ValueError, "implemented requiere evidencia"):
            self.read_spec(implemented)
        accepted = implemented.replace("Human-acceptance: pending", "Human-acceptance: accepted by Ana | acta 1")
        with self.assertRaisesRegex(ValueError, "implemented requiere evidencia"):
            self.read_spec(accepted)
        self.assertEqual(self.read_spec(accepted + "- CA-01 | smoke OK\n")[1][0], "implemented")

    def test_active_spec_requires_approval(self):
        with self.assertRaisesRegex(ValueError, "autorización de implementación"):
            self.read_spec(SPEC.replace("Approved-by: desarrollador", "Approved-by: pending"))


if __name__ == "__main__":
    unittest.main()
