# Testes de banco isolado

Execute apenas em PostgreSQL descartável, sem rede e sem credenciais reais. Os fixtures simulam `auth.uid()` e políticas: não representam Supabase Auth real nem o estado de Preview.

Ordem: `fixture.sql`, schema do commit base `git show HEAD:schema.sql`, `fixture-policies.sql`, `migration_archive_profiles.sql`, `write-boundary.sql`, `unarchive.sql`, `slot-actions.sql`, `edit-revision.sql`, `legacy-announcement.sql`, `create-delete.sql`, `batch-rollback.sql`, `batch-delete.sql`, `batch-success.sql`, `privileges.sql`, `slot-integrity.sql`, `mass-color.sql`, `new-rpc-security.sql` e, depois de `migration_planejamento_compartilhado.sql` e `migration_planejamento_sem_reserva.sql`, `planejamento-compartilhado.sql` (e, depois de `migration_planejamento_configuracoes.sql`, `configuracoes-planejamento.sql`). Use `psql -X -v ON_ERROR_STOP=1 -1` para cada arquivo, em um banco vazio. A fixture é sintética e deliberadamente permissiva para testar as restrições.

`planejamento-compartilhado.sql` cobre `schedule_plans` e as funções `plan_*` (acesso só por funções, sem reserva por aparelho, idempotência por `request_id`, cópia entre coordenadores, expiração); cria seus próprios perfis sintéticos, então rode-o uma vez por banco (a `migration_planejamento_compartilhado_rollback.sql` desfaz as duas migrations; `migration_planejamento_sem_reserva.sql` é idempotente e só substitui funções). `planejamento-concurrency.sh` (`PG_LOCAL_SOCKET_DIR=<dir> PG_LOCAL_DB=<banco> tests/database/planejamento-concurrency.sh`, após a migration) dispara sessões `psql` paralelas e confere: `plan_open` idempotente (uma só linha), um único sucesso em `plan_save` com a mesma revisão e purga paralela de vencidos sem deadlock.

`concurrency.cjs` confirma o container de teste pelo nome, imagem, ausência de rede e portas. Ele exige o banco `audit_final4` já inicializado pela ordem acima e cria dados sintéticos próprios. Executa cada par nas duas ordens. Alterar o nome do banco exige revisar a configuração do script; nunca o aponte para um banco existente.

`legacy-reproduction.sql`, `archive-integration.sql`, `direct-unassignment.sql`, `edit-history.sql` e `rollback.sql` registram testes de etapas anteriores. Alguns dependem de permissões diretas que a migration agora revoga e, portanto, não compõem a sequência atual de regressão.

## Espelho das policies do Preview (v1.39)

`fixture-preview-policies.sql` reproduz as policies e grants observados (somente leitura) no Supabase Preview e substitui `fixture-policies.sql` quando se quer testar contra o estado real. `preview-archived-actor.sql` (após a migration) prova que um administrador arquivado não escreve em `app_settings`, avisos, missas etc., que `app_settings` continua legível por `anon` e que um perfil arquivado sem vínculo não pode ser reivindicado. `unarchive.sql` cobre a reativação. Para a concorrência sem Docker: `PG_LOCAL_SOCKET_DIR=<dir do socket> PG_LOCAL_PORT=<porta> PG_LOCAL_DB=audit_final4 node tests/database/concurrency.cjs`.

Recuperação: `migration_archive_profiles_rollback.sql` remove tudo o que a migration criou, preserva colunas e histórico e restaura os grants anteriores.

## Saúde do banco (proposta v1.43, não aplicada)

`migration_v143_db_health.sql` (índices em chaves estrangeiras, revogação de `handle_new_user()` e policies com `(select auth.uid())`) e o rollback `migration_v143_db_health_rollback.sql` foram validados aplicando sobre `fixture-preview-policies.sql` + `migration_archive_profiles.sql`, repetindo a migration (idempotência), rodando `preview-archived-actor.sql`, `unarchive.sql`, `write-boundary.sql`, `slot-actions.sql`, `edit-revision.sql`, `create-delete.sql`, `batch-success.sql`, `privileges.sql` e `new-rpc-security.sql`, e comparando as policies antes e depois do rollback. `ops/2026-11-cron-auth-fix.sql` é um roteiro para o Production (segredo via Vault), sem valores.

## Configurações do planejamento

`migration_planejamento_configuracoes.sql` (após as duas migrations de planejamento; idempotente, **não semeia dados**) cria `planner_settings` (uma linha por coordenador; RLS sem políticas), `planner_settings_get/save` (validação de missas padrão e regras da lâmpada), `plan_copy` de 4 argumentos (copia as configurações do dono da origem na mesma transação) e `ownerHasSettings` em `plan_item`. `configuracoes-planejamento.sql` cobre privilégios, validações, normalização, isolamento entre coordenadores, cópia com/sem configurações, origem sem configurações significativas, atomicidade e cascade; rode-o uma vez por banco. `migration_planejamento_configuracoes_rollback.sql` remove tudo isso (as configurações salvas são apagadas) e restaura `plan_item`.

## Histórico só para escala publicada

`migration_draft_history.sql` (após `migration_archive_profiles.sql`; idempotente) faz `record_slot_replacement` gravar `assignment_changed` só quando a missa está publicada e move para `schedule_assignment_history_draft_backup` (sem acesso para `anon`/`authenticated`) os `assignment_changed` de missas hoje em rascunho; missas publicadas e `member_archived` não são tocados. `draft-history.sql` (rode uma vez por banco, depois da migration) cobre edição de rascunho sem histórico, troca real em missa publicada registrada e arquivamento ainda registrado. `migration_draft_history_rollback.sql` restaura o trigger anterior e devolve as linhas do backup. O teste falha sem a migration.
