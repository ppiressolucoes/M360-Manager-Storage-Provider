-- Core Manager Storage Provider
-- Monitoramento global de uso — fase 1 (rascunho para revisão)
--
-- Não executar em produção antes de confrontar os pré-requisitos com o DDL real:
--   SHOW CREATE TABLE Config_API_IA;
--   SHOW CREATE TABLE Core_Storage_Provider;
--   SHOW CREATE TABLE Cloudinary_Usage;
-- Este script não altera essas tabelas nem contém credenciais.
-- Reutiliza Config_API_IA para Cloudinary e contas de API Cloudflare (IA/Storage).
-- Para Cloudflare R2, registry_table/registry_id apontam à linha Storage em Config_API_IA;
-- a evidência recebida mostra dsc_plataforma='cloudflare' tanto para IA quanto Storage.
-- Não selecionar a linha R2 só por dsc_plataforma: exigir discriminador não secreto validado
-- (por exemplo, finalidade explícita ou URL de serviço claramente tipada).
-- Core_Storage_Provider segue como referência operacional de buckets/uploads;
-- B2 mantém a linhagem para Core_Storage_Provider quando esse for seu cadastro vigente.
-- Não usa num_count, dsc_status, dth_acesso ou chaves como métricas de consumo.
-- provider_account_key é o identificador de escopo retornado/consultado pela API;
-- registry_table/registry_id guardam a linhagem para a conta API; storage_id liga o uso ao registro operacional.
-- dsc_plataforma sozinho não distingue Cloudflare Storage de Cloudflare IA.
-- A SP_Core_Storage_Reserva mostrou storage_id=11/provider=cloudflare_r2 (R2-02);
-- esse storage_id identifica a configuração de upload, não a credencial de Analytics.
-- A coleta dos providers deve continuar sendo feita pelas APIs oficiais.

