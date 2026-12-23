-- Carga única de testes: altera TODOS os produtos existentes, inclusive arquivados.
-- O backup contém os valores anteriores e os valores de teste efetivamente aplicados.
-- Se a tabela de backup já existir, a transação falha e nenhuma alteração é feita.
begin;

lock table public.products in share row exclusive mode;

do $$ begin
  if not exists (select 1 from public.products) then
    raise exception 'Nenhum produto encontrado; carga não realizada.';
  end if;
end $$;

create table public.jd_test_data_backup_20261223 (
  product_id uuid primary key,
  previous_stock numeric,
  previous_sale_price_cents integer,
  test_stock numeric not null,
  test_sale_price_cents integer not null,
  recorded_at timestamptz not null default now()
);
alter table public.jd_test_data_backup_20261223 enable row level security;
revoke all on public.jd_test_data_backup_20261223 from public, anon, authenticated;

insert into public.jd_test_data_backup_20261223
  (product_id, previous_stock, previous_sale_price_cents, test_stock, test_sale_price_cents)
select p.id, p.stock_quantity, p.sale_price_cents,
       floor(random() * 21)::integer,
       989 + floor(random() * 14012)::integer
from public.products p;

update public.products p
set stock_quantity = b.test_stock,
    sale_price_cents = b.test_sale_price_cents,
    updated_at = now()
from public.jd_test_data_backup_20261223 b
where p.id = b.product_id;

select count(*) as produtos_atualizados,
       min(test_stock) as menor_estoque, max(test_stock) as maior_estoque,
       min(test_sale_price_cents)::numeric / 100 as menor_preco_reais,
       max(test_sale_price_cents)::numeric / 100 as maior_preco_reais
from public.jd_test_data_backup_20261223;

commit;
