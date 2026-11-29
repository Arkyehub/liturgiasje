-- Corrige: editar uma escala em RASCUNHO gerava histórico "Anteriormente", exibido como se fosse troca.
-- Regra nova: só é troca (assignment_changed) a mudança de leitor feita com a missa publicada.
-- update_mass_with_slots marca a missa como rascunho antes de alterar os slots, então a edição do admin nunca grava;
-- trocas reais (perform_slot_action) só ocorrem em missa publicada e continuam registradas. member_archived não muda.
-- Limpeza: move para um backup (não apaga) os assignment_changed de missas hoje em rascunho. Isso também libera a
-- exclusão desses rascunhos, hoje bloqueada por slot_has_assignment_history. Missas já publicadas não são tocadas
-- (não há published_at para separar ruído de rascunho de troca real). Idempotente.
-- Recuperação: migration_draft_history_rollback.sql. Production/Preview só com autorização específica.
CREATE TABLE IF NOT EXISTS public.schedule_assignment_history_draft_backup (LIKE public.schedule_assignment_history INCLUDING ALL);
ALTER TABLE public.schedule_assignment_history_draft_backup ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.schedule_assignment_history_draft_backup FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.record_slot_replacement() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF OLD.profile_id IS NOT NULL AND OLD.profile_id IS DISTINCT FROM NEW.profile_id
     AND EXISTS (SELECT 1 FROM public.masses m WHERE m.id = OLD.mass_id AND m.is_published IS TRUE)
     AND NOT (NEW.profile_id IS NULL AND EXISTS (
       SELECT 1 FROM public.schedule_assignment_history h
       WHERE h.slot_id = OLD.id AND h.profile_id = OLD.profile_id
         AND h.event_type = 'member_archived' AND h.occurred_at = now()
         AND h.actor_auth_user_id IS NOT DISTINCT FROM auth.uid()
     )) THEN
    INSERT INTO public.schedule_assignment_history(slot_id, mass_id, role, profile_id, event_type, actor_auth_user_id)
      VALUES(OLD.id, OLD.mass_id, OLD.role, OLD.profile_id, 'assignment_changed', auth.uid());
  END IF;
  RETURN NEW;
END $$;

DO $$
DECLARE moved integer;
BEGIN
  PERFORM pg_advisory_xact_lock(13739001);
  INSERT INTO public.schedule_assignment_history_draft_backup
    SELECT h.* FROM public.schedule_assignment_history h
    JOIN public.masses m ON m.id = h.mass_id
    WHERE h.event_type = 'assignment_changed' AND m.is_published IS NOT TRUE
    ON CONFLICT (id) DO NOTHING;
  DELETE FROM public.schedule_assignment_history h
    USING public.masses m
    WHERE m.id = h.mass_id AND h.event_type = 'assignment_changed' AND m.is_published IS NOT TRUE
      AND EXISTS (SELECT 1 FROM public.schedule_assignment_history_draft_backup b WHERE b.id = h.id);
  GET DIAGNOSTICS moved = ROW_COUNT;
  RAISE NOTICE 'draft assignment_changed rows moved to backup: %', moved;
END $$;
