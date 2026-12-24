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

-- synced_at selalu diisi server pada setiap insert/update. Kiriman yang lebih
-- lama dari isi server (mis. HP yang lama offline) tidak menimpa yang baru.
create or replace function public.touch_synced_at()
returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and new.updated_at < old.updated_at then
    return null;
  end if;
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

-- Riwayat pindah saldo antar rekening sendiri
create table if not exists public.transfers (
  id           uuid primary key,
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  from_id      uuid not null,
  to_id        uuid not null,
  amount       bigint not null check (amount > 0 and amount <= 1000000000000),
  note         text not null default '' check (char_length(note) <= 200),
  occurred_at  timestamptz not null,
  updated_at   timestamptz not null,
  deleted      boolean not null default false, -- dibatalkan
  synced_at    timestamptz not null default now(),
  check (from_id <> to_id)
);
create index if not exists transfers_user_synced_idx on public.transfers (user_id, synced_at);

drop trigger if exists trg_touch_synced_at on public.transfers;
create trigger trg_touch_synced_at
  before insert or update on public.transfers
  for each row execute function public.touch_synced_at();

alter table public.transfers enable row level security;
alter table public.transfers force row level security;
revoke all on public.transfers from anon;
grant select, insert, update, delete on public.transfers to authenticated;

drop policy if exists "own rows" on public.transfers;
create policy "own rows" on public.transfers
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Utang & piutang (tanpa batas jumlah catatan)
create table if not exists public.debts (
  id           uuid primary key,
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  person       text not null check (char_length(person) between 1 and 40),
  kind         text not null check (kind in ('utang', 'piutang')),
  amount       bigint not null check (amount > 0 and amount <= 1000000000000),
  manual_paid  bigint not null default 0 check (manual_paid >= 0),
  pay_count    integer not null default 0 check (pay_count >= 0),
  note         text not null default '' check (char_length(note) <= 200),
  date         date not null,
  updated_at   timestamptz not null,
  deleted      boolean not null default false,
  synced_at    timestamptz not null default now()
);
create index if not exists debts_user_synced_idx on public.debts (user_id, synced_at);

drop trigger if exists trg_touch_synced_at on public.debts;
create trigger trg_touch_synced_at
  before insert or update on public.debts
  for each row execute function public.touch_synced_at();

alter table public.debts enable row level security;
alter table public.debts force row level security;
revoke all on public.debts from anon;
grant select, insert, update, delete on public.debts to authenticated;

drop policy if exists "own rows" on public.debts;
create policy "own rows" on public.debts
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Tabel fleksibel: target, cicilan, kategori buatan sendiri, kata yang diingat.
-- Isinya JSON, jadi jenis data baru di aplikasi tidak perlu mengubah server.
create table if not exists public.user_items (
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  id           text not null check (char_length(id) between 3 and 200), -- 'jenis:kunci'
  kind         text not null check (kind ~ '^[a-z_]{1,24}$'),
  data         jsonb not null default '{}'::jsonb
    check (jsonb_typeof(data) = 'object' and pg_column_size(data) <= 16384),
  sort         bigint not null default 0,
  updated_at   timestamptz not null,
  deleted      boolean not null default false,
  synced_at    timestamptz not null default now(),
  primary key (user_id, id)
);
create index if not exists user_items_synced_idx on public.user_items (user_id, synced_at);

drop trigger if exists trg_touch_synced_at on public.user_items;
create trigger trg_touch_synced_at
  before insert or update on public.user_items
  for each row execute function public.touch_synced_at();

alter table public.user_items enable row level security;
alter table public.user_items force row level security;
revoke all on public.user_items from anon;
grant select, insert, update, delete on public.user_items to authenticated;

drop policy if exists "own rows" on public.user_items;
create policy "own rows" on public.user_items
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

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

-- =====================================================================
-- Teman & tabungan bersama
-- Data teman hanya bisa dibaca lewat fungsi di bawah (bukan langsung dari
-- tabel), jadi email, transaksi, dan nominal pribadi tidak pernah terlihat.
-- =====================================================================

create table if not exists public.friend_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  code text not null unique check (code ~ '^[0-9A-F]{8}$'),
  share_stats boolean not null default true,
  stats jsonb not null default '{}'::jsonb
    check (jsonb_typeof(stats) = 'object' and pg_column_size(stats) <= 1024),
  updated_at timestamptz not null default now()
);
alter table public.friend_profiles enable row level security;
alter table public.friend_profiles force row level security;
revoke all on public.friend_profiles from anon, authenticated;
grant select on public.friend_profiles to authenticated;
grant update (name, share_stats, stats, updated_at) on public.friend_profiles to authenticated;
drop policy if exists "own profile read" on public.friend_profiles;
create policy "own profile read" on public.friend_profiles
  for select to authenticated using (user_id = auth.uid());
