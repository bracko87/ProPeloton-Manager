-- Rider photos are public game assets, but uploads must belong to an owned rider.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('rider-custom-images','rider-custom-images',true,2097152,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=2097152,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "owned rider image upload" on storage.objects;
create policy "owned rider image upload" on storage.objects for insert to authenticated
with check (
  bucket_id='rider-custom-images'
  and (storage.foldername(name))[1]=(select auth.uid())::text
  and array_length(storage.foldername(name),1)=2
  and storage.extension(name) in ('jpg','png','webp')
  and exists (
    select 1 from public.club_roster cr
    where cr.rider_id::text=(storage.foldername(name))[2]
    and cr.club_id in (select family.club_id from public.get_club_family_ids(public.get_current_main_club_id()) family)
  )
);
-- Intentionally no client UPDATE or DELETE: every replacement uses a new immutable URL.
-- A former owner cannot overwrite or delete the current rider image after a transfer.
