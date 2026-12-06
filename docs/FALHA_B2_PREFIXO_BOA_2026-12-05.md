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

## Resultado da reexecução

Em 05/12/2026, o usuário reexecutou o node de upload. A resposta confirmou o objeto em `boa/featured`, com `existing=false`, `lookup_status=403`, `lookup_bypassed=true` e `reconciled_after_put_error=false`. A captura do console B2 mostra o prefixo `boa` com aproximadamente 136.5 KB, compatível com o tamanho informado pelo node. Isso confirma que a validação de destino e o PUT funcionaram.

A leitura HEAD para deduplicação foi negada com 403 e o Worker prosseguiu pelo contorno de PUT. Não é uma verificação limpa de leitura, deduplicação ou entrega pública; a URL ainda precisa ser aberta/validada e a finalização da reserva precisa ser confirmada.

Na S3-Compatible API do Backblaze, `readFiles` habilita `Head Object` e `Get Object`, enquanto `writeFiles` habilita upload. O resultado é consistente principalmente com uma chave sem `readFiles`. Conferir também restrição de bucket/prefixo. Como a mesma configuração do Worker atende os destinos listados, uma chave com `namePrefix` limitado somente a `boa/featured/` pode bloquear os outros prefixos. A correção recomendada é criar uma Application Key substituta com `readFiles` e `writeFiles`, restrita ao bucket correto e sem prefixo estreito; atualizar a chave e o ID nos secrets do Worker, validar, e só então revogar a anterior. As capacidades de uma chave existente não podem ser alteradas. [Mapeamento de capacidades S3 do Backblaze](https://www.backblaze.com/docs/cloud-storage-s3-compatible-app-keys), [substituição de Application Keys](https://www.backblaze.com/docs/cloud-storage-map-iam-policies-and-s3-acls-to-backblaze-b2-access-controls).

## Estado do deployment e próximos gates

O usuário informou deployment do código ajustado em Cloudflare produção. A resposta e a captura desta reexecução apontam especificamente para o Worker e bucket de HML, portanto essa evidência homologa a correção do prefixo em HML; a implantação de produção não foi verificada independentemente.

1. Confirmar `/health/storage` autenticado; `boa` deve retornar 404 para sentinela inexistente (ou 200 se existir) e `bucket_read_verified=true`. Um 403 indica capacidade/prefixo de leitura ainda pendente.
2. Após trocar a Application Key, repetir o mesmo binário desde o início; espera-se que o HEAD retorne 404 na primeira gravação, e `existing=true` na repetição, sem bypass.
3. Confirmar a URL pública com GET e a finalização da reserva no Core.
4. Em 05/12/2026, o usuário informou que atualizou o Worker B2-02 com a lista compartilhada. Health check, upload, deduplicação, URL pública e finalização dessa conta ainda precisam de evidência própria; usar a Application Key independente de B2-01.
Esta análise não executou deployment. O usuário informou que a revisão foi implantada em Cloudflare produção; nenhum binário, token de reserva, hash completo ou credencial foi versionado. Nenhum binário, token de reserva, hash completo ou credencial foi versionado.