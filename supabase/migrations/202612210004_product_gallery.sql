begin;
create table public.product_gallery_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  image_url text not null,
  image_public_id text not null,
  sort_order integer not null check (sort_order >= 0),
  is_primary boolean not null default false,
  unique(product_id,sort_order)
);
create unique index product_gallery_one_primary on public.product_gallery_images(product_id) where is_primary;
alter table public.product_gallery_images enable row level security;
revoke all on public.product_gallery_images from public,anon,authenticated;
do $$
begin
  if exists(select 1 from public.products p where nullif(trim(p.image_url),'') is not null and nullif(trim(p.image_public_id),'') is null) then
    raise exception 'Existem produtos com URL de foto sem identificador Cloudinary. Revise-os antes de migrar a galeria.';
  end if;
end $$;
insert into public.product_gallery_images(product_id,image_url,image_public_id,sort_order,is_primary)
select p.id,p.image_url,p.image_public_id,0,true from public.products p
where p.image_url is not null and p.image_public_id is not null;

create or replace function public.get_product_gallery(p_id uuid) returns table(id uuid,image_url text,sort_order integer,is_primary boolean)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select g.id,g.image_url,g.sort_order,g.is_primary from public.product_gallery_images g where g.product_id=p_id order by g.sort_order;
end $$;
revoke all on function public.get_product_gallery(uuid) from public,anon;
grant execute on function public.get_product_gallery(uuid) to authenticated;

-- Recebe referências verificadas pelo servidor; grava produto e galeria na mesma transação.
create or replace function public.save_product_gallery_from_server(p_mode text,p_id uuid,p_data jsonb,p_images jsonb) returns table(id uuid,internal_code text)
language plpgsql security definer set search_path='' as $$
declare v_item jsonb; v_gallery jsonb:='[]'::jsonb; v_source public.product_gallery_images%rowtype; v_primary_count integer:=0; v_order integer:=0; v_url text; v_public_id text; v_primary_url text; v_primary_id text; v_product_id uuid; v_code text;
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
  select result.id,result.internal_code into v_product_id,v_code from public.save_jd_product_from_server(p_mode,p_id,p_data,case when v_primary_count=1 then 'replace' else 'remove' end,v_primary_url,v_primary_id) result;
  if p_mode='edit' then delete from public.product_gallery_images g where g.product_id=v_product_id; end if;
  for v_item in select value from jsonb_array_elements(v_gallery) loop
    insert into public.product_gallery_images(product_id,image_url,image_public_id,sort_order,is_primary) values(v_product_id,v_item->>'url',v_item->>'public_id',v_order,(v_item->>'primary')::boolean);
    v_order:=v_order+1;
  end loop;
  return query select v_product_id,v_code;
end $$;
revoke all on function public.save_product_gallery_from_server(text,uuid,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.save_product_gallery_from_server(text,uuid,jsonb,jsonb) to service_role;
commit;
