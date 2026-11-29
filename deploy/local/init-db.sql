\getenv app_password SPRING_DATASOURCE_PASSWORD
\getenv migrator_password SPRING_FLYWAY_PASSWORD

BEGIN;

CREATE ROLE finzen_app LOGIN PASSWORD :'app_password';
CREATE ROLE finzen_migrator LOGIN PASSWORD :'migrator_password';

CREATE SCHEMA finzen AUTHORIZATION finzen_migrator;
CREATE SCHEMA flyway_history AUTHORIZATION finzen_migrator;

COMMIT;
