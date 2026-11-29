package com.finzen;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.UUID;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class IsolatedDatabaseIT {

    @BeforeAll
    static void verifyConnection(@Autowired JdbcTemplate database) {
        String id = System.getenv("FINZEN_HARNESS_ID");
        String fingerprint = System.getenv("FINZEN_TEMPLATE_FINGERPRINT");
        assertThat(id).matches("[0-9a-f]{24}");
        assertThat(fingerprint).matches("[0-9a-f]{64}");
        assertThat(database.queryForObject("SELECT current_database()", String.class))
                .isEqualTo("finzen_test_" + id);
        assertThat(database.queryForObject("SELECT current_user", String.class)).isEqualTo("finzen_app");
        assertThat(database.queryForObject("""
                SELECT value FROM finzen.harness_fixture WHERE code = 'template-sha256'
                """, String.class)).isEqualTo(fingerprint);
    }

    @Test
    void applicationRoleCannotChangeSchemaOrReadMigrationHistory(@Autowired JdbcTemplate database) {
        assertThat(database.queryForObject("""
                SELECT has_schema_privilege(current_user, 'finzen', 'USAGE')
                    AND NOT has_schema_privilege(current_user, 'finzen', 'CREATE')
                    AND NOT has_schema_privilege(current_user, 'flyway_history', 'USAGE')
                """, Boolean.class)).isTrue();
    }

    @Test
    @Transactional
    void applicationWritesRespectDatabaseConstraints(@Autowired JdbcTemplate database) {
        String code = UUID.randomUUID().toString();
        assertThat(database.update("INSERT INTO finzen.harness_fixture VALUES (?, ?)", code, "test"))
                .isEqualTo(1);
        assertThat(database.queryForObject("SELECT value FROM finzen.harness_fixture WHERE code = ?",
                String.class, code)).isEqualTo("test");
        assertThatThrownBy(() -> database.update("INSERT INTO finzen.harness_fixture VALUES (' ', 'test')"))
                .isInstanceOf(DataIntegrityViolationException.class);
    }
}
