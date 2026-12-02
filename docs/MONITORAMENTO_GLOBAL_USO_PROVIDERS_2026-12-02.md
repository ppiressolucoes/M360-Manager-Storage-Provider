# Monitoramento global de uso dos providers

Atualizado em 02/12/2026. Proposta de evolução; ainda não aplicada aos runtimes n8n, MySQL, Cloudflare ou Backblaze.

## Objetivo

Consolidar em um painel o uso das contas Cloudinary, Backblaze B2 e Cloudflare R2 utilizadas pelo Core Editorial M360. Gerar um alerta por e-mail quando uma métrica monitorada cruzar 80% do limite configurado para aquela conta e janela.

A coleta é somente leitura e não altera elegibilidade, prioridade, bloqueio ou rodízio de storage. O campo `num_count` do Core não é métrica de consumo.

O primeiro painel será consultado por SQL ou Stored Procedure no banco, conforme definido pelo usuário. Não há interface de dashboard externa no escopo inicial.

## Estado conhecido

O fluxo Cloudinary fornecido pelo usuário já coleta `GET /usage` através do Worker, valida a resposta e grava os dados em `Cloudinary_Usage`. A consulta usada para listar `Config_API_IA` mostra cadastro/status legado; não é a leitura consolidada do uso. A nova visão deve ler `Cloudinary_Usage` e os registros dos outros providers, sem sobrescrever `Config_API_IA.dsc_status`.

Reutilizar `Config_API_IA` como cadastro de contas de API do Cloudinary e da Cloudflare (IA e Storage), sem criar outro cadastro. A captura enviada mostra apenas `dsc_plataforma='cloudflare'`, compartilhado pelas duas finalidades; esse campo sozinho não identifica a linha Storage. A reserva confirma R2-02 em `Core_Storage_Provider.storage_id=11`, mas a SP não associa esse registro à credencial Analytics. O coletor R2 exige identificar qual linha de `Config_API_IA` corresponde a Storage antes de selecionar a conta. `Core_Storage_Provider.storage_id`/metadados continuam como cadastro operacional de providers, buckets e uploads; B2 usa esse cadastro quando for sua fonte vigente. A coleta não deve ler nem copiar `dsc_api_key`, `dsc_api_secret` ou segredos referenciados por `credential_ref`. `num_count`, `dsc_status` e `dth_acesso` pertencem à operação/seleção e não são cotas nem histórico de uso.

No export Cloudinary fornecido, o fluxo faz upsert de `Cloudinary_Usage` por `api_id` e atualiza a mesma linha. Não foi demonstrada uma tabela append-only de histórico. Reaproveitar essa tabela como leitura atual; acrescentar histórico somente após conferir se já existe uma estrutura histórica no banco.

A execução fornecida de `CALL SP_Core_Storage_Reserva(NULL, 3)` retornou `storage_id=11`, provider `cloudflare_r2` e alias `R2-02`. Esse é o registro operacional/bucket em `Core_Storage_Provider`, não uma leitura de uso. Na definição anexada, a procedure resolve credenciais de `Config_API_IA` apenas no ramo Cloudinary; o R2 não recebe ali um vínculo à credencial Analytics. O relatório poderá ligar a leitura ao `storage_id`, mas ainda é necessário identificar qual linha Cloudflare de `Config_API_IA` fornece a API de métricas.

Os exports de 20/11 informados pelo usuário indicam a versão WordPress 0.1.12 em produção no Mengão 360 e no PEL. Essa informação é contexto fornecido pelo usuário; este documento não valida a implantação do pacote nem o estado atual dos workflows ativos.

## Desenho recomendado

Manter coletores por provider e uma camada comum de persistência, classificação e alerta:

1. O coletor Cloudinary reaproveita o fluxo existente e grava também no contrato comum.
2. Um coletor R2 consulta métricas da conta Cloudflare e, quando necessário, os datasets de Analytics por bucket.
3. Um coletor B2 ingere os relatórios diários de uso ou usa a alternativa operacional aprovada quando relatórios não estiverem disponíveis.
4. Um subfluxo comum normaliza métricas, atualiza leituras atuais, mantém histórico e avalia limiares.
5. Uma view SQL expõe o painel geral. O envio de e-mail é deduplicado pelo estado do alerta.

Isso preserva os comportamentos próprios de cada API e impede que buckets pertencentes à mesma conta multipliquem o limite ou o alerta.

## Estrutura por provider e entregas incrementais

A separação por provider deve ocorrer na coleta e normalização; o painel e o controle de alertas devem consumir um modelo comum.

1. **Base SQL e Cloudinary:** conferir `SHOW CREATE TABLE Cloudinary_Usage`, criar o contrato comum e uma SP/adaptador para publicar a leitura já coletada no modelo normalizado, sem mudar `Config_API_IA.dsc_status`. Entregar a view/SP global desde esta etapa, mostrando R2 e B2 como `PENDENTE` ou `SEM_LEITURA`.
2. **Cloudflare R2 (primeiro novo coletor):** consultar as métricas da conta por API REST/GraphQL, mapear conta e buckets, e normalizar storage por classe, operações e bandwidth. Este é o primeiro provider novo recomendado porque oferece consultas programáticas diretas; evita depender da habilitação e do ciclo diário de relatório do B2.
3. **Backblaze B2:** consultar por API S3-compatible o bucket de relatórios, ingerir o CSV Usage diário e normalizar storage, downloads/uploads e transações A–D. Confirmar leitura do relatório para B2-01 e B2-02.
4. **Camada comum:** manter limites por provider/conta/métrica/período, leituras atuais, histórico e estado de alertas com chaves idempotentes.
5. **Relatório global:** começar com Cloudinary e acrescentar R2 e B2 à mesma view/SP à medida que cada coletor for homologado. Enquanto uma leitura estiver pendente, mostrar `PENDENTE` ou `SEM_LEITURA`, sem inventar valores zero.

