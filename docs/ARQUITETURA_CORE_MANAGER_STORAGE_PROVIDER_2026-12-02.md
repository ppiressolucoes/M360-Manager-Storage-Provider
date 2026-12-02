# Arquitetura e estrutura do Core Manager Storage Provider

Atualizado em 02/12/2026. Registro consolidado a partir dos schemas, exports, capturas e definições de procedures fornecidos pelo usuário. Não representa leitura direta do banco nem validação do n8n/Workers em produção.

## Responsabilidade dos componentes

- Config_API_IA: cadastro e origem das credenciais das APIs, inclusive Cloudinary e Cloudflare. As credenciais não devem ser exibidas em relatórios nem copiadas para novos registros.
- Core_Storage_Provider: cadastro operacional dos storages e fonte oficial indicada pelo usuário para cotas e comportamento de uso do storage.
- Cloudinary_Usage: leitura atual da API Cloudinary normalizada pelo workflow de gestão de contas.
- n8n: orquestra reserva, upload, finalização, coleta de uso e tratamento de erro.
- Workers: proxies de upload para os providers externos; a existência/versão exata em runtime deve ser validada por deployment.
- Plugin WordPress M360 Core Media Storage External: integra o fluxo editorial com a seleção e entrega do storage externo.

## Modelo de dados confirmado

### Core_Storage_Provider

Tabela de cadastro e controle operacional. Colunas informadas:

| Grupo | Colunas |
| --- | --- |
| Identidade do storage | storage_id (PK), provider, storage_driver, storage_alias |
| Conta e destino | account_email, endpoint_url, public_base_url, bucket_name, region_name, credential_ref |
| Estado e bloqueio | dsc_status, dth_acesso, dth_bloqueio_ate, ind_ativo |
| Reserva e comportamento | reservation_token, dth_reserva_ate, num_count, prioridade |
| Auditoria | created_at, updated_at |

A execução fornecida confirmou o registro R2-02 em storage_id 11, provider cloudflare_r2. A procedure de reserva incrementa num_count e atualiza dth_acesso; portanto, esses campos registram comportamento operacional do pool. Eles não equivalem, isoladamente, a bytes armazenados, bandwidth ou operações faturáveis.

### Config_API_IA

Tabela de contas e credenciais de API. Colunas informadas:

| Grupo | Colunas |
| --- | --- |
| Identidade e serviço | id (PK), dsc_plataforma, dsc_url_servico, dsc_email_cad |
| Credenciais protegidas | dsc_api_key, dsc_api_secret |
| Estado operacional | dsc_status, dth_acesso, dth_bloqueio_ate, num_count, ind_ativo |

O usuário confirmou que Cloudflare IA e Cloudflare Storage estão nesta tabela. A consulta de valores distintos mostrou dsc_plataforma='cloudflare' para ambas; esse campo não diferencia finalidade. A linha de API Storage correspondente ao R2-02 ainda precisa ser identificada por um vínculo não secreto.

### Cloudinary_Usage

O contrato de escrita visto no export n8n contém api_id, cloud_name, account_email, plan, créditos usados/limite/percentual, métricas de transformação, bandwidth e storage, contagens de recursos, status operacional, timestamp de origem, limite de chamadas Admin API, HTTP status, checked_at e raw_usage.

O fluxo faz INSERT com upsert por api_id, substituindo a leitura atual. A definição DDL completa e a existência de histórico separado ainda não foram fornecidas. Não gravar dsc_api_key ou dsc_api_secret nesta tabela nem reproduzir raw_usage sem inspeção de segurança.

## Procedures MySQL fornecidas

### SP_Core_Storage_Reserva

Assinatura recebida: SP_Core_Storage_Reserva(p_provider, p_ttl_reserva_minutos).

- Seleciona um storage ativo, sem bloqueio vigente e sem reserva não expirada.
- Ordena por prioridade, acesso mais antigo (nulos primeiro), num_count e storage_id.
- Bloqueia a linha com FOR UPDATE, cria reservation_token, define dth_reserva_ate, atualiza dth_acesso e incrementa num_count.
- TTL permitido de 1 a 30 minutos; caso contrário usa 3 minutos. A sessão opera em UTC−3 durante a procedure.
- Para Cloudinary, interpreta credential_ref no formato config_api_ia:<id> e busca a chave/secret na Config_API_IA.
- Para a execução exibida, retornou R2-02 (storage_id 11), cloudflare_r2, bucket e endpoints operacionais. credential_ref estava nulo nessa linha; isso não associa o storage à credencial de Analytics Cloudflare.

### SP_Core_Storage_Finaliza

Assinatura recebida: SP_Core_Storage_Finaliza(p_storage_id, p_reservation_token, p_sucesso, p_status, p_bloqueio_minutos).

