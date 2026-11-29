# Políticas del backend

- Mantén las specs en `docs/specs/` cuando este repositorio sea el dueño. Revisa permisos sobre recursos personales por propietario y coordina los cambios HTTP mediante [OpenAPI](openapi.yaml).
- Toda migración tiene un identificador nuevo. Para corregir una versión ya aplicada, agrega otra migración. El desarrollador maneja la base compartida y realiza las escrituras en Git. El runner migra solo su infraestructura descartable.
- El runner crea una plantilla con Flyway y [fixtures versionados](../deploy/harness/fixtures.sql). Calcula su huella, crea un clon y confirma desde Spring que la prueba usa la base correcta con el rol de aplicación. Antes de escribir, las nuevas suites de integración deben verificar esas condiciones. Cada escenario genera sus datos, ejerce las restricciones reales y usa rollback cuando corresponde.
- Verifica las pruebas nuevas tanto solas como en la suite. Registra el comando exacto, la salida y la evidencia de regresión en la spec. Una ejecución fallida deja un directorio de evidencia para diagnóstico.
- Mantén `active` hasta contar con la evidencia completa y la aceptación del líder técnico.
