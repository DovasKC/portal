begin;

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated;

create or replace function private.is_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner', 'admin', 'editor')
  );
$$;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner', 'admin')
  );
$$;

create or replace function private.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'owner'
  );
$$;

revoke execute on function private.is_staff() from public;
revoke execute on function private.is_admin() from public;
revoke execute on function private.is_owner() from public;
grant execute on function private.is_staff() to anon, authenticated;
grant execute on function private.is_admin() to authenticated;
grant execute on function private.is_owner() to authenticated;

drop policy public_read_dkc_assets on storage.objects;

alter policy owner_manage_allowlist on public.admin_allowlist
using ((select private.is_owner()))
with check ((select private.is_owner()));

alter policy user_read_own_profile on public.profiles
using (id = (select auth.uid()) or (select private.is_staff()));

drop policy admin_manage_profiles on public.profiles;
create policy admin_insert_profiles on public.profiles for insert to authenticated
with check ((select private.is_admin()));
create policy admin_update_profiles on public.profiles for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy admin_delete_profiles on public.profiles for delete to authenticated
using ((select private.is_admin()));

alter policy public_read_public_media_metadata on public.media_assets
using (bucket_id = 'dkc-public' or (select private.is_staff()));
drop policy staff_manage_media_metadata on public.media_assets;
create policy staff_insert_media_metadata on public.media_assets for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_media_metadata on public.media_assets for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_media_metadata on public.media_assets for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_published_pages on public.pages
using ((status = 'published' and published_at <= now()) or (select private.is_staff()));
drop policy staff_manage_pages on public.pages;
create policy staff_insert_pages on public.pages for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_pages on public.pages for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_pages on public.pages for delete to authenticated
using ((select private.is_staff()));

drop policy staff_manage_categories on public.categories;
create policy staff_insert_categories on public.categories for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_categories on public.categories for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_categories on public.categories for delete to authenticated
using ((select private.is_staff()));

drop policy staff_manage_tags on public.tags;
create policy staff_insert_tags on public.tags for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_tags on public.tags for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_tags on public.tags for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_published_articles on public.articles
using ((status = 'published' and published_at <= now()) or (select private.is_staff()));
drop policy staff_manage_articles on public.articles;
create policy staff_insert_articles on public.articles for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_articles on public.articles for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_articles on public.articles for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_article_categories on public.article_categories
using (
  (select private.is_staff()) or exists (
    select 1 from public.articles a
    where a.id = article_id and a.status = 'published' and a.published_at <= now()
  )
);
drop policy staff_manage_article_categories on public.article_categories;
create policy staff_insert_article_categories on public.article_categories for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_article_categories on public.article_categories for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_article_categories on public.article_categories for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_article_tags on public.article_tags
using (
  (select private.is_staff()) or exists (
    select 1 from public.articles a
    where a.id = article_id and a.status = 'published' and a.published_at <= now()
  )
);
drop policy staff_manage_article_tags on public.article_tags;
create policy staff_insert_article_tags on public.article_tags for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_article_tags on public.article_tags for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_article_tags on public.article_tags for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_article_media on public.article_media
using (
  (select private.is_staff()) or exists (
    select 1 from public.articles a
    where a.id = article_id and a.status = 'published' and a.published_at <= now()
  )
);
drop policy staff_manage_article_media on public.article_media;
create policy staff_insert_article_media on public.article_media for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_article_media on public.article_media for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_article_media on public.article_media for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_page_media on public.page_media
using (
  (select private.is_staff()) or exists (
    select 1 from public.pages p
    where p.id = page_id and p.status = 'published' and p.published_at <= now()
  )
);
drop policy staff_manage_page_media on public.page_media;
create policy staff_insert_page_media on public.page_media for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_page_media on public.page_media for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_page_media on public.page_media for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_published_sign_language on public.sign_language_videos
using ((status = 'published' and published_at <= now()) or (select private.is_staff()));
drop policy staff_manage_sign_language on public.sign_language_videos;
create policy staff_insert_sign_language on public.sign_language_videos for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_sign_language on public.sign_language_videos for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_sign_language on public.sign_language_videos for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_published_primus_items on public.primus_items
using ((status = 'published' and published_at <= now()) or (select private.is_staff()));
drop policy staff_manage_primus_items on public.primus_items;
create policy staff_insert_primus_items on public.primus_items for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_primus_items on public.primus_items for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_primus_items on public.primus_items for delete to authenticated
using ((select private.is_staff()));

