# Guía del backend de FinZen

El backend usa Java 27, Spring Boot 4.2.0, Spring MVC y PostgreSQL 19. Se ejecuta como un monolito modular. La base actual expone una comprobación de disponibilidad y aplica las migraciones al arrancar. Los módulos de negocio se incorporarán con los casos de uso.

| Ruta | Responsabilidad |
| --- | --- |
| `src/main/java/` | Paquetes por dominio. Cada módulo reúne sus controladores, DTO, servicios, entidades y repositorios según los necesite. |
| `src/main/resources/db/migration/` | Migraciones SQL versionadas para Flyway. |
| `src/test/` | Pruebas de integración con PostgreSQL y futuras suites de dominio y API. |
| `deploy/local/` | Manifiestos de Compose y Nginx y preparación inicial de PostgreSQL. |
| `deploy/harness/` | Compose y fixtures del runner aislado. |
| `deploy/prod/` | Ubicación prevista para la configuración de producción. |
| `Dockerfile` | Compilación con Maven y empaquetado en una imagen de ejecución Java. |

## Límites de los módulos

- Los controladores reciben la identidad autenticada, validan el formato de los DTO y asignan las respuestas HTTP. Los DTO definen el contrato que consume el cliente.
- Los servicios ejecutan casos de uso, verifican la propiedad de los recursos y delimitan las transacciones. Un módulo accede a las operaciones de otro a través de sus servicios.
- Los repositorios encapsulan consultas y persistencia mediante Spring Data JPA. Las consultas de recursos personales se acotan al propietario. La paginación de movimientos mantiene un orden estable por fecha e identificador.

## Persistencia, verificación y publicación

Las comprobaciones actuales cubren la compilación, el arranque con PostgreSQL y las migraciones. Las futuras pruebas de integración usarán una base separada para verificar la autorización, la precisión de los importes y la atomicidad de las operaciones. Cuando se incorporen escrituras idempotentes, se probarán los reintentos concurrentes y la respuesta `409 Conflict` al reutilizar una clave con datos distintos.

Las plantillas `.env.example` y `.env.db.example` describen la configuración de la API y de PostgreSQL. Las credenciales locales quedan fuera de Git y del contexto de construcción. La publicación generará una imagen identificada por versión y digest tras superar las pruebas. Los cambios de esquema documentan sus condiciones de actualización y compatibilidad con la versión anterior de la API.

## Desarrollo local

- Ejecuta `./mvnw verify` con JDK 27 desde este repositorio para compilar y verificar el proyecto. En Windows, usa `mvnw.cmd verify`.
- Para ejecutar la API con PostgreSQL y Nginx, sigue `FinZen/docs/entorno-local.md`. También puedes usar `./mvnw spring-boot:run` con un PostgreSQL accesible desde el equipo, los roles y esquemas de `deploy/local/init-db.sql` ya preparados y las variables de `.env.example` exportadas con la URL JDBC del entorno.
- `GET /api/actuator/health/readiness` responde con el estado de disponibilidad y comprueba la conexión con PostgreSQL. Flyway aplica las migraciones con su propio rol durante el arranque. El rol de ejecución dispone de acceso a los datos de aplicación y el historial de Flyway vive en un esquema separado.

Las propiedades `flyway.version` y `postgresql.version` del `pom.xml` fijan las versiones de Flyway y del controlador JDBC. Al modificarlas, verifica tanto el arranque sobre un volumen nuevo como la validación del historial de migraciones sobre un volumen existente. Con PostgreSQL 19, Flyway 13.13.0 emite un aviso porque su verificación oficial llega a PostgreSQL 18. Las comprobaciones locales de FinZen cubren ambos recorridos en PostgreSQL 19.

## Harness y specs

`./scripts/verify.sh` ejecuta Maven y las pruebas de integración sobre un clon de PostgreSQL descartable. Usa `./scripts/verify.sh --test IsolatedDatabaseIT` para ejecutar solo esa clase, o `./scripts/verify.sh --smoke` para añadir el frontend servido y Chromium. Consulta las [políticas](politicas.md), el [contrato HTTP](openapi.yaml) y la [spec del harness](specs/SDD-001-harness.md).
