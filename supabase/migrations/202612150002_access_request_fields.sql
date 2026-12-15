begin;
alter table public.access_requests
  add column if not exists birth_date date,
  add column if not exists email text,
  add column if not exists phone text,
  add column if not exists requested_type text,
  add column if not exists personal_address jsonb,
  add column if not exists company_cnpj text,
  add column if not exists company_name text,
  add column if not exists company_trade_name text,
  add column if not exists company_address jsonb,
  add column if not exists status text not null default 'pendente',
  add column if not exists privacy_policy_version text,
  add column if not exists privacy_accepted_at timestamptz not null default now(),
  add column if not exists reviewed_at timestamptz,
  add column if not exists reviewed_by uuid references auth.users(id);
alter table public.access_requests enable row level security;
revoke all on public.access_requests from anon, authenticated;
commit;
