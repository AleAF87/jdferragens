begin;
create table public.jd_pdv_customers(id uuid primary key default gen_random_uuid(),name text not null check(length(trim(name)) between 2 and 160),phone text,cpf text,created_at timestamptz not null default now(),created_by uuid not null references auth.users(id));
create unique index jd_pdv_customers_cpf_unique on public.jd_pdv_customers(cpf) where cpf is not null;
create table public.jd_pdv_sales(id uuid primary key default gen_random_uuid(),request_id uuid not null unique,customer_id uuid references public.jd_pdv_customers(id),payment_method text not null check(payment_method in ('pix','dinheiro','credito','debito','fiado')),due_date date,total_cents bigint not null check(total_cents>0),created_by uuid not null references auth.users(id),created_at timestamptz not null default now(),check(payment_method<>'fiado' or (customer_id is not null and due_date is not null)));
create table public.jd_pdv_sale_items(id uuid primary key default gen_random_uuid(),sale_id uuid not null references public.jd_pdv_sales(id),product_id uuid not null references public.products(id),product_code text not null,product_name text not null,quantity numeric not null check(quantity>0),unit_price_cents integer not null check(unit_price_cents>0),unit_cost_cents integer not null check(unit_cost_cents>=0),line_total_cents bigint not null check(line_total_cents>0));
create table public.jd_pdv_stock_movements(id uuid primary key default gen_random_uuid(),sale_id uuid not null references public.jd_pdv_sales(id),product_id uuid not null references public.products(id),quantity numeric not null check(quantity>0),created_by uuid not null references auth.users(id),created_at timestamptz not null default now());
alter table public.jd_pdv_customers enable row level security;
alter table public.jd_pdv_sales enable row level security;
alter table public.jd_pdv_sale_items enable row level security;
alter table public.jd_pdv_stock_movements enable row level security;
revoke all on public.jd_pdv_customers,public.jd_pdv_sales,public.jd_pdv_sale_items,public.jd_pdv_stock_movements from public,anon,authenticated;

