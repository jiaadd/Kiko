-- UNEXECUTED isolated-preexisting-harness source. Never provision/run on production.
-- Harness supplies kiko.push.{user,session,token,environment,detach_a,detach_b,
-- request_a,request_b,challenge_a,challenge_b,event,device,version,batch,lease,wake,delivery}.
-- Harness APNs tokens/capabilities are placeholders in a disposable preexisting DB.
-- All mutations here roll back. No fixtures, actual deletion, or provider calls.
begin;
do $$ declare a jsonb;b jsonb;v uuid;denied boolean:=false;u uuid:=current_setting('kiko.push.user')::uuid;s uuid:=current_setting('kiko.push.session')::uuid;p jsonb;
begin
 -- testNewChallengeBindsBeforeOld
 perform public.push_configure(true);
 p:=jsonb_build_object('token',current_setting('kiko.push.token'),'environment',current_setting('kiko.push.environment'));
 a:=public.push_action(u,s,'prepare',p||jsonb_build_object('request_id',current_setting('kiko.push.request_a')));
 b:=public.push_action(u,s,'prepare',p||jsonb_build_object('request_id',current_setting('kiko.push.request_b')));
 b:=public.push_action(u,s,'register',p||jsonb_build_object('request_id',current_setting('kiko.push.request_b'),'challenge_id',b->>'challenge_id','detach_token',current_setting('kiko.push.detach_b')));v:=(b->>'registration_id')::uuid;
 begin perform public.push_action(u,s,'register',p||jsonb_build_object('request_id',current_setting('kiko.push.request_a'),'challenge_id',a->>'challenge_id','detach_token',current_setting('kiko.push.detach_a')));exception when others then if sqlerrm<>'registration_conflict' then raise;end if;denied:=true;end;
 if not denied then raise exception 'old sequence bound';end if;
 -- testTokenRotationSessionFenceAndOldDetach: retry exact current, then detach;
 -- consumed receipt must not resurrect; a second harness schedule rotates token
 -- on same session and asserts old token request is fenced by session sequence.
 p:=p||jsonb_build_object('request_id',current_setting('kiko.push.request_b'),'challenge_id',(select challenge_id from private.push_registration_challenges where request_id=current_setting('kiko.push.request_b')::uuid),'detach_token',current_setting('kiko.push.detach_b'));
 if public.push_action(u,s,'register',p)<>b then raise exception 'current retry mismatch';end if;
 perform public.push_detach(current_setting('kiko.push.detach_a'));
 if not exists(select 1 from private.push_devices where version=v) then raise exception 'old detach removed replacement';end if;
 perform public.push_detach(current_setting('kiko.push.detach_b'));denied:=false;
 begin perform public.push_action(u,s,'register',p);exception when others then if sqlerrm<>'registration_conflict' then raise;end if;denied:=true;end;
 if not denied then raise exception 'retry resurrected detached binding';end if;
end $$;
rollback;
begin;
do $$ declare u uuid:=current_setting('kiko.push.user')::uuid;s uuid:=current_setting('kiko.push.session')::uuid;e uuid:=current_setting('kiko.push.event')::uuid;r jsonb;denied boolean:=false;begin
 -- testPendingOrDeletedAccountCannotRegisterOrSend: harness user already pending
 -- or has revoked session, in separate schedules; don't perform account deletion.
 begin perform public.push_action(u,s,'prepare',jsonb_build_object('request_id',current_setting('kiko.push.request_a'),'token',current_setting('kiko.push.token'),'environment','sandbox'));exception when others then if sqlerrm<>'invalid_session' then raise;end if;denied:=true;end;
 if not denied then raise exception 'pending/revoked registration accepted';end if;
 if private.push_live(u,s) then raise exception 'pending session remained live';end if;
 r:=public.push_step(current_setting('kiko.push.batch')::uuid,current_setting('kiko.push.lease')::uuid,'manifest',jsonb_build_object('delivery_id',current_setting('kiko.push.delivery')));
 if r is not null then raise exception 'pending/deleted session produced send manifest';end if;
