-- One-time bootstrap. Replace both UUID placeholders before running.
-- Run only for the owner's identified administrative request after verifying
-- ownership of the Auth account. Email confirmation is a separate Auth step.
begin;

do $$
declare
  target_request_id uuid := 'REPLACE_WITH_ACCESS_REQUEST_ID';
  target_auth_user_id uuid := 'REPLACE_WITH_AUTH_USER_ID';
  target_full_name text;
  affected_rows integer;
begin
  select full_name
    into target_full_name
  from public.access_requests
  where id = target_request_id
    and auth_user_id = target_auth_user_id
    and requested_type = 'administrativo'
    and status = 'pendente'
  for update;

  if not found then
    raise exception 'The specified pending administrative request was not found.';
  end if;

  update public.profiles
  set full_name = target_full_name,
      role = 'admin'::public.user_role,
      access_level = 0,
      active = true,
      updated_at = now()
  where id = target_auth_user_id;

  get diagnostics affected_rows = row_count;

  if affected_rows > 1 then
    raise exception 'More than one profile matched the Auth user.';
  elsif affected_rows = 0 then
    insert into public.profiles
      (id, full_name, role, access_level, active, created_at, updated_at)
    values
      (target_auth_user_id, target_full_name, 'admin'::public.user_role, 0, true, now(), now());
  end if;

  update public.access_requests
  set status = 'aprovada',
      reviewed_at = now(),
      reviewed_by = null
  where id = target_request_id
    and auth_user_id = target_auth_user_id
    and requested_type = 'administrativo'
    and status = 'pendente';

  get diagnostics affected_rows = row_count;

  if affected_rows <> 1 then
    raise exception 'The pending request could not be approved exactly once.';
  end if;
end;
$$;

commit;
