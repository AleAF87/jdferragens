begin;
create or replace function public.save_jd_product_from_server(p_mode text,p_id uuid,p_data jsonb,p_image_action text,p_image_url text,p_image_public_id text) returns table(id uuid,internal_code text)
language plpgsql security definer set search_path='' as $$
declare v_source public.products%rowtype; v_id uuid; v_code text; v_category_id uuid; v_subcategory_id uuid; v_category text; v_subcategory text; v_description text; v_unit text; v_force text; v_measure text; v_color text; v_finish text; v_sku text; v_image_url text; v_image_id text;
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
  if p_mode='edit' then
    update public.products p set taxonomy_category_id=v_category_id,taxonomy_subcategory_id=v_subcategory_id,technical_description=v_description,force_n=nullif(replace(v_force,',','.'),'')::numeric,measure_mm=nullif(replace(v_measure,',','.'),'')::numeric,color=nullif(v_color,''),finish=nullif(v_finish,''),sku=nullif(v_sku,''),unit=v_unit,ncm=nullif(trim(coalesce(p_data->>'ncm','')),''),notes=nullif(trim(coalesce(p_data->>'notes','')),''),location=nullif(trim(coalesce(p_data->>'location','')),''),image_url=v_image_url,image_public_id=v_image_id,name=concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),updated_at=now() where p.id=p_id returning p.id,p.internal_code into v_id,v_code;
  else
    if not exists(select 1 from pg_catalog.pg_trigger where tgrelid='public.products'::regclass and tgname='products_assign_internal_code' and tgenabled in ('O','A') and not tgisinternal) then raise exception 'O gerador de códigos não está ativo.'; end if;
    insert into public.products(name,sku,brand_id,taxonomy_category_id,taxonomy_subcategory_id,technical_description,force_n,measure_mm,color,finish,unit,ncm,notes,location,cost_cents,sale_price_cents,minimum_margin_percent,minimum_stock_quantity,stock_quantity,active,image_url,image_public_id)
    values(concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),nullif(v_sku,''),v_source.brand_id,v_category_id,v_subcategory_id,v_description,nullif(replace(v_force,',','.'),'')::numeric,nullif(replace(v_measure,',','.'),'')::numeric,nullif(v_color,''),nullif(v_finish,''),v_unit,nullif(trim(coalesce(p_data->>'ncm','')),''),nullif(trim(coalesce(p_data->>'notes','')),''),nullif(trim(coalesce(p_data->>'location','')),''),coalesce(v_source.cost_cents,0),coalesce(v_source.sale_price_cents,0),coalesce(v_source.minimum_margin_percent,0),coalesce(v_source.minimum_stock_quantity,0),0,true,v_image_url,v_image_id)
    returning products.id,products.internal_code into v_id,v_code;
  end if;
  return query select v_id,v_code;
end $$;
revoke all on function public.save_jd_product_from_server(text,uuid,jsonb,text,text,text) from public,anon,authenticated;
grant execute on function public.save_jd_product_from_server(text,uuid,jsonb,text,text,text) to service_role;
commit;
