-- =========================================================
-- Dompetku — skema Supabase (Postgres)
-- Jalankan sekali di: Supabase Dashboard → SQL Editor → New query → Run
-- =========================================================

create table if not exists public.transactions (
  id           uuid primary key,
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  type         text not null check (type in ('expense', 'income')),
  amount       bigint not null check (amount > 0 and amount <= 1000000000000),
  category     text not null check (char_length(category) <= 40),
  note         text not null default '' check (char_length(note) <= 200),
  occurred_at  timestamptz not null,
  updated_at   timestamptz not null,           -- jam perangkat (untuk resolusi konflik)
  deleted      boolean not null default false, -- soft delete agar terhapus juga di HP lain
  synced_at    timestamptz not null default now() -- jam server (untuk tarik perubahan)
);

create index if not exists transactions_user_synced_idx
  on public.transactions (user_id, synced_at);
create index if not exists transactions_user_occurred_idx
  on public.transactions (user_id, occurred_at);

-- synced_at selalu diisi server pada setiap insert/update
create or replace function public.touch_synced_at()
returns trigger language plpgsql as $$
begin
  new.synced_at := now();
  return new;
end $$;

drop trigger if exists trg_touch_synced_at on public.transactions;
create trigger trg_touch_synced_at
  before insert or update on public.transactions
  for each row execute function public.touch_synced_at();

-- Row Level Security: setiap user hanya bisa melihat/mengubah datanya sendiri
alter table public.transactions enable row level security;
alter table public.transactions force row level security;
-- Akses anonim (tanpa login) ditutup total
revoke all on public.transactions from anon;
grant select, insert, update, delete on public.transactions to authenticated;

drop policy if exists "own rows" on public.transactions;
create policy "own rows" on public.transactions
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- =========================================================
-- Rekening (v2) — aman dijalankan ulang di atas skema lama
-- =========================================================
create table if not exists public.accounts (
  id          uuid primary key,
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 24),
  emoji       text not null default '' check (char_length(emoji) <= 8),
  opening     bigint not null default 0 check (opening between -1000000000000 and 1000000000000),
  sort        integer not null default 0,
  updated_at  timestamptz not null,
  deleted     boolean not null default false,
  synced_at   timestamptz not null default now()
);
create index if not exists accounts_user_synced_idx on public.accounts (user_id, synced_at);

drop trigger if exists trg_touch_synced_at on public.accounts;
create trigger trg_touch_synced_at
  before insert or update on public.accounts
  for each row execute function public.touch_synced_at();

alter table public.accounts enable row level security;
alter table public.accounts force row level security;
revoke all on public.accounts from anon;
grant select, insert, update, delete on public.accounts to authenticated;

drop policy if exists "own rows" on public.accounts;
create policy "own rows" on public.accounts
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Biaya admin & bunga bulanan per rekening (dicatat otomatis oleh aplikasi)
alter table public.accounts add column if not exists auto jsonb not null default '{}'::jsonb;
alter table public.accounts drop constraint if exists accounts_auto_check;
alter table public.accounts add constraint accounts_auto_check
  check (jsonb_typeof(auto) = 'object' and pg_column_size(auto) <= 512);

-- Transaksi boleh terikat ke rekening (null = tanpa rekening)
alter table public.transactions add column if not exists account_id uuid;

-- View bantu untuk analisis di dashboard Supabase / tools BI
-- set search_path agar fungsi trigger tidak bisa dibajak lewat schema lain
alter function public.touch_synced_at() set search_path = '';

create or replace view public.monthly_summary
with (security_invoker = true) as
select
  user_id,
  date_trunc('month', occurred_at at time zone 'Asia/Jakarta') as month,
  sum(amount) filter (where type = 'income')  as income,
  sum(amount) filter (where type = 'expense') as expense,
  count(*) as tx_count
from public.transactions
where not deleted
group by 1, 2
order by 2 desc;

revoke all on public.monthly_summary from anon;
