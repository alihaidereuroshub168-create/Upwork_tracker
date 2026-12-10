-- service_role is the trusted server-side role used by the Edge Functions.
-- The app tables created by these migrations did not inherit Supabase's
-- usual service_role grants, so the create-employee function failed with
-- "permission denied for table tracker_users" and surfaced that as a 403
-- "Admin access required" error.
--
-- service_role is only available to backend code and bypasses RLS, so it is
-- safe (and expected) to give it full access to the public application
-- schema. Keep this grant scoped to service_role; authenticated/anon stay
-- read-only except where explicitly granted.
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- Future tables/functions created by migrations (owned by postgres) should
-- keep the same service_role access without another manual grant.
alter default privileges in schema public
  grant all on tables to service_role;
alter default privileges in schema public
  grant all on sequences to service_role;
alter default privileges in schema public
  grant execute on functions to service_role;