Tabelas de ingestão específicas são úteis para preservar CSV/JSON e depurar cada API; elas não precisam virar três modelos finais incompatíveis. As SPs por provider calculam/unificam campos de origem e inserem snapshots no contrato comum. Uma avaliação central deduplica alertas e impede regras divergentes entre providers.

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

Reutilizar os cadastros existentes: `Config_API_IA` para contas de API Cloudinary e Cloudflare, e `Core_Storage_Provider` para configuração operacional de buckets/providers e o cadastro B2 vigente. A captura confirma que `dsc_plataforma` não distingue Cloudflare IA de Storage. O coletor R2 deve usar outro discriminador não secreto já existente ou uma finalidade explícita, sem incluir contas de IA. O SQL acrescenta fatos/configuração de monitoramento, sem duplicar esses catálogos:

- `Storage_Usage_Limit`: limite e limiar por identidade de conta da API, métrica e período, com fonte e vigência.
- `Storage_Usage_Current`: leitura atual por conta/métrica/período, com `registry_table/registry_id` para a conta API e `storage_id` opcional para ligar a configuração operacional em `Core_Storage_Provider` (por exemplo, R2-02).
- `Storage_Usage_History`: snapshots append-only para tendência e auditoria, se a checagem confirmar que não há histórico existente.
- `Storage_Usage_Alert_State`: limiar, período, estado de cruzamento, data do último e-mail e chave de deduplicação.

A chave de quota é a identidade do escopo de cobrança retornada/consultada pela API; a linhagem aponta ao cadastro homologado. Para R2/B2, confirmar se cada linha de `Core_Storage_Provider` representa uma conta ou um bucket. Se vários buckets compartilham uma conta, agregá-los sob o mesmo escopo da API e contar o limite uma vez. A view `vw_Storage_Usage_Global` devolve provider, alias, métrica, usado, limite, percentual, janela e atualização.

A primeira versão do script está em [001_monitoramento_global.sql](../sql/001_monitoramento_global.sql). Ela cria o contrato compartilhado e a view/SP inicial, lê Cloudinary a partir de `Cloudinary_Usage` alimentada pela API e representa R2/B2 sem leitura como pendentes. O script é uma proposta versionada: conferir `SHOW CREATE TABLE Config_API_IA`, `SHOW CREATE TABLE Core_Storage_Provider` e `SHOW CREATE TABLE Cloudinary_Usage` no runtime antes de aplicar.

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

1. **Revisar a base SQL versionada:** comparar [001_monitoramento_global.sql](../sql/001_monitoramento_global.sql) com `SHOW CREATE TABLE Config_API_IA`, `SHOW CREATE TABLE Core_Storage_Provider` e `SHOW CREATE TABLE Cloudinary_Usage`; ajustar diferenças, aplicar primeiro em homologação e conferir o resultado da view/SP global.
2. **Implementar Cloudflare R2 como primeiro coletor novo:** validar o discriminador não secreto entre contas Cloudflare IA e Storage, token somente leitura, `accountTag`, vínculo com buckets e limites por classe/métrica; coletar as métricas via API REST/GraphQL e carregar a estrutura normalizada.
3. **Implementar Backblaze B2 em seguida:** verificar para B2-01 e B2-02 acesso somente leitura ao bucket de relatórios e ao CSV Usage diário via API S3-compatible; então criar ingestão e SP de normalização.
4. Confirmar aliases, contas de cobrança e relações conta–bucket para os três providers; registrar quota e vigência de cada métrica.
5. Homologar frescor, idempotência, buckets duplicados, leitura ausente/stale e cálculo abaixo/no/acima de 80%; só então habilitar e-mail com destinatários definidos.
6. Exportar e auditar os workflows sanitizados; ativar a coleta gradualmente após comparar cada primeira leitura com a API/relatório oficial do provider.

## Gates pendentes

- Limites por métrica: confirmar se o escopo é franquia/limite técnico ou orçamento financeiro; o padrão proposto é percentual do limite por métrica/conta/período.
- Identificar a linha de `Config_API_IA` usada para Cloudflare Storage e associá-la ao registro operacional `storage_id=11` (R2-02). A evidência atual confirma que `dsc_plataforma='cloudflare'` para IA e Storage; se nenhum campo existente distinguir a finalidade, avaliar um marcador explícito, sem criar um cadastro paralelo.
- Mapeamento entre cada escopo de cobrança da API e os registros `Core_Storage_Provider`; confirmar se várias linhas/buckets compartilham uma conta para evitar duplicar limites.
- Confirmar que o CSV Usage e o bucket de relatórios estão acessíveis nas contas B2-01 e B2-02.
- Destinatários e remetente de e-mail.
- Acesso ao DDL real antes de aplicar migração: conferir `SHOW CREATE TABLE Config_API_IA`, `SHOW CREATE TABLE Core_Storage_Provider`, `SHOW CREATE TABLE Cloudinary_Usage` e eventuais tabelas históricas já existentes.

Nenhum workflow ou banco foi alterado como parte desta proposta.
