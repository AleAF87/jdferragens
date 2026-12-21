-- Fotos principais de produtos. A duplica??o com foto ? restrita ao servidor.
begin;
alter table public.products add column if not exists image_url text;
alter table public.products add column if not exists image_public_id text;
create or replace function public.duplicate_jd_product_with_photo(p_id uuid,p_data jsonb) returns table(id uuid,internal_code text)
language plpgsql security definer set search_path='' as $$
declare v_source public.products%rowtype; v_id uuid; v_code text; v_category_id uuid; v_subcategory_id uuid; v_category text; v_subcategory text; v_description text; v_unit text; v_force text; v_measure text; v_color text; v_finish text; v_sku text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Opera??o restrita ao servidor.'; end if;
  select * into v_source from public.products p where p.id=p_id;
  if not found then raise exception 'Produto de origem não encontrado.'; end if;
  if not exists(select 1 from pg_catalog.pg_trigger where tgrelid='public.products'::regclass and tgname='products_assign_internal_code' and tgenabled in ('O','A') and not tgisinternal) then raise exception 'O gerador de códigos não está ativo.'; end if;
  v_category:=trim(coalesce(p_data->>'category','')); v_subcategory:=trim(coalesce(p_data->>'subcategory','')); v_description:=trim(coalesce(p_data->>'description','')); v_unit:=trim(coalesce(p_data->>'unit','')); v_force:=trim(coalesce(p_data->>'force','')); v_measure:=trim(coalesce(p_data->>'measure','')); v_color:=trim(coalesce(p_data->>'color','')); v_finish:=trim(coalesce(p_data->>'finish','')); v_sku:=trim(coalesce(p_data->>'sku',''));
  if v_category='' or v_subcategory='' or v_description='' or v_unit='' then raise exception 'Categoria, subcategoria, descrição e unidade são obrigatórias.'; end if;
  if (v_force<>'' and v_force !~ '^[0-9]+([.,][0-9]+)?$') or (v_measure<>'' and v_measure !~ '^[0-9]+([.,][0-9]+)?$') then raise exception 'Força ou medida inválida.'; end if;
  select c.id into v_category_id from public.product_categories c where c.active and lower(trim(c.name))=lower(v_category);
  if v_category_id is null then raise exception 'Selecione uma categoria ativa.'; end if;
  select s.id into v_subcategory_id from public.product_subcategories s where s.active and s.category_id=v_category_id and lower(trim(s.name))=lower(v_subcategory);
  if v_subcategory_id is null then raise exception 'Selecione uma subcategoria ativa.'; end if;
  insert into public.products(name,sku,brand_id,taxonomy_category_id,taxonomy_subcategory_id,technical_description,force_n,measure_mm,color,finish,unit,ncm,original_description,notes,location,cost_cents,sale_price_cents,minimum_margin_percent,minimum_stock_quantity,stock_quantity,active,image_url,image_public_id)
  values(concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),nullif(v_sku,''),v_source.brand_id,v_category_id,v_subcategory_id,v_description,nullif(replace(v_force,',','.'),'')::numeric,nullif(replace(v_measure,',','.'),'')::numeric,nullif(v_color,''),nullif(v_finish,''),v_unit,nullif(trim(coalesce(p_data->>'ncm','')),''),nullif(trim(coalesce(p_data->>'original_description','')),''),nullif(trim(coalesce(p_data->>'notes','')),''),nullif(trim(coalesce(p_data->>'location','')),''),v_source.cost_cents,v_source.sale_price_cents,v_source.minimum_margin_percent,v_source.minimum_stock_quantity,0,true,nullif(p_data->>'image_url',''),nullif(p_data->>'image_public_id',''))
  returning products.id,products.internal_code into v_id,v_code;
  return query select v_id,v_code;
end $$;
revoke all on function public.duplicate_jd_product_with_photo(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.duplicate_jd_product_with_photo(uuid,jsonb) to service_role;
create or replace function public.list_jd_products_v3() returns table(id uuid,internal_code text,legacy_code text,sku text,image_url text,category text,subcategory text,description text,force_n numeric,measure_mm numeric,color text,finish text,unit text,stock_quantity numeric,minimum_stock_quantity numeric,active boolean)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.id,p.internal_code,p.legacy_code,p.sku,p.image_url,coalesce(c.name,''),coalesce(s.name,''),coalesce(p.technical_description,p.name),p.force_n,p.measure_mm,p.color,p.finish,p.unit,p.stock_quantity,p.minimum_stock_quantity,p.active from public.products p left join public.product_categories c on c.id=p.taxonomy_category_id left join public.product_subcategories s on s.id=p.taxonomy_subcategory_id order by p.created_at desc,p.id;
end $$;
revoke all on function public.list_jd_products_v3() from public, anon;
grant execute on function public.list_jd_products_v3() to authenticated;
commit;