- Busca e bloqueia a linha correspondente a storage_id + reservation_token. Token ausente ou inválido encerra com reserva não encontrada.
- Em sucesso, grava dsc_status (p_status ou Sucesso) e limpa dth_bloqueio_ate.
- Em falha, grava dsc_status (p_status ou Erro) e bloqueia pelo período recebido; aceita 0–1440 minutos, usando 60 como padrão fora dessa faixa.
- Limpa reservation_token e dth_reserva_ate, confirma a transação e retorna o estado final.
- Não altera num_count nem dth_acesso; esses campos são registrados na reserva.
- A definição recebida atualiza status e bloqueio, mas não mostra gravação de quota numérica nem histórico append-only. A rotina de Core que registra as métricas de quota/uso precisa ser identificada antes de projetar consultas globais.

### Ciclo de reserva

1. SUB | Storage Media External chama a reserva global com CALL SP_Core_Storage_Reserva(NULL, 3).
2. O fluxo envia o arquivo ao proxy/provider escolhido.
3. O fluxo chama SP_Core_Storage_Finaliza com o token para liberar ou bloquear a reserva, conforme o resultado.
4. O procedimento e o fluxo administram elegibilidade/estado do pool. A coleta de métricas de uso por API é uma responsabilidade separada e deve persistir segundo o contrato Core já homologado.

## Workflows e integrações

| Componente | Responsabilidade confirmada | Fonte / limite |
| --- | --- | --- |
| SUB | Storage Media External | Recebe mídia, reserva destino, seleciona Cloudinary/R2/B2, executa upload proxy e finaliza a reserva. Export n8n fornecido pelo usuário; estado ativo do runtime não foi conferido nesta atualização. |
| Gestão Cloudinary | Lista contas ativas, chama GET /usage pela API, valida e normaliza a resposta e atualiza Cloudinary_Usage por api_id. O export atualiza a mesma linha; não comprova histórico separado nem alerta por e-mail. |
| Cloudflare R2 | Conta de API em Config_API_IA; cadastro operacional/bucket em Core_Storage_Provider. API de métricas deve ser consultada por token de leitura. O registro R2-02 confirmado é storage_id 11. |
| Backblaze B2 | Registro de storage e upload pelo Core; relatório Usage API pode fornecer métricas diárias. A integração automatizada e o escritor dessas leituras no Core ainda precisam ser confirmados. |
| WordPress | Plugin M360 Core Media Storage External no fluxo editorial. O usuário informou v0.1.12 em produção no Mengão 360 e no PEL; o repositório consultado contém baseline/pacote v0.1.9, portanto essa diferença deve ser preservada no inventário de versões. |

Repositórios relacionados: M360-Manager-Storage-Provider mantém workflow, Workers, SQL e documentação; m360-External-Featured-Media mantém o plugin WordPress.

## Relatório de uso Cloudinary e monitoramento global

O usuário confirmou que a única rotina existente que registra métricas é o fluxo "FLUXO | Cloudinary Gestão de Contas", dedicado às contas e cotas Cloudinary. Ele consulta a API e atualiza a leitura corrente em Cloudinary_Usage. O SQL versionado em sql/001_monitoramento_global.sql reproduz a consulta aceita pelo usuário: liga Config_API_IA.id a Cloudinary_Usage.api_id, lista somente contas Cloudinary ativas e preserva contas sem leitura por meio de LEFT JOIN. status_legado é o cadastro em Config_API_IA; status_operacional e métricas vêm da leitura da API.

A coleta de uso deve continuar sendo feita pelas APIs e o relatório inicial será SQL/SP. Core_Storage_Provider foi indicado pelo usuário como fonte operacional de cotas e comportamento de storage; porém, o schema e as duas procedures compartilhadas até aqui registram seleção, acesso, contagem, reserva, status e bloqueio, sem mostrar uma rotina que grave métricas quantitativas de quota. Não há rotina de gravação de métricas B2/R2 confirmada. Localizar o mecanismo Core homologado antes de decidir se existe lacuna ou estrutura a reutilizar; não duplicar cadastros nem sobrescrever dsc_status como percentual.

A auditoria SQL versionada em sql/001_monitoramento_global.sql é somente leitura; ela não cria tabelas, views ou procedures. Antes de fechar a view global, faltam:

- a routine/workflow que persiste as cotas e métricas API no Core;
- as tabelas ou mecanismos de histórico já existentes;
- a associação não secreta entre R2-02 (storage_id 11) e a linha Cloudflare Storage em Config_API_IA;
- o DDL real de Core_Storage_Provider, Config_API_IA e Cloudinary_Usage;
- o mapeamento de escopo conta–bucket para não duplicar limites compartilhados.

## Segurança e limites da evidência

A SP_Core_Storage_Reserva fornecida inclui dsc_api_key e dsc_api_secret na saída de sucesso do ramo Cloudinary. O resultado visível de R2 não inclui esses campos, mas uma execução Cloudinary pode persistir a saída no histórico do n8n. Revisar retenção/sanitização das execuções; nenhum segredo foi registrado aqui.

As definições das procedures foram coladas pelo usuário e removidas do DEFINER ambiental neste registro. Não foram executadas nem comparadas com SHOW CREATE PROCEDURE do banco. Nenhum banco, workflow ou Worker foi alterado nesta atualização.
