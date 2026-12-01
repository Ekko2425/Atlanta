-- Atlanta DayZ: herramientas administrativas para completar/restablecer logros propios.
-- Los cambios manuales no alteran eventos ADM ni estadísticas reales.
begin;

create table if not exists public.dayz_admin_achievement_overrides (
  user_id uuid not null references auth.users(id) on delete cascade,
  achievement_key text not null references public.dayz_achievement_definitions(achievement_key) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, achievement_key)
);
alter table public.dayz_admin_achievement_overrides enable row level security;
revoke all on public.dayz_admin_achievement_overrides from anon, authenticated;

-- Conservamos intacta la lógica original del dashboard y la envolvemos con los logros forzados.
do $$
begin
  if to_regprocedure('public.get_my_dayz_dashboard_base()') is null then
    alter function public.get_my_dayz_dashboard() rename to get_my_dayz_dashboard_base;
  end if;
end $$;

create or replace function public.get_my_dayz_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_data jsonb;
  v_achievements jsonb;
begin
  if v_user_id is null then raise exception 'Debés iniciar sesión.'; end if;
  v_data := public.get_my_dayz_dashboard_base();
  select coalesce(jsonb_agg(
    case when o.achievement_key is not null then
      jsonb_set(jsonb_set(a, '{progress}', a->'target'), '{unlocked}', 'true'::jsonb)
    else a end
  ), '[]'::jsonb)
  into v_achievements
  from jsonb_array_elements(coalesce(v_data->'achievements','[]'::jsonb)) a
  left join public.dayz_admin_achievement_overrides o
    on o.user_id = v_user_id and o.achievement_key = a->>'achievement_key';
  return jsonb_set(v_data, '{achievements}', v_achievements);
end;
$$;
revoke all on function public.get_my_dayz_dashboard() from public, anon;
grant execute on function public.get_my_dayz_dashboard() to authenticated;

-- Perfil público: añade únicamente los logros completados manualmente por su propietario.
do $$
begin
  if to_regprocedure('public.get_public_player_achievements_base(uuid)') is null then
    alter function public.get_public_player_achievements(uuid) rename to get_public_player_achievements_base;
  end if;
end $$;

create or replace function public.get_public_player_achievements(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_data jsonb;
  v_items jsonb;
begin
  if p_user_id is null then raise exception 'Perfil no válido.'; end if;
  v_data := public.get_public_player_achievements_base(p_user_id);
  select coalesce(jsonb_agg(item), '[]'::jsonb)
  into v_items
  from (
    select value as item
    from jsonb_array_elements(coalesce(v_data->'achievements','[]'::jsonb))
    union
    select jsonb_build_object(
      'achievement_key', d.achievement_key,
      'name', d.name,
      'description', d.description
    )
    from public.dayz_admin_achievement_overrides o
    join public.dayz_achievement_definitions d using (achievement_key)
    where o.user_id = p_user_id and d.active
  ) q;
  return jsonb_set(v_data, '{achievements}', v_items);
end;
$$;
revoke all on function public.get_public_player_achievements(uuid) from public;
grant execute on function public.get_public_player_achievements(uuid) to anon, authenticated;

create or replace function public.admin_complete_my_achievements()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare v_user_id uuid := auth.uid(); v_count integer;
begin
  if v_user_id is null or not coalesce(public.is_atlanta_admin(), false) then
    raise exception 'No tenés permisos de administrador.';
  end if;
  insert into public.dayz_admin_achievement_overrides(user_id, achievement_key)
  select v_user_id, achievement_key
  from public.dayz_achievement_definitions where active
  on conflict (user_id, achievement_key) do nothing;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.admin_reset_my_achievements()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare v_user_id uuid := auth.uid(); v_count integer;
begin
  if v_user_id is null or not coalesce(public.is_atlanta_admin(), false) then
    raise exception 'No tenés permisos de administrador.';
  end if;
  delete from public.dayz_admin_achievement_overrides where user_id = v_user_id;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.admin_complete_my_achievements() from public, anon;
revoke all on function public.admin_reset_my_achievements() from public, anon;
grant execute on function public.admin_complete_my_achievements() to authenticated;
grant execute on function public.admin_reset_my_achievements() to authenticated;

commit;
