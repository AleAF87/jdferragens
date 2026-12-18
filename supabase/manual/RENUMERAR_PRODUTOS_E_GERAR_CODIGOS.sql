-- Executar uma única vez, depois de conferir a prévia de renumeração.
-- Atualiza somente products.internal_code; não altera sku nem barcode.
-- A atribuição é sequencial a partir de 10000 e pode ultrapassar cinco dígitos.
begin;
lock table public.products in access exclusive mode;

do $$
begin
  if to_regclass('public.product_code_migration_backup') is not null then
    raise exception 'Renumeração já executada ou tabela de backup existente. Nenhuma alteração foi aplicada.';
  end if;
  if exists (
    select 1 from pg_constraint con
    join pg_attribute a on a.attrelid=con.confrelid and a.attnum=any(con.confkey)
    where con.contype='f' and con.confrelid='public.products'::regclass
      and a.attname='internal_code'
  ) then
    raise exception 'Há referências por chave estrangeira ao código. Revise-as antes de renumerar.';
  end if;
end $$;

-- Registro permanente para auditoria e conferência; acesso somente administrativo.
create table public.product_code_migration_backup (
  product_id uuid primary key,
  previous_code text,
  assigned_code text not null unique,
  migrated_at timestamptz not null default now()
);
alter table public.product_code_migration_backup enable row level security;
revoke all on public.product_code_migration_backup from public, anon, authenticated;
insert into public.product_code_migration_backup (product_id,previous_code,assigned_code)
select id,internal_code,(9999 + row_number() over (
  order by case when internal_code ~ '^[0-9]{1,15}$' then internal_code::numeric end nulls last,
           internal_code nulls last, created_at, id
))::text from public.products;

-- Libera temporariamente os valores para evitar conflitos no índice único.
update public.products set internal_code=null;
update public.products p set internal_code=b.assigned_code
from public.product_code_migration_backup b where p.id=b.product_id;

-- A linha do contador é bloqueada e incrementada na transação do INSERT;
-- rollback desfaz a atribuição e evita que dois cadastros recebam o mesmo código.
create table public.product_code_counter (
  singleton boolean primary key default true check (singleton),
  last_value bigint not null check (last_value>=9999)
);
insert into public.product_code_counter(singleton,last_value)
select true,coalesce(max(assigned_code::bigint),9999) from public.product_code_migration_backup;
alter table public.product_code_counter enable row level security;
revoke all on public.product_code_counter from public, anon, authenticated;

create function public.assign_product_internal_code() returns trigger
language plpgsql security definer set search_path = '' as $$
declare next_value bigint;
begin
  if tg_op='UPDATE' then
    if new.internal_code is distinct from old.internal_code then
      raise exception 'O código interno é gerado automaticamente e não pode ser alterado.';
    end if;
    return new;
  end if;
  if new.internal_code is not null and btrim(new.internal_code) <> '' then
    raise exception 'O código interno é gerado automaticamente no cadastro.';
  end if;
  update public.product_code_counter set last_value=last_value+1
  where singleton=true returning last_value into strict next_value;
  new.internal_code=next_value::text;
  return new;
end $$;
revoke all on function public.assign_product_internal_code() from public;
create trigger products_assign_internal_code before insert or update of internal_code
on public.products for each row execute function public.assign_product_internal_code();
alter table public.products alter column internal_code set not null;
commit;

-- Consulta de conferência dos códigos antigos e novos.
select product_id,previous_code,assigned_code,migrated_at
from public.product_code_migration_backup order by assigned_code::bigint;
