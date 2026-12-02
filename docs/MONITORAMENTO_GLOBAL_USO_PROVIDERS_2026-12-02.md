# Monitoramento global de uso dos providers

Atualizado em 02/12/2026. Proposta de evolução; ainda não aplicada aos runtimes n8n, MySQL, Cloudflare ou Backblaze.

## Objetivo

Consolidar em um painel o uso das contas Cloudinary, Backblaze B2 e Cloudflare R2 utilizadas pelo Core Editorial M360. Gerar um alerta por e-mail quando uma métrica monitorada cruzar 80% do limite configurado para aquela conta e janela.

A coleta é somente leitura e não altera elegibilidade, prioridade, bloqueio ou rodízio de storage. `Core_Storage_Provider` é a fonte de registro de cotas e comportamento de uso conforme esclarecido pelo usuário; `num_count` mede reservas/seleções no fluxo, não bytes ou operações faturáveis por si só.

O primeiro painel será consultado por SQL ou Stored Procedure no banco, conforme definido pelo usuário. Não há interface de dashboard externa no escopo inicial.

## Estado conhecido

A única rotina existente confirmada pelo usuário que registra métricas é o fluxo `FLUXO | Cloudinary Gestão de Contas`: consulta o endpoint de uso pela API, valida e normaliza a resposta e atualiza `Cloudinary_Usage` por `api_id`. A consulta abaixo é o relatório Cloudinary aceito para acompanhar essa leitura corrente. Ela mostra o cadastro/status legado e, separadamente, o status e as métricas retornadas pela API. Para B2 e R2, ainda não há rotina de registro de métricas confirmada.

Conforme esclarecido pelo usuário, `Config_API_IA` é a fonte das chaves e credenciais de API, enquanto `Core_Storage_Provider` é a fonte operacional para monitoramento e registro de cotas/comportamento de uso do storage. A execução fornecida da reserva confirma R2-02 em `Core_Storage_Provider.storage_id=11`. A captura de plataformas mostra `dsc_plataforma='cloudflare'` para Cloudflare IA e Storage, então o campo sozinho não identifica a finalidade. A SP de reserva registra seleção/acesso e consulta o cadastro; ela não basta para explicar o caminho de gravação das cotas. Localizar a rotina que atualiza o estado de uso e as tabelas de histórico antes de criar qualquer estrutura paralela. Não ler nem copiar `dsc_api_key`, `dsc_api_secret` ou segredos referenciados por `credential_ref`.

No export Cloudinary fornecido, o fluxo faz upsert de `Cloudinary_Usage` por `api_id` e atualiza a mesma linha. Não foi demonstrada uma tabela append-only de histórico. Reaproveitar essa tabela como leitura atual; acrescentar histórico somente após conferir se já existe uma estrutura histórica no banco.

A execução fornecida de `CALL SP_Core_Storage_Reserva(NULL, 3)` retornou `storage_id=11`, provider `cloudflare_r2` e alias `R2-02`. Esse é o registro operacional/bucket em `Core_Storage_Provider`, não uma leitura de uso. Na definição anexada, a procedure resolve credenciais de `Config_API_IA` apenas no ramo Cloudinary; o R2 não recebe ali um vínculo à credencial Analytics. O relatório poderá ligar a leitura ao `storage_id`, mas ainda é necessário identificar qual linha Cloudflare de `Config_API_IA` fornece a API de métricas.

Os exports de 20/11 informados pelo usuário indicam a versão WordPress 0.1.12 em produção no Mengão 360 e no PEL. Essa informação é contexto fornecido pelo usuário; este documento não valida a implantação do pacote nem o estado atual dos workflows ativos.

## Relatório Cloudinary aceito

O usuário forneceu e aceitou esta consulta somente leitura para o status de uso Cloudinary. Ela preserva contas ativas sem leitura atual e separa o status legado da leitura operacional:

```sql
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
```

A consulta corresponde aos campos gravados pelo fluxo Cloudinary em `Cloudinary_Usage`. Esse fluxo faz upsert da leitura atual por `api_id`; a consulta não representa histórico append-only e não agrega B2/R2.

