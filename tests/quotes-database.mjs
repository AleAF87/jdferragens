import {PGlite} from '@electric-sql/pglite';
import {readFile} from 'node:fs/promises';
const db=new PGlite();
const root=new URL('../supabase/migrations/',import.meta.url);
await db.exec(`create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql stable as $$select 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid$$;create function public.can_manage_product_taxonomy() returns boolean language sql stable as $$select true$$;insert into auth.users values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');create table public.profiles(id uuid primary key,full_name text);insert into public.profiles values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Operador Teste');create table public.products(id uuid primary key default gen_random_uuid(),internal_code text,sku text,barcode text,name text,unit text,sale_price_cents integer,stock_quantity numeric,image_url text,cost_cents integer,minimum_margin_percent numeric,active boolean,updated_at timestamptz);`);
await db.exec(await readFile(new URL('202612210008_pdv.sql',root),'utf8'));
await db.exec(await readFile(new URL('202612230002_quotes.sql',root),'utf8'));
await db.exec(await readFile(new URL('202612230003_quote_search.sql',root),'utf8'));
const run=async(sql,params=[])=>db.query(sql,params);
const product=(await run("insert into products(internal_code,name,unit,sale_price_cents,stock_quantity,cost_cents,minimum_margin_percent,active) values('10001','Produto','Unidade',1000,10,0,0,true) returning id")).rows[0].id;
await run("update products set sku='SKU-01',barcode='7890000000010',image_url='https://example.com/foto.png' where id=$1",[product]);
const searchProduct=(await run('select * from jd_quote_products_v2()')).rows[0];
if(searchProduct.sku!=='SKU-01'||searchProduct.barcode!=='7890000000010'||!searchProduct.image_url)throw Error('Dados para busca de produtos ausentes');
const customer=(await run("select jd_quote_customer_create('Cliente CNPJ',null,'12345678000190','16999999999') id")).rows[0].id;
if(!(await run('select * from jd_quote_customers()')).rows.some(c=>c.id===customer&&c.cnpj==='12345678000190'))throw Error('Cliente com CNPJ não retornado');
const items=JSON.stringify([{product_id:product,quantity:7,price_cents:1000}]);
const quote=(await run("select jd_quote_save(null,'Cliente Teste',$1::jsonb,500,true) id",[items])).rows[0].id;
const linked=(await run("select jd_quote_save_v2(null,$1,$2::jsonb,0,false) id",[customer,JSON.stringify([{product_id:product,quantity:1,price_cents:1000}])])).rows[0].id;
if((await run('select customer_id from jd_quotes where id=$1',[linked])).rows[0].customer_id!==customer)throw Error('Cliente não vinculado ao orçamento');
const available=(await run('select available from jd_quote_products()')).rows[0].available;if(Number(available)!==3)throw Error('Reserva não foi descontada da disponibilidade');
try{await run('update products set stock_quantity=2 where id=$1',[product]);throw Error('Redução abaixo da reserva não foi bloqueada')}catch(e){if(!String(e.message).includes('Saldo insuficiente'))throw e}
try{await run("select jd_pdv_checkout(gen_random_uuid(),null,'pix',null,$1::jsonb)",[JSON.stringify([{product_id:product,quantity:4,unit_price_cents:1000}])]);throw Error('Venda acima da disponibilidade não foi bloqueada')}catch(e){if(!String(e.message).includes('Saldo insuficiente'))throw e}
const token=(await run('select public_token from jd_quotes where id=$1',[quote])).rows[0].public_token;
await run("select jd_quote_respond($1,'aprovar','entrega','')",[token]);
try{await run("select jd_quote_respond($1,'aprovar','entrega','')",[token]);throw Error('Resposta duplicada aceita')}catch(e){if(!String(e.message).includes('já respondido'))throw e}
await run("select jd_quote_separation($1,'assumir')",[quote]);
if((await run('select separation_user_name from jd_quotes where id=$1',[quote])).rows[0].separation_user_name!=='Operador Teste')throw Error('Responsável não registrado');
try{await run("select jd_quote_separation($1,'assumir')",[quote]);throw Error('Pedido assumido duas vezes')}catch(e){if(!String(e.message).includes('já assumido'))throw e}
await run("select jd_quote_separation($1,'pronto')",[quote]);
await run('select jd_quote_cancel_reservation($1)',[quote]);
if(Number((await run('select available from jd_quote_products()')).rows[0].available)!==10)throw Error('Cancelamento não liberou estoque');
await run('select jd_quote_reserve($1)',[quote]);
if(Number((await run('select available from jd_quote_products()')).rows[0].available)!==3)throw Error('Não foi possível refazer a reserva');
await run('select jd_quote_cancel_reservation($1)',[quote]);
const quote2=(await run("select jd_quote_save(null,'Cliente Dois',$1::jsonb,0,false) id",[JSON.stringify([{product_id:product,quantity:11,price_cents:1000}])])).rows[0].id;
const token2=(await run('select public_token from jd_quotes where id=$1',[quote2])).rows[0].public_token;
try{await run("select jd_quote_respond($1,'aprovar','retirada','')",[token2]);throw Error('Aprovação sem estoque aceita')}catch(e){if(!String(e.message).includes('Estoque disponível insuficiente'))throw e}
if((await run('select status from jd_quotes where id=$1',[quote2])).rows[0].status!=='pendente')throw Error('Aprovação alterou status sem estoque');
try{await run("select jd_quote_respond($1,'recusar','retirada','')",[token2]);throw Error('Recusa sem motivo aceita')}catch(e){if(!String(e.message).includes('motivo'))throw e}
await run('select jd_quote_save($1,$2,$3::jsonb,0,false)',[quote2,'Cliente Dois',JSON.stringify([{product_id:product,quantity:2,price_cents:1000}])]);
if((await run('select jd_quote_public($1) value',[token2])).rows[0].value!==null)throw Error('Link antigo continuou válido após edição');
const token3=(await run('select public_token from jd_quotes where id=$1',[quote2])).rows[0].public_token;
await run("select jd_quote_respond($1,'recusar','retirada','Não preciso mais')",[token3]);
if((await run('select status from jd_quotes where id=$1',[quote2])).rows[0].status!=='recusado')throw Error('Recusa não registrada');
const perms=(await run("select has_table_privilege('anon','public.jd_quotes','select') as quote_access,has_function_privilege('anon','public.jd_quote_save(uuid,text,jsonb,integer,boolean)','execute') as edit_access,has_function_privilege('anon','public.jd_quote_public(uuid)','execute') as public_access")).rows[0];
if(perms.quote_access||perms.edit_access||!perms.public_access)throw Error('Permissões públicas inválidas');
await run("select jd_quote_progress($1,'pagamento')",[quote]);
await run("select jd_quote_progress($1,'entrega')",[quote]);
await run("select jd_quote_progress($1,'recebimento')",[quote]);
console.log('OK: reserva, saldo, PDV, aprovação, escassez, recusa e separação');
await db.close();
