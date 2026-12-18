-- Corrige ambiguidade na fun??o de importa??o existente.
begin;
create or replace function public.import_jd_products(items jsonb) returns integer
language plpgsql security definer set search_path='' as $$
declare item jsonb; v_category_id uuid; v_subcategory_id uuid; legacy text; category_name text; subcategory_name text; description text; unit_name text; force_value text; measure_value text; product_name text; imported integer:=0;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items)=0 or jsonb_array_length(items)>1000 then raise exception 'O arquivo deve conter entre 1 e 1000 produtos.'; end if;
  if not exists (select 1 from pg_catalog.pg_trigger where tgrelid='public.products'::regclass and tgname='products_assign_internal_code' and tgenabled in ('O','A') and not tgisinternal) then raise exception 'O gerador de códigos de produtos não está ativo.'; end if;
  for item in select value from jsonb_array_elements(items) loop
    legacy:=trim(coalesce(item->>'codigo_produto','')); category_name:=trim(coalesce(item->>'categoria','')); subcategory_name:=trim(coalesce(item->>'subcategoria','')); description:=trim(coalesce(item->>'descricao','')); unit_name:=trim(coalesce(item->>'unidade','')); force_value:=trim(coalesce(item->>'forca_n','')); measure_value:=trim(coalesce(item->>'medida_mm',''));
    if legacy='' or category_name='' or subcategory_name='' or description='' or unit_name='' then raise exception 'Código legado, categoria, subcategoria, descrição e unidade são obrigatórios (código legado: %).', legacy; end if;
    if (force_value<>'' and force_value !~ '^[0-9]+([.,][0-9]+)?$') or (measure_value<>'' and measure_value !~ '^[0-9]+([.,][0-9]+)?$') then raise exception 'Força ou medida inválida para o código legado %.',legacy; end if;
    select c.id into v_category_id from public.product_categories c where c.active and lower(trim(c.name))=lower(category_name);
    if v_category_id is null then raise exception 'Categoria ativa não encontrada para o código legado %: %.',legacy,category_name; end if;
    select s.id into v_subcategory_id from public.product_subcategories s where s.active and s.category_id=v_category_id and lower(trim(s.name))=lower(subcategory_name);
    if v_subcategory_id is null then raise exception 'Subcategoria ativa não encontrada para o código legado %: %.',legacy,subcategory_name; end if;
    product_name:=concat_ws(' | ',category_name,subcategory_name,description,case when force_value<>'' then force_value||'N' end,case when measure_value<>'' then measure_value||'mm' end,nullif(trim(coalesce(item->>'cor','')),''),nullif(trim(coalesce(item->>'acabamento','')),''),unit_name);
    insert into public.products(name,legacy_code,ncm,taxonomy_category_id,taxonomy_subcategory_id,technical_description,force_n,measure_mm,color,finish,unit,original_description)
    values(product_name,legacy,nullif(trim(coalesce(item->>'ncm','')),''),v_category_id,v_subcategory_id,description,nullif(replace(force_value,',','.'),'')::numeric,nullif(replace(measure_value,',','.'),'')::numeric,nullif(trim(coalesce(item->>'cor','')),''),nullif(trim(coalesce(item->>'acabamento','')),''),unit_name,nullif(trim(coalesce(item->>'descricao_original','')),''));
    imported:=imported+1;
  end loop;
  return imported;
end $$;
revoke all on function public.import_jd_products(jsonb) from public, anon;
grant execute on function public.import_jd_products(jsonb) to authenticated;

commit;
