CREATE TABLE finzen.harness_fixture (
    code text PRIMARY KEY CHECK (btrim(code) <> ''),
    value text NOT NULL
);

INSERT INTO finzen.harness_fixture (code, value) VALUES ('template-sha256', :'fingerprint');
