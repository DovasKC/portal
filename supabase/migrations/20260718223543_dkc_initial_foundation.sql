begin;

create type public.app_role as enum ('owner', 'admin', 'editor', 'viewer');
create type public.content_status as enum ('draft', 'review', 'published', 'archived');
create type public.media_kind as enum ('image', 'document', 'video', 'audio', 'other');
create type public.booking_type as enum ('lecture', 'school_visit', 'study_visit', 'guided_tour', 'collaboration', 'other');
create type public.booking_status as enum ('new', 'contacted', 'pending', 'confirmed', 'completed', 'cancelled', 'declined');

create table public.admin_allowlist (
  email text primary key check (email = lower(email)),
  role public.app_role not null check (role in ('owner', 'admin', 'editor')),
  created_at timestamptz not null default now()
);

insert into public.admin_allowlist (email, role)
values ('erik.akervall@sdr.org', 'owner');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  display_name text,
  role public.app_role not null default 'viewer',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index profiles_email_lower_idx on public.profiles (lower(email));

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  assigned_role public.app_role;
begin
  select a.role into assigned_role
  from public.admin_allowlist a
  where a.email = lower(coalesce(new.email, ''));

  insert into public.profiles (id, email, display_name, role)
  values (
    new.id,
    lower(coalesce(new.email, new.id::text || '@pending.local')),
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name'),
    coalesce(assigned_role, 'viewer'::public.app_role)
  )
  on conflict (id) do update
    set email = excluded.email,
        display_name = coalesce(excluded.display_name, public.profiles.display_name),
        role = case
          when assigned_role is not null then assigned_role
          else public.profiles.role
        end,
        updated_at = now();

  return new;
end;
$$;

create trigger on_auth_user_created
after insert or update of email, raw_user_meta_data on auth.users
for each row execute procedure public.handle_new_user();

insert into public.profiles (id, email, display_name, role)
select
  u.id,
  lower(coalesce(u.email, u.id::text || '@pending.local')),
  coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name'),
  coalesce(a.role, 'viewer'::public.app_role)
from auth.users u
left join public.admin_allowlist a on a.email = lower(coalesce(u.email, ''))
on conflict (id) do nothing;

create or replace function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner', 'admin', 'editor')
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner', 'admin')
  );
$$;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table public.media_assets (
  id uuid primary key default gen_random_uuid(),
  bucket_id text not null default 'dkc-public' check (bucket_id in ('dkc-public', 'dkc-private')),
  storage_path text not null,
  file_name text not null,
  kind public.media_kind not null,
  mime_type text,
  title text,
  caption text,
  alt_text text,
  credit text,
  rights_statement text,
  source_url text,
  metadata jsonb not null default '{}'::jsonb,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (bucket_id, storage_path)
);

create table public.pages (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug = lower(slug) and slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  title text not null,
  summary text,
  body text not null default '',
  hero_media_id uuid references public.media_assets(id) on delete set null,
  status public.content_status not null default 'draft',
  sort_order integer not null default 0,
  seo_title text,
  seo_description text,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'published' or published_at is not null)
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug = lower(slug) and slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  name text not null,
  description text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.tags (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug = lower(slug) and slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  name text not null,
  created_at timestamptz not null default now()
);

create table public.articles (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug = lower(slug) and slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  title text not null,
  excerpt text,
  body text not null default '',
  primary_media_id uuid references public.media_assets(id) on delete set null,
  historical_period text,
  source_notes text,
  status public.content_status not null default 'draft',
  featured boolean not null default false,
  seo_title text,
  seo_description text,
  original_url text,
  wordpress_id bigint,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'published' or published_at is not null)
);

create unique index articles_wordpress_id_idx on public.articles (wordpress_id) where wordpress_id is not null;
create index articles_status_published_idx on public.articles (status, published_at desc);
create index articles_search_idx on public.articles using gin (
  to_tsvector('swedish', coalesce(title, '') || ' ' || coalesce(excerpt, '') || ' ' || coalesce(body, ''))
);

