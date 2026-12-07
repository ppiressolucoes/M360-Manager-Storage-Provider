# Registro WordPress B2: provider não reconhecido — 07/12/2026

## Evidência

O fluxo de publicação BOA enviou ao endpoint REST de mídia externa um item com provider backblaze_b2 e URL HTTPS do Worker B2-01 HML. O proxy n8n encaminhou a chamada ao WordPress de boatrilha.com, e a origem respondeu HTTP 400 com reason unsupported_provider.

A resposta não indica falha de upload nem erro do Worker. Na versão 0.1.12 fornecida pelo usuário, o handler diferencia provider desconhecido de provider desabilitado e URL não autorizada. O Registry padrão trazia Cloudinary e Cloudflare R2, sem inicializar Backblaze B2.

## Correção preparada

A versão candidata 0.1.13 parte do pacote 0.1.12 informado como versão em produção e inclui backblaze_b2 nos defaults do Registry, habilitado e em passthrough. Instalações com uma opção de Registry já salva recebem o provider quando ele está ausente, preservando configurações existentes.

A allowlist inicial contém os hosts HML conhecidos:
- flow-b2-storage-proxy-hml.core360.workers.dev
- flow-b2-02-storage-proxy-hml.core360.workers.dev

Hosts de Workers de produção não foram fornecidos; adicione cada host exato ao Registry antes de registrar URLs de produção. O evento reportado combinou o WordPress BOA de produção com uma URL de Worker HML.

## Recuperação do item enviado

O upload ao storage já ocorreu. Após instalar a versão atualizada em homologação e conferir o Registry, reexecute somente o node Registrar Mídia Virtual WP para o objeto já enviado. Não repita upload, reserva ou finalização do storage. A versão 0.1.12 reutiliza attachments somente quando a identidade técnica (SHA-256, provider, asset, public ID, URL, dimensões e MIME) coincide.

## Estado

O código e o pacote 0.1.13 foram preparados para o repositório oficial. A instalação do ZIP no WordPress, o novo POST, a associação ao post e a leitura pública da URL ainda dependem de validação operacional. Nenhuma alteração foi feita no Worker Cloudflare ou no workflow n8n.