## Desenho recomendado

Reaproveitar os responsáveis atuais por cada dado:

1. `Config_API_IA` fornece as credenciais de API; os segredos não entram no relatório nem em novas tabelas.
2. `Core_Storage_Provider` mantém o estado, as cotas e o comportamento de uso dos storages; os coletores consultam as APIs e atualizam esse modelo pelas rotinas homologadas.
3. O monitor Cloudinary continua lendo `Cloudinary_Usage`, ligado a `Config_API_IA.id`.
4. Uma view/SP global consolida as leituras já persistidas no Core e no Cloudinary. Só haverá estrutura adicional para métricas ou histórico se a auditoria comprovar que o modelo existente não cobre algum dado.
5. O alerta de 80% consome o estado/quota do Core por métrica e período, sem somar métricas de unidades diferentes.

## Estrutura por provider e entregas incrementais

A coleta continuará sendo feita por API. A persistência do uso/cotas deve reaproveitar `Core_Storage_Provider` e as rotinas já homologadas que o atualizam; `Config_API_IA` fornece as credenciais, sem copiar secrets para o relatório.

1. **Auditar o modelo Core existente:** localizar as procedures/fluxos que escrevem cotas, status de uso e histórico; comparar com `SHOW CREATE TABLE` e identificar o formato estruturado já disponível.
2. **Cloudinary:** ler a coleta API já persistida em `Cloudinary_Usage` e preservar a ligação com `Config_API_IA.id`; confirmar se há histórico fora do upsert atual.
3. **Cloudflare R2:** reutilizar `Core_Storage_Provider.storage_id=11` para R2-02 e identificar a linha de credencial Cloudflare Storage em `Config_API_IA`. O valor `dsc_plataforma='cloudflare'` é compartilhado com IA, então exige outro discriminador.
4. **Backblaze B2:** reaproveitar as mesmas rotinas/campos Core quando forem a fonte vigente; consultar o CSV Usage via API se essa for a coleta homologada de cotas/uso.
5. **Relatório global:** publicar uma view/SP sobre as estruturas existentes. Só propor coluna ou histórico adicional se a auditoria mostrar uma lacuna concreta, sem duplicar cadastros ou métricas já mantidas pelo Core.

## Fontes e limites dos providers

### Cloudinary

Reutilizar o endpoint `GET /usage` já chamado pelo fluxo, usando `credits.used_percent` para o principal indicador agregado. O relatório da API também contém storage, bandwidth, transformations, limites e timestamp de atualização. A Cloudinary atualiza esses números periodicamente; créditos representam uma janela móvel de 30 dias, enquanto alguns add-ons usam o ciclo de cobrança. Guardar a janela e a data da fonte com cada leitura.

