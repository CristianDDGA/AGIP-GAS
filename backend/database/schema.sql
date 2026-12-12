-- Esquema de AGIP-GAS (Supabase / PostgreSQL). Es seguro ejecutarlo varias veces: `python database.py`.

CREATE TABLE IF NOT EXISTS usuarios (
    id                BIGSERIAL PRIMARY KEY,
    usuario           VARCHAR(20)  NOT NULL UNIQUE CHECK (usuario ~ '^[a-z0-9_]{3,20}$'),
    nombre            VARCHAR(60)  NOT NULL,
    rol               VARCHAR(10)  NOT NULL CHECK (rol IN ('admin', 'vendedor')),
    clave_hash        VARCHAR(255) NOT NULL,            -- scrypt: nunca la clave en texto
    activo            BOOLEAN      NOT NULL DEFAULT TRUE,
    intentos_fallidos INTEGER      NOT NULL DEFAULT 0 CHECK (intentos_fallidos >= 0),
    bloqueado_hasta   TIMESTAMPTZ,
    creado_en         TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- Un dispositivo = una sesión de un teléfono o de un navegador. Su token se revoca sin afectar a otros.
CREATE TABLE IF NOT EXISTS dispositivos (
    id            BIGSERIAL PRIMARY KEY,
    usuario_id    BIGINT       NOT NULL REFERENCES usuarios(id),
    nombre        VARCHAR(60)  NOT NULL,
    token_huella  CHAR(64)     NOT NULL UNIQUE,           -- SHA-256 del token: el token nunca se guarda
    expira_en     TIMESTAMPTZ,                             -- NULL = no caduca por tiempo (vendedores)
    revocado_en   TIMESTAMPTZ,
    creado_en     TIMESTAMPTZ  NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_dispositivos_usuario ON dispositivos (usuario_id);

-- Quién hizo qué. Nunca guarda claves, PIN ni tokens.
CREATE TABLE IF NOT EXISTS auditoria (
    id          BIGSERIAL PRIMARY KEY,
    usuario_id  BIGINT REFERENCES usuarios(id),
    accion      VARCHAR(40)  NOT NULL,
    detalle     VARCHAR(200) NOT NULL DEFAULT '',
    creado_en   TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- Supabase expone sus tablas por API automática: con RLS activo y sin políticas, esa API no las ve.
-- El backend se conecta con la cuenta de la base, que sí las usa.
ALTER TABLE usuarios     ENABLE ROW LEVEL SECURITY;
ALTER TABLE dispositivos ENABLE ROW LEVEL SECURITY;
ALTER TABLE auditoria    ENABLE ROW LEVEL SECURITY;
