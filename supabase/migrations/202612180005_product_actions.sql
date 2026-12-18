begin;
create or replace function public.update_jd_product(p_id uuid, p_data jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare v_product public.products%rowtype; v_category_id uuid; v_subcategory_id uuid; v_category text; v_subcategory text; v_description text; v_unit text; v_force text; v_measure text; v_color text; v_finish text; v_sku text;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  select * into v_product from public.products where id=p_id for update;
  if not found then raise exception 'Produto não encontrado.'; end if;
  v_category:=trim(coalesce(p_data->>'category','')); v_subcategory:=trim(coalesce(p_data->>'subcategory',''));
  v_description:=trim(coalesce(p_data->>'description','')); v_unit:=trim(coalesce(p_data->>'unit',''));
  v_force:=trim(coalesce(p_data->>'force','')); v_measure:=trim(coalesce(p_data->>'measure',''));
  v_color:=trim(coalesce(p_data->>'color','')); v_finish:=trim(coalesce(p_data->>'finish','')); v_sku:=trim(coalesce(p_data->>'sku',''));
  if v_category='' or v_subcategory='' or v_description='' or v_unit='' then raise exception 'Categoria, subcategoria, descrição e unidade são obrigatórias.'; end if;
  if (v_force<>'' and v_force !~ '^[0-9]+([.,][0-9]+)?$') or (v_measure<>'' and v_measure !~ '^[0-9]+([.,][0-9]+)?$') then raise exception 'Força ou medida inválida.'; end if;
  select c.id into v_category_id from public.product_categories c where lower(trim(c.name))=lower(v_category) and (c.active or c.id=v_product.taxonomy_category_id);
  if v_category_id is null then raise exception 'Categoria não encontrada ou arquivada.'; end if;
  select s.id into v_subcategory_id from public.product_subcategories s where s.category_id=v_category_id and lower(trim(s.name))=lower(v_subcategory) and (s.active or s.id=v_product.taxonomy_subcategory_id);
  if v_subcategory_id is null then raise exception 'Subcategoria não encontrada ou arquivada.'; end if;
  update public.products set taxonomy_category_id=v_category_id, taxonomy_subcategory_id=v_subcategory_id, technical_description=v_description,
    force_n=nullif(replace(v_force,',','.'),'')::numeric, measure_mm=nullif(replace(v_measure,',','.'),'')::numeric,
    color=nullif(v_color,''), finish=nullif(v_finish,''), sku=nullif(v_sku,''), unit=v_unit,
    name=concat_ws(' | ',v_category,v_subcategory,v_description,case when v_force<>'' then v_force||'N' end,case when v_measure<>'' then v_measure||'mm' end,nullif(v_color,''),nullif(v_finish,''),v_unit),updated_at=now()
  where id=p_id;
end $$;
revoke all on function public.update_jd_product(uuid,jsonb) from public, anon;
grant execute on function public.update_jd_product(uuid,jsonb) to authenticated;

create or replace function public.archive_jd_product(p_id uuid, p_active boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_active is null then raise exception 'Status inválido.'; end if;
  update public.products set active=p_active,updated_at=now() where id=p_id;
  if not found then raise exception 'Produto não encontrado.'; end if;
end $$;
revoke all on function public.archive_jd_product(uuid,boolean) from public, anon;
grant execute on function public.archive_jd_product(uuid,boolean) to authenticated;
commit;
