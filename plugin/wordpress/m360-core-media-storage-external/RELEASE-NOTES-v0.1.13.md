# M360 - Core Media Storage External v0.1.13

## Backblaze B2 no Registry padrão

- Inclui o provider lógico backblaze_b2 nos defaults do Storage Provider Registry, habilitado e em modo passthrough.
- Adiciona a allowlist exata dos Workers HML conhecidos B2-01 e B2-02.
- Instalações com Registry já salvo recebem o provider padrão quando ele ainda não existe; configurações já existentes são preservadas.
- Protege a chave do provider contra remoção acidental e mantém delivery_mode passthrough.
- Resolve a causa do HTTP 400 unsupported_provider quando backblaze_b2 ainda não está cadastrado no Registry WordPress.

## Compatibilidade e operação

- Mantém os contratos Cloudinary e Cloudflare R2.
- Não altera Workers, endpoints REST, workflow n8n, credenciais, uploads, objetos existentes nem metadados de attachments.
- Hosts B2 de produção precisam ser adicionados como hosts exatos ao Registry; a allowlist embutida cobre somente os dois Workers HML identificados nesta evidência.
- O evento de 07/12/2026 usou a origem WordPress BOA de produção com uma URL do Worker B2 HML. Alinhe os ambientes antes de publicar conteúdo final.

## Validação operacional pendente

Após instalar a v0.1.13 em homologação, conferir no Registry o provider Backblaze B2 e a URL do Worker; reexecutar somente Registrar Mídia Virtual WP para o objeto já enviado. O pacote não foi instalado no WordPress por esta alteração de repositório.