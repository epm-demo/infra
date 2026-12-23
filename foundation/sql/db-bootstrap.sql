DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'report') THEN
    CREATE ROLE report LOGIN;
  END IF;
END
$$;

SELECT 'GRANT report TO CURRENT_USER'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'report')
\gexec

SELECT 'CREATE DATABASE report OWNER report'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'report')
\gexec

REVOKE report FROM CURRENT_USER;
GRANT rds_iam TO report;

REVOKE ALL ON DATABASE report FROM PUBLIC;
REVOKE CONNECT ON DATABASE supply FROM PUBLIC;
