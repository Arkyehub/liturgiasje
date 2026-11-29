-- Rollback de migration_draft_history.sql: restaura o trigger anterior e devolve ao histórico as linhas
-- guardadas no backup (a tabela de backup é removida depois de devolvidas). Não apaga nada que já esteja no histórico.
CREATE OR REPLACE FUNCTION public.record_slot_replacement() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF OLD.profile_id IS NOT NULL AND OLD.profile_id IS DISTINCT FROM NEW.profile_id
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
DO $$ BEGIN
  IF to_regclass('public.schedule_assignment_history_draft_backup') IS NOT NULL THEN
    INSERT INTO public.schedule_assignment_history SELECT * FROM public.schedule_assignment_history_draft_backup ON CONFLICT (id) DO NOTHING;
    DROP TABLE public.schedule_assignment_history_draft_backup;
  END IF;
END $$;
