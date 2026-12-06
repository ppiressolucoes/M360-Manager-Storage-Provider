# Falha de upload B2 — prefixo boa/featured

Data do relato: 05/12/2026. Ambiente: fluxo n8n Storage Media External e Worker B2 de homologação. Este registro não comprova deployment.

## Evidências

O usuário confirmou que o binário foi baixado e está presente. O n8n envia `storage_folder=boa/featured` no cabeçalho `x-storage-folder` para B2-01 e recebeu HTTP 400 com `invalid_media_metadata`.

A captura do console B2 fornecida nesta conversa mostra o bucket de homologação com os prefixos `m360` e `pel`; `boa` não aparece na listagem. A imagem é evidência do estado visível na captura, não de permissões da application key.

No contrato versionado, `Upload S3B2 - Proxy` envia `storage_folder` como `x-storage-folder`. O Worker monta `<folder>/<sha256>.<extension>`. A validação de metadados ocorre antes de ler o corpo binário e antes de chamar HEAD ou PUT no B2.

Para os metadados informados, MIME JPEG, extensão jpg, dimensões 1200×800 e SHA-256 no formato hexadecimal de 64 caracteres satisfazem o contrato. O prefixo `boa` não estava na allowlist do Worker (`m360|pel|trilhas`), por isso a chave é recusada pelo próprio Worker.

O classificador n8n agrupa `invalid_media_metadata` como `entrada_invalida` e define `retryable=false`; repetir a mesma entrada não resolve o erro.

## Como o prefixo funciona no B2

O bucket B2 apresenta pastas como prefixos virtuais. Um PUT para uma chave como `boa/featured/<sha256>.jpg` pode criar esse prefixo sem a criação manual de uma pasta vazia. A pasta vazia criada pela interface é um marcador separado e não é requisito para gravar objetos. Consulte a [documentação oficial do Backblaze sobre buckets e pastas](https://www.backblaze.com/docs/cloud-storage-buckets).

Se a application key estiver limitada por `namePrefix`, verificar que a restrição permite a chave iniciada por `boa/featured/`; as permissões atuais não foram comprovadas pela captura. Consulte [Application Keys do Backblaze](https://www.backblaze.com/docs/cloud-storage-application-keys).

## Correção candidata

A branch centraliza os destinos na constante `ALLOWED_PORTALS`, usada pela validação do upload, pelas rotas públicas GET/HEAD e pelas sondagens de `/health/storage`. A lista contém m360, pel, trilhas e boa. Para adicionar outro destino, inclua o slug nessa constante e confirme que a application key B2 permite o prefixo correspondente.

## Estado do deployment e homologação pendente

Em 05/12/2026, o usuário informou que o código ajustado foi atualizado e implantado em Cloudflare produção. Esse status é confirmação do usuário; endpoint e revisão ativa não foram verificados independentemente. O payload da falha original apontava para HML, portanto é necessário confirmar que a revisão está no Worker correspondente ao endpoint da execução.

1. Consultar `/health/storage` autenticado e confirmar `probe_statuses.boa` (esperado 404 para a chave-sentinela inexistente, ou 200 se ela existir) e `bucket_read_verified=true` para todos os destinos. Um 403 em `boa` indica que a application key/capability não cobre esse prefixo.
2. Reexecutar uma publicação controlada desde o início do fluxo para obter uma nova reserva.
3. Confirmar resposta HTTP 200, objeto e URL pública; confirmar também a finalização da reserva no Core.
4. Se `boa` também for usado em B2-02, conferir a lista de destinos e homologar o Worker dessa conta separadamente.
Esta análise não executou deployment. O usuário informou que a revisão foi implantada em Cloudflare produção; nenhum binário, token de reserva, hash completo ou credencial foi versionado. Nenhum binário, token de reserva, hash completo ou credencial foi versionado.