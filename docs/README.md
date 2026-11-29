# Guía del backend de FinZen

El backend es una API REST en Java 25 con Spring Boot, Spring MVC y PostgreSQL. Se despliega como un monolito modular.

| Ruta | Responsabilidad |
| --- | --- |
| `src/main/java/` | Paquetes por dominio. Cada módulo reúne sus controladores, DTO, servicios, entidades y repositorios según los necesite. |
| `src/main/resources/db/migration/` | Migraciones SQL versionadas para Flyway. |
| `src/test/` | Ubicación prevista para las pruebas de dominio, de API y de integración con PostgreSQL. |
| `deploy/local/` | Manifiestos de Compose y Nginx y preparación inicial de PostgreSQL. |
| `deploy/prod/` | Ubicación prevista para la configuración de producción. |
| `Dockerfile` | Compilación con Maven y empaquetado en una imagen de ejecución Java. |

## Límites de los módulos

- Los controladores reciben la identidad autenticada, validan el formato de los DTO y asignan las respuestas HTTP. Los DTO definen el contrato que consume el cliente.
- Los servicios ejecutan casos de uso, verifican la propiedad de los recursos y delimitan las transacciones. Un módulo accede a las operaciones de otro a través de sus servicios.
- Los repositorios encapsulan consultas y persistencia mediante Spring Data JPA. Las consultas de recursos personales se acotan al propietario. La paginación de movimientos mantiene un orden estable por fecha e identificador.

## Persistencia, verificación y publicación

Las pruebas de integración usan una base PostgreSQL separada y verifican las migraciones, la autorización, la conservación exacta de importes y la atomicidad de las operaciones que escriben varios movimientos. Para una escritura idempotente, guardar la clave y el resultado en la misma transacción permite devolver el resultado original ante una repetición con los mismos datos. Reutilizar la clave con datos distintos devuelve `409 Conflict`. La unicidad se verifica también con solicitudes concurrentes.

Las plantillas `.env.example` y `.env.db.example` describen la configuración de la API y de PostgreSQL. Las credenciales locales quedan fuera de Git y del contexto de construcción. La publicación generará una imagen identificada por versión y digest tras superar las pruebas. Los cambios de esquema documentan sus condiciones de actualización y compatibilidad con la versión anterior de la API.

## Desarrollo local

- Ejecuta `./mvnw verify` con JDK 25 desde este repositorio para compilar y verificar el proyecto. En Windows, usa `mvnw.cmd verify`.
- Para ejecutar la API con PostgreSQL y Nginx, sigue `FinZen/docs/entorno-local.md`. También puedes usar `./mvnw spring-boot:run` con un PostgreSQL accesible desde el equipo, los roles y esquemas de `deploy/local/init-db.sql` ya preparados y las variables de `.env.example` exportadas con la URL JDBC del entorno.
- `GET /api/actuator/health/readiness` responde con el estado de disponibilidad y comprueba la conexión con PostgreSQL. Flyway aplica las migraciones con su propio rol durante el arranque. El rol de ejecución dispone de acceso a los datos de aplicación y el historial de Flyway vive en un esquema separado.
