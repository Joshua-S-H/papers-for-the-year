-- Run once in Supabase: SQL Editor > New query > paste > Run.
-- Replace CHANGE-ME with your secret list key (the part after # in the link).

create table if not exists public.papers (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  url text,
  pdf_url text,
  note text,
  month int not null default 0 check (month between 0 and 12),
  position double precision not null default 0,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create schema if not exists private;
create table if not exists private.list_key (key text not null);
alter table private.list_key enable row level security;
delete from private.list_key;
insert into private.list_key values ('CHANGE-ME');

-- True only when the browser sends the right key in the x-list-key header.
create or replace function public.has_list_key() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.list_key
    where key = (current_setting('request.headers', true)::json ->> 'x-list-key')
  );
$$;

-- New Supabase projects don't expose new tables to the API automatically.
grant usage on schema public to anon;
grant select, insert, update, delete on public.papers to anon;
grant execute on function public.has_list_key() to anon;

alter table public.papers enable row level security;
drop policy if exists "key holders" on public.papers;
create policy "key holders" on public.papers
  for all to anon using (public.has_list_key()) with check (public.has_list_key());

-- PDFs: public bucket, files get random unguessable names.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pdfs', 'pdfs', true, 50000000, array['application/pdf'])
on conflict (id) do nothing;
drop policy if exists "upload pdfs" on storage.objects;
create policy "upload pdfs" on storage.objects
  for insert to anon with check (bucket_id = 'pdfs');
drop policy if exists "read pdfs" on storage.objects;
create policy "read pdfs" on storage.objects
  for select to anon using (bucket_id = 'pdfs');
