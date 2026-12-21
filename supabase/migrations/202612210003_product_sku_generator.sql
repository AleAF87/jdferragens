begin;
-- Gera no banco: duas letras da categoria + duas da subcategoria + iniciais
-- da descrição + número de 01 a 99. SKUs já existentes são preservadas.
create or replace function public.assign_jd_product_sku() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_category text; v_subcategory text; v_description text; v_word text; v_initials text:=''; v_prefix text; v_candidate text; v_number integer;
begin
  if new.sku is not null and btrim(new.sku)<>'' then return new; end if;
  select c.name into v_category from public.product_categories c where c.id=new.taxonomy_category_id;
  select s.name into v_subcategory from public.product_subcategories s where s.id=new.taxonomy_subcategory_id and s.category_id=new.taxonomy_category_id;
  if v_category is null or v_subcategory is null or coalesce(trim(new.technical_description),'')='' then
    raise exception 'Categoria, subcategoria e descrição são necessárias para gerar o SKU.';
  end if;
  v_category:=upper(translate(v_category,'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ','aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN'));
  v_subcategory:=upper(translate(v_subcategory,'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ','aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN'));
  v_description:=upper(translate(new.technical_description,'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ','aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN'));
  foreach v_word in array regexp_split_to_array(trim(v_description), E'\\s+') loop
    v_word:=regexp_replace(v_word,'[^A-Z]','','g');
    if v_word<>'' then v_initials:=v_initials||left(v_word,1); end if;
  end loop;
  v_prefix:=left(regexp_replace(v_category,'[^A-Z]','','g'),2)||left(regexp_replace(v_subcategory,'[^A-Z]','','g'),2)||v_initials;
  if length(v_prefix)=0 then raise exception 'Não foi possível gerar o SKU com os dados informados.'; end if;
  -- Serializa as atribuições do mesmo prefixo até o fim da transação.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jd-product-sku:'||v_prefix,0));
  for v_number in 1..99 loop
    v_candidate:=v_prefix||lpad(v_number::text,2,'0');
    if not exists(select 1 from public.products p where upper(trim(p.sku))=v_candidate and p.id is distinct from new.id) then
      new.sku:=v_candidate;
      return new;
    end if;
  end loop;
  raise exception 'Limite de 99 SKUs para o prefixo % atingido.',v_prefix;
end $$;
revoke all on function public.assign_jd_product_sku() from public;
drop trigger if exists products_assign_sku on public.products;
create trigger products_assign_sku before insert or update of sku on public.products
for each row execute function public.assign_jd_product_sku();

-- Os produtos sem SKU e com classificação completa recebem a nova regra.
-- Os registros incompletos permanecem para revisão, sem impedir a migração.
update public.products p set sku=null
where (p.sku is null or trim(p.sku)='') and p.taxonomy_category_id is not null
  and p.taxonomy_subcategory_id is not null and coalesce(trim(p.technical_description),'')<>'';
commit;
