-- Atlanta DayZ: estadísticas agregadas visibles en perfiles públicos.
-- Solo devuelve contadores; nunca expone BI UID ni eventos ADM individuales.

create or replace function public.get_public_player_dayz_stats(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bi_uid text;
  v_normalized_uid text;
  v_stats jsonb;
begin
  if p_user_id is null then
    raise exception 'Perfil no válido.';
  end if;

  select l.bi_uid into v_bi_uid
  from public.dayz_player_links l
  where l.user_id = p_user_id;

  if v_bi_uid is null then
    return jsonb_build_object(
      'linked', false,
      'stats', jsonb_build_object(
        'connections', 0, 'kills', 0, 'deaths', 0,
        'constructions', 0, 'objects_placed', 0, 'emotes', 0
      )
    );
  end if;

  v_normalized_uid := regexp_replace(
    regexp_replace(v_bi_uid, '^id=', ''),
    '_c=$',
    ''
  );

  select jsonb_build_object(
    'connections', count(*) filter (
      where e.event_type = 'connected'
        and regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and regexp_replace(regexp_replace(e.actor_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e
  where regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c=$', '') = v_normalized_uid
     or regexp_replace(regexp_replace(e.actor_uid, '^id=', ''), '_c=$', '') = v_normalized_uid;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb)
  );
end;
$$;

revoke all on function public.get_public_player_dayz_stats(uuid) from public;
grant execute on function public.get_public_player_dayz_stats(uuid) to anon, authenticated;
