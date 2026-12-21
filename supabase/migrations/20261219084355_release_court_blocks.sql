grant delete on public.court_blocks to authenticated;
create policy court_blocks_admin_release on public.court_blocks
for delete to authenticated
using ((select binamuda_private.is_admin()));

alter publication supabase_realtime add table public.court_blocks;