create table public.article_categories (
  article_id uuid not null references public.articles(id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete cascade,
  primary key (article_id, category_id)
);

create table public.article_tags (
  article_id uuid not null references public.articles(id) on delete cascade,
  tag_id uuid not null references public.tags(id) on delete cascade,
  primary key (article_id, tag_id)
);

create table public.article_media (
  article_id uuid not null references public.articles(id) on delete cascade,
  media_id uuid not null references public.media_assets(id) on delete cascade,
  role text not null default 'inline' check (role in ('primary', 'inline', 'gallery', 'attachment')),
  sort_order integer not null default 0,
  primary key (article_id, media_id)
);

create table public.page_media (
  page_id uuid not null references public.pages(id) on delete cascade,
  media_id uuid not null references public.media_assets(id) on delete cascade,
  role text not null default 'inline' check (role in ('hero', 'inline', 'gallery', 'attachment')),
  sort_order integer not null default 0,
  primary key (page_id, media_id)
);

create table public.sign_language_videos (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  language_code text not null default 'swl',
  video_url text,
  bucket_id text check (bucket_id in ('dkc-public', 'dkc-private')),
  storage_path text,
  transcript text,
  duration_seconds integer check (duration_seconds is null or duration_seconds >= 0),
  status public.content_status not null default 'draft',
  article_id uuid references public.articles(id) on delete cascade,
  page_id uuid references public.pages(id) on delete cascade,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (num_nonnulls(article_id, page_id) = 1),
  check (num_nonnulls(video_url, storage_path) >= 1),
  check (status <> 'published' or published_at is not null)
);

create table public.primus_items (
  id uuid primary key default gen_random_uuid(),
  external_id text,
  primus_url text not null,
  title text not null,
  summary text,
  media_id uuid references public.media_assets(id) on delete set null,
  status public.content_status not null default 'draft',
  featured boolean not null default false,
  metadata jsonb not null default '{}'::jsonb,
  published_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'published' or published_at is not null)
);

create unique index primus_items_external_id_idx on public.primus_items (external_id) where external_id is not null;

create table public.article_primus_items (
  article_id uuid not null references public.articles(id) on delete cascade,
  primus_item_id uuid not null references public.primus_items(id) on delete cascade,
  sort_order integer not null default 0,
  primary key (article_id, primus_item_id)
);

