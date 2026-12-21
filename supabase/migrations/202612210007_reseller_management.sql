begin;
alter table public.access_requests add column if not exists rejection_reason text;

create or replace function public.list_reseller_requests()
returns table(id uuid,full_name text,cpf text,email text,phone text,birth_date date,personal_address jsonb,company_cnpj text,company_name text,company_trade_name text,company_address jsonb,status text,rejection_reason text,created_at timestamptz,reviewed_at timestamptz)
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  return query select r.id,r.full_name,r.cpf,r.email,r.phone,r.birth_date,r.personal_address,r.company_cnpj,r.company_name,r.company_trade_name,r.company_address,r.status,r.rejection_reason,r.created_at,r.reviewed_at
  from public.access_requests r where r.requested_type='revendedor' order by r.created_at desc,r.id;
end $$;
revoke all on function public.list_reseller_requests() from public,anon;
grant execute on function public.list_reseller_requests() to authenticated;

create or replace function public.review_reseller_request(p_request_id uuid,p_decision text,p_reason text default null) returns void
language plpgsql security definer set search_path='' as $$
declare v_request public.access_requests%rowtype; v_profile public.profiles%rowtype;
begin
  if auth.uid() is null or not public.can_manage_product_taxonomy() then raise exception 'Acesso restrito a administradores ativos.'; end if;
  if p_decision is null or p_decision not in ('aprovar','recusar') then raise exception 'Decisão inválida.'; end if;
  if p_decision='recusar' and nullif(trim(p_reason),'') is null then raise exception 'Informe o motivo da recusa.'; end if;
  select * into v_request from public.access_requests r where r.id=p_request_id and r.requested_type='revendedor' for update;
  if not found or v_request.status<>'pendente' then raise exception 'Solicitação não encontrada ou já analisada.'; end if;
  if v_request.auth_user_id is null or not exists(select 1 from auth.users u where u.id=v_request.auth_user_id) then raise exception 'Conta de autenticação não encontrada.'; end if;
  if v_request.auth_user_id=auth.uid() then raise exception 'Não é permitido analisar a própria solicitação.'; end if;
  if p_decision='aprovar' then
    select * into v_profile from public.profiles p where p.id=v_request.auth_user_id for update;
    if found then
      if v_profile.access_level is distinct from 30 or v_profile.role::text<>'customer' then raise exception 'A conta já possui outro perfil. Revise o cadastro antes da aprovação.'; end if;
      update public.profiles set full_name=v_request.full_name,active=true,updated_at=now() where id=v_request.auth_user_id;
    else
      insert into public.profiles(id,full_name,role,access_level,active) values(v_request.auth_user_id,v_request.full_name,'customer'::public.user_role,30,true);
    end if;
  end if;
  update public.access_requests set status=case when p_decision='aprovar' then 'aprovada' else 'recusada' end,rejection_reason=case when p_decision='recusar' then trim(p_reason) else null end,reviewed_at=now(),reviewed_by=auth.uid() where id=v_request.id;
end $$;
revoke all on function public.review_reseller_request(uuid,text,text) from public,anon;
grant execute on function public.review_reseller_request(uuid,text,text) to authenticated;
commit;