end $$;
rollback;
begin;
do $$ declare e uuid:=current_setting('kiko.push.event')::uuid;u uuid:=current_setting('kiko.push.user')::uuid;s uuid:=current_setting('kiko.push.session')::uuid;denied boolean:=false;r jsonb;begin
 -- testReadBlockedDeletedSourceCannotResolve: harness independently supplies
 -- read message, blocked source, soft-deleted comment, expired event schedules.
 if private.push_event_target(e,u) is not null then raise exception 'unavailable source routed';end if;
 begin perform public.push_action(u,s,'resolve',jsonb_build_object('event_id',e));exception when others then if sqlerrm<>'unavailable' then raise;end if;denied:=true;end;
 if not denied then raise exception 'unavailable source resolved';end if;
 r:=public.push_step(current_setting('kiko.push.batch')::uuid,current_setting('kiko.push.lease')::uuid,'manifest',jsonb_build_object('delivery_id',current_setting('kiko.push.delivery')));
 if r is not null then raise exception 'unavailable source produced send manifest';end if;
end $$;
rollback;
begin;
do $$ declare b uuid:=current_setting('kiko.push.batch')::uuid;l uuid:=current_setting('kiko.push.lease')::uuid;r jsonb;begin
 -- testLeaseRetryAndBatchSurvivesDeliveryCascade: preleased batch with >=2 devices.
 delete from private.push_devices where id=current_setting('kiko.push.device')::uuid;
 if not exists(select 1 from private.push_batches where id=b and lease_token=l) then raise exception 'anchor cascaded';end if;
 if not exists(select 1 from private.push_deliveries where batch_id=b and result is null) then raise exception 'requires surviving batch work';end if;
 r:=public.push_step(b,l,'finish','{}');if r->>'finished'<>'true' then raise exception 'surviving batch could not finish';end if;
 -- separate schedule: expired lease is rejected; surviving due rows reclaimable.
end $$;
rollback;
begin;
do $$ declare before_count bigint;after_count bigint;begin
 -- testEmptyTickDoesNotWake: harness contains zero due deliveries (enabled or disabled).
 if exists(select 1 from private.push_deliveries where result is null and due_at<=clock_timestamp() and expires_at>clock_timestamp()) then raise exception 'requires empty harness';end if;
 select count(*) into before_count from net.http_request_queue;
 perform private.push_tick();select count(*) into after_count from net.http_request_queue;
 if after_count<>before_count or exists(select 1 from private.push_wakes where expires_at>clock_timestamp()) then raise exception 'empty tick woke';end if;
end $$;
rollback;
begin;
do $$ declare u uuid:=current_setting('kiko.push.user')::uuid;s uuid:=current_setting('kiko.push.session')::uuid;old uuid:=current_setting('kiko.push.version')::uuid;v uuid;r jsonb;begin
 -- testColdDeniedPermissionAndOldVersionUnregister: harness has valid binding;
 -- simulate replacement version in-place (no raw token/capability generation).
 select version into v from private.push_devices where user_id=u and session_id=s and environment=current_setting('kiko.push.environment');
 if v is null or v=old then raise exception 'requires preexisting replacement version';end if;
 r:=public.push_action(u,s,'status',jsonb_build_object('environment',current_setting('kiko.push.environment')));
 if (r->>'registration_id')::uuid<>v then raise exception 'status version missing';end if;
 perform public.push_configure(false);
 perform public.push_action(u,s,'unregister',jsonb_build_object('registration_id',old));
 if not exists(select 1 from private.push_devices where version=v) then raise exception 'stale unregister removed replacement';end if;
 perform public.push_action(u,s,'unregister',jsonb_build_object('registration_id',v));
 r:=public.push_action(u,s,'status',jsonb_build_object('environment',current_setting('kiko.push.environment')));
 if r->>'registered'<>'false' or r->'registration_id'<>'null'::jsonb then raise exception 'cold permission unregister failed';end if;
