# SDD-001 · Harness de desarrollo y verificación

Status: implemented
Owner: finzen-backend
Affected: finzen-backend, finzen-frontend
Approved-by: solicitud explícita del desarrollador para incorporar el harness
Human-acceptance: accepted by Anthony Rengifo | 2026-11-29, confirmación en la sesión de Codex del recorrido en escritorio y ancho móvil

## Objetivo

Demostrar el flujo SDD con la disponibilidad de FinZen desde el navegador hasta PostgreSQL.

## Alcance y exclusiones

Incluye las instrucciones de agentes, las specs, los runners, el control de cierre y CI. Quedan fuera los casos de uso financieros, el despliegue y la configuración de los remotos.

## Actores, permisos y precondiciones

El agente implementa con autorización. El runner crea un proyecto Docker descartable, migra con `finzen_migrator` y verifica la conexión del producto como `finzen_app`. El desarrollador conserva las escrituras en Git y el líder técnico acepta el flujo. Se requiere Docker Compose y un checkout de ambos repositorios para el smoke.

## Flujos y errores

El navegador carga `/` por Nginx y consulta `GET /api/actuator/health/readiness`. Nginx reenvía la ruta sin cambiarla a Spring. La respuesta esperada es `200` con `status: UP`, y la pantalla informa la conexión. Una aserción incumplida, una dependencia ausente o una limpieza incompleta dejan visible el fallo.

## Contratos, datos y compatibilidad

El [contrato HTTP de disponibilidad](../openapi.yaml) describe la ruta y sus respuestas. El flujo es anónimo y de solo lectura. La suite del backend verifica la identidad, la procedencia del clon, el historial Flyway y una restricción del esquema usando datos descartables.

## Criterios de aceptación

- CA-01 El runner aplica las migraciones en una plantilla descartable y la suite opera sobre un clon con permisos de aplicación.
- CA-02 Chromium abre la entrada servida y confirma disponibilidad y resultado visible en escritorio y móvil.
- CA-03 Una regresión inducida en una copia descartable falla y el runner elimina solo los recursos de la ejecución.
- CA-04 La validación de specs exige trazabilidad entre criterios, pruebas y evidencia humana. El hook reporta una comprobación fallida.
- CA-05 El equipo puede reproducir los comandos locales y CI ejecuta los mismos runners cuando dispone de ambos repositorios.

## Plan de validación

- CA-01 | `./scripts/verify.sh --test IsolatedDatabaseIT` y `./scripts/verify.sh` | Falla si el rol, la base efectiva, Flyway o la restricción son incorrectos.
- CA-02 | `./scripts/verify.sh --smoke` y aceptación humana desde el navegador | Falla si la respuesta pública o el estado visible difieren en cualquier tamaño.
- CA-03 | `./scripts/prove-harness.sh` | Falla si la mutación pasa, el artefacto restaurado falla o quedan recursos de la ejecución.
- CA-04 | Validador de specs, casos inválidos y ejecución del handler `Stop` | Falla si una spec inválida o un control roto se informa como verde.
- CA-05 | Ejecutar runners desde los checkouts y consultar los checks de GitHub | Falla si un comando requerido falla o la integración carece del repositorio consumidor.

## Evidencia y aceptación

- CA-01 | `./scripts/verify.sh --test IsolatedDatabaseIT` y `./scripts/verify.sh` devolvieron `Tests run: 2, Failures: 0, Errors: 0, Skipped: 0` y `Limpieza OK`. Las migraciones se aplicaron en infraestructura descartable.
- CA-02 | `./scripts/verify.sh --smoke` devolvió `2 passed` en Chromium de escritorio y móvil. El desarrollador confirmó el resultado visible en ambos tamaños el 29 de noviembre de 2026.
- CA-03 | `./scripts/prove-harness.sh` devolvió `Fallo controlado OK: dos aserciones detectaron la regresión y la ejecución se limpió.` El artefacto restaurado devolvió `2 passed` y `Limpieza OK`. La ejecución roja conservó trazas y capturas.
- CA-04 | `python3 scripts/test-check-specs.py` devolvió `Ran 4 tests` y `OK`. `check-specs.py --changed` rechazó una edición de `V1` en una copia descartable. El handler `Stop` pidió continuar con `FINZEN_SPEC=SDD-999`, reportó el fallo persistente en la segunda llamada y devolvió `FinZen: controles de cierre ejecutados correctamente.` con `SDD-001`. El desarrollador confirmó que aceptó el hook el 29 de noviembre de 2026.
- CA-05 | `finzen-frontend/scripts/verify.sh` devolvió `Frontend OK: tipos y artefacto estático compilados con pnpm.` En copias limpias de ambos repositorios sin `.env`, `finzen-backend/scripts/ci-verify.sh finzen-backend` y `finzen-backend/scripts/ci-verify.sh finzen-frontend` devolvieron `SDD OK`, `2 passed` y `Limpieza OK`. Actionlint validó los dos workflows. El 29 de noviembre de 2026 el desarrollador confirmó que ambos workflows pasaron en GitHub Actions tras configurar el repositorio vecino.

### Aceptación humana y cierre

El desarrollador aceptó el recorrido como visitante en `http://127.0.0.1:8080`, con el estado «API conectada a PostgreSQL.» visible en escritorio y ancho móvil. La ruta de disponibilidad desde ese mismo origen devolvió `200` con `{"status":"UP"}` en la comprobación local. La spec pasó a `implemented` tras la confirmación de la autorización del hook `Stop`.

### Entrega

Los cambios quedan en el árbol de trabajo de ambos repositorios. Revisa `git status --short` y `git diff` en cada uno y abre los archivos nuevos antes de agregarlos. La documentación común y la configuración de Codex en la raíz forman parte del workspace.

```sh
git -C finzen-backend add --all
git -C finzen-backend commit -m "Añadir harness SDD y verificación aislada del backend"
git -C finzen-frontend add --all
git -C finzen-frontend commit -m "Añadir harness SDD y verificación del frontend en navegador"
```
