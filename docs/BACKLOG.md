# Backlog compartilhado — Core Manager Storage Provider

Atualizado em 02/12/2026, Brasília. Referências: [inventário atual](INVENTARIO_E_CONTINUIDADE_2026-10-20.md), [plano de evolução](PLANO_EVOLUCAO_CORE_STORAGE_PROVIDER_2026-10-23.md) e [monitoramento global de uso](MONITORAMENTO_GLOBAL_USO_PROVIDERS_2026-12-02.md).

| Prioridade | Iniciativa | Estado | Próxima ação / gate |
| --- | --- | --- | --- |
| Preservar | Cloudinary | Sucesso homologado | Preservar legado; CLOUDINARY-07 inativo |
| Operar | R2-01 | Publicação confirmada | Monitorar |
| P0 | R2-02 (11) | Novo fluxo integral não confirmado; item foi reutilizado apenas como massa do teste R2-08 | Obter evidência sanitizada de release integral |
| P0 | B2-01 (12) | Upload PEL aprovado; finalização da reexecução parcial rejeitada corretamente porque o token anterior já havia sido consumido | Executar fluxo integral desde Start para obter nova reserva; se B2-01 for selecionado, confirmar `existing=true`, finalização e URL |
| P0 | B2-02 (13) | Revisão mais recente implantada; novo objeto PEL gravado por HEAD=404 e PUT normal, sem bypass | Repetir o mesmo binário para confirmar HEAD=200/`existing=true` e validar a URL pública |
| Operar | R2-03 (14) | Publicação confirmada | Monitorar |
| Operar | R2-04 (15) | Publicação confirmada | Monitorar |
| P0 | R2-05 (16) | Testes isolados e cadastro inativo confirmados | Consultar estado real; confirmar ativação e publicação integrada |
| P0 | R2-06 (17) | Testes isolados e cadastro inativo confirmados | Consultar estado real; confirmar ativação e publicação integrada |
| P0 | R2-07 (18) | Testes isolados e cadastro inativo confirmados em 21/10 | Revisar/efetivar ativação preparada e confirmar publicação integrada |
| P0 | R2-08 (19) | Ativo em homologação; upload, URL pública e deduplicação isolados aprovados | Observar seleção natural, finalização e publicação integrada |
| P1 | Baseline operacional | Export v0.4 e nove Code nodes recuperados/sanitizados; Worker R2 e DDLs ainda incompletos | Recuperar Worker R2 e `SHOW CREATE PROCEDURE` |
| P1 | Observabilidade B2 degradada | Worker informa `lookup_status` e `lookup_bypassed`, mas sucesso com bypass ainda não gera sinal operacional | Persistir os campos na finalização e alertar quando `lookup_bypassed=true` |
| P0 | Registro de mídia WP M360 | v0.3 liga erro a Wait 120s e retorna ao registro sem refazer storage; faltam classificação, limite e restauração de contexto | Inserir gates antes de publicar e recuperar export sanitizado para auditoria |
| P2 | Retry de até três tentativas | v0.4 homologada em falha real: B2 falhou, retry reservou R2 e concluiu com sucesso | Aplicar classificador candidato e publicar/auditar v0.5 |
| P1 | Monitoramento global de uso — Cloudinary, B2 e R2 | Arquitetura e SPs Reserva/Finaliza registradas; Cloudinary é a única rotina de métricas confirmada; ainda não aplicado | Registrar o SQL Cloudinary aceito; identificar o mecanismo Core homologado e as rotinas de coleta/escrita B2 e R2; ligar R2-02 (`storage_id=11`) à conta Cloudflare Storage em `Config_API_IA`; consultar [auditoria SQL](../sql/001_monitoramento_global.sql) e [inventário da arquitetura](ARQUITETURA_CORE_MANAGER_STORAGE_PROVIDER_2026-12-02.md); então elaborar view/SP sobre o modelo existente; consultar [plano](MONITORAMENTO_GLOBAL_USO_PROVIDERS_2026-12-02.md) |
| P4 | Entrega R2 de produção | URLs `r2.dev` usadas em homologação | Planejar domínio/CDN, compatibilidade e rollback |
| Aguardar | OCI | Apenas sugestão | Reavaliar somente se priorizado |

## Ordem de evolução consolidada em 23/10 (registro histórico)

A sequência abaixo registra a decisão histórica de 23/10. Para o estado atual, a tabela deste backlog prevalece: em 02/12 o monitoramento foi ampliado para Cloudinary, B2 e R2 e passou a P1, com plano próprio. A proposta ainda aguarda os gates de conta, limite e acesso listados no documento.