CREATE TABLE IF NOT EXISTS Storage_Usage_Limit (
    provider_code VARCHAR(24) NOT NULL,
    provider_account_key VARCHAR(128) NOT NULL,
    metric_code VARCHAR(48) NOT NULL,
    period_code VARCHAR(40) NOT NULL,
    limit_value DECIMAL(30,6) NOT NULL,
    threshold_percent DECIMAL(5,2) NOT NULL DEFAULT 80.00,
    unit_code VARCHAR(24) NOT NULL,
    source_description VARCHAR(255) NULL,
    source_url VARCHAR(512) NULL,
    valid_from DATE NULL,
    valid_to DATE NULL,
    ind_ativo TINYINT(1) NOT NULL DEFAULT 1,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (provider_code, provider_account_key, metric_code, period_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS Storage_Usage_Current (
    provider_code VARCHAR(24) NOT NULL,
    provider_account_key VARCHAR(128) NOT NULL,
    account_alias VARCHAR(160) NOT NULL,
    registry_table VARCHAR(32) NULL,
    registry_id INT NULL,
    storage_id INT NULL,
    metric_code VARCHAR(48) NOT NULL,
    period_code VARCHAR(40) NOT NULL,
    metric_value DECIMAL(30,6) NULL,
    limit_value DECIMAL(30,6) NULL,
    percent_used DECIMAL(9,4) NULL,
    unit_code VARCHAR(24) NOT NULL,
    source_updated_at DATETIME NULL,
    collected_at DATETIME NOT NULL,
    read_status VARCHAR(24) NOT NULL,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (provider_code, provider_account_key, metric_code, period_code),
    KEY ix_storage_usage_current_collected (collected_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS Storage_Usage_History (
    snapshot_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    collection_id CHAR(36) NOT NULL,
    provider_code VARCHAR(24) NOT NULL,
    provider_account_key VARCHAR(128) NOT NULL,
    account_alias VARCHAR(160) NOT NULL,
    registry_table VARCHAR(32) NULL,
    registry_id INT NULL,
    storage_id INT NULL,
    metric_code VARCHAR(48) NOT NULL,
    period_code VARCHAR(40) NOT NULL,
    metric_value DECIMAL(30,6) NULL,
    limit_value DECIMAL(30,6) NULL,
    percent_used DECIMAL(9,4) NULL,
    unit_code VARCHAR(24) NOT NULL,
    source_updated_at DATETIME NULL,
    collected_at DATETIME NOT NULL,
    read_status VARCHAR(24) NOT NULL,
    PRIMARY KEY (snapshot_id),
    UNIQUE KEY uq_storage_usage_history_collection (
        collection_id, provider_code, provider_account_key, metric_code, period_code
    ),
    KEY ix_storage_usage_history_account_time (
        provider_code, provider_account_key, collected_at
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS Storage_Usage_Alert_State (
    provider_code VARCHAR(24) NOT NULL,
    provider_account_key VARCHAR(128) NOT NULL,
    metric_code VARCHAR(48) NOT NULL,
    period_code VARCHAR(40) NOT NULL,
    threshold_percent DECIMAL(5,2) NOT NULL DEFAULT 80.00,
    above_threshold TINYINT(1) NOT NULL DEFAULT 0,
    last_notified_at DATETIME NULL,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (provider_code, provider_account_key, metric_code, period_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Cloudinary já é coletado por API e gravado em Cloudinary_Usage.
-- A visão expõe créditos e métricas de uso existentes sem acessar chaves/segredos.
-- Somente créditos têm limite/percentual conhecido pelo export atual.
CREATE OR REPLACE VIEW vw_Storage_Usage_Cloudinary_Source AS
SELECT
    'CLOUDINARY' AS provider_code,
    CAST(c.id AS CHAR(128)) AS provider_account_key,
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)) AS account_alias,
    'CREDITS' AS metric_code,
    'ROLLING_30D' AS period_code,
    u.credit_used AS metric_value,
    u.credit_limit AS limit_value,
    COALESCE(u.credit_percent, 100.0 * u.credit_used / NULLIF(u.credit_limit, 0)) AS percent_used,
    'credits' AS unit_code,
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc) AS source_updated_at,
    u.checked_at AS collected_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END AS read_status
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'TRANSFORMATIONS',
    'API_REPORTED',
    u.transformation_usage,
    NULL,
    NULL,
    'count',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'BANDWIDTH_BYTES',
    'API_REPORTED',
    u.bandwidth_bytes,
    NULL,
    NULL,
    'bytes',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'STORAGE_BYTES',
    'API_REPORTED',
    u.storage_bytes,
    NULL,
    NULL,
    'bytes',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'RESOURCES',
    'API_REPORTED',
    u.resources,
    NULL,
    NULL,
    'count',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'DERIVED_RESOURCES',
    'API_REPORTED',
    u.derived_resources,
    NULL,
    NULL,
    'count',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'OBJECTS',
    'API_REPORTED',
    u.objects,
    NULL,
    NULL,
    'count',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'REQUESTS',
    'API_REPORTED',
    u.requests,
    NULL,
    NULL,
    'count',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1

UNION ALL

SELECT
    'CLOUDINARY',
    CAST(c.id AS CHAR(128)),
    COALESCE(NULLIF(u.cloud_name, ''), NULLIF(c.dsc_url_servico, ''), CONCAT('Cloudinary #', c.id)),
    'IMPRESSIONS',
    'API_REPORTED',
    u.impressions,
    NULL,
    NULL,
    'count',
    COALESCE(u.cloudinary_last_updated, u.date_requested_utc),
    u.checked_at,
    CASE
        WHEN u.api_id IS NULL THEN 'SEM_LEITURA'
        WHEN u.http_status IS NULL OR u.http_status < 200 OR u.http_status >= 300 THEN 'FALHA_COLETA'
        WHEN u.checked_at IS NULL THEN 'SEM_LEITURA'
        ELSE 'OK'
    END
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u ON u.api_id = c.id
WHERE c.dsc_plataforma = 'cloudinary'
  AND c.ind_ativo = 1;

CREATE OR REPLACE VIEW vw_Storage_Usage_Global AS
SELECT
    r.provider_code,
    r.provider_account_key,
    r.account_alias,
    r.metric_code,
    r.period_code,
    r.metric_value,
    COALESCE(l.limit_value, r.limit_value) AS limit_value,
    COALESCE(
        r.percent_used,
        100.0 * r.metric_value / NULLIF(COALESCE(l.limit_value, r.limit_value), 0)
    ) AS percent_used,
    COALESCE(l.threshold_percent, 80.00) AS threshold_percent,
    r.unit_code,
    r.source_updated_at,
    r.collected_at,
    r.read_status,
    CASE
        WHEN r.read_status <> 'OK' THEN r.read_status
        WHEN COALESCE(l.limit_value, r.limit_value) IS NULL
          OR COALESCE(l.limit_value, r.limit_value) <= 0 THEN 'SEM_LIMITE'
        WHEN COALESCE(
            r.percent_used,
            100.0 * r.metric_value / NULLIF(COALESCE(l.limit_value, r.limit_value), 0)
        ) >= COALESCE(l.threshold_percent, 80.00) THEN 'ACIMA_LIMIAR'
        ELSE 'OK'
    END AS alert_status
FROM (
    SELECT
        provider_code, provider_account_key, account_alias, metric_code, period_code,
        metric_value, limit_value, percent_used, unit_code, source_updated_at,
        collected_at, read_status
    FROM vw_Storage_Usage_Cloudinary_Source

    UNION ALL

    SELECT
        c.provider_code,
        c.provider_account_key,
        COALESCE(
            NULLIF(c.account_alias, ''),
            NULLIF(api.dsc_url_servico, ''),
            NULLIF(p.storage_alias, ''),
            NULLIF(p.account_email, ''),
            c.provider_account_key
        ),
        c.metric_code, c.period_code, c.metric_value, c.limit_value, c.percent_used, c.unit_code,
        c.source_updated_at, c.collected_at, c.read_status
    FROM Storage_Usage_Current c
    LEFT JOIN Config_API_IA api
        ON c.registry_table = 'CONFIG_API_IA'
       AND c.registry_id = api.id
    LEFT JOIN Core_Storage_Provider p
        ON p.storage_id = COALESCE(
            c.storage_id,
            CASE WHEN c.registry_table = 'CORE_STORAGE_PROVIDER' THEN c.registry_id END
        )
    WHERE c.provider_code IN ('CLOUDFLARE_R2', 'BACKBLAZE_B2')
      AND (
          (c.registry_table = 'CONFIG_API_IA' AND (api.id IS NULL OR api.ind_ativo = 1))
          OR (c.registry_table = 'CORE_STORAGE_PROVIDER' AND (p.storage_id IS NULL OR p.ind_ativo = 1))
          OR c.registry_table IS NULL
      )

    UNION ALL

    SELECT
        'CLOUDINARY', '', 'Nenhuma conta ativa', 'SEM_LEITURA', 'N/A',
        NULL, NULL, NULL, 'n/a', NULL, NULL, 'PENDENTE_CONFIG'
    FROM DUAL
    WHERE NOT EXISTS (
        SELECT 1 FROM Config_API_IA
        WHERE dsc_plataforma = 'cloudinary' AND ind_ativo = 1
    )

    UNION ALL

    SELECT
        'CLOUDFLARE_R2', '', 'Aguardando cadastro da conta', 'SEM_LEITURA', 'N/A',
        NULL, NULL, NULL, 'n/a', NULL, NULL, 'PENDENTE_CONFIG'
    FROM DUAL
    WHERE NOT EXISTS (
        SELECT 1 FROM Storage_Usage_Current
        WHERE provider_code = 'CLOUDFLARE_R2'
    )

    UNION ALL

    SELECT
        'BACKBLAZE_B2', '', 'Aguardando cadastro da conta', 'SEM_LEITURA', 'N/A',
        NULL, NULL, NULL, 'n/a', NULL, NULL, 'PENDENTE_CONFIG'
    FROM DUAL
    WHERE NOT EXISTS (
        SELECT 1 FROM Storage_Usage_Current
        WHERE provider_code = 'BACKBLAZE_B2'
    )
) r
LEFT JOIN Storage_Usage_Limit l
    ON l.provider_code = r.provider_code
   AND l.provider_account_key = r.provider_account_key
   AND l.metric_code = r.metric_code
   AND l.period_code = r.period_code
   AND l.ind_ativo = 1
   AND (l.valid_from IS NULL OR l.valid_from <= CURRENT_DATE())
   AND (l.valid_to IS NULL OR l.valid_to >= CURRENT_DATE());

DROP PROCEDURE IF EXISTS SP_Storage_Usage_Report_Global;

DELIMITER $$
CREATE PROCEDURE SP_Storage_Usage_Report_Global()
SQL SECURITY INVOKER
READS SQL DATA
BEGIN
    SELECT
        provider_code,
        provider_account_key,
        account_alias,
        metric_code,
        period_code,
        metric_value,
        limit_value,
        percent_used,
        threshold_percent,
        unit_code,
        source_updated_at,
        collected_at,
        read_status,
        alert_status
    FROM vw_Storage_Usage_Global
    ORDER BY
        CASE provider_code
            WHEN 'CLOUDINARY' THEN 1
            WHEN 'CLOUDFLARE_R2' THEN 2
            WHEN 'BACKBLAZE_B2' THEN 3
            ELSE 4
        END,
        account_alias,
        metric_code,
        period_code;
END$$
DELIMITER ;

-- Consulta alternativa sem procedure:
-- SELECT * FROM vw_Storage_Usage_Global
-- ORDER BY provider_code, account_alias, metric_code, period_code;