create or replace function public.jd_pdv_products() returns table(id uuid,code text,sku text,barcode text,name text,unit text,price_cents integer,stock numeric,image_url text)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.id,p.internal_code,p.sku,p.barcode,p.name,p.unit,p.sale_price_cents,p.stock_quantity,p.image_url from public.products p where p.active order by p.name,p.id;
end $$;
create or replace function public.jd_pdv_customers_list() returns table(id uuid,name text,phone text,cpf text)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select c.id,c.name,c.phone,c.cpf from public.jd_pdv_customers c order by c.name,c.id;
end $$;
create or replace function public.jd_pdv_customer_create(p_name text,p_phone text,p_cpf text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid;v_cpf text;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  v_cpf:=nullif(regexp_replace(coalesce(p_cpf,''),'[^0-9]','','g'),'');
  if length(trim(coalesce(p_name,'')))<2 or (v_cpf is not null and length(v_cpf)<>11) then raise exception 'Nome ou CPF inválido.'; end if;
  insert into public.jd_pdv_customers(name,phone,cpf,created_by) values(trim(p_name),nullif(trim(p_phone),''),v_cpf,auth.uid()) returning id into v_id;
  return v_id;
end $$;

create or replace function public.jd_pdv_checkout(p_request_id uuid,p_customer_id uuid,p_method text,p_due_date date,p_items jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_sale public.jd_pdv_sales%rowtype;v_line record;v_product public.products%rowtype;v_total bigint:=0;v_line_total bigint;v_count integer;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_request_id is null then raise exception 'Identificador da venda obrigatório.'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jd-pdv:'||p_request_id::text,0));
  select * into v_sale from public.jd_pdv_sales s where s.request_id=p_request_id;
  if found then
    if v_sale.created_by<>auth.uid() then raise exception 'Venda indisponível.'; end if;
    return jsonb_build_object('id',v_sale.id,'total_cents',v_sale.total_cents,'created_at',v_sale.created_at,'payment_method',v_sale.payment_method,'due_date',v_sale.due_date);
  end if;
  if p_method is null or p_method not in ('pix','dinheiro','credito','debito','fiado') then raise exception 'Forma de pagamento inválida.'; end if;
  if p_method='fiado' and (p_customer_id is null or p_due_date is null or p_due_date<current_date) then raise exception 'Para fiado, selecione cliente e vencimento válido.'; end if;
  if p_method<>'fiado' and p_due_date is not null then raise exception 'Vencimento permitido somente para fiado.'; end if;
  if p_customer_id is not null and not exists(select 1 from public.jd_pdv_customers c where c.id=p_customer_id) then raise exception 'Cliente não encontrado.'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>200 then raise exception 'Selecione entre 1 e 200 itens.'; end if;
  if exists(select 1 from jsonb_array_elements(p_items) x where coalesce(x->>'product_id','') !~ '^[0-9a-fA-F-]{36}$' or coalesce(x->>'quantity','') !~ '^[0-9]+([.][0-9]{1,3})?$' or coalesce(x->>'unit_price_cents','') !~ '^[0-9]{1,9}$') then raise exception 'Item, preço ou quantidade inválida.'; end if;
  if exists(select 1 from jsonb_array_elements(p_items) x group by (x->>'product_id')::uuid having count(*)>1) then raise exception 'Produto repetido no carrinho.'; end if;
  for v_line in select (x->>'product_id')::uuid as product_id,(x->>'quantity')::numeric as quantity,(x->>'unit_price_cents')::integer as expected_price from jsonb_array_elements(p_items) x order by 1 loop
    select * into v_product from public.products p where p.id=v_line.product_id for update;
    if not found or not v_product.active then raise exception 'Produto indisponível.'; end if;
    if v_line.quantity<=0 or v_line.quantity>1000000 or v_product.stock_quantity<v_line.quantity then raise exception 'Estoque insuficiente ou quantidade inválida para o produto %.',v_product.internal_code; end if;
    if v_product.sale_price_cents<=0 then raise exception 'Informe um preço de venda para o produto % antes de vender.',v_product.internal_code; end if;
    if v_product.sale_price_cents<>v_line.expected_price then raise exception 'O preço do produto % mudou. Atualize os produtos e confira o carrinho.',v_product.internal_code; end if;
    if v_product.sale_price_cents*(1-v_product.minimum_margin_percent/100)<v_product.cost_cents then raise exception 'O produto % está abaixo da margem mínima.',v_product.internal_code; end if;
    v_line_total:=round(v_line.quantity*v_product.sale_price_cents);if v_line_total<=0 then raise exception 'Valor de item inválido.'; end if;v_total:=v_total+v_line_total;
  end loop;
  insert into public.jd_pdv_sales(request_id,customer_id,payment_method,due_date,total_cents,created_by) values(p_request_id,p_customer_id,p_method,p_due_date,v_total,auth.uid()) returning * into v_sale;
  for v_line in select (x->>'product_id')::uuid as product_id,(x->>'quantity')::numeric as quantity from jsonb_array_elements(p_items) x order by 1 loop
    select * into v_product from public.products p where p.id=v_line.product_id;
    insert into public.jd_pdv_sale_items(sale_id,product_id,product_code,product_name,quantity,unit_price_cents,unit_cost_cents,line_total_cents) values(v_sale.id,v_product.id,v_product.internal_code,v_product.name,v_line.quantity,v_product.sale_price_cents,v_product.cost_cents,round(v_line.quantity*v_product.sale_price_cents));
    update public.products p set stock_quantity=p.stock_quantity-v_line.quantity,updated_at=now() where p.id=v_product.id;
    insert into public.jd_pdv_stock_movements(sale_id,product_id,quantity,created_by) values(v_sale.id,v_product.id,v_line.quantity,auth.uid());
  end loop;
  return jsonb_build_object('id',v_sale.id,'total_cents',v_sale.total_cents,'created_at',v_sale.created_at,'payment_method',v_sale.payment_method,'due_date',v_sale.due_date);
end $$;
create or replace function public.jd_pdv_recent_sales() returns table(id uuid,created_at timestamptz,customer text,payment_method text,due_date date,total_cents bigint)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select s.id,s.created_at,coalesce(c.name,'Consumidor final'),s.payment_method,s.due_date,s.total_cents from public.jd_pdv_sales s left join public.jd_pdv_customers c on c.id=s.customer_id order by s.created_at desc,s.id limit 30;
end $$;
revoke all on function public.jd_pdv_products(),public.jd_pdv_customers_list(),public.jd_pdv_customer_create(text,text,text),public.jd_pdv_checkout(uuid,uuid,text,date,jsonb),public.jd_pdv_recent_sales() from public,anon;
grant execute on function public.jd_pdv_products(),public.jd_pdv_customers_list(),public.jd_pdv_customer_create(text,text,text),public.jd_pdv_checkout(uuid,uuid,text,date,jsonb),public.jd_pdv_recent_sales() to authenticated;
commit;