1. **P0 — B2:** recuperar B2-01 e B2-02, começando pelo probe autenticado somente leitura de B2-01.
2. **P1 — classificação:** fallback real B2 → R2 homologado; publicar v0.5 com precedência do upstream 403.
3. **P2 — baseline/evidências restantes:** recuperar artefatos operacionais e fechar R2-02, R2-05, R2-06, R2-07 e a inclusão controlada de R2-08.
4. **P3 — observabilidade:** implementar monitoramento R2/B2 inicialmente sem bloqueio automático.
5. **P4 — produção:** definir entrega R2, compatibilidade de URLs, SLOs e rollback.

Critérios de aceite, dependências e limites estão no [plano de evolução de 23/10](PLANO_EVOLUCAO_CORE_STORAGE_PROVIDER_2026-10-23.md). Esta consolidação não executou ativações, imports, procedures ou testes contra runtimes operacionais.

## Próxima retomada de falha

O gatilho ocorreu em B2-01 em 23/10: `b2_upload_failed`, HTTP 502 e upstream 520. A evidência e o candidato estão em [Falha B2-01 e preparação do retry](FALHA_B2_01_E_RETRY_2026-10-23.md). Classificar erro sanitizado; finalizar e validar reserva antes de nova; preservar binário/contexto e limitar tentativas. Cooldown temporário impede repetição imediata da conta. Timeout ou resposta ambígua pode ter escrito objeto e deve ser reconciliado. Falha de finalização e tentativas esgotadas encerram com erro. Os artefatos locais não provam implantação do laço.

Após a publicação da v0.4, B2-01 e B2-02 produziram alertas reais independentes de `b2_lookup_failed`, com HTTP 502 do Worker e upstream 403 no `HEAD` inicial. Não houve tentativa de PUT nessas ocorrências. O alerta/finalização de falha está comprovado, mas os e-mails não demonstram a passagem pelo retorno do retry nem o resultado terminal. O candidato agora dá precedência ao status upstream 401/403/404, classifica como `configuracao_storage` e aplica cooldown de 60 minutos. A causa operacional deve ser tratada nas credenciais, capabilities e escopo de bucket de cada conta B2.

Uma captura completa de execução fornecida em seguida comprovou o restante do laço para uma ocorrência: após falhar no ramo B2, finalizar a reserva, alertar e restaurar o contexto, o IF retornou à preparação; a segunda reserva selecionou Cloudflare R2 e terminou em `Valida Finalização Sucesso`. Portanto, o retry entre providers está homologado em runtime. Continua pendente corrigir os dois acessos B2 e promover o classificador revisado para a v0.5.

Os dois acessos B2 foram posteriormente recuperados. B2-01 passou por health autenticado, PUT, deduplicação e entrega pública no deployment atual. B2-02 reproduziu o 403 no probe; a criação de uma nova Application Key corrigiu o acesso e passou pelos mesmos quatro gates. Após revogar a chave anterior de B2-02 e repetir o probe, a prioridade retorna à publicação/auditoria da v0.5 do classificador.

## Monitoramento

Em 02/12/2026, o escopo foi consolidado para Cloudinary, Backblaze B2 e Cloudflare R2, com relatório SQL/SP e alerta por e-mail ao cruzar 80% do limite configurado. Por orientação do usuário, Core_Storage_Provider é a fonte de cotas e comportamento; o relatório deve reutilizar essa estrutura. O cadastro de contas API fica em Config_API_IA. A auditoria está versionada e somente leitura; não há view/tabelas globais aplicadas. Definições confirmadas de tabela/procedures e pendências estão no [inventário da arquitetura](ARQUITETURA_CORE_MANAGER_STORAGE_PROVIDER_2026-12-02.md) e no [plano de monitoramento](MONITORAMENTO_GLOBAL_USO_PROVIDERS_2026-12-02.md).

## Pendências transversais e artefatos

- Confrontar SQL reconstruído com SHOW CREATE PROCEDURE do runtime; sem aplicar automaticamente.
- Obter export operacional sanitizado atual do storage e código completo R2; baseline existente não foi reimportado após sanitização.
- Validar concorrência, TTL e datas históricas UTC/UTC−3 antes de migração.
- Revisar erros anteriores ao HTTP, pool vazio e driver desconhecido para evitar reserva órfã.
- Avaliar histórico separado de reservas; tabela atual mantém estado operacional.
- Revisar retenção de execuções e rotação recomendada de secrets expostas; não confirmada.
- Investigar permissão/redirecionamento pós-save no Registry; cadastro persistiu, causa não confirmada.
- Planejar entrega R2 adequada ao tráfego de produção e compatibilidade das URLs antigas.
- Manter JSON/Code nodes/SQL por fluxo e sprint conforme [catálogo](ARTEFATOS_DAS_SPRINTS.md); sincronizar GitHub ao concluir ações, sem secrets.
