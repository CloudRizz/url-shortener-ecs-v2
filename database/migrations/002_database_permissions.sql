-- URL Shortener ECS v2
-- Database roles and least-privilege permissions.
-- Run using an authorised database administration account.

-- Non-login privilege roles.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_migrator'
    ) THEN
        CREATE ROLE url_migrator NOLOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_api'
    ) THEN
        CREATE ROLE url_api NOLOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_worker'
    ) THEN
        CREATE ROLE url_worker NOLOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_dashboard'
    ) THEN
        CREATE ROLE url_dashboard NOLOGIN;
    END IF;
END
$$;

-- Permit the migration owner to own and manage schema objects.
GRANT USAGE, CREATE ON SCHEMA public TO url_migrator;

-- PostgreSQL requires SET ROLE capability for ownership transfers.
-- This membership applies to the authorised bootstrap administrator,
-- not to application service accounts.
GRANT url_migrator TO CURRENT_USER
    WITH INHERIT TRUE, SET TRUE, ADMIN FALSE;

-- Schema ownership.
ALTER TABLE public.urls OWNER TO url_migrator;
ALTER TABLE public.click_events OWNER TO url_migrator;
ALTER TABLE public.click_stats_hourly OWNER TO url_migrator;

-- Restrict public schema creation.
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

-- API permissions.
GRANT USAGE ON SCHEMA public TO url_api;
GRANT SELECT, INSERT, UPDATE ON public.urls TO url_api;

-- Worker permissions.
GRANT USAGE ON SCHEMA public TO url_worker;
GRANT SELECT, INSERT ON public.click_events TO url_worker;
GRANT SELECT, INSERT, UPDATE ON public.click_stats_hourly TO url_worker;
GRANT USAGE ON SEQUENCE public.click_events_id_seq TO url_worker;

-- Dashboard permissions.
GRANT USAGE ON SCHEMA public TO url_dashboard;
GRANT SELECT ON
    public.urls,
    public.click_events,
    public.click_stats_hourly
TO url_dashboard;