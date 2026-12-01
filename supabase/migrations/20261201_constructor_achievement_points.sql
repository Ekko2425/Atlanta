-- Atlanta DayZ: agregar recompensas de puntos para Constructor II y Constructor III.
-- Constructor II: +50 puntos. Constructor III: +120 puntos.
-- Reemplaza las funciones de saldo/compras sin alterar transacciones ni puntos ya gastados.

begin;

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
  if v_user_id is null then
    raise exception 'Debés iniciar sesión.';
  end if;

  insert into public.profile_frame_inventory (user_id, frame_id)
  select v_user_id, f.id
  from public.profile_frame_catalog f
  where f.is_free and f.active
  on conflict (user_id, frame_id) do nothing;

  v_dashboard := public.get_my_dayz_dashboard();
  select coalesce(sum(case a->>'achievement_key'
    when 'first_connection' then 10
    when 'regular_survivor' then 30
    when 'first_kill' then 20
    when 'hunter' then 50
    when 'builder' then 30
    when 'builder_2' then 50
    when 'builder_3' then 120
    when 'expressive' then 20
    else 0 end), 0)::integer
  into v_earned
  from jsonb_array_elements(coalesce(v_dashboard->'achievements', '[]'::jsonb)) as items(a)
  where coalesce((a->>'unlocked')::boolean, false);

  select coalesce(sum(t.amount), 0)::integer
  into v_spent
  from public.point_transactions t
  where t.user_id = v_user_id;

  select p.equipped_frame_id into v_equipped
  from public.profiles p where p.id = v_user_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', f.id, 'name', f.name, 'price_points', f.price_points,
    'is_free', f.is_free, 'owned', (i.frame_id is not null)
  ) order by f.is_free desc, f.price_points, f.id), '[]'::jsonb)
  into v_frames
  from public.profile_frame_catalog f
  left join public.profile_frame_inventory i
    on i.user_id = v_user_id and i.frame_id = f.id
  where f.active;

  select coalesce(jsonb_agg(i.frame_id), '[]'::jsonb)
  into v_owned
  from public.profile_frame_inventory i
  where i.user_id = v_user_id;

  return jsonb_build_object(
    'frames', v_frames,
    'owned', v_owned,
    'equipped_frame_id', coalesce(v_equipped, 'acero'),
    'earned_points', v_earned,
    'spent_points', v_spent,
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

  select * into v_frame
  from public.profile_frame_catalog
  where id = p_frame_id and active and not is_free
  for update;
  if not found then raise exception 'El marco no está disponible para comprar.'; end if;

  if exists (select 1 from public.profile_frame_inventory
             where user_id = v_user_id and frame_id = p_frame_id) then
    raise exception 'Ya tenés este marco.';
  end if;

  v_dashboard := public.get_my_dayz_dashboard();
  if not coalesce((v_dashboard->>'linked')::boolean, false) then
    raise exception 'Primero vinculá tu cuenta con DayZ.';
  end if;

  select coalesce(sum(case a->>'achievement_key'
    when 'first_connection' then 10
    when 'regular_survivor' then 30
    when 'first_kill' then 20
    when 'hunter' then 50
    when 'builder' then 30
    when 'builder_2' then 50
    when 'builder_3' then 120
    when 'expressive' then 20
    else 0 end), 0)::integer
  into v_earned
  from jsonb_array_elements(coalesce(v_dashboard->'achievements', '[]'::jsonb)) as items(a)
  where coalesce((a->>'unlocked')::boolean, false);

  select coalesce(sum(amount), 0)::integer into v_spent
  from public.point_transactions where user_id = v_user_id;

  v_balance := v_earned - v_spent;
  if v_balance < v_frame.price_points then
    raise exception 'No tenés puntos suficientes. Saldo disponible: %.', greatest(v_balance, 0);
  end if;

  insert into public.point_transactions (user_id, amount, transaction_type, reference_id)
  values (v_user_id, v_frame.price_points, 'profile_frame_purchase', p_frame_id);

  insert into public.profile_frame_inventory (user_id, frame_id)
  values (v_user_id, p_frame_id);

  return jsonb_build_object(
    'success', true,
    'frame_id', p_frame_id,
    'spent_points', v_frame.price_points,
    'available_points', v_balance - v_frame.price_points
  );
end;
$$;



revoke all on function public.get_my_profile_frames() from public, anon;
revoke all on function public.buy_profile_frame(text) from public, anon;
grant execute on function public.get_my_profile_frames() to authenticated;
grant execute on function public.buy_profile_frame(text) to authenticated;

commit;
