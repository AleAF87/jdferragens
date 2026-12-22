begin;
-- Valores históricos desconhecidos não são preenchidos com o saldo atual.
create table public.product_initial_stocks (
  product_id uuid primary key references public.products(id) on delete restrict,
  quantity numeric not null check (quantity >= 0),
  recorded_at timestamptz not null default now()
);
alter table public.product_initial_stocks enable row level security;
revoke all on public.product_initial_stocks from public,anon,authenticated;

create function public.record_product_initial_stock() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into public.product_initial_stocks(product_id,quantity) values(new.id,coalesce(new.stock_quantity,0));
  return new;
end $$;
revoke all on function public.record_product_initial_stock() from public,anon,authenticated;
create trigger product_record_initial_stock after insert on public.products
for each row execute function public.record_product_initial_stock();

create function public.get_product_stock_details(p_id uuid) returns table(current_stock numeric,initial_stock numeric)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.stock_quantity,i.quantity from public.products p left join public.product_initial_stocks i on i.product_id=p.id where p.id=p_id;
end $$;
revoke all on function public.get_product_stock_details(uuid) from public,anon;
grant execute on function public.get_product_stock_details(uuid) to authenticated;

create or replace function public.save_jd_product_from_server(p_mode text,p_id uuid,p_data jsonb,p_image_action text,p_image_url text,p_image_public_id text) returns table(id uuid,internal_code text,stock_quantity numeric)
language plpgsql security definer set search_path='' as $$
declare v_source public.products%rowtype; v_id uuid; v_code text; v_stock numeric; v_category_id uuid; v_subcategory_id uuid; v_category text; v_subcategory text; v_description text; v_unit text; v_force text; v_measure text; v_color text; v_finish text; v_sku text; v_image_url text; v_image_id text; v_initial_stock numeric;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Operação restrita ao servidor.'; end if;
  if p_mode not in ('create','edit','duplicate') or p_image_action not in ('keep','remove','replace') then raise exception 'Operação inválida.'; end if;
  if p_mode in ('edit','duplicate') then
    select * into v_source from public.products p where p.id=p_id for update;
    if not found then raise exception 'Produto não encontrado.'; end if;
  end if;
  v_category:=trim(coalesce(p_data->>'category','')); v_subcategory:=trim(coalesce(p_data->>'subcategory','')); v_description:=trim(coalesce(p_data->>'description','')); v_unit:=trim(coalesce(p_data->>'unit','')); v_force:=trim(coalesce(p_data->>'force','')); v_measure:=trim(coalesce(p_data->>'measure','')); v_color:=trim(coalesce(p_data->>'color','')); v_finish:=trim(coalesce(p_data->>'finish','')); v_sku:=trim(coalesce(p_data->>'sku',''));
  if v_category='' or v_subcategory='' or v_description='' or v_unit='' then raise exception 'Categoria, subcategoria, descrição e unidade são obrigatórias.'; end if;
  if (v_force<>'' and v_force !~ '^[0-9]+([.,][0-9]+)?$') or (v_measure<>'' and v_measure !~ '^[0-9]+([.,][0-9]+)?$') then raise exception 'Força ou medida inválida.'; end if;
  select c.id into v_category_id from public.product_categories c where lower(trim(c.name))=lower(v_category) and (c.active or (p_mode='edit' and c.id=v_source.taxonomy_category_id));
  if v_category_id is null then raise exception 'Selecione uma categoria ativa.'; end if;
  select s.id into v_subcategory_id from public.product_subcategories s where s.category_id=v_category_id and lower(trim(s.name))=lower(v_subcategory) and (s.active or (p_mode='edit' and s.id=v_source.taxonomy_subcategory_id));
  if v_subcategory_id is null then raise exception 'Selecione uma subcategoria ativa.'; end if;
  if p_image_action='keep' and p_mode<>'create' then v_image_url:=v_source.image_url; v_image_id:=v_source.image_public_id;
  elsif p_image_action='replace' then v_image_url:=p_image_url; v_image_id:=p_image_public_id;
    if v_image_url is null or v_image_id is null then raise exception 'Foto inválida.'; end if;
  else v_image_url:=null; v_image_id:=null; end if;
  if p_mode <> 'edit' then
    if coalesce(p_data->>'stock_quantity','') !~ '^[0-9]{1,9}$' then raise exception 'Informe uma quantidade inteira de estoque entre 0 e 999999999.'; end if;
    v_initial_stock:=(p_data->>'stock_quantity')::numeric;
  end if;
  if p_mode='edit' then
    if coalesce(p_data->>'stock_quantity','') !~ '^[0-9]{1,9}$' then raise exception 'Informe uma quantidade inteira de estoque entre 0 e 999999999.'; end if;
    update public.products p set stock_quantity=(p_data->>'stock_quantity')::numeric,taxonomy_category_id=v_category_id,taxonomy_subcategory_id=v_subcategory_id,technical_description=v_description,force_n=nullif(replace(v_force,',','.'),'')::numeric,measure_mm=nullif(replace(v_measure,',','.'),'')::numeric,color=nullif(v_color,''),finish=nullif(v_finish,''),sku=nullif(v_sku,''),unit=v_unit,ncm=nullif(trim(coalesce(p_data->>'ncm','')),''),notes=nullif(trim(coalesce(p_data->>'notes','')),''),location=nullif(trim(coalesce(p_data->>'location','')),''),image_url=v_image_url,image_public_id=v_image_id,name=concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),updated_at=now() where p.id=p_id returning p.id,p.internal_code,p.stock_quantity into v_id,v_code,v_stock;
  else
    if not exists(select 1 from pg_catalog.pg_trigger where tgrelid='public.products'::regclass and tgname='products_assign_internal_code' and tgenabled in ('O','A') and not tgisinternal) then raise exception 'O gerador de códigos não está ativo.'; end if;
    insert into public.products(name,sku,brand_id,taxonomy_category_id,taxonomy_subcategory_id,technical_description,force_n,measure_mm,color,finish,unit,ncm,notes,location,cost_cents,sale_price_cents,minimum_margin_percent,minimum_stock_quantity,stock_quantity,active,image_url,image_public_id)
    values(concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),nullif(v_sku,''),v_source.brand_id,v_category_id,v_subcategory_id,v_description,nullif(replace(v_force,',','.'),'')::numeric,nullif(replace(v_measure,',','.'),'')::numeric,nullif(v_color,''),nullif(v_finish,''),v_unit,nullif(trim(coalesce(p_data->>'ncm','')),''),nullif(trim(coalesce(p_data->>'notes','')),''),nullif(trim(coalesce(p_data->>'location','')),''),coalesce(v_source.cost_cents,0),coalesce(v_source.sale_price_cents,0),coalesce(v_source.minimum_margin_percent,0),coalesce(v_source.minimum_stock_quantity,0),v_initial_stock,true,v_image_url,v_image_id)
    returning products.id,products.internal_code into v_id,v_code;
  end if;
  return query select v_id,v_code,v_stock;