end $$;
rollback;
begin;
do $$ declare u uuid:=current_setting('kiko.push.user')::uuid;s uuid:=current_setting('kiko.push.session')::uuid;env text:=current_setting('kiko.push.environment');p jsonb;c jsonb;old uuid:=current_setting('kiko.push.challenge_a')::uuid;denied boolean:=false;v uuid;begin
 -- testTokenRotationSessionFenceAndOldDetach (rotation schedule): harness has
 -- earlier unconsumed challenge_a for token_a and current newer token_b binding.
 select version into v from private.push_devices where user_id=u and session_id=s and environment=env;
 if v is null then raise exception 'requires rotated current binding';end if;
 select jsonb_build_object('request_id',request_id,'challenge_id',challenge_id,'token',current_setting('kiko.push.token'),'environment',environment,'detach_token',current_setting('kiko.push.detach_a')) into p from private.push_registration_challenges where challenge_id=old;
 if p is null then raise exception 'requires old challenge';end if;
 begin perform public.push_action(u,s,'register',p);exception when others then if sqlerrm<>'registration_conflict' then raise;end if;denied:=true;end;
 perform public.push_detach(current_setting('kiko.push.detach_a'));
 if not denied or not exists(select 1 from private.push_devices where version=v) then raise exception 'rotation session fence failed';end if;
end $$;
rollback;
begin;
do $$ declare b uuid:=current_setting('kiko.push.batch')::uuid;l uuid:=current_setting('kiko.push.lease')::uuid;d uuid;v uuid;stamp numeric;r jsonb;denied boolean:=false;begin
 -- testProvider410VersionAndTimestampSQL: preleased current delivery; older Apple
 -- timestamp cannot invalidate this newer binding, nor any replacement version.
 select x.id,x.device_version,extract(epoch from y.registered_at)*1000-1000 into d,v,stamp from private.push_deliveries x join private.push_devices y on y.id=x.device_id where x.batch_id=b and x.result is null limit 1;
 if d is null then raise exception 'requires leased delivery';end if;
 r:=public.push_step(b,l,'result',jsonb_build_object('delivery_id',d,'outcome','unregistered','invalidated_at',stamp));
 if not exists(select 1 from private.push_devices where version=v) then raise exception 'old 410 invalidated newer registration';end if;
 update private.push_batches set lease_until=clock_timestamp()-interval '1 second' where id=b;
 begin perform public.push_step(b,l,'finish','{}');exception when others then if sqlerrm<>'invalid_wake' then raise;end if;denied:=true;end;
 if not denied then raise exception 'expired lease accepted';end if;
end $$;
rollback;
begin;
do $$ declare wake text:=current_setting('kiko.push.wake');b jsonb;denied boolean:=false;d uuid;r jsonb;begin
 -- testLeaseRetryAndBatchSurvivesDeliveryCascade (claim/replay/retry schedule):
 -- harness supplies a preexisting one-use wake and due work; source never ticks.
 b:=public.push_claim(wake);if b is null or jsonb_array_length(b->'delivery_ids')=0 then raise exception 'requires due batch';end if;
 begin perform public.push_claim(wake);exception when others then if sqlerrm<>'invalid_wake' then raise;end if;denied:=true;end;
 if not denied then raise exception 'wake replay accepted';end if;
 d:=(b->'delivery_ids'->>0)::uuid;
 r:=public.push_step((b->>'batch_id')::uuid,(b->>'lease_token')::uuid,'result',jsonb_build_object('delivery_id',d,'outcome','retry'));
 if not exists(select 1 from private.push_deliveries where id=d and result is null and batch_id is null and lease_until is null and due_at>clock_timestamp() and expires_at<=clock_timestamp()+interval '5 minutes') then raise exception 'retry extended TTL or retained lease';end if;
end $$;
rollback;