create table public.booking_requests (
  id uuid primary key default gen_random_uuid(),
  type public.booking_type not null,
  contact_name text not null check (char_length(contact_name) between 2 and 200),
  contact_email text not null check (char_length(contact_email) between 3 and 320),
  contact_phone text,
  organization_name text,
  preferred_date date,
  alternative_date date,
  location text,
  audience text,
  person_count integer check (person_count is null or person_count > 0),
  details text not null check (char_length(details) between 10 and 10000),
  consent_privacy boolean not null default false,
  privacy_policy_version text,
  status public.booking_status not null default 'new',
  assigned_to uuid references auth.users(id) on delete set null,
  internal_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index booking_requests_status_created_idx on public.booking_requests (status, created_at desc);

create table public.booking_activity (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.booking_requests(id) on delete cascade,
  status public.booking_status,
  note text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  check (status is not null or note is not null)
);

create table public.site_settings (
  key text primary key,
  value jsonb not null,
  is_public boolean not null default false,
  description text,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table public.audit_log (
  id bigint generated always as identity primary key,
  table_name text not null,
  record_id uuid,
  action text not null check (action in ('INSERT', 'UPDATE', 'DELETE')),
  old_data jsonb,
  new_data jsonb,
  actor_id uuid references auth.users(id) on delete set null,
  occurred_at timestamptz not null default now()
);

create index audit_log_table_record_idx on public.audit_log (table_name, record_id, occurred_at desc);

create or replace function public.log_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  row_data jsonb;
begin
  row_data := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  insert into public.audit_log (table_name, record_id, action, old_data, new_data, actor_id)
  values (
    tg_table_name,
    nullif(row_data ->> 'id', '')::uuid,
    tg_op,
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end,
    auth.uid()
  );
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

create trigger profiles_updated_at before update on public.profiles for each row execute procedure public.set_updated_at();
create trigger media_assets_updated_at before update on public.media_assets for each row execute procedure public.set_updated_at();
create trigger pages_updated_at before update on public.pages for each row execute procedure public.set_updated_at();
create trigger categories_updated_at before update on public.categories for each row execute procedure public.set_updated_at();
create trigger articles_updated_at before update on public.articles for each row execute procedure public.set_updated_at();
create trigger sign_language_videos_updated_at before update on public.sign_language_videos for each row execute procedure public.set_updated_at();
create trigger primus_items_updated_at before update on public.primus_items for each row execute procedure public.set_updated_at();
create trigger booking_requests_updated_at before update on public.booking_requests for each row execute procedure public.set_updated_at();
create trigger site_settings_updated_at before update on public.site_settings for each row execute procedure public.set_updated_at();

create trigger audit_media_assets after insert or update or delete on public.media_assets for each row execute procedure public.log_change();
create trigger audit_pages after insert or update or delete on public.pages for each row execute procedure public.log_change();
create trigger audit_categories after insert or update or delete on public.categories for each row execute procedure public.log_change();
create trigger audit_articles after insert or update or delete on public.articles for each row execute procedure public.log_change();
create trigger audit_sign_language_videos after insert or update or delete on public.sign_language_videos for each row execute procedure public.log_change();
create trigger audit_primus_items after insert or update or delete on public.primus_items for each row execute procedure public.log_change();
create trigger audit_booking_requests after insert or update or delete on public.booking_requests for each row execute procedure public.log_change();
create trigger audit_booking_activity after insert or update or delete on public.booking_activity for each row execute procedure public.log_change();

insert into storage.buckets (id, name, public, file_size_limit)
values
  ('dkc-public', 'dkc-public', true, 104857600),
  ('dkc-private', 'dkc-private', false, 104857600)
on conflict (id) do nothing;

insert into public.categories (slug, name, description, sort_order)
values
  ('dovhistoria', 'Dövhistoria', 'Historiska skeenden och berättelser.', 10),
  ('personer', 'Personer', 'Personporträtt och betydelsefulla profiler.', 20),
  ('platser', 'Platser', 'Platser med betydelse för dövas kulturarv.', 30),
  ('organisationer', 'Organisationer', 'Föreningar, institutioner och rörelser.', 40),
  ('utbildning', 'Utbildning', 'Skolor, pedagogik och utbildningshistoria.', 50),
  ('kultur', 'Kultur', 'Språk, konst, scen, medier och kultur.', 60),
  ('samlingar', 'Samlingar', 'Föremål och material med koppling till Primus.', 70),
  ('nyheter', 'Nyheter', 'Aktuellt från DKC.', 80)
on conflict (slug) do nothing;

insert into public.pages (slug, title, summary, body, status, sort_order)
values
  ('start', 'Start', 'Digital entré till Dövas Kulturarvscentrum.', '', 'draft', 10),
  ('om-dkc', 'Om DKC', 'Om verksamheten, visionen och vägen mot en stiftelse.', '', 'draft', 20),
  ('kunskapsbank', 'Kunskapsbank', 'Sök bland artiklar om dövas historia och kulturarv.', '', 'draft', 30),
  ('samlingar', 'Samlingar', 'Upptäck utvalda föremål och gå vidare till Primus.', '', 'draft', 40),
  ('bildbank', 'Bildbank', 'Bilder och media med beskrivningar, rättigheter och alt-texter.', '', 'draft', 50),
  ('bokning', 'Boka DKC', 'Förfrågningar om föreläsningar, besök, visningar och samarbeten.', '', 'draft', 60),
  ('stod-oss', 'Stöd oss', 'Så kan du stödja DKC och den framtida stiftelsen.', '', 'draft', 70),
  ('kontakt', 'Kontakt', 'Kontakta Dövas Kulturarvscentrum.', '', 'draft', 80)
on conflict (slug) do nothing;

insert into public.site_settings (key, value, is_public, description)
values
  ('organization', '{"short_name":"DKC","name":"Dövas Kulturarvscentrum"}'::jsonb, true, 'Organisationens publika namn.'),
  ('features', '{"knowledge_base":true,"collections":true,"booking":true,"donations":true,"sign_language":true}'::jsonb, true, 'Aktiverade publika huvudfunktioner.'),
  ('accessibility', '{"wcag_target":"AA","standard":"EN 301 549","modes":["default","large_text","extra_large_text","high_contrast","dark","light","yellow_black"]}'::jsonb, true, 'Mål och val för tillgänglighet.')
on conflict (key) do nothing;

alter table public.admin_allowlist enable row level security;
alter table public.profiles enable row level security;
alter table public.media_assets enable row level security;
alter table public.pages enable row level security;
alter table public.categories enable row level security;
alter table public.tags enable row level security;
alter table public.articles enable row level security;
alter table public.article_categories enable row level security;
alter table public.article_tags enable row level security;
alter table public.article_media enable row level security;
alter table public.page_media enable row level security;
alter table public.sign_language_videos enable row level security;
alter table public.primus_items enable row level security;
alter table public.article_primus_items enable row level security;
alter table public.booking_requests enable row level security;
alter table public.booking_activity enable row level security;
alter table public.site_settings enable row level security;
alter table public.audit_log enable row level security;

create policy owner_manage_allowlist on public.admin_allowlist
for all to authenticated using (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'owner')
) with check (
  exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'owner')
);

