# Monitoramento global de uso dos providers

Atualizado em 02/12/2026. Proposta de evolução; ainda não aplicada aos runtimes n8n, MySQL, Cloudflare ou Backblaze.

## Objetivo

Consolidar em um painel o uso das contas Cloudinary, Backblaze B2 e Cloudflare R2 utilizadas pelo Core Editorial M360. Gerar um alerta por e-mail quando uma métrica monitorada cruzar 80% do limite configurado para aquela conta e janela.

A coleta é somente leitura e não altera elegibilidade, prioridade, bloqueio ou rodízio de storage. O campo `num_count` do Core não é métrica de consumo.

## Estado conhecido

O fluxo Cloudinary fornecido pelo usuário já coleta `GET /usage` através do Worker, valida a resposta e grava os dados em `Cloudinary_Usage`. A consulta usada para listar `Config_API_IA` mostra cadastro/status legado; não é a leitura consolidada do uso. A nova visão deve ler `Cloudinary_Usage` e os registros dos outros providers, sem sobrescrever `Config_API_IA.dsc_status`.

Os exports de 20/11 informados pelo usuário indicam a versão WordPress 0.1.12 em produção no Mengão 360 e no PEL. Essa informação é contexto fornecido pelo usuário; este documento não valida a implantação do pacote nem o estado atual dos workflows ativos.

## Desenho recomendado

Manter coletores por provider e uma camada comum de persistência, classificação e alerta:

1. O coletor Cloudinary reaproveita o fluxo existente e grava também no contrato comum.
2. Um coletor R2 consulta métricas da conta Cloudflare e, quando necessário, os datasets de Analytics por bucket.
3. Um coletor B2 ingere os relatórios diários de uso ou usa a alternativa operacional aprovada quando relatórios não estiverem disponíveis.
4. Um subfluxo comum normaliza métricas, atualiza leituras atuais, mantém histórico e avalia limiares.
5. Uma view SQL expõe o painel geral. O envio de e-mail é deduplicado pelo estado do alerta.

Isso preserva os comportamentos próprios de cada API e impede que buckets pertencentes à mesma conta multipliquem o limite ou o alerta.

## Fontes e limites dos providers

### Cloudinary

Reutilizar o endpoint `GET /usage` já chamado pelo fluxo, usando `credits.used_percent` para o principal indicador agregado. O relatório da API também contém storage, bandwidth, transformations, limites e timestamp de atualização. A Cloudinary atualiza esses números periodicamente; créditos representam uma janela móvel de 30 dias, enquanto alguns add-ons usam o ciclo de cobrança. Guardar a janela e a data da fonte com cada leitura.

Fontes: [Cloudinary Admin API — Usage](https://cloudinary.com/documentation/admin_api#usage), [Cloudinary — acompanhar créditos](https://cloudinary.com/documentation/developer_onboarding_faq_track_credits).

### Cloudflare R2

Usar a API REST de métricas de conta para storage por classe e os datasets GraphQL para operações, storage e bandwidth. Analytics exige o filtro `accountTag`; as consultas aceitam até 31 dias. O dataset de bandwidth não inclui transferências menores que 100 KiB, então o campo não representa todos os bytes de transferência.

As porcentagens precisam de limites identificados por conta, métrica e classe de armazenamento. A documentação atual lista franquias mensais de Standard para storage, Class A e Class B; Infrequent Access não recebe essa franquia e tem tarifa de retrieval. Não inferir a classe nem congelar preços/limites no Code node: guardar os limites em configuração revisável, com fonte e data de vigência.

Fontes: [R2 Metrics and Analytics](https://developers.cloudflare.com/r2/platform/metrics-analytics/), [R2 Account-Level Metrics API](https://developers.cloudflare.com/api/resources/r2/subresources/buckets/subresources/metrics/), [R2 Pricing](https://developers.cloudflare.com/r2/pricing/).

### Backblaze B2

A API S3 usada pelos Workers de upload não fornece o relatório completo de consumo necessário ao painel. Preferir os Usage Reports oficiais: CSV diário por conta/bucket com storage, downloads, uploads e transações das classes A–D. Relatórios de contas standalone precisam ser habilitados pela Backblaze; organizações configuram os relatórios no Enterprise Web Console. A idade do dado deve aparecer no painel e no alerta, pois essa fonte é diária, não em tempo real.

Se os relatórios não estiverem disponíveis, manter o provider como `SEM_LEITURA` ou usar temporariamente os Caps & Alerts nativos para proteção de gasto. Caps são limites monetários diários com alertas do provider; não devem ser apresentados como se fossem percentuais de storage/transferência no painel global.

Fontes: [B2 Usage Reports](https://www.backblaze.com/docs/cloud-storage-use-partner-api-reports), [B2 Data Caps and Alerts](https://www.backblaze.com/docs/cloud-storage-data-caps-and-alerts).

## Modelo de dados proposto

Criar configuração e fatos de monitoramento sem credenciais:

- `Storage_Usage_Account`: provider, alias, referência lógica da conta, storages/buckets associados, classe de armazenamento, ciclo e configuração de limites. Não armazenar API secrets.
- `Storage_Usage_Current`: uma leitura mais recente por conta, métrica e período, com valor usado, limite, unidade, percentagem, data da fonte, hora da coleta e estado da leitura.
- `Storage_Usage_History`: snapshots append-only para tendência e auditoria.
- `Storage_Usage_Alert_State`: limiar, período, estado de cruzamento, data do último e-mail e chave de deduplicação.

Chaves únicas devem usar a identidade da conta do provider, métrica e janela/período. O mapeamento de múltiplos buckets para uma mesma conta deve ser explícito, para somar buckets quando a métrica permitir e contar o limite da conta uma única vez. O painel pode ser uma view, por exemplo `vw_Storage_Usage_Global`, que devolve provider, alias, métrica, usado, limite, percentual, janela e atualização.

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

1. Inventariar IDs/aliases dos providers, contas de cobrança e buckets; declarar relações conta–bucket–storage.
2. Confirmar limites que definem os 80% por provider e métrica. Usar quotas/plano Cloudinary, franquia/configuração R2 e quotas ou orçamento/caps B2 com unidade claramente descrita.
3. Confirmar acesso de leitura para GraphQL/R2 e disponibilidade dos Usage Reports B2; criar credenciais somente de leitura fora do Git e dos exports sanitizados.
4. Confirmar o destino do e-mail de alerta e se o painel inicial será SQL/view ou uma interface existente.
5. Versionar DDL e contratos normalizados; implementar coletores em workflows separados e o subfluxo comum.
6. Validar leituras abaixo/no/acima do limiar, deduplicação, troca de período, buckets duplicados, erro/staleness e ausência de dados sensíveis.
7. Exportar e auditar os workflows sanitizados. Ativar gradualmente depois de comparar a primeira leitura com os painéis dos providers.

## Gates pendentes

- Limites por métrica e política: percentual de franquia/plano ou orçamento/cap configurado.
- Mapeamento de cada conta de cobrança para alias e buckets; em especial, se B2-01/B2-02 e os IDs R2 compartilham contas.
- Habilitação e acesso aos relatórios B2.
- Destinatários e remetente de e-mail.
- Destino do painel: consulta/view SQL ou interface já usada pelo Core.
- Acesso ao DDL real antes de aplicar migração: conferir `SHOW CREATE TABLE Cloudinary_Usage` e regras de unicidade.

Nenhum workflow ou banco foi alterado como parte desta proposta.
