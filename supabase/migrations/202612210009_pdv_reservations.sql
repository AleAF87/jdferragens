begin;
create table public.jd_pdv_reservations (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  customer_id uuid not null references public.jd_pdv_customers(id),
  items jsonb not null,
  status text not null default 'pendente' check (status in ('pendente','concluida','cancelada')),
  sale_id uuid references public.jd_pdv_sales(id),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.jd_pdv_reservations enable row level security;
revoke all on public.jd_pdv_reservations from public, anon, authenticated;

create function public.jd_pdv_reservation_save(p_request_id uuid,p_customer_id uuid,p_items jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid; v_creator uuid; v_line record; v_product public.products%rowtype;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_request_id is null then raise exception 'Identificador obrigatório.'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jd-pdv-reserva:'||p_request_id::text,0));
  select r.id,r.created_by into v_id,v_creator from public.jd_pdv_reservations r where r.request_id=p_request_id;
  if found then
    if v_creator<>auth.uid() then raise exception 'Reserva indisponível.'; end if;
    return v_id;
  end if;
  if not exists(select 1 from public.jd_pdv_customers c where c.id=p_customer_id) then raise exception 'Selecione um cliente cadastrado.'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>200 then raise exception 'Selecione entre 1 e 200 itens.'; end if;
  if exists(select 1 from jsonb_array_elements(p_items) x where coalesce(x->>'product_id','') !~ '^[0-9a-fA-F-]{36}$' or coalesce(x->>'quantity','') !~ '^[0-9]{1,6}$' or coalesce(x->>'unit_price_cents','') !~ '^[0-9]{1,9}$') then raise exception 'Item inválido.'; end if;
  if exists(select 1 from jsonb_array_elements(p_items) x group by (x->>'product_id')::uuid having count(*)>1) then raise exception 'Produto repetido.'; end if;
  for v_line in select (x->>'product_id')::uuid id,(x->>'quantity')::integer quantity,(x->>'unit_price_cents')::integer price from jsonb_array_elements(p_items) x order by 1 loop
    select * into v_product from public.products p where p.id=v_line.id;
    if not found or not v_product.active or v_line.quantity<1 or v_product.sale_price_cents<=0 or v_product.sale_price_cents<>v_line.price then raise exception 'Produto indisponível ou preço alterado. Atualize o PDV.'; end if;
  end loop;
  insert into public.jd_pdv_reservations(request_id,customer_id,items,created_by) values(p_request_id,p_customer_id,p_items,auth.uid()) returning id into v_id;
  return v_id;
end $$;

create function public.jd_pdv_reservations_list() returns table(id uuid,customer_id uuid,customer_name text,items jsonb,created_at timestamptz)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select r.id,r.customer_id,c.name,r.items,r.created_at from public.jd_pdv_reservations r join public.jd_pdv_customers c on c.id=r.customer_id where r.status='pendente' order by r.created_at desc,r.id;
end $$;

create function public.jd_pdv_reservation_cancel(p_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  update public.jd_pdv_reservations r set status='cancelada',updated_at=now() where r.id=p_id and r.status='pendente';
  if not found then raise exception 'Reserva não encontrada ou já encerrada.'; end if;
end $$;

create function public.jd_pdv_reservation_checkout(p_reservation_id uuid,p_request_id uuid,p_customer_id uuid,p_method text,p_due_date date,p_items jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_reservation public.jd_pdv_reservations%rowtype; v_result jsonb;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  select * into v_reservation from public.jd_pdv_reservations r where r.id=p_reservation_id for update;
  if not found or v_reservation.customer_id is distinct from p_customer_id then raise exception 'Reserva ou cliente inválido.'; end if;
  if v_reservation.status='concluida' then
    if exists(select 1 from public.jd_pdv_sales s where s.id=v_reservation.sale_id and s.request_id=p_request_id and s.created_by=auth.uid()) then
      return public.jd_pdv_checkout(p_request_id,p_customer_id,p_method,p_due_date,p_items);
    end if;
    raise exception 'Esta reserva já foi concluída.';
  end if;
  if v_reservation.status<>'pendente' then raise exception 'Esta reserva não está pendente.'; end if;
  v_result:=public.jd_pdv_checkout(p_request_id,p_customer_id,p_method,p_due_date,p_items);
  update public.jd_pdv_reservations set status='concluida',sale_id=(v_result->>'id')::uuid,updated_at=now() where id=p_reservation_id;
  return v_result;
end $$;
revoke all on function public.jd_pdv_reservation_save(uuid,uuid,jsonb),public.jd_pdv_reservations_list(),public.jd_pdv_reservation_cancel(uuid),public.jd_pdv_reservation_checkout(uuid,uuid,uuid,text,date,jsonb) from public,anon;
grant execute on function public.jd_pdv_reservation_save(uuid,uuid,jsonb),public.jd_pdv_reservations_list(),public.jd_pdv_reservation_cancel(uuid),public.jd_pdv_reservation_checkout(uuid,uuid,uuid,text,date,jsonb) to authenticated;
commit;
