-- Consulta somente a estrutura e as restrições da tabela de produtos.
-- Não inclui registros de produtos nem altera dados.
select 'coluna' as tipo, column_name as nome,
       data_type || coalesce(' (' || udt_name || ')', '') as detalhes,
       is_nullable as permite_nulo, column_default as valor_padrao
from information_schema.columns
where table_schema = 'public' and table_name = 'products'
union all
select 'restricao', con.conname, pg_get_constraintdef(con.oid), null, null
from pg_constraint con
join pg_class t on t.oid = con.conrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public' and t.relname = 'products'
union all
select 'indice', indexname, indexdef, null, null
from pg_indexes where schemaname = 'public' and tablename = 'products'
order by tipo, nome;
