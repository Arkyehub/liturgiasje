\set ON_ERROR_STOP on
-- Regressão: edição de escala em rascunho NÃO é troca e não pode gerar histórico "Anteriormente".
-- Depois de migration_archive_profiles.sql e migration_draft_history.sql. Dados sintéticos; rode uma vez por banco.
INSERT INTO auth.users(id) VALUES ('10000000-0000-0000-0000-0000000000ad');
INSERT INTO public.profiles(id,auth_user_id,email,full_name,role) VALUES
 ('20000000-0000-0000-0000-0000000000ad','10000000-0000-0000-0000-0000000000ad','ad@local','Admin','admin'),
 ('20000000-0000-0000-0000-0000000000a1',NULL,'a1@local','A1','reader'),
 ('20000000-0000-0000-0000-0000000000a2',NULL,'a2@local','A2','reader'),
 ('20000000-0000-0000-0000-0000000000a3',NULL,'a3@local','A3','reader');
INSERT INTO public.masses(id,date,time,month_reference,is_published) VALUES
 ('30000000-0000-0000-0000-0000000000d1','2099-03-01','10:00','2099-03',false),
 ('30000000-0000-0000-0000-0000000000d2','2099-03-02','10:00','2099-03',true);
INSERT INTO public.schedule_slots(id,mass_id,role,profile_id) VALUES
 ('40000000-0000-0000-0000-0000000000d1','30000000-0000-0000-0000-0000000000d1','2L','20000000-0000-0000-0000-0000000000a1'),
 ('40000000-0000-0000-0000-0000000000d2','30000000-0000-0000-0000-0000000000d2','2L','20000000-0000-0000-0000-0000000000a1');

-- 1) admin edita rascunho pelo fluxo real: trocar A1 -> A2 -> A3 não gera histórico
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-0000-0000-0000000000ad',false);
SELECT public.update_mass_with_slots('30000000-0000-0000-0000-0000000000d1',jsonb_build_object('date','2099-03-01','time','10:00','month_reference','2099-03','expected_revision',(SELECT schedule_revision FROM public.masses WHERE id='30000000-0000-0000-0000-0000000000d1')),jsonb_build_array(jsonb_build_object('id','40000000-0000-0000-0000-0000000000d1','role','2L','profileId','20000000-0000-0000-0000-0000000000a2')));
SELECT public.update_mass_with_slots('30000000-0000-0000-0000-0000000000d1',jsonb_build_object('date','2099-03-01','time','10:00','month_reference','2099-03','expected_revision',(SELECT schedule_revision FROM public.masses WHERE id='30000000-0000-0000-0000-0000000000d1')),jsonb_build_array(jsonb_build_object('id','40000000-0000-0000-0000-0000000000d1','role','2L','profileId','20000000-0000-0000-0000-0000000000a3')));
RESET ROLE;
DO $$ BEGIN
 IF (SELECT profile_id FROM public.schedule_slots WHERE id='40000000-0000-0000-0000-0000000000d1') <> '20000000-0000-0000-0000-0000000000a3' THEN RAISE EXCEPTION 'draft edit not applied'; END IF;
 IF EXISTS (SELECT 1 FROM public.schedule_assignment_history WHERE slot_id='40000000-0000-0000-0000-0000000000d1') THEN RAISE EXCEPTION 'draft edit created history'; END IF;
 -- rascunho sem histórico continua podendo ser apagado
END $$;

-- 2) troca real em missa publicada continua registrada
UPDATE public.schedule_slots SET profile_id='20000000-0000-0000-0000-0000000000a2' WHERE id='40000000-0000-0000-0000-0000000000d2';
DO $$ BEGIN
 IF (SELECT count(*) FROM public.schedule_assignment_history WHERE slot_id='40000000-0000-0000-0000-0000000000d2' AND profile_id='20000000-0000-0000-0000-0000000000a1' AND event_type='assignment_changed') <> 1 THEN RAISE EXCEPTION 'published change not recorded'; END IF;
END $$;

-- 3) arquivar membro continua registrando em missa futura (evento explícito, não depende do trigger)
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-0000-0000-0000000000ad',false);
SELECT public.archive_member('20000000-0000-0000-0000-0000000000a3');
RESET ROLE;
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.schedule_assignment_history WHERE slot_id='40000000-0000-0000-0000-0000000000d1' AND event_type='member_archived') THEN RAISE EXCEPTION 'archive history lost'; END IF;
END $$;
SELECT 'draft history assertions passed' AS result;
