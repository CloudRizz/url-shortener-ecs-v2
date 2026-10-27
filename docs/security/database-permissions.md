# PostgreSQL Database Permissions — Security Validation

## Objective

Implement and validate least-privilege PostgreSQL permissions for the URL Shortener ECS v2 application.

## Database Roles

| Role | Purpose | Permissions |
|---|---|---|
| `url_migrator` | Schema ownership | Owns application tables |
| `url_api` | FastAPI service | SELECT, INSERT, UPDATE on URLs |
| `url_worker` | SQS worker | INSERT/SELECT click events; SELECT/INSERT/UPDATE hourly analytics; sequence usage |
| `url_dashboard` | Analytics dashboard | Read-only access to application tables |

## Initial Manual Validation

Database permissions were initially tested manually using PostgreSQL role switching.

Positive tests confirmed authorised operations succeeded.

Negative tests confirmed unauthorised operations were rejected with PostgreSQL permission errors.

Tests were performed against an isolated local PostgreSQL database.

## Automated Validation

Automated permission tests were subsequently implemented using Python, pytest and psycopg2.

Test file: `tests/security/test_database_permissions.py`

Validated on: 27 October 2026

Results:

- 12 tests passed
- 0 failures
- Execution time: 0.22 seconds

The automated tests use `SET LOCAL ROLE` within transactions and roll back changes after execution.

## Security Boundaries

These tests validate effective PostgreSQL role permissions. They do not yet validate service authentication using dedicated database login credentials.

Additional validation is required for:

- Dedicated service database login accounts
- Secrets Manager credential injection
- Application-level database connectivity
- Migration execution in the target AWS RDS environment
- CI integration

## Future Testing Approach

Use automated pytest checks for repeatable permission regression testing. Retain manual SQL testing for investigations and exceptional scenarios.

Run tests only against an isolated disposable database, never production.

## Deployment Status

Local permission validation completed. AWS RDS deployment and application-level authentication validation remain outstanding.
