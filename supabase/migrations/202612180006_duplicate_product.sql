begin;
create or replace function public.product_duplicate_defaults(p_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_product public.products%rowtype;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  select * into v_product from public.products where id=p_id;
  if not found then raise exception 'Produto não encontrado.'; end if;
  return jsonb_build_object('ncm',v_product.ncm,'original_description',v_product.original_description,'notes',v_product.notes,'location',v_product.location,'cost_cents',v_product.cost_cents,'sale_price_cents',v_product.sale_price_cents,'minimum_margin_percent',v_product.minimum_margin_percent,'minimum_stock_quantity',v_product.minimum_stock_quantity);
end $$;
revoke all on function public.product_duplicate_defaults(uuid) from public,anon;
grant execute on function public.product_duplicate_defaults(uuid) to authenticated;

create or replace function public.duplicate_jd_product(p_id uuid,p_data jsonb) returns table(id uuid,internal_code text)
language plpgsql security definer set search_path='' as $$
declare v_source public.products%rowtype; v_id uuid; v_code text; v_category_id uuid; v_subcategory_id uuid; v_category text; v_subcategory text; v_description text; v_unit text; v_force text; v_measure text; v_color text; v_finish text; v_sku text;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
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
  insert into public.products(name,sku,brand_id,taxonomy_category_id,taxonomy_subcategory_id,technical_description,force_n,measure_mm,color,finish,unit,ncm,original_description,notes,location,cost_cents,sale_price_cents,minimum_margin_percent,minimum_stock_quantity,stock_quantity,active)
  values(concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),nullif(v_sku,''),v_source.brand_id,v_category_id,v_subcategory_id,v_description,nullif(replace(v_force,',','.'),'')::numeric,nullif(replace(v_measure,',','.'),'')::numeric,nullif(v_color,''),nullif(v_finish,''),v_unit,nullif(trim(coalesce(p_data->>'ncm','')),''),nullif(trim(coalesce(p_data->>'original_description','')),''),nullif(trim(coalesce(p_data->>'notes','')),''),nullif(trim(coalesce(p_data->>'location','')),''),v_source.cost_cents,v_source.sale_price_cents,v_source.minimum_margin_percent,v_source.minimum_stock_quantity,0,true)
  returning products.id,products.internal_code into v_id,v_code;
  return query select v_id,v_code;
end $$;
revoke all on function public.duplicate_jd_product(uuid,jsonb) from public,anon;
grant execute on function public.duplicate_jd_product(uuid,jsonb) to authenticated;
commit;