Fontes: [Cloudinary Admin API — Usage](https://cloudinary.com/documentation/admin_api#usage), [Cloudinary — acompanhar créditos](https://cloudinary.com/documentation/developer_onboarding_faq_track_credits).

### Cloudflare R2

Usar a conta Cloudflare Storage cadastrada em `Config_API_IA`; como IA e Storage compartilham `dsc_plataforma='cloudflare'`, filtrar por outro discriminador não secreto validado, e os metadados de bucket de `Core_Storage_Provider` quando necessários. Consultar a API REST de métricas de conta para storage por classe e os datasets GraphQL para operações, storage e bandwidth. Analytics exige o filtro `accountTag`; as consultas aceitam até 31 dias. O dataset de bandwidth não inclui transferências menores que 100 KiB, então o campo não representa todos os bytes de transferência.

As porcentagens precisam de limites identificados por conta, métrica e classe de armazenamento. A documentação atual lista franquias mensais de Standard para storage, Class A e Class B; Infrequent Access não recebe essa franquia e tem tarifa de retrieval. Não inferir a classe nem congelar preços/limites no Code node: guardar os limites em configuração revisável, com fonte e data de vigência.

Fontes: [R2 Metrics and Analytics](https://developers.cloudflare.com/r2/platform/metrics-analytics/), [R2 Account-Level Metrics API](https://developers.cloudflare.com/api/resources/r2/subresources/buckets/subresources/metrics/), [R2 Pricing](https://developers.cloudflare.com/r2/pricing/).

### Backblaze B2

A API S3 usada pelos Workers de upload não fornece o relatório completo de consumo necessário ao painel. Preferir os Usage Reports oficiais: CSV diário por conta/bucket com storage, downloads, uploads e transações das classes A–D. Relatórios de contas standalone precisam ser habilitados pela Backblaze; organizações configuram os relatórios no Enterprise Web Console. A idade do dado deve aparecer no painel e no alerta, pois essa fonte é diária, não em tempo real.

Se os relatórios não estiverem disponíveis, manter o provider como `SEM_LEITURA` ou usar temporariamente os Caps & Alerts nativos para proteção de gasto. Caps são limites monetários diários com alertas do provider; não devem ser apresentados como se fossem percentuais de storage/transferência no painel global.

Fontes: [B2 Usage Reports](https://www.backblaze.com/docs/cloud-storage-use-partner-api-reports), [B2 Data Caps and Alerts](https://www.backblaze.com/docs/cloud-storage-data-caps-and-alerts).

#### Arquivo exigido para a integração

A captura enviada em 02/12 mostra a página **Reports** disponível para a conta B2 exibida e informa atualização diária à meia-noite GMT. Para automatizar a ingestão, a tela-resumo não basta: o n8n deve listar e baixar o CSV **Usage** diário no bucket de relatórios (`b2-reports-<ACCOUNTID>`) pela API S3-compatible, usando uma chave de aplicação somente de leitura. Não haverá download manual nem envio do CSV pelo operador. A captura não comprova acesso ao bucket/CSV nem habilitação nas demais contas B2.

- Conta standalone: procurar o arquivo `usage.account-{account_id}.csv` dentro da pasta da data UTC.
- Grupo: `usage.group-{group_id}.{reporting_location}.csv`.
- Organização/conta de cobrança: `usage.{resource_name}.{reporting_location}.csv`.

O CSV Usage contém linhas por bucket com `stored_gb`, `storage_byte_hours`, `downloaded_gb/bytes`, `uploaded_gb` e uma linha de transações no nível da conta com classes A–D. O arquivo **Audit** é um resumo mínimo e omite transações, portanto não atende ao painel completo. Para contas standalone, a documentação da Backblaze diz que Usage Reports podem precisar ser habilitados via suporte ou representante; confirmar isso para B2-01 e B2-02 separadamente.

## Modelo de dados proposto

Não criar cadastro ou tabelas paralelas antes de conferir a estrutura homologada. A fonte definida pelo usuário é `Core_Storage_Provider` para cotas e comportamento de uso do storage; `Config_API_IA` fornece as credenciais de API, e `Cloudinary_Usage` guarda a leitura atual Cloudinary fornecida pelo fluxo.

O arquivo [001_monitoramento_global.sql](../sql/001_monitoramento_global.sql) agora contém somente consultas de auditoria, sem DDL. Ele lista estado atual do Core, contas API sem chaves/segredos, leitura Cloudinary e tabelas candidatas a histórico. Com a procedure que persiste quota/uso identificada, o relatório global deve consultar a estrutura existente. Um histórico adicional só será proposto se não houver histórico equivalente.

## Definição do percentual de 80%

Não existe um denominador único aplicável a todos os providers. Para cada linha do painel, calcular `percentual = uso_da_metrica / limite_da_mesma_metrica_e_periodo * 100`. O alerta ocorre quando o resultado cruza 80%. Storage em GB, operações, bandwidth e créditos ficam em linhas separadas; não são somados.

Base recomendada:

| Provider | Métrica principal | Denominador |
| --- | --- | --- |
| Cloudinary | Créditos | `credits.limit` e `credits.used_percent` retornados pela API; janela móvel de créditos da própria Cloudinary. |
| Cloudflare R2 | Storage, Class A, Class B | Limite mensal configurado para a conta/classe. As franquias públicas atuais do Standard são 10 GB-month, 1 milhão de Class A e 10 milhões de Class B. Infrequent Access não tem essa franquia. |
| Backblaze B2 | Storage, download e transações A–D | Limite configurado para cada métrica, conta e período do relatório. A tela Reports mostra quantidades, não um percentual comum de quota. |

Os limites devem ser dados de configuração com fonte e vigência, não constantes espalhadas nos Code nodes. Se o objetivo for alertar sobre **gasto**, o denominador passa a ser o teto financeiro definido para aquela conta e período; isso é diferente de percentual de quota física. No B2, Caps & Alerts são tetos monetários por dia, não limites mensais de armazenamento ou de operações.

## Política inicial de alertas

- Limiar padrão configurável: 80% do limite daquela métrica/conta/período.
- Enviar um e-mail ao cruzar o limiar, não um e-mail em cada coleta enquanto continuar acima dele.
- Rearmar após recuperação abaixo do limiar ou início de nova janela de cobrança.
- Mostrar no e-mail provider, alias sanitizado, métrica, percentagem, usado/limite/unidade, janela e data da fonte.
- Nunca incluir secrets, headers de autorização, tokens ou JSON bruto da API.
- Falha de coleta preserva a última leitura válida e marca `SEM_LEITURA`/stale; nunca grava zero nem envia alerta de consumo baixo.

Destinatários, eventual escalonamento acima de 80% e aviso de falha de coleta permanecem como configuração pendente.

## Frequência e frescor

Preservar a frequência atual do coletor Cloudinary até conferir o schedule efetivo. R2 pode usar janela de coleta configurada e documentada. B2 deve consultar após a geração do relatório diário. Cada linha deve exibir `source_updated_at` e `collected_at` para que as frequências diferentes não pareçam leituras simultâneas.

## Plano de implementação

1. **Auditar as estruturas homologadas:** executar [001_monitoramento_global.sql](../sql/001_monitoramento_global.sql) somente para leitura; obter `SHOW CREATE TABLE` das tabelas encontradas e a definição da procedure/fluxo que atualiza cotas e comportamento de uso; localizar histórico existente.
2. **Implementar Cloudflare R2 como primeiro coletor novo:** validar a linha de API Cloudflare Storage e o vínculo com R2-02 (`storage_id=11`); usar API somente leitura e gravar conforme o contrato Core já homologado.
3. **Implementar Backblaze B2 em seguida:** verificar para B2-01 e B2-02 acesso somente leitura ao bucket de relatórios e ao CSV Usage diário via API S3-compatible; então criar ingestão e SP de normalização.
4. Confirmar aliases, contas de cobrança e relações conta–bucket para os três providers; mapear os campos/Core procedures que mantêm cada quota e período.
5. Homologar frescor, idempotência, buckets duplicados, leitura ausente/stale e cálculo abaixo/no/acima de 80%; só então habilitar e-mail com destinatários definidos.
6. Exportar e auditar os workflows sanitizados; ativar a coleta gradualmente após comparar cada primeira leitura com a API/relatório oficial do provider.

## Gates pendentes

- Limites por métrica: confirmar se o escopo é franquia/limite técnico ou orçamento financeiro; o padrão proposto é percentual do limite por métrica/conta/período.
- Identificar a linha de `Config_API_IA` usada para Cloudflare Storage e associá-la ao registro operacional `storage_id=11` (R2-02). A evidência atual confirma que `dsc_plataforma='cloudflare'` para IA e Storage; se nenhum campo existente distinguir a finalidade, avaliar um marcador explícito, sem criar um cadastro paralelo.
- Mapeamento entre cada escopo de cobrança da API e os registros `Core_Storage_Provider`; confirmar se várias linhas/buckets compartilham uma conta para evitar duplicar limites.
- Confirmar que o CSV Usage e o bucket de relatórios estão acessíveis nas contas B2-01 e B2-02.
- Destinatários e remetente de e-mail.
- Identificar a procedure/fluxo que grava cotas e uso em `Core_Storage_Provider` e as tabelas históricas; o SQL atual não cria estruturas.

Nenhum workflow ou banco foi alterado como parte desta proposta.