drop policy if exists "own profile update" on public.friend_profiles;
create policy "own profile update" on public.friend_profiles
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create table if not exists public.friend_links (
  id uuid primary key default gen_random_uuid(),
  requester uuid not null references auth.users (id) on delete cascade,
  addressee uuid not null references auth.users (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  check (requester <> addressee)
);
create unique index if not exists friend_links_pair
  on public.friend_links (least(requester, addressee), greatest(requester, addressee));
alter table public.friend_links enable row level security;
alter table public.friend_links force row level security;
revoke all on public.friend_links from anon, authenticated;
grant select, delete on public.friend_links to authenticated;
drop policy if exists "own links" on public.friend_links;
create policy "own links" on public.friend_links
  for select to authenticated using (auth.uid() in (requester, addressee));
drop policy if exists "remove own links" on public.friend_links;
create policy "remove own links" on public.friend_links -- diperketat di akhir berkas
  for delete to authenticated using (auth.uid() in (requester, addressee));

create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.friend_links l
    where l.status = 'accepted'
      and least(l.requester, l.addressee) = least(a, b)
      and greatest(l.requester, l.addressee) = greatest(a, b)
  );
$$;
revoke all on function public.are_friends(uuid, uuid) from public, anon;

-- Buat/perbarui profil teman sendiri; kode dibuat server, tidak bisa diubah.
create or replace function public.ensure_friend_profile(p_name text)
returns public.friend_profiles language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  r public.friend_profiles;
  n text := left(btrim(coalesce(p_name, '')), 40);
begin
  if me is null then raise exception 'not authenticated'; end if;
  if n = '' then n := 'Teman'; end if;
  select * into r from public.friend_profiles where user_id = me;
  if found then
    update public.friend_profiles set name = n, updated_at = now()
      where user_id = me returning * into r;
    return r;
  end if;
  loop
    begin
      insert into public.friend_profiles (user_id, name, code)
      values (me, n, upper(left(replace(gen_random_uuid()::text, '-', ''), 8)))
      returning * into r;
      return r;
    exception when unique_violation then
      -- Profil baru saja dibuat permintaan lain: pakai itu.
      select * into r from public.friend_profiles where user_id = me;
      if found then return r; end if;
      -- selain itu kodenya bentrok: coba lagi
    end;
  end loop;
end;
$$;
revoke all on function public.ensure_friend_profile(text) from public, anon;
grant execute on function public.ensure_friend_profile(text) to authenticated;

-- Tambah teman lewat kode. Bila orang itu sudah lebih dulu mengundang,
-- langsung berteman.
create or replace function public.request_friend(p_code text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  other uuid;
  l public.friend_links;
begin
  if me is null then raise exception 'not authenticated'; end if;
  if not exists (select 1 from public.friend_profiles where user_id = me) then
    return 'no_profile';
  end if;
  select user_id into other from public.friend_profiles
    where code = upper(btrim(coalesce(p_code, '')));
  if other is null then return 'not_found'; end if;
  if other = me then return 'self'; end if;
  select * into l from public.friend_links
    where least(requester, addressee) = least(me, other)
      and greatest(requester, addressee) = greatest(me, other);
  if found then
    if l.status = 'accepted' then return 'already'; end if;
    if l.addressee = me then
      update public.friend_links set status = 'accepted' where id = l.id;
      return 'accepted';
    end if;
    return 'pending';
  end if;
  if (select count(*) from public.friend_links
        where requester = me and status = 'pending') >= 20 then
    return 'limit';
  end if;
  if (select count(*) from public.friend_links
        where auth.uid() in (requester, addressee)) >= 100 then
    return 'limit';
  end if;
  insert into public.friend_links (requester, addressee) values (me, other);
  return 'sent';
end;
$$;
revoke all on function public.request_friend(text) from public, anon;
grant execute on function public.request_friend(text) to authenticated;

create or replace function public.respond_friend(p_link uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_accept then
    update public.friend_links set status = 'accepted'
      where id = p_link and addressee = auth.uid() and status = 'pending';
  else
    delete from public.friend_links
      where id = p_link and addressee = auth.uid() and status = 'pending';
  end if;
end;
$$;
revoke all on function public.respond_friend(uuid, boolean) from public, anon;
grant execute on function public.respond_friend(uuid, boolean) to authenticated;

-- Daftar teman & permintaan. Statistik (tanpa nominal) hanya untuk teman
-- yang sudah diterima dan mengizinkan berbagi.
create or replace function public.friends_overview()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'link', l.id,
    'user', p.user_id,
    'name', p.name,
    'status', l.status,
    'incoming', l.addressee = auth.uid(),
    'stats', case when l.status = 'accepted' and p.share_stats
                  then p.stats else null end
  ) order by l.status, p.name), '[]'::jsonb)
  from public.friend_links l
  join public.friend_profiles p
    on p.user_id = case when l.requester = auth.uid() then l.addressee else l.requester end
  where auth.uid() in (l.requester, l.addressee);