create policy user_read_own_profile on public.profiles
for select to authenticated using (id = auth.uid() or public.is_staff());
create policy admin_manage_profiles on public.profiles
for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy public_read_public_media_metadata on public.media_assets
for select to anon, authenticated using (bucket_id = 'dkc-public' or public.is_staff());
create policy staff_manage_media_metadata on public.media_assets
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_published_pages on public.pages
for select to anon, authenticated using (
  (status = 'published' and published_at <= now()) or public.is_staff()
);
create policy staff_manage_pages on public.pages
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_categories on public.categories
for select to anon, authenticated using (true);
create policy staff_manage_categories on public.categories
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_tags on public.tags
for select to anon, authenticated using (true);
create policy staff_manage_tags on public.tags
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_published_articles on public.articles
for select to anon, authenticated using (
  (status = 'published' and published_at <= now()) or public.is_staff()
);
create policy staff_manage_articles on public.articles
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_article_categories on public.article_categories
for select to anon, authenticated using (
  public.is_staff() or exists (
    select 1 from public.articles a
    where a.id = article_id and a.status = 'published' and a.published_at <= now()
  )
);
create policy staff_manage_article_categories on public.article_categories
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_article_tags on public.article_tags
for select to anon, authenticated using (
  public.is_staff() or exists (
    select 1 from public.articles a
    where a.id = article_id and a.status = 'published' and a.published_at <= now()
  )
);
create policy staff_manage_article_tags on public.article_tags
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_article_media on public.article_media
for select to anon, authenticated using (
  public.is_staff() or exists (
    select 1 from public.articles a
    where a.id = article_id and a.status = 'published' and a.published_at <= now()
  )
);
create policy staff_manage_article_media on public.article_media
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_page_media on public.page_media
for select to anon, authenticated using (
  public.is_staff() or exists (
    select 1 from public.pages p
    where p.id = page_id and p.status = 'published' and p.published_at <= now()
  )
);
create policy staff_manage_page_media on public.page_media
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_published_sign_language on public.sign_language_videos
for select to anon, authenticated using (
  (status = 'published' and published_at <= now()) or public.is_staff()
);
create policy staff_manage_sign_language on public.sign_language_videos
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_published_primus_items on public.primus_items
for select to anon, authenticated using (
  (status = 'published' and published_at <= now()) or public.is_staff()
);
create policy staff_manage_primus_items on public.primus_items
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_article_primus_links on public.article_primus_items
for select to anon, authenticated using (
  public.is_staff() or exists (
    select 1 from public.articles a
    join public.primus_items p on p.id = primus_item_id
    where a.id = article_id
      and a.status = 'published' and a.published_at <= now()
      and p.status = 'published' and p.published_at <= now()
  )
);
create policy staff_manage_article_primus_links on public.article_primus_items
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_submit_booking_request on public.booking_requests
for insert to anon, authenticated with check (
  status = 'new' and consent_privacy = true and assigned_to is null and internal_notes is null
);
create policy staff_manage_booking_requests on public.booking_requests
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy staff_manage_booking_activity on public.booking_activity
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy public_read_public_settings on public.site_settings
for select to anon, authenticated using (is_public or public.is_staff());
create policy staff_manage_site_settings on public.site_settings
for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy staff_read_audit_log on public.audit_log
for select to authenticated using (public.is_staff());

create policy public_read_dkc_assets on storage.objects
for select to public using (bucket_id = 'dkc-public');
create policy staff_manage_dkc_assets on storage.objects
for all to authenticated using (
  bucket_id in ('dkc-public', 'dkc-private') and public.is_staff()
) with check (
  bucket_id in ('dkc-public', 'dkc-private') and public.is_staff()
);

revoke all on public.admin_allowlist from anon;
revoke all on public.audit_log from anon;
revoke insert, update, delete on public.audit_log from authenticated;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.log_change() from public, anon, authenticated;
grant execute on function public.is_staff() to anon, authenticated;
grant execute on function public.is_admin() to authenticated;

commit;
