-- Keep SECURITY DEFINER transaction RPCs callable only by signed-in app users.
revoke all on function public.tracker_is_admin() from public, anon;
revoke all on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz) from public, anon;
revoke all on function public.tracker_decide_request(uuid, boolean) from public, anon;
revoke all on function public.tracker_confirm_still_using(uuid) from public, anon;
revoke all on function public.tracker_release_asset(uuid, boolean) from public, anon;
grant execute on function public.tracker_is_admin() to authenticated;
grant execute on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz) to authenticated;
grant execute on function public.tracker_decide_request(uuid, boolean) to authenticated;
grant execute on function public.tracker_confirm_still_using(uuid) to authenticated;
grant execute on function public.tracker_release_asset(uuid, boolean) to authenticated;