# Baseline candidata v0.1.13

Base real: pacote WordPress v0.1.12 fornecido pelo usuário e informado como versão em produção em 07/12/2026. SHA-256 do ZIP original: 638701CEC6728A8FCD510710D8A11CE6EAADB01EAF16C868FDB7510DC77EE9B4.

A v0.1.13 adiciona Backblaze B2 aos defaults do Storage Provider Registry, habilitado em modo passthrough, com hosts HML explícitos para os Workers B2-01 e B2-02. Instalações que já tenham uma opção de Registry recebem o provider quando estiver ausente; configurações existentes são preservadas. Cloudinary e Cloudflare R2 mantêm seus contratos.

Hosts conhecidos nesta evidência:
- flow-b2-storage-proxy-hml.core360.workers.dev
- flow-b2-02-storage-proxy-hml.core360.workers.dev

Hosts de Workers de produção não foram fornecidos nesta tarefa. Eles devem ser adicionados como hosts exatos no Registry WordPress antes de usar URLs de produção. A solicitação atual combina o endpoint WordPress de produção BOA com uma URL de storage HML; valide a segregação de ambiente antes de publicar a mídia.

O pacote WordPress deve conter a pasta m360-external-featured-media e o arquivo principal m360-external-featured-media.php. Não embuta credenciais, assets, conteúdo ou configuração de um portal no repositório ou no pacote.

A v0.1.13 é candidata no repositório; não há confirmação de instalação em WordPress, reexecução do endpoint ou publicação em runtime.