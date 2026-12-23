begin;
alter table public.jd_pdv_customers add column cnpj text check(cnpj is null or cnpj ~ '^[0-9]{14}$');
create unique index jd_pdv_customers_cnpj_unique on public.jd_pdv_customers(cnpj) where cnpj is not null;
alter table public.jd_quotes add column customer_id uuid references public.jd_pdv_customers(id);

create function public.jd_quote_products_v2() returns table(id uuid,code text,sku text,barcode text,name text,price_cents integer,available numeric,image_url text)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.id,p.internal_code,p.sku,p.barcode,p.name,p.sale_price_cents,p.stock_quantity-coalesce((select sum(r.quantity) from public.jd_quote_stock_reservations r where r.product_id=p.id),0),p.image_url from public.products p where p.active order by p.name,p.id;
end $$;
create function public.jd_quote_customers() returns table(id uuid,name text,cpf text,cnpj text,phone text)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select c.id,c.name,c.cpf,c.cnpj,c.phone from public.jd_pdv_customers c order by c.name,c.id;
end $$;
create function public.jd_quote_customer_create(p_name text,p_cpf text,p_cnpj text,p_phone text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid;v_cpf text;v_cnpj text;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  v_cpf:=nullif(regexp_replace(coalesce(p_cpf,''),'[^0-9]','','g'),'');
  v_cnpj:=nullif(regexp_replace(coalesce(p_cnpj,''),'[^0-9]','','g'),'');
  if length(trim(coalesce(p_name,''))) not between 2 and 160 or (v_cpf is not null and length(v_cpf)<>11) or (v_cnpj is not null and length(v_cnpj)<>14) then raise exception 'Nome, CPF ou CNPJ inválido.'; end if;
  insert into public.jd_pdv_customers(name,cpf,cnpj,phone,created_by) values(trim(p_name),v_cpf,v_cnpj,nullif(trim(coalesce(p_phone,'')),''),auth.uid()) returning id into v_id;
  return v_id;
end $$;
create function public.jd_quote_save_v2(p_id uuid,p_customer_id uuid,p_items jsonb,p_delivery_cents integer,p_reserve boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_name text;v_id uuid;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  select c.name into v_name from public.jd_pdv_customers c where c.id=p_customer_id;
  if not found then raise exception 'Selecione um cliente cadastrado.'; end if;
  v_id:=public.jd_quote_save(p_id,v_name,p_items,p_delivery_cents,p_reserve);
  update public.jd_quotes set customer_id=p_customer_id where id=v_id;
  return v_id;
end $$;
revoke all on function public.jd_quote_products_v2(),public.jd_quote_customers(),public.jd_quote_customer_create(text,text,text,text),public.jd_quote_save_v2(uuid,uuid,jsonb,integer,boolean) from public,anon;
grant execute on function public.jd_quote_products_v2(),public.jd_quote_customers(),public.jd_quote_customer_create(text,text,text,text),public.jd_quote_save_v2(uuid,uuid,jsonb,integer,boolean) to authenticated;
commit;
