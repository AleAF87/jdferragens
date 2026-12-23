begin;
create table public.jd_quotes (
  id uuid primary key default gen_random_uuid(),
  public_token uuid not null unique default gen_random_uuid(),
  customer_name text not null check(length(trim(customer_name)) between 2 and 160),
  items jsonb not null,
  delivery_cents integer not null default 0 check(delivery_cents>=0),
  status text not null default 'pendente' check(status in ('pendente','aprovado','recusado')),
  delivery_method text check(delivery_method in ('entrega','retirada')),
  customer_notes text,
  archived boolean not null default false,
  reserved boolean not null default false,
  separation_status text not null default 'aguardando' check(separation_status in ('aguardando','separando','pronto')),
  separation_user uuid references auth.users(id),
  separation_user_name text,
  payment_confirmed boolean not null default false,
  fulfillment_done boolean not null default false,
  received_confirmed boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.jd_quote_stock_reservations (
  quote_id uuid not null references public.jd_quotes(id),
  product_id uuid not null references public.products(id),
  quantity integer not null check(quantity>0),
  primary key(quote_id,product_id)
);
alter table public.jd_quotes enable row level security;
alter table public.jd_quote_stock_reservations enable row level security;
revoke all on public.jd_quotes,public.jd_quote_stock_reservations from public,anon,authenticated;

-- Toda redução de saldo, inclusive no PDV, deve preservar as reservas existentes.
create function public.jd_guard_reserved_stock() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_reserved numeric;
begin
  select coalesce(sum(r.quantity),0) into v_reserved from public.jd_quote_stock_reservations r where r.product_id=new.id;
  if new.stock_quantity is null or new.stock_quantity<v_reserved then raise exception 'Saldo insuficiente: existem % unidades reservadas para o produto %.',v_reserved,new.internal_code; end if;
  return new;
end $$;
revoke all on function public.jd_guard_reserved_stock() from public,anon,authenticated;
create trigger jd_guard_reserved_stock before update of stock_quantity on public.products for each row execute function public.jd_guard_reserved_stock();

-- Somente funções internas usam esta rotina. Bloqueia produtos em ordem para evitar concorrência.
create function public.jd_quote_reserve_internal(p_quote uuid,p_items jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare v_line record;v_stock numeric;v_other numeric;
begin
  for v_line in select distinct product_id from (select (x->>'product_id')::uuid product_id from jsonb_array_elements(p_items) x union select r.product_id from public.jd_quote_stock_reservations r where r.quote_id=p_quote) p order by product_id loop
    perform 1 from public.products p where p.id=v_line.product_id for update;
    if not found then raise exception 'Produto não encontrado.'; end if;
  end loop;
  for v_line in select (x->>'product_id')::uuid product_id,(x->>'quantity')::integer quantity from jsonb_array_elements(p_items) x order by 1 loop
    select p.stock_quantity into v_stock from public.products p where p.id=v_line.product_id and p.active;
    select coalesce(sum(r.quantity),0) into v_other from public.jd_quote_stock_reservations r where r.product_id=v_line.product_id and r.quote_id<>p_quote;
    if v_stock is null or v_stock-v_other<v_line.quantity then raise exception 'Estoque disponível insuficiente para reservar todas as peças.'; end if;
  end loop;
  delete from public.jd_quote_stock_reservations r where r.quote_id=p_quote;
  insert into public.jd_quote_stock_reservations(quote_id,product_id,quantity)
    select p_quote,(x->>'product_id')::uuid,(x->>'quantity')::integer from jsonb_array_elements(p_items) x;
  update public.jd_quotes set reserved=true,updated_at=now() where id=p_quote;
end $$;
revoke all on function public.jd_quote_reserve_internal(uuid,jsonb) from public,anon,authenticated;

create function public.jd_quote_save(p_id uuid,p_customer_name text,p_items jsonb,p_delivery_cents integer,p_reserve boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid;v_quote public.jd_quotes%rowtype;v_line record;v_product public.products%rowtype;v_items jsonb:='[]'::jsonb;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if length(trim(coalesce(p_customer_name,''))) not between 2 and 160 or p_delivery_cents is null or p_delivery_cents<0 then raise exception 'Cliente ou valor de entrega inválido.'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 200 then raise exception 'Informe entre 1 e 200 itens.'; end if;
  if exists(select 1 from jsonb_array_elements(p_items) x where coalesce(x->>'product_id','') !~ '^[0-9a-fA-F-]{36}$' or coalesce(x->>'quantity','') !~ '^[1-9][0-9]{0,5}$' or coalesce(x->>'price_cents','') !~ '^[0-9]{1,9}$') then raise exception 'Produto, quantidade ou preço inválido.'; end if;
  if exists(select 1 from jsonb_array_elements(p_items) x group by (x->>'product_id')::uuid having count(*)>1) then raise exception 'Produto repetido.'; end if;
  if p_id is not null then
    select * into v_quote from public.jd_quotes q where q.id=p_id for update;
    if not found or v_quote.archived or v_quote.status<>'pendente' then raise exception 'Orçamento indisponível para edição.'; end if;
    if v_quote.reserved and not coalesce(p_reserve,false) then raise exception 'Cancele a reserva explicitamente antes de editar sem reserva.'; end if;
    v_id:=p_id;
  else
    insert into public.jd_quotes(customer_name,items,delivery_cents,created_by) values(trim(p_customer_name),'[]'::jsonb,p_delivery_cents,auth.uid()) returning id into v_id;
  end if;
  for v_line in select (x->>'product_id')::uuid product_id,(x->>'quantity')::integer quantity,(x->>'price_cents')::integer price from jsonb_array_elements(p_items) x order by 1 loop
    select * into v_product from public.products p where p.id=v_line.product_id;
    if not found or not v_product.active then raise exception 'Produto indisponível.'; end if;
    v_items:=v_items||jsonb_build_array(jsonb_build_object('product_id',v_product.id,'code',v_product.internal_code,'name',v_product.name,'quantity',v_line.quantity,'price_cents',v_line.price));
  end loop;
  update public.jd_quotes set customer_name=trim(p_customer_name),items=v_items,delivery_cents=p_delivery_cents,updated_at=now(),public_token=case when p_id is null then public_token else gen_random_uuid() end where id=v_id;
  if coalesce(p_reserve,false) then perform public.jd_quote_reserve_internal(v_id,v_items); end if;
  return v_id;
end $$;

create function public.jd_quotes_list() returns setof public.jd_quotes
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select q.* from public.jd_quotes q order by q.created_at desc,q.id;
end $$;
create function public.jd_quote_products() returns table(id uuid,code text,name text,price_cents integer,available numeric)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.id,p.internal_code,p.name,p.sale_price_cents,p.stock_quantity-coalesce((select sum(r.quantity) from public.jd_quote_stock_reservations r where r.product_id=p.id),0) from public.products p where p.active order by p.name,p.id;
end $$;
create function public.jd_quote_stock_positions() returns table(product_id uuid,reserved numeric)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select r.product_id,sum(r.quantity)::numeric from public.jd_quote_stock_reservations r group by r.product_id;
end $$;
create or replace function public.jd_pdv_products() returns table(id uuid,code text,sku text,barcode text,name text,unit text,price_cents integer,stock numeric,image_url text)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.id,p.internal_code,p.sku,p.barcode,p.name,p.unit,p.sale_price_cents,p.stock_quantity-coalesce((select sum(r.quantity) from public.jd_quote_stock_reservations r where r.product_id=p.id),0),p.image_url from public.products p where p.active order by p.name,p.id;
end $$;
create function public.jd_quote_archive(p_id uuid,p_archived boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  update public.jd_quotes set archived=p_archived,updated_at=now() where id=p_id;
  if not found then raise exception 'Orçamento não encontrado.'; end if;
end $$;
create function public.jd_quote_cancel_reservation(p_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v_line record;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  perform 1 from public.jd_quotes q where q.id=p_id for update;
  if not found then raise exception 'Orçamento não encontrado.'; end if;
  for v_line in select r.product_id from public.jd_quote_stock_reservations r where r.quote_id=p_id order by r.product_id loop perform 1 from public.products p where p.id=v_line.product_id for update; end loop;
  delete from public.jd_quote_stock_reservations where quote_id=p_id;
  update public.jd_quotes set reserved=false,updated_at=now() where id=p_id;
end $$;
create function public.jd_quote_reserve(p_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v_quote public.jd_quotes%rowtype;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  select * into v_quote from public.jd_quotes q where q.id=p_id for update;
  if not found or v_quote.archived or v_quote.status='recusado' then raise exception 'Orçamento indisponível para reserva.'; end if;
  if v_quote.reserved then raise exception 'As peças já estão reservadas.'; end if;
  perform public.jd_quote_reserve_internal(v_quote.id,v_quote.items);
end $$;

create function public.jd_quote_public(p_token uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_quote public.jd_quotes%rowtype;
begin
  select * into v_quote from public.jd_quotes q where q.public_token=p_token and not q.archived;
  if not found then return null; end if;
  return jsonb_build_object('customer_name',v_quote.customer_name,'items',v_quote.items,'delivery_cents',v_quote.delivery_cents,'status',v_quote.status,'delivery_method',v_quote.delivery_method,'customer_notes',v_quote.customer_notes,'separation_status',v_quote.separation_status,'payment_confirmed',v_quote.payment_confirmed,'fulfillment_done',v_quote.fulfillment_done,'received_confirmed',v_quote.received_confirmed,'created_at',v_quote.created_at);
end $$;

create function public.jd_quote_progress(p_id uuid,p_stage text) returns void
language plpgsql security definer set search_path='' as $$
declare v_count integer;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_stage='pagamento' then
    update public.jd_quotes set payment_confirmed=true,updated_at=now() where id=p_id and status='aprovado' and not archived and not payment_confirmed;
  elsif p_stage='entrega' then
    update public.jd_quotes set fulfillment_done=true,updated_at=now() where id=p_id and status='aprovado' and not archived and payment_confirmed and separation_status='pronto' and not fulfillment_done;
  elsif p_stage='recebimento' then
    update public.jd_quotes set received_confirmed=true,updated_at=now() where id=p_id and status='aprovado' and not archived and fulfillment_done and not received_confirmed;
  else raise exception 'Etapa inválida.'; end if;
  get diagnostics v_count=row_count;
  if v_count=0 then raise exception 'Etapa indisponível ou já concluída.'; end if;
end $$;
create function public.jd_quote_respond(p_token uuid,p_action text,p_delivery_method text,p_notes text) returns void
language plpgsql security definer set search_path='' as $$
declare v_quote public.jd_quotes%rowtype;
begin
  select * into v_quote from public.jd_quotes q where q.public_token=p_token and not q.archived for update;
  if not found or v_quote.status<>'pendente' then raise exception 'Orçamento indisponível ou já respondido.'; end if;
  if p_action not in ('aprovar','recusar') or p_action is null then raise exception 'Resposta inválida.'; end if;
  if length(coalesce(p_notes,''))>1000 then raise exception 'Observação muito longa.'; end if;
  if p_action='recusar' and length(trim(coalesce(p_notes,'')))<3 then raise exception 'Informe o motivo da recusa.'; end if;
  if p_action='aprovar' and (p_delivery_method is null or p_delivery_method not in ('entrega','retirada')) then raise exception 'Escolha entrega ou retirada.'; end if;
  if p_action='aprovar' then perform public.jd_quote_reserve_internal(v_quote.id,v_quote.items); end if;
  update public.jd_quotes set status=case when p_action='aprovar' then 'aprovado' else 'recusado' end,delivery_method=case when p_action='aprovar' then p_delivery_method else null end,customer_notes=nullif(trim(coalesce(p_notes,'')),''),updated_at=now() where id=v_quote.id;
end $$;

create function public.jd_quote_separation(p_id uuid,p_action text) returns void
language plpgsql security definer set search_path='' as $$
declare v_count integer;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_action='assumir' then
    update public.jd_quotes set separation_status='separando',separation_user=auth.uid(),separation_user_name=coalesce((select p.full_name from public.profiles p where p.id=auth.uid()),'Usuário'),updated_at=now() where id=p_id and status='aprovado' and not archived and reserved and separation_status='aguardando';
  elsif p_action='pronto' then
    update public.jd_quotes set separation_status='pronto',updated_at=now() where id=p_id and status='aprovado' and not archived and reserved and separation_status='separando' and separation_user=auth.uid();
  else raise exception 'Ação inválida.'; end if;
  get diagnostics v_count=row_count;
  if v_count=0 then raise exception 'Pedido indisponível ou já assumido por outro operador.'; end if;
end $$;

revoke all on function public.jd_quote_save(uuid,text,jsonb,integer,boolean),public.jd_quotes_list(),public.jd_quote_products(),public.jd_quote_stock_positions(),public.jd_quote_archive(uuid,boolean),public.jd_quote_cancel_reservation(uuid),public.jd_quote_reserve(uuid),public.jd_quote_public(uuid),public.jd_quote_respond(uuid,text,text,text),public.jd_quote_separation(uuid,text),public.jd_quote_progress(uuid,text) from public,anon;
grant execute on function public.jd_quote_save(uuid,text,jsonb,integer,boolean),public.jd_quotes_list(),public.jd_quote_products(),public.jd_quote_stock_positions(),public.jd_quote_archive(uuid,boolean),public.jd_quote_cancel_reservation(uuid),public.jd_quote_reserve(uuid),public.jd_quote_separation(uuid,text),public.jd_quote_progress(uuid,text) to authenticated;
grant execute on function public.jd_quote_public(uuid),public.jd_quote_respond(uuid,text,text,text) to anon,authenticated;
commit;
