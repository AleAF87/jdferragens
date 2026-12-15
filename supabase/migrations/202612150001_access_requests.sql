-- Solicitações de acesso: dados pessoais protegidos por RLS.
-- Execute uma única vez no SQL Editor após revisar o ambiente.
begin;
create table if not exists public.access_requests (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid unique references auth.users(id) on delete restrict,
  cpf text not null unique check (cpf ~ '^[0-9]{11}$'),
  full_name text not null,
  birth_date date not null,
  email text not null,
  phone text not null,
  requested_type text not null check (requested_type in ('cliente','revendedor','administrativo')),
  personal_address jsonb not null,
  company_cnpj text check (company_cnpj is null or company_cnpj ~ '^[0-9]{14}$'),
  company_name text,
  company_trade_name text,
  company_address jsonb,
  status text not null default 'pendente' check (status in ('pendente','aprovada','recusada')),
  privacy_policy_version text not null,
  privacy_accepted_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  check (requested_type <> 'revendedor' or company_cnpj is not null),
  check (company_cnpj is null or (company_name is not null and company_address is not null))
);
alter table public.access_requests enable row level security;
-- Sem políticas públicas: o acesso somente será liberado após implementação
-- e revisão da função de servidor e das políticas de aprovação.
revoke all on public.access_requests from anon, authenticated;
commit;
