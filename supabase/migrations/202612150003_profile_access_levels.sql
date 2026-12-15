begin;

-- Niveis numericos de acesso do ERP. Os papeis legados manager e employee
-- ficam sem nivel ate que suas permissoes sejam definidas explicitamente.
alter table public.profiles
  add column if not exists access_level smallint;

update public.profiles
set access_level = case role::text
  when 'admin' then 10
  when 'customer' then 50
  else null
end
where access_level is null;

alter table public.profiles
  alter column access_level set default 50;

alter table public.profiles
  drop constraint if exists profiles_access_level_allowed;

alter table public.profiles
  add constraint profiles_access_level_allowed check (
    access_level is null
    or access_level = 0
    or access_level between 10 and 19
    or access_level between 30 and 39
    or access_level between 50 and 59
  );

create or replace function public.guard_profile_access_level()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('anon', 'authenticated') then
    if tg_op = 'INSERT' then
      if new.role::text <> 'customer' or new.access_level is distinct from 50 then
        raise exception 'Access role can only be assigned by a trusted administrator.';
      end if;
    elsif new.role is distinct from old.role
       or new.access_level is distinct from old.access_level then
      raise exception 'Access role can only be changed by a trusted administrator.';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists profiles_guard_access_level on public.profiles;

create trigger profiles_guard_access_level
before insert or update of role, access_level
on public.profiles
for each row
execute function public.guard_profile_access_level();

comment on column public.profiles.access_level is
  'ERP access level: 0 superuser, 10-19 administrative roles, 30-39 reseller roles, 50-59 customer roles. NULL means legacy role mapping still requires review.';

commit;
