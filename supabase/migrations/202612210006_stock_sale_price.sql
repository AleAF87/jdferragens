-- Acrescenta o preço de venda à listagem administrativa.
begin;
create or replace function public.list_jd_products_v4() returns table(id uuid,internal_code text,legacy_code text,sku text,image_url text,category text,subcategory text,description text,force_n numeric,measure_mm numeric,color text,finish text,unit text,sale_price_cents integer,stock_quantity numeric,minimum_stock_quantity numeric,active boolean)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select p.id,p.internal_code,p.legacy_code,p.sku,p.image_url,coalesce(c.name,''),coalesce(s.name,''),coalesce(p.technical_description,p.name),p.force_n,p.measure_mm,p.color,p.finish,p.unit,p.sale_price_cents,p.stock_quantity,p.minimum_stock_quantity,p.active from public.products p left join public.product_categories c on c.id=p.taxonomy_category_id left join public.product_subcategories s on s.id=p.taxonomy_subcategory_id order by p.created_at desc,p.id;
end $$;
revoke all on function public.list_jd_products_v4() from public, anon;
grant execute on function public.list_jd_products_v4() to authenticated;
commit;
