-- Atlanta DayZ: reparar estadísticas y progreso privado cuando el UID del ADM
-- llega con prefijos/sufijos de formato. No borra ni modifica eventos, vínculos,
-- logros almacenados ni puntos. Solo reemplaza la función de lectura del panel.

create or replace function public.get_my_dayz_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_bi_uid text;
  v_normalized_uid text;
  v_stats jsonb;
  v_achievements jsonb;
begin
  if v_user_id is null then
    raise exception 'Debés iniciar sesión.';
  end if;

  select l.bi_uid into v_bi_uid
  from public.dayz_player_links l
  where l.user_id = v_user_id;

  if v_bi_uid is null then
    return jsonb_build_object(
      'linked', false,
      'stats', jsonb_build_object(
        'connections', 0, 'kills', 0, 'deaths', 0,
        'constructions', 0, 'objects_placed', 0, 'emotes', 0
      ),
      'achievements', '[]'::jsonb
    );
  end if;

  v_normalized_uid := regexp_replace(
    regexp_replace(v_bi_uid, '^id=', ''),
    '_c=

  select jsonb_build_object(
    'connections', count(*) filter (
      where e.event_type = 'connected'
        and regexp_replace(regexp_replace(e.player_uid, '^id=', ''), '_c= = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and regexp_replace(regexp_replace(e.actor_uid, '^id=', ''), '_c= = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
,
    ''
  );

  select jsonb_build_object(
    'connections', count(*) filter (
      where e.event_type = 'connected'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.actor_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
, '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.actor_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
,
    ''
  );

  select jsonb_build_object(
    'connections', count(*) filter (
      where e.event_type = 'connected'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.actor_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
, '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
,
    ''
  );

  select jsonb_build_object(
    'connections', count(*) filter (
      where e.event_type = 'connected'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.actor_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
, '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.actor_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
,
    ''
  );

  select jsonb_build_object(
    'connections', count(*) filter (
      where e.event_type = 'connected'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'kills', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.actor_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'deaths', count(*) filter (
      where e.event_type = 'pvp_kill'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'constructions', count(*) filter (
      where e.event_type = 'construction_completed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'objects_placed', count(*) filter (
      where e.event_type = 'object_placed'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    ),
    'emotes', count(*) filter (
      where e.event_type = 'emote'
        and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
    )
  )
  into v_stats
  from public.dayz_events e;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'achievement_key', d.achievement_key,
        'name', d.name,
        'description', d.description,
        'progress', case
          when d.achievement_key = 'builder_2'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 10 then 0
          when d.achievement_key = 'builder_3'
            and (
              select count(*) from public.dayz_events e
              where e.event_type = 'construction_completed'
                and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
            ) < 50 then 0
          else least(p.current_progress, (d.rule->>'target')::bigint)
        end,
        'target', (d.rule->>'target')::bigint,
        'unlocked', p.current_progress >= (d.rule->>'target')::bigint
          and (d.achievement_key <> 'builder_2' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 10)
          and (d.achievement_key <> 'builder_3' or (
            select count(*) from public.dayz_events e
            where e.event_type = 'construction_completed'
              and replace(replace(e.player_uid, 'id=', ''), '_c=', '') = v_normalized_uid
          ) >= 50)
      )
      order by d.achievement_key
    ),
    '[]'::jsonb
  )
  into v_achievements
  from public.dayz_achievement_definitions d
  cross join lateral (
    select count(*)::bigint as current_progress
    from public.dayz_events e
    where e.event_type = d.rule->>'event_type'
      and case
        when d.rule->>'uid_field' = 'actor_uid'
          then replace(replace(e.actor_uid, 'id=', ''), '_c=', '')
        else replace(replace(e.player_uid, 'id=', ''), '_c=', '')
      end = v_normalized_uid
  ) p
  where d.active = true;

  return jsonb_build_object(
    'linked', true,
    'stats', coalesce(v_stats, '{}'::jsonb),
    'achievements', v_achievements
  );
end;
$$;

revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;
