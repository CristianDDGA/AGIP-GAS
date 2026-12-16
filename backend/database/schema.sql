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

-- ---------------------------------------------------------------- precios y cuenta
-- Historial: nunca se edita ni se borra. El precio vigente es el de `vigente_desde` más reciente.
-- creado_por NULL = precio inicial del sistema.
CREATE TABLE IF NOT EXISTS precios (
    id               BIGSERIAL PRIMARY KEY,
    precio_centavos  INTEGER     NOT NULL CHECK (precio_centavos BETWEEN 1 AND 1000000),
    vigente_desde    TIMESTAMPTZ NOT NULL,
    creado_por       BIGINT REFERENCES usuarios(id),
    creado_en        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_precios_vigencia ON precios (vigente_desde DESC);

-- Precio inicial del negocio (USD 1.65), solo si aún no hay historial.
INSERT INTO precios (precio_centavos, vigente_desde, creado_por)
SELECT 165, '2026-01-01T00:00:00-05', NULL
WHERE NOT EXISTS (SELECT 1 FROM precios);

-- Historial de cuentas para transferencias. Igual que los precios: se agrega, no se edita.
CREATE TABLE IF NOT EXISTS cuentas_bancarias (
    id             BIGSERIAL PRIMARY KEY,
    banco          VARCHAR(60)  NOT NULL CHECK (length(banco) >= 2),
    tipo           VARCHAR(10)  NOT NULL CHECK (tipo IN ('Ahorros', 'Corriente')),
    numero         VARCHAR(30)  NOT NULL CHECK (numero ~ '^[0-9]{6,30}$'),
    titular        VARCHAR(100) NOT NULL CHECK (length(titular) >= 2),
    vigente_desde  TIMESTAMPTZ  NOT NULL,
    creado_por     BIGINT NOT NULL REFERENCES usuarios(id),
    creado_en      TIMESTAMPTZ  NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_cuentas_vigencia ON cuentas_bancarias (vigente_desde DESC);

-- ---------------------------------------------------------------- ventas
-- Un registro por cédula y día: las compras del mismo día se SUMAN aquí (máximo 4 tanques).
-- La fila de la hoja (hoja, fila) la abre la primera compra del día y pertenece al vendedor que la abrió.
CREATE TABLE IF NOT EXISTS registros_diarios (
    id           BIGSERIAL PRIMARY KEY,
    cedula       VARCHAR(10) NOT NULL CHECK (cedula ~ '^[0-9]{10}$'),
    fecha        DATE        NOT NULL,
    tanques      INTEGER     NOT NULL DEFAULT 0 CHECK (tanques BETWEEN 0 AND 4),
    vendedor_id  BIGINT      NOT NULL REFERENCES usuarios(id),
    hoja         INTEGER     NOT NULL CHECK (hoja BETWEEN 1 AND 100000),
    fila         INTEGER     CHECK (fila IS NULL OR fila BETWEEN 1 AND 20),  -- NULL: venta anulada, ya no está en la hoja
    fila_original INTEGER   CHECK (fila_original BETWEEN 1 AND 20),              -- dónde estaba antes de anularse
    creado_en    TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (cedula, fecha),                       -- una sola línea por cédula y día
    UNIQUE (vendedor_id, fecha, hoja, fila)       -- una fila de hoja no se ocupa dos veces
);

-- Cada compra (o anulación) es un evento. `id` lo genera el teléfono: reenviar la misma venta no la duplica.
CREATE TABLE IF NOT EXISTS ventas (
    id                 VARCHAR(36) PRIMARY KEY CHECK (id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'),
    registro_id        BIGINT      NOT NULL REFERENCES registros_diarios(id),
    vendedor_id        BIGINT      NOT NULL REFERENCES usuarios(id),
    dispositivo_id     BIGINT REFERENCES dispositivos(id),
    fecha_venta        DATE        NOT NULL,
    cantidad           INTEGER     NOT NULL CHECK (cantidad BETWEEN 1 AND 4),
    precio_centavos    INTEGER     NOT NULL CHECK (precio_centavos > 0),
    total_centavos     INTEGER     NOT NULL CHECK (total_centavos = precio_centavos * cantidad),
    forma_pago         VARCHAR(15) NOT NULL CHECK (forma_pago IN ('Efectivo', 'Transferencia')),
    recibida_en        TIMESTAMPTZ NOT NULL DEFAULT now(),
    anulada_en         TIMESTAMPTZ,
    requiere_revision  BOOLEAN     NOT NULL DEFAULT FALSE
);
CREATE INDEX IF NOT EXISTS ix_ventas_registro ON ventas (registro_id);
CREATE INDEX IF NOT EXISTS ix_ventas_vendedor_fecha ON ventas (vendedor_id, fecha_venta);

-- Foto del comprobante de transferencia. Se guarda aquí hasta confirmar la copia en Google Drive.
CREATE TABLE IF NOT EXISTS comprobantes (
    venta_id    VARCHAR(36) PRIMARY KEY REFERENCES ventas(id),
    sha256      CHAR(64)    NOT NULL,
    estado      VARCHAR(10) NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'subido')),
    drive_id    VARCHAR(100),
    creado_en   TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE precios            ENABLE ROW LEVEL SECURITY;
ALTER TABLE cuentas_bancarias  ENABLE ROW LEVEL SECURITY;
ALTER TABLE registros_diarios  ENABLE ROW LEVEL SECURITY;
ALTER TABLE ventas             ENABLE ROW LEVEL SECURITY;
ALTER TABLE comprobantes       ENABLE ROW LEVEL SECURITY;

-- La foto se guarda en la base hasta que Google Drive confirme la copia (después se vacía).
ALTER TABLE comprobantes ADD COLUMN IF NOT EXISTS contenido BYTEA;

-- Al anular, la venta sale de la hoja y las filas siguientes suben una posición (sin huecos en el papel).
-- Estas líneas hacen el cambio también en bases que ya existen. Se pueden ejecutar varias veces.
ALTER TABLE registros_diarios ALTER COLUMN fila DROP NOT NULL;
ALTER TABLE registros_diarios DROP CONSTRAINT IF EXISTS registros_diarios_fila_check;
ALTER TABLE registros_diarios ADD CONSTRAINT registros_diarios_fila_check CHECK (fila IS NULL OR fila BETWEEN 1 AND 20);
ALTER TABLE registros_diarios ADD COLUMN IF NOT EXISTS fila_original INTEGER CHECK (fila_original BETWEEN 1 AND 20);
UPDATE registros_diarios SET fila_original = fila, fila = NULL WHERE tanques = 0 AND fila IS NOT NULL;
