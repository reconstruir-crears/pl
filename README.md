# CREA-RS — Vistorias e Laudos (base inicial)

## O que esta entrega é

Protótipo estático responsivo para validar interface e publicar uma primeira versão de demonstração no GitHub Pages. Inclui navegação entre telas, formulário, captura/entrada manual de coordenadas, regra de texto dos moradores, disciplinas expansíveis, desenho de zonas no mapa e armazenamento local de rascunhos/zonas no navegador.

**Não é ainda o sistema de produção.** Não contém login real, banco conectado, sincronização offline/online, atribuição efetiva de operadores, detecção transacional de duplicidade, upload de fotos, aprovação segura no servidor, códigos definitivos concorrentes ou assinatura de laudo. Os controles de foto estão desativados nesta base. Não cadastrar dados pessoais ou laudos reais.

A identificação visual CREA-RS é apenas uma marca textual provisória; inserir a arte oficial autorizada no projeto quando disponível.

## Publicar gratuitamente no GitHub Pages

1. Entre em https://github.com e crie um repositório **público** chamado `Reconstruir_CREA-RS` (GitHub Free exige repositório público para Pages).
2. Descompacte este ZIP no computador.
3. Abra o repositório e clique em **Add file → Upload files**.
4. Arraste os arquivos e pastas desta pasta para a área de upload. Não envie a pasta externa que contém o ZIP; envie `index.html`, `app.js`, `styles.css`, `manifest.json`, `sw.js`, `README.md` e a pasta `supabase`.
5. Clique em **Commit changes**.
6. No repositório, abra **Settings → Pages**.
7. Em **Build and deployment**, escolha **Deploy from a branch**.
8. Selecione branch `main` e pasta `/ (root)`; clique **Save**.
9. Aguarde a publicação e abra `https://SEU-USUARIO.github.io/Reconstruir_CREA-RS/`.
10. No smartphone, abra o endereço no navegador e use **Adicionar à tela inicial/Instalar aplicativo** quando disponível.

A publicação pode levar alguns minutos. GitHub Pages hospeda arquivos estáticos; não executa banco de dados ou código servidor.

## Backend gratuito para próxima etapa (Supabase)

O sistema completo necessita backend para autenticação, dados centralizados, sincronização, IDs definitivos, validação de duplicidade e armazenamento de fotos. Esta base inclui apenas o esqueleto SQL.

1. Crie conta em https://supabase.com e um projeto Free.
2. No painel do projeto, abra **SQL Editor → New query**.
3. Copie `supabase/schema.sql`, cole e execute.
4. Em **Project Settings → API**, copie a URL do projeto e a chave pública/Publishable (não a `service_role`).
5. Não coloque a chave `service_role` em arquivos publicados. A chave pública só pode ser usada com RLS e políticas adequadas.
6. Antes de conectar o frontend, implemente e teste as policies RLS por organização e perfil. O SQL liga RLS e deliberadamente não libera policies genéricas.
7. Configure autenticação, buckets privados para fotos, funções de sincronização e geração transacional de códigos no backend. Isso será uma etapa de desenvolvimento separada.

### Limites do plano gratuito (consultar antes de produção)

As quotas e condições mudam. No momento da consulta, o Supabase Free indica, entre outros, banco de 500 MB por projeto, armazenamento de arquivos de 1 GB e pausa de projetos após período de inatividade. Não é uma garantia de disponibilidade para operação institucional; avalie backups, privacidade, suporte e plano pago antes de usar dados reais.

## Mapa

A primeira versão utiliza Leaflet e tiles públicos do OpenStreetMap. O mapa precisa de internet para carregar a cartografia; os registros criados nesta demonstração ficam localmente no navegador. Respeite a política de uso do serviço de tiles e não trate o serviço público como SLA de produção.

## Segurança e privacidade

- Repositório Pages público: nunca incluir nomes, CPF, endereços reais, fotos, credenciais ou dados de ocorrência.
- Nunca publicar secrets ou chave `service_role`.
- Dados locais do navegador não são backup e podem ser apagados pelo usuário/navegador.
- Não usar este protótipo para emitir laudos oficiais.
