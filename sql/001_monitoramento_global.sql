-- Core Manager Storage Provider
-- Auditoria somente leitura para preparar o relatório global.
--
-- Fonte de credenciais/API: Config_API_IA.
-- Fonte operacional de storage, cotas e comportamento de uso: Core_Storage_Provider,
-- conforme informado pelo usuário. Não criar estruturas paralelas antes de localizar
-- as colunas/tabelas e procedures que já persistem as métricas e o histórico.
--
-- A SP_Core_Storage_Reserva confirma R2-02 em storage_id=11, provider=cloudflare_r2.
-- Essa rotina registra reserva/seleção; consultar também a rotina que atualiza
-- dsc_status e quaisquer leituras de quota/uso após a chamada aos providers.
--
-- Não retorna dsc_api_key, dsc_api_secret, credential_ref ou reservation_token.
-- Não altera tabelas, procedures, workflows ou dados.

-- 1) Estado e comportamento operacional atuais do cadastro de storage.
SELECT
    storage_id,
    provider,
    storage_driver,
    storage_alias,
    bucket_name,
    dsc_status,
    dth_acesso,
    dth_bloqueio_ate,
    dth_reserva_ate,
    num_count,
    prioridade,
    ind_ativo,
    created_at,
    updated_at
FROM Core_Storage_Provider
ORDER BY provider, prioridade, storage_id;

-- 2) Contas de API registradas, sem consultar nem retornar credenciais.
-- cloudflare pode conter entradas de IA e Storage; o id/finalidade deve ser mapeado.
SELECT
    id,
    dsc_plataforma,
    ind_ativo,
    dth_acesso,
    dth_bloqueio_ate,
    dsc_status,
    num_count
FROM Config_API_IA
WHERE LOWER(dsc_plataforma) IN ('cloudinary', 'cloudflare')
ORDER BY dsc_plataforma, id;

-- 3) Relatório de uso Cloudinary aceito pelo usuário.
-- O fluxo "FLUXO | Cloudinary Gestão de Contas" é a rotina confirmada que consulta
-- a API e atualiza a leitura corrente em Cloudinary_Usage por api_id.
-- status_legado vem do cadastro da conta; status_operacional vem da leitura de uso.
-- STATUS DE USABILIDADE CLOUDINARY
SELECT
    c.id AS api_id,
    c.dsc_url_servico AS cloud_name,
    c.dsc_email_cad AS account_email,
    c.dsc_status AS status_legado,
    u.checked_at,
    u.status_operacional,
    u.credit_used,
    u.credit_limit,
    u.credit_percent,
    u.credit_available,
    u.transformation_usage,
    u.bandwidth_bytes,
    u.storage_bytes,
    u.http_status
FROM Config_API_IA c
LEFT JOIN Cloudinary_Usage u
    ON u.api_id = c.id
WHERE c.ind_ativo = 1
  AND c.dsc_plataforma = 'cloudinary'
ORDER BY c.dth_acesso ASC, c.id;

-- 4) Localizar tabelas existentes de uso, quota e histórico no schema atual.
SELECT
    TABLE_NAME
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE()
  AND (
      LOWER(TABLE_NAME) LIKE '%usage%'
      OR LOWER(TABLE_NAME) LIKE '%quota%'
      OR LOWER(TABLE_NAME) LIKE '%histor%'
      OR LOWER(TABLE_NAME) LIKE '%monitor%'
  )
ORDER BY TABLE_NAME;

-- Após localizar a rotina que persiste o uso, consultar sua definição:
-- SHOW CREATE PROCEDURE <procedure_name>;
