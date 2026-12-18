-- Prévia somente leitura: a ordem segue o código numérico atual, depois os
-- demais códigos, usando data e UUID para desempate. Nenhum dado é alterado.
select id, internal_code as codigo_atual, name,
       (9999 + row_number() over (
         order by case when internal_code ~ '^[0-9]{1,15}$' then internal_code::numeric end nulls last,
                  internal_code nulls last, created_at, id
       ))::text as codigo_proposto
from public.products
order by (9999 + row_number() over (
  order by case when internal_code ~ '^[0-9]{1,15}$' then internal_code::numeric end nulls last,
           internal_code nulls last, created_at, id
));

-- Referências externas que apontam para products.internal_code.
select con.conrelid::regclass as tabela_referente, con.conname,
       pg_get_constraintdef(con.oid) as definicao
from pg_constraint con
join pg_attribute a on a.attrelid=con.confrelid and a.attnum=any(con.confkey)
where con.contype='f' and con.confrelid='public.products'::regclass
  and a.attname='internal_code';
