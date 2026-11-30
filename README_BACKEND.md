# Backend e sincronização — Reconstruir_CREA-RS

Esta entrega acrescenta **autenticação Supabase, sincronização manual de rascunhos, RLS e atribuição de códigos no servidor** à interface estática.

## Arquivos novos/alterados
- `cloud.js`: login, logout, validação do perfil ativo e botão de sincronização manual.
- `supabase/config.example.js`: modelo da configuração pública. Criar `supabase/config.js` localmente e preencher.
- `supabase/migrations/20261130_backend.sql`: atribuições de ocorrência, contador transacional, RPC de sincronização, policies RLS.
- `index.html` e `styles.css`: painel de login/sincronização.

## Instalação no Supabase
1. Crie um projeto Supabase.
2. SQL Editor: execute primeiro `supabase/schema.sql`.
3. Execute depois `supabase/migrations/20261130_backend.sql` **uma única vez**. A migration cria policies; não a execute novamente sem remover/revisar as policies existentes.
4. Em Authentication, crie um usuário inicial (e-mail do administrador).
5. Crie a organização e associe o usuário ao perfil de administrador usando SQL Editor. Exemplo, substitua os valores e o UUID do usuário obtido em Authentication → Users:

```sql
insert into public.organizations(name) values ('CREA-RS') returning id;
-- Com o organization_id retornado:
insert into public.profiles(id, organization_id, full_name, role, active)
values ('UUID-DO-USUARIO-AUTH', 'UUID-DA-ORGANIZACAO', 'Administrador', 'admin', true);
```

6. Para cada operador, crie a conta em Authentication e o perfil `role='operator'`, `active=true`, ligado à mesma organização.
7. Cadastre ocorrência oficial na tabela `occurrences` e atribua operador em `occurrence_operators`. O texto digitado no campo Ocorrência do formulário precisa corresponder ao título e município cadastrados. Administrador pode criar ocorrência via sincronização, operador não.
8. Copie `supabase/config.example.js` para `supabase/config.js`; preencha `url` e chave `publishable/anon` do projeto. A chave pública é apropriada para frontend somente com RLS ativo. Nunca exponha `service_role`.
9. Envie `cloud.js`, `supabase/config.js` e a migration/schema para o caminho publicado do site. Se a página está em `/pl/`, os arquivos precisam estar dentro da pasta `pl` do repositório, mantendo o caminho `supabase/config.js`.
10. Faça hard refresh (Ctrl+F5) ou limpe o cache do PWA.

## Fluxo
- O operador salva rascunhos offline no navegador.
- Login exige conexão e valida perfil ativo no banco.
- O operador aciona **Sincronizar pendências**; não há sincronização automática ao abrir/reconectar.
- O banco atribui códigos únicos por organização/ano com contador transacional.
- Possível duplicidade por endereço ou distância geográfica inferior a aproximadamente 20 m retorna `possible_duplicate`; o registro local não é apagado.
- O banco atribui status inicial `approved` ou `pending` por completude básica. Isso é validação cadastral automática, não aprovação técnica por responsável.

## Limitações desta etapa — não usar ainda para laudo oficial
- Fotos permanecem desativadas e não há upload para Storage nem geração de marca d'água.
- Não há geração/assinatura de PDF final, modelo institucional, trilha de alterações completa nem painel administrativo CRUD integral.
- O campo ocorrência ainda é texto livre na interface; a sincronização do operador depende de ocorrência e atribuição previamente cadastradas.
- O mecanismo de duplicidade é uma triagem heurística, não substitui confirmação humana e pode sinalizar falsos positivos.
- A migration é uma base inicial: faça revisão de segurança, teste em projeto Supabase separado e validação jurídica/privacidade antes de dados reais.