end $$;
revoke all on function public.save_jd_product_from_server(text,uuid,jsonb,text,text,text) from public,anon,authenticated;
grant execute on function public.save_jd_product_from_server(text,uuid,jsonb,text,text,text) to service_role;
commit;

create or replace function public.save_product_gallery_from_server(p_mode text,p_id uuid,p_data jsonb,p_images jsonb) returns table(id uuid,internal_code text,stock_quantity numeric)
language plpgsql security definer set search_path='' as $$
declare v_item jsonb; v_gallery jsonb:='[]'::jsonb; v_source public.product_gallery_images%rowtype; v_primary_count integer:=0; v_order integer:=0; v_url text; v_public_id text; v_primary_url text; v_primary_id text; v_product_id uuid; v_code text; v_stock numeric;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Operação restrita ao servidor.'; end if;
  if jsonb_typeof(p_images) is distinct from 'array' or jsonb_array_length(p_images)>20 then raise exception 'A galeria aceita até 20 fotos.'; end if;
  for v_item in select value from jsonb_array_elements(p_images) loop
    if v_item ? 'source_id' then
      select * into v_source from public.product_gallery_images g where g.id=(v_item->>'source_id')::uuid and g.product_id=p_id;
      if not found then raise exception 'Uma foto não pertence ao produto de origem.'; end if;
      v_url:=v_source.image_url; v_public_id:=v_source.image_public_id;
    else
      v_url:=nullif(v_item->>'image_url',''); v_public_id:=nullif(v_item->>'image_public_id','');
      if v_url is null or v_public_id is null then raise exception 'Foto inválida.'; end if;
    end if;
    if coalesce((v_item->>'is_primary')::boolean,false) then v_primary_count:=v_primary_count+1;v_primary_url:=v_url;v_primary_id:=v_public_id; end if;
    v_gallery:=v_gallery||jsonb_build_array(jsonb_build_object('url',v_url,'public_id',v_public_id,'primary',coalesce((v_item->>'is_primary')::boolean,false)));
  end loop;
  if (jsonb_array_length(v_gallery)>0 and v_primary_count<>1) or (jsonb_array_length(v_gallery)=0 and v_primary_count<>0) then raise exception 'Selecione uma única foto principal.'; end if;
  select result.id,result.internal_code,result.stock_quantity into v_product_id,v_code,v_stock from public.save_jd_product_from_server(p_mode,p_id,p_data,case when v_primary_count=1 then 'replace' else 'remove' end,v_primary_url,v_primary_id) result;
  if p_mode='edit' then delete from public.product_gallery_images g where g.product_id=v_product_id; end if;
  for v_item in select value from jsonb_array_elements(v_gallery) loop
    insert into public.product_gallery_images(product_id,image_url,image_public_id,sort_order,is_primary) values(v_product_id,v_item->>'url',v_item->>'public_id',v_order,(v_item->>'primary')::boolean);
    v_order:=v_order+1;
  end loop;
  return query select v_product_id,v_code,v_stock;
end $$;
revoke all on function public.save_product_gallery_from_server(text,uuid,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.save_product_gallery_from_server(text,uuid,jsonb,jsonb) to service_role;
commit;