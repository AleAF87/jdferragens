begin;
-- Fila privada. Uma foto compartilhada só pode ser excluída após perder
-- todas as referências; pendências são repetidas em salvamentos posteriores.
create table public.cloudinary_deletion_queue (
  public_id text primary key,
  status text not null default 'pending' check(status in ('pending','processing')),
  lease_until timestamptz,
  attempts integer not null default 0,
  last_error text,
  created_at timestamptz not null default now()
);
alter table public.cloudinary_deletion_queue enable row level security;
revoke all on public.cloudinary_deletion_queue from public,anon,authenticated;

create or replace function public.guard_cloudinary_image_reference() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_public_id text;
begin
  v_public_id:=new.image_public_id;
  if nullif(trim(v_public_id),'') is null then return new; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jd-cloudinary:'||v_public_id,0));
  if exists(select 1 from public.cloudinary_deletion_queue q where q.public_id=v_public_id and q.status='processing') then
    raise exception 'A foto está em processo de exclusão. Atualize a página e tente novamente.';
  end if;
  delete from public.cloudinary_deletion_queue q where q.public_id=v_public_id and q.status='pending';
  return new;
end $$;

create or replace function public.queue_unreferenced_cloudinary_image() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_public_id text;
begin
  v_public_id:=old.image_public_id;
  if nullif(trim(v_public_id),'') is null then return old; end if;
  if tg_op='UPDATE' and new.image_public_id is not distinct from old.image_public_id then return new; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jd-cloudinary:'||v_public_id,0));
  if not exists(select 1 from public.product_gallery_images g where g.image_public_id=v_public_id)
     and not exists(select 1 from public.products p where p.image_public_id=v_public_id) then
    insert into public.cloudinary_deletion_queue(public_id) values(v_public_id) on conflict(public_id) do nothing;
  end if;
  if tg_op='DELETE' then return old; else return new; end if;
end $$;
revoke all on function public.guard_cloudinary_image_reference() from public;
revoke all on function public.queue_unreferenced_cloudinary_image() from public;
create trigger gallery_guard_image before insert or update of image_public_id on public.product_gallery_images for each row execute function public.guard_cloudinary_image_reference();
create trigger products_guard_image before insert or update of image_public_id on public.products for each row execute function public.guard_cloudinary_image_reference();
create trigger gallery_queue_image after delete or update of image_public_id on public.product_gallery_images for each row execute function public.queue_unreferenced_cloudinary_image();
create trigger products_queue_image after update of image_public_id on public.products for each row execute function public.queue_unreferenced_cloudinary_image();

create or replace function public.claim_cloudinary_deletion() returns text
language plpgsql security definer set search_path='' as $$
declare v_id text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Operação restrita ao servidor.'; end if;
  select q.public_id into v_id from public.cloudinary_deletion_queue q
  where q.status='pending' or (q.status='processing' and q.lease_until<now())
  order by q.created_at for update skip locked limit 1;
  if v_id is null then return null; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('jd-cloudinary:'||v_id,0));
  if exists(select 1 from public.product_gallery_images g where g.image_public_id=v_id) or exists(select 1 from public.products p where p.image_public_id=v_id) then
    delete from public.cloudinary_deletion_queue q where q.public_id=v_id;
    return null;
  end if;
  update public.cloudinary_deletion_queue q set status='processing',lease_until=now()+interval '5 minutes',attempts=q.attempts+1 where q.public_id=v_id;
  return v_id;
end $$;
create or replace function public.finish_cloudinary_deletion(p_public_id text,p_success boolean,p_error text default null) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Operação restrita ao servidor.'; end if;
  if p_success then delete from public.cloudinary_deletion_queue q where q.public_id=p_public_id and q.status='processing';
  else update public.cloudinary_deletion_queue q set status='pending',lease_until=null,last_error=left(p_error,500) where q.public_id=p_public_id and q.status='processing'; end if;
end $$;
revoke all on function public.claim_cloudinary_deletion() from public,anon,authenticated;
revoke all on function public.finish_cloudinary_deletion(text,boolean,text) from public,anon,authenticated;
grant execute on function public.claim_cloudinary_deletion() to service_role;
grant execute on function public.finish_cloudinary_deletion(text,boolean,text) to service_role;
commit;
