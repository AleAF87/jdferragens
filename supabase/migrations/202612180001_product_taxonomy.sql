create table public.product_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  active boolean not null default true
);
create unique index product_categories_name_unique on public.product_categories (lower(trim(name)));
create table public.product_subcategories (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.product_categories(id) on delete restrict,
  name text not null check (length(trim(name)) between 1 and 120),
  active boolean not null default true
);
create unique index product_subcategories_name_unique on public.product_subcategories (category_id, lower(trim(name)));
alter table public.product_categories enable row level security;
alter table public.product_subcategories enable row level security;
create function public.can_manage_product_taxonomy() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and active = true and access_level <= 10);
$$;
revoke all on function public.can_manage_product_taxonomy() from public;
grant execute on function public.can_manage_product_taxonomy() to authenticated;
grant select, insert, update on public.product_categories, public.product_subcategories to authenticated;
create policy categories_read on public.product_categories for select to authenticated using (true);
create policy subcategories_read on public.product_subcategories for select to authenticated using (true);
create policy categories_insert on public.product_categories for insert to authenticated with check (public.can_manage_product_taxonomy());
create policy categories_update on public.product_categories for update to authenticated using (public.can_manage_product_taxonomy()) with check (public.can_manage_product_taxonomy());
create policy subcategories_insert on public.product_subcategories for insert to authenticated with check (public.can_manage_product_taxonomy());
create policy subcategories_update on public.product_subcategories for update to authenticated using (public.can_manage_product_taxonomy()) with check (public.can_manage_product_taxonomy());