alter policy public_read_article_primus_links on public.article_primus_items
using (
  (select private.is_staff()) or exists (
    select 1 from public.articles a
    join public.primus_items p on p.id = primus_item_id
    where a.id = article_id
      and a.status = 'published' and a.published_at <= now()
      and p.status = 'published' and p.published_at <= now()
  )
);
drop policy staff_manage_article_primus_links on public.article_primus_items;
create policy staff_insert_article_primus_links on public.article_primus_items for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_article_primus_links on public.article_primus_items for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_article_primus_links on public.article_primus_items for delete to authenticated
using ((select private.is_staff()));

drop policy staff_manage_booking_requests on public.booking_requests;
create policy staff_read_booking_requests on public.booking_requests for select to authenticated
using ((select private.is_staff()));
create policy staff_update_booking_requests on public.booking_requests for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_booking_requests on public.booking_requests for delete to authenticated
using ((select private.is_staff()));

alter policy staff_manage_booking_activity on public.booking_activity
using ((select private.is_staff())) with check ((select private.is_staff()));

alter policy public_read_public_settings on public.site_settings
using (is_public or (select private.is_staff()));
drop policy staff_manage_site_settings on public.site_settings;
create policy staff_insert_site_settings on public.site_settings for insert to authenticated
with check ((select private.is_staff()));
create policy staff_update_site_settings on public.site_settings for update to authenticated
using ((select private.is_staff())) with check ((select private.is_staff()));
create policy staff_delete_site_settings on public.site_settings for delete to authenticated
using ((select private.is_staff()));

alter policy staff_read_audit_log on public.audit_log
using ((select private.is_staff()));

alter policy staff_manage_dkc_assets on storage.objects
using (bucket_id in ('dkc-public', 'dkc-private') and (select private.is_staff()))
with check (bucket_id in ('dkc-public', 'dkc-private') and (select private.is_staff()));

drop function public.is_staff();
drop function public.is_admin();

create index article_categories_category_id_idx on public.article_categories (category_id);
create index article_media_media_id_idx on public.article_media (media_id);
create index article_primus_items_primus_item_id_idx on public.article_primus_items (primus_item_id);
create index article_tags_tag_id_idx on public.article_tags (tag_id);
create index articles_created_by_idx on public.articles (created_by);
create index articles_primary_media_id_idx on public.articles (primary_media_id);
create index articles_updated_by_idx on public.articles (updated_by);
create index audit_log_actor_id_idx on public.audit_log (actor_id);
create index booking_activity_booking_id_idx on public.booking_activity (booking_id);
create index booking_activity_created_by_idx on public.booking_activity (created_by);
create index booking_requests_assigned_to_idx on public.booking_requests (assigned_to);
create index media_assets_created_by_idx on public.media_assets (created_by);
create index media_assets_updated_by_idx on public.media_assets (updated_by);
create index page_media_media_id_idx on public.page_media (media_id);
create index pages_created_by_idx on public.pages (created_by);
create index pages_hero_media_id_idx on public.pages (hero_media_id);
create index pages_updated_by_idx on public.pages (updated_by);
create index primus_items_created_by_idx on public.primus_items (created_by);
create index primus_items_media_id_idx on public.primus_items (media_id);
create index primus_items_updated_by_idx on public.primus_items (updated_by);
create index sign_language_videos_article_id_idx on public.sign_language_videos (article_id);
create index sign_language_videos_created_by_idx on public.sign_language_videos (created_by);
create index sign_language_videos_page_id_idx on public.sign_language_videos (page_id);
create index sign_language_videos_updated_by_idx on public.sign_language_videos (updated_by);
create index site_settings_updated_by_idx on public.site_settings (updated_by);

commit;
