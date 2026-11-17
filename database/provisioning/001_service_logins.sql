-- URL Shortener ECS v2
-- Provision dedicated PostgreSQL service login accounts.
--
-- Run using an authorised database administrator.
-- Passwords must be assigned separately using a secure process.
-- Do not grant application services administrator privileges.

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_api_login'
    ) THEN
        CREATE ROLE url_api_login LOGIN NOINHERIT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_worker_login'
    ) THEN
        CREATE ROLE url_worker_login LOGIN NOINHERIT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = 'url_dashboard_login'
    ) THEN
        CREATE ROLE url_dashboard_login LOGIN NOINHERIT;
    END IF;
END
$$;

-- Application logins inherit permissions from their assigned roles.
ALTER ROLE url_api_login INHERIT;
ALTER ROLE url_worker_login INHERIT;
ALTER ROLE url_dashboard_login INHERIT;

GRANT url_api TO url_api_login WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;
GRANT url_worker TO url_worker_login WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;
GRANT url_dashboard TO url_dashboard_login WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;