$$;
revoke all on function public.friends_overview() from public, anon;
grant execute on function public.friends_overview() to authenticated;

-- ---------- Tabungan bersama ----------
create table if not exists public.shared_goals (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  icon text not null default 'target' check (char_length(icon) <= 20),
  target bigint not null check (target > 0 and target <= 1000000000000),
  deadline date,
  created_at timestamptz not null default now()
);
create table if not exists public.shared_goal_members (
  goal_id uuid not null references public.shared_goals (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  primary key (goal_id, user_id)
);
create table if not exists public.shared_goal_deposits (
  id uuid primary key default gen_random_uuid(),
  goal_id uuid not null references public.shared_goals (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  amount bigint not null check (amount <> 0 and abs(amount) <= 1000000000000),
  note text not null default '' check (char_length(note) <= 60),
  created_at timestamptz not null default now()
);
alter table public.shared_goals add column if not exists bank text not null default ''
  check (char_length(bank) <= 40);
alter table public.shared_goals add column if not exists holder uuid
  references auth.users (id) on delete set null;
-- Uang disimpan di mana: 'own' = bank masing-masing anggota (tiap anggota
-- memilih banknya), 'joint' = satu rekening bersama (bank & holder di atas).
alter table public.shared_goals add column if not exists bank_mode text not null default 'joint'
  check (bank_mode in ('own', 'joint'));
-- false = rekening bersama masih rencana, belum dibuka
alter table public.shared_goals add column if not exists bank_open boolean not null default true;
alter table public.shared_goal_members add column if not exists bank text not null default ''
  check (char_length(bank) <= 40);
create index if not exists shared_goal_deposits_goal on public.shared_goal_deposits (goal_id);

create or replace function public.is_goal_member(g uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.shared_goal_members m
                 where m.goal_id = g and m.user_id = auth.uid());
$$;
revoke all on function public.is_goal_member(uuid) from public, anon;
grant execute on function public.is_goal_member(uuid) to authenticated;

alter table public.shared_goals enable row level security;
alter table public.shared_goals force row level security;
alter table public.shared_goal_members enable row level security;
alter table public.shared_goal_members force row level security;
alter table public.shared_goal_deposits enable row level security;
alter table public.shared_goal_deposits force row level security;
revoke all on public.shared_goals, public.shared_goal_members, public.shared_goal_deposits
  from anon, authenticated;
grant select, delete on public.shared_goals to authenticated;
grant update (name, icon, target, deadline) on public.shared_goals to authenticated;
grant select, delete on public.shared_goal_members to authenticated;
grant select, insert, delete on public.shared_goal_deposits to authenticated;

drop policy if exists "members read" on public.shared_goals;
create policy "members read" on public.shared_goals
  for select to authenticated using (public.is_goal_member(id));
drop policy if exists "owner edits" on public.shared_goals;
create policy "owner edits" on public.shared_goals
  for update to authenticated using (owner = auth.uid()) with check (owner = auth.uid());
drop policy if exists "owner deletes" on public.shared_goals;
create policy "owner deletes" on public.shared_goals
  for delete to authenticated using (owner = auth.uid());

drop policy if exists "members read" on public.shared_goal_members;
create policy "members read" on public.shared_goal_members
  for select to authenticated using (public.is_goal_member(goal_id));
drop policy if exists "leave or remove" on public.shared_goal_members;
create policy "leave or remove" on public.shared_goal_members
  for delete to authenticated using (
    user_id = auth.uid()
    or exists (select 1 from public.shared_goals g
               where g.id = goal_id and g.owner = auth.uid())
  );

drop policy if exists "members read" on public.shared_goal_deposits;
create policy "members read" on public.shared_goal_deposits
  for select to authenticated using (public.is_goal_member(goal_id));
drop policy if exists "member deposits" on public.shared_goal_deposits;
create policy "member deposits" on public.shared_goal_deposits
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_goal_member(goal_id));
drop policy if exists "remove own deposit" on public.shared_goal_deposits;
create policy "remove own deposit" on public.shared_goal_deposits
  for delete to authenticated using (user_id = auth.uid());

-- Buat tabungan bersama; anggota harus teman yang sudah diterima.
create or replace function public.create_shared_goal(
  p_name text, p_icon text, p_target bigint, p_deadline date, p_members uuid[]
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  g uuid;
  m uuid;
begin
  if me is null then raise exception 'not authenticated'; end if;
  if (select count(*) from public.shared_goals where owner = me) >= 20 then
    raise exception 'limit';
  end if;
  insert into public.shared_goals (owner, name, icon, target, deadline)
    values (me, left(btrim(p_name), 40), left(coalesce(p_icon, 'target'), 20), p_target, p_deadline)
    returning id into g;
  insert into public.shared_goal_members (goal_id, user_id) values (g, me);
  foreach m in array coalesce(p_members, '{}') loop
    if m <> me and public.are_friends(me, m) then
      insert into public.shared_goal_members (goal_id, user_id) values (g, m)
        on conflict do nothing;
    end if;
  end loop;
  return g;
end;
$$;
revoke all on function public.create_shared_goal(text, text, bigint, date, uuid[]) from public, anon;
grant execute on function public.create_shared_goal(text, text, bigint, date, uuid[]) to authenticated;

create or replace function public.add_goal_member(p_goal uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.shared_goals where id = p_goal and owner = auth.uid()) then
    raise exception 'not owner';
  end if;
  if not public.are_friends(auth.uid(), p_user) then raise exception 'not friends'; end if;
  if (select count(*) from public.shared_goal_members where goal_id = p_goal) >= 20 then
    raise exception 'limit';
  end if;
  insert into public.shared_goal_members (goal_id, user_id) values (p_goal, p_user)
    on conflict do nothing;
end;
$$;
revoke all on function public.add_goal_member(uuid, uuid) from public, anon;
grant execute on function public.add_goal_member(uuid, uuid) to authenticated;

-- Semua tabungan bersama milikku beserta setoran per anggota.
create or replace function public.shared_goals_overview()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', g.id,
    'name', g.name,
    'icon', g.icon,
    'target', g.target,
    'deadline', g.deadline,
    'mine', g.owner = auth.uid(),
    'bank', g.bank,
    'bank_mode', g.bank_mode,
    'bank_open', g.bank_open,
    'holder', g.holder,
    'holder_name', (select p.name from public.friend_profiles p where p.user_id = g.holder),
    'collected', coalesce((select sum(d.amount) from public.shared_goal_deposits d
                           where d.goal_id = g.id), 0),
    'members', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'user', m.user_id,
        'name', coalesce(p.name, 'Anggota'),
        'me', m.user_id = auth.uid(),
        'bank', m.bank,
        'total', coalesce((select sum(d.amount) from public.shared_goal_deposits d
                           where d.goal_id = g.id and d.user_id = m.user_id), 0)
      ) order by p.name), '[]'::jsonb)
      from public.shared_goal_members m
      left join public.friend_profiles p on p.user_id = m.user_id
      where m.goal_id = g.id
    )
  ) order by g.created_at), '[]'::jsonb)
  from public.shared_goals g
  where public.is_goal_member(g.id);
