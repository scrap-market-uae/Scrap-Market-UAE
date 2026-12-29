-- Allow authenticated sellers to permanently delete only their own marketplace ads.
-- Admin delete policy remains unchanged.
create policy "Users can delete own ads"
on public.ads
for delete
to authenticated
using ((select auth.uid()) = user_id);