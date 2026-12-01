-- Atlanta DayZ: conservar las recompensas aunque se reinicien los logros manuales.
-- Incluye recuperación única para el administrador que completó todos los logros antes del reset.
begin;

create table if not exists public.dayz_achievement_point_earnings (
  user_id uuid not null references auth.users(id) on delete cascade,
  achievement_key text not null,
  points integer not null check (points >= 0),
  earned_at timestamptz not null default now(),
  primary key (user_id, achievement_key)
);
alter table public.dayz_achievement_point_earnings enable row level security;
revoke all on public.dayz_achievement_point_earnings from anon, authenticated;

-- Registra de forma permanente cada recompensa que ya se haya desbloqueado.
create or replace function public.sync_my_dayz_achievement_point_earnings()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_dashboard jsonb;
  v_count integer;
begin
  if v_user_id is null then raise exception 'Debés iniciar sesión.'; end if;
  v_dashboard := public.get_my_dayz_dashboard();

  insert into public.dayz_achievement_point_earnings(user_id, achievement_key, points)
  select v_user_id, a->>'achievement_key',
    case a->>'achievement_key'
      when 'first_connection' then 10
      when 'regular_survivor' then 30
      when 'first_kill' then 20
      when 'hunter' then 50
      when 'builder' then 30
      when 'builder_2' then 50
      when 'builder_3' then 120
      when 'expressive' then 20
      else 0
    end
  from jsonb_array_elements(coalesce(v_dashboard->'achievements', '[]'::jsonb)) a
  where coalesce((a->>'unlocked')::boolean, false)
    and (case a->>'achievement_key'
      when 'first_connection' then 10
      when 'regular_survivor' then 30
      when 'first_kill' then 20
      when 'hunter' then 50
      when 'builder' then 30
      when 'builder_2' then 50
      when 'builder_3' then 120
      when 'expressive' then 20
      else 0 end) > 0
  on conflict (user_id, achievement_key) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- Recupera una sola vez todas las recompensas del "Completar todos mis logros"
-- que el administrador confirmó haber usado antes de resetearlos.
create or replace function public.admin_recover_my_achievement_points()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_count integer;
begin
  if v_user_id is null or not coalesce(public.is_atlanta_admin(), false) then
    raise exception 'No tenés permisos de administrador.';
  end if;

  insert into public.dayz_achievement_point_earnings(user_id, achievement_key, points)
  select v_user_id, d.achievement_key,
    case d.achievement_key
      when 'first_connection' then 10
      when 'regular_survivor' then 30
      when 'first_kill' then 20
      when 'hunter' then 50
      when 'builder' then 30
      when 'builder_2' then 50
      when 'builder_3' then 120
      when 'expressive' then 20
      else 0
    end
  from public.dayz_achievement_definitions d
  where d.active
    and (case d.achievement_key
      when 'first_connection' then 10
      when 'regular_survivor' then 30
      when 'first_kill' then 20
      when 'hunter' then 50
      when 'builder' then 30
      when 'builder_2' then 50
      when 'builder_3' then 120
      when 'expressive' then 20
      else 0 end) > 0
  on conflict (user_id, achievement_key) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.get_my_profile_frames()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_dashboard jsonb;
  v_earned integer := 0;
  v_spent integer := 0;
  v_equipped text;
  v_frames jsonb;
  v_owned jsonb;
begin
  if v_user_id is null then raise exception 'Debés iniciar sesión.'; end if;

  insert into public.profile_frame_inventory (user_id, frame_id)
  select v_user_id, f.id from public.profile_frame_catalog f
  where f.is_free and f.active
  on conflict (user_id, frame_id) do nothing;

  v_dashboard := public.get_my_dayz_dashboard();
  perform public.sync_my_dayz_achievement_point_earnings();

  select coalesce(sum(e.points), 0)::integer into v_earned
  from public.dayz_achievement_point_earnings e where e.user_id = v_user_id;

  select coalesce(sum(t.amount), 0)::integer into v_spent
  from public.point_transactions t where t.user_id = v_user_id;

  select p.equipped_frame_id into v_equipped from public.profiles p where p.id = v_user_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', f.id, 'name', f.name, 'price_points', f.price_points,
    'is_free', f.is_free, 'owned', (i.frame_id is not null)
  ) order by f.is_free desc, f.price_points, f.id), '[]'::jsonb)
  into v_frames
  from public.profile_frame_catalog f
  left join public.profile_frame_inventory i on i.user_id = v_user_id and i.frame_id = f.id
  where f.active;

  select coalesce(jsonb_agg(i.frame_id), '[]'::jsonb) into v_owned
  from public.profile_frame_inventory i where i.user_id = v_user_id;

  return jsonb_build_object(
    'frames', v_frames, 'owned', v_owned,
    'equipped_frame_id', coalesce(v_equipped, 'acero'),
    'earned_points', v_earned, 'spent_points', v_spent,
    'available_points', greatest(v_earned - v_spent, 0),
    'linked', coalesce((v_dashboard->>'linked')::boolean, false)
  );
end;
$$;

create or replace function public.buy_profile_frame(p_frame_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_frame public.profile_frame_catalog%rowtype;
  v_dashboard jsonb;
  v_earned integer := 0;
  v_spent integer := 0;
  v_balance integer := 0;
begin
  if v_user_id is null then raise exception 'Debés iniciar sesión.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  select * into v_frame from public.profile_frame_catalog
  where id = p_frame_id and active and not is_free for update;
  if not found then raise exception 'El marco no está disponible para comprar.'; end if;
  if exists (select 1 from public.profile_frame_inventory
             where user_id = v_user_id and frame_id = p_frame_id) then
    raise exception 'Ya tenés este marco.';
  end if;

  v_dashboard := public.get_my_dayz_dashboard();
  if not coalesce((v_dashboard->>'linked')::boolean, false) then
    raise exception 'Primero vinculá tu cuenta con DayZ.';
  end if;
  perform public.sync_my_dayz_achievement_point_earnings();

  select coalesce(sum(points), 0)::integer into v_earned
  from public.dayz_achievement_point_earnings where user_id = v_user_id;
  select coalesce(sum(amount), 0)::integer into v_spent
  from public.point_transactions where user_id = v_user_id;

  v_balance := v_earned - v_spent;
  if v_balance < v_frame.price_points then
    raise exception 'No tenés puntos suficientes. Saldo disponible: %.', greatest(v_balance, 0);
  end if;

  insert into public.point_transactions(user_id, amount, transaction_type, reference_id)
  values (v_user_id, v_frame.price_points, 'profile_frame_purchase', p_frame_id);
  insert into public.profile_frame_inventory(user_id, frame_id) values (v_user_id, p_frame_id);

  return jsonb_build_object('success', true, 'frame_id', p_frame_id,
    'spent_points', v_frame.price_points, 'available_points', v_balance - v_frame.price_points);
end;
$$;

revoke all on function public.sync_my_dayz_achievement_point_earnings() from public, anon;
revoke all on function public.admin_recover_my_achievement_points() from public, anon;
revoke all on function public.get_my_profile_frames() from public, anon;
revoke all on function public.buy_profile_frame(text) from public, anon;
grant execute on function public.sync_my_dayz_achievement_point_earnings() to authenticated;
grant execute on function public.admin_recover_my_achievement_points() to authenticated;
grant execute on function public.get_my_profile_frames() to authenticated;
grant execute on function public.buy_profile_frame(text) to authenticated;

commit;