$$;
revoke all on function public.shared_goals_overview() from public, anon;
grant execute on function public.shared_goals_overview() to authenticated;

-- Lihat nama pemilik kode sebelum mengirim permintaan pertemanan.
create or replace function public.lookup_friend(p_code text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  p public.friend_profiles;
begin
  if me is null then raise exception 'not authenticated'; end if;
  select * into p from public.friend_profiles
    where code = upper(btrim(coalesce(p_code, '')));
  if not found then return null; end if;
  return jsonb_build_object(
    'name', p.name,
    'self', p.user_id = me,
    'friend', public.are_friends(me, p.user_id)
  );
end;
$$;
revoke all on function public.lookup_friend(text) from public, anon;
grant execute on function public.lookup_friend(text) to authenticated;

-- Rekening tujuan tabungan bersama: bank & pemegang (harus anggota).
create or replace function public.set_goal_bank(p_goal uuid, p_holder uuid, p_bank text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.shared_goals where id = p_goal and owner = auth.uid()) then
    raise exception 'not owner';
  end if;
  if p_holder is not null and not exists (
    select 1 from public.shared_goal_members where goal_id = p_goal and user_id = p_holder
  ) then
    raise exception 'not member';
  end if;
  update public.shared_goals
    set holder = p_holder, bank = left(btrim(coalesce(p_bank, '')), 40)
    where id = p_goal;
end;
$$;
revoke all on function public.set_goal_bank(uuid, uuid, text) from public, anon;
grant execute on function public.set_goal_bank(uuid, uuid, text) to authenticated;

-- Cara menyimpan uang tabungan bersama (hanya pemilik).
create or replace function public.set_goal_bank_mode(
  p_goal uuid, p_mode text, p_holder uuid, p_bank text, p_open boolean
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.shared_goals where id = p_goal and owner = auth.uid()) then
    raise exception 'not owner';
  end if;
  if p_mode is null or p_mode not in ('own', 'joint') then raise exception 'bad mode'; end if;
  if p_mode = 'own' then
    update public.shared_goals
      set bank_mode = 'own', bank = '', holder = null, bank_open = true
      where id = p_goal;
    return;
  end if;
  if p_holder is not null and not exists (
    select 1 from public.shared_goal_members where goal_id = p_goal and user_id = p_holder
  ) then
    raise exception 'not member';
  end if;
  update public.shared_goals
    set bank_mode = 'joint', holder = p_holder,
        bank = left(btrim(coalesce(p_bank, '')), 40),
        bank_open = coalesce(p_open, true)
    where id = p_goal;
end;
$$;
revoke all on function public.set_goal_bank_mode(uuid, text, uuid, text, boolean) from public, anon;
grant execute on function public.set_goal_bank_mode(uuid, text, uuid, text, boolean) to authenticated;

-- Bank milik sendiri di sebuah tabungan bersama (hanya namanya, tanpa nomor).
create or replace function public.set_my_goal_bank(p_goal uuid, p_bank text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.shared_goal_members
    set bank = left(btrim(coalesce(p_bank, '')), 40)
    where goal_id = p_goal and user_id = auth.uid();
  if not found then raise exception 'not member'; end if;
end;
$$;
revoke all on function public.set_my_goal_bank(uuid, text) from public, anon;
grant execute on function public.set_my_goal_bank(uuid, text) to authenticated;

-- =========================================================
-- Aturan hapus teman & judul tabungan bersama
-- =========================================================
create index if not exists shared_goal_members_user on public.shared_goal_members (user_id);

-- Apakah aku dan [p_other] masih punya tabungan bersama?
create or replace function public.shares_goal_with(p_other uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.shared_goal_members a
    join public.shared_goal_members b on b.goal_id = a.goal_id
    where a.user_id = auth.uid() and b.user_id = p_other and p_other <> auth.uid()
  );
$$;
revoke all on function public.shares_goal_with(uuid) from public, anon;
grant execute on function public.shares_goal_with(uuid) to authenticated;

-- Teman tidak bisa dihapus selama masih ada tabungan bersama, juga dari
-- aplikasi versi lama yang menghapus langsung ke tabel.
drop policy if exists "remove own links" on public.friend_links;
create policy "remove own links" on public.friend_links
  for delete to authenticated using (
    auth.uid() in (requester, addressee)
    and (status <> 'accepted' or not public.shares_goal_with(
      case when requester = auth.uid() then addressee else requester end))
  );

create or replace function public.remove_friend(p_link uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  l public.friend_links;
begin
  if me is null then raise exception 'not authenticated'; end if;
  select * into l from public.friend_links
    where id = p_link and me in (requester, addressee);
  if not found then return 'ok'; end if;
  if l.status = 'accepted' and public.shares_goal_with(
    case when l.requester = me then l.addressee else l.requester end) then
    return 'shared';
  end if;
  delete from public.friend_links where id = p_link;
  return 'ok';
end;
$$;
revoke all on function public.remove_friend(uuid) from public, anon;
grant execute on function public.remove_friend(uuid) to authenticated;

-- Judul tabungan boleh diganti semua anggota.
create or replace function public.rename_shared_goal(p_goal uuid, p_name text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_goal_member(p_goal) then raise exception 'not member'; end if;
  if btrim(coalesce(p_name, '')) = '' then raise exception 'empty name'; end if;
  update public.shared_goals set name = left(btrim(p_name), 40) where id = p_goal;
end;
$$;
revoke all on function public.rename_shared_goal(uuid, text) from public, anon;
grant execute on function public.rename_shared_goal(uuid, text) to authenticated;
