begin;
create table public.jd_reservation_settings (
  singleton boolean primary key default true check (singleton),
  alert_days integer check (alert_days between 1 and 3650),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
alter table public.jd_reservation_settings enable row level security;
revoke all on public.jd_reservation_settings from public, anon, authenticated;
insert into public.jd_reservation_settings(singleton) values (true);

create function public.jd_reservation_settings_get() returns table(alert_days integer,updated_at timestamptz)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select s.alert_days,s.updated_at from public.jd_reservation_settings s where s.singleton;
end $$;

create function public.jd_reservation_settings_set(p_alert_days integer) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_alert_days is null or p_alert_days<1 or p_alert_days>3650 then raise exception 'Informe um prazo entre 1 e 3650 dias.'; end if;
  update public.jd_reservation_settings set alert_days=p_alert_days,updated_at=now(),updated_by=auth.uid() where singleton;
  if not found then raise exception 'Configuração de reserva não encontrada.'; end if;
end $$;
revoke all on function public.jd_reservation_settings_get(),public.jd_reservation_settings_set(integer) from public,anon;
grant execute on function public.jd_reservation_settings_get(),public.jd_reservation_settings_set(integer) to authenticated;
commit;
