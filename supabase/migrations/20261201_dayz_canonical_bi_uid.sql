-- Atlanta DayZ: guardar el BI UID canonico al verificar +ATLANTA.
-- El identificador de Chat puede venir con el sufijo tecnico "_c=".
-- Los eventos ADM usan el BI UID sin ese sufijo.

begin;

alter table public.dayz_player_links
  drop constraint if exists dayz_player_links_bi_uid_check;

update public.dayz_player_links
set bi_uid = regexp_replace(bi_uid, '_c=$', '')
where bi_uid like '%_c=';

alter table public.dayz_player_links
  add constraint dayz_player_links_bi_uid_check
  check (
    char_length(bi_uid) in (41, 44)
    and bi_uid ~ '^[-A-Za-z0-9_=]{41,44}$'
    and bi_uid !~ '_c=$'
  );

create or replace function public.dayz_confirm_link(p_code text, p_bi_uid text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code public.dayz_link_codes%rowtype;
  v_existing_uid text;
  v_existing_user uuid;
  v_hash text;
  v_bi_uid text;
begin
  if p_code is null or p_code !~ '^[A-Fa-f0-9]{12}$'
     or p_bi_uid is null
     or char_length(p_bi_uid) not in (41, 44)
     or p_bi_uid !~ '^[-A-Za-z0-9_=]{41,44}$' then
    return jsonb_build_object('ok', false, 'reason', 'invalid_format');
  end if;

  -- Normalizar el ID del chat: quitar el sufijo "_c=" si está presente.
  v_bi_uid := regexp_replace(p_bi_uid, '_c=$', '');

  if char_length(v_bi_uid) not in (41, 44) then
    return jsonb_build_object('ok', false, 'reason', 'invalid_format');
  end if;

  v_hash := encode(extensions.digest(convert_to(upper(p_code), 'UTF8'), 'sha256'), 'hex');

  select * into v_code
  from public.dayz_link_codes
  where token_hash = v_hash
  for update;

  if not found or v_code.used_at is not null or v_code.expires_at <= now() then
    return jsonb_build_object('ok', false, 'reason', 'invalid_or_expired');
  end if;

  select l.bi_uid into v_existing_uid
  from public.dayz_player_links l
  where l.user_id = v_code.user_id;

  if v_existing_uid is not null then
    update public.dayz_link_codes set used_at = now() where user_id = v_code.user_id;
    if v_existing_uid = v_bi_uid then
      return jsonb_build_object('ok', true, 'reason', 'already_linked');
    end if;
    return jsonb_build_object('ok', false, 'reason', 'account_already_linked');
  end if;

  select l.user_id into v_existing_user
  from public.dayz_player_links l
  where l.bi_uid = v_bi_uid;

  if v_existing_user is not null then
    update public.dayz_link_codes set used_at = now() where user_id = v_code.user_id;
    return jsonb_build_object('ok', false, 'reason', 'uid_already_linked');
  end if;

  insert into public.dayz_player_links (user_id, bi_uid)
  values (v_code.user_id, v_bi_uid);

  update public.dayz_link_codes set used_at = now() where user_id = v_code.user_id;

  return jsonb_build_object('ok', true, 'reason', 'linked');
end;
$$;

revoke all on function public.dayz_confirm_link(text, text) from public, anon, authenticated;
grant execute on function public.dayz_confirm_link(text, text) to service_role;

commit;
