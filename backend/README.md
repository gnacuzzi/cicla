# Cicla Backend

Backend API for Cicla, built with Java 21, Spring Boot and PostgreSQL.

## Requirements

- Java 21
- Docker and Docker Compose

## Run locally

```bash
cd backend
docker compose up -d
./mvnw spring-boot:run
```

Check the technical health endpoint:

```bash
curl http://localhost:8080/api/health
```

Expected response when the application and database are available:

```json
{
  "status": "UP",
  "application": "UP",
  "database": "UP"
}
```

## Configuration

Example local values are provided in `.env.example`.

The default local database connection is:

- URL: `jdbc:postgresql://127.0.0.1:55432/cicla`
- Username: `cicla`
- Password: `cicla`

These values can be overridden with:

- `SPRING_DATASOURCE_URL`
- `SPRING_DATASOURCE_USERNAME`
- `SPRING_DATASOURCE_PASSWORD`

Do not commit real environment files or credentials. Use local environment variables or
deployment secrets for non-local values.

## Tests

```bash
cd backend
./mvnw test
```

## Periods API

The first period feature uses a demo local patient with `id = 1` until authentication
is implemented.

Register a period start date:

```bash
curl -X POST http://localhost:8080/api/periods \
  -H "Content-Type: application/json" \
  -d '{"startDate":"2026-10-07"}'
```

Load saved starts for the calendar (ordered by date, newest first):

```bash
curl http://localhost:8080/api/periods
```

This returns an array with `id`, `patientId`, `startDate`, `durationDays`, and `endDate`
for each registration. HU03.2 assigns five days automatically when creating a period;
the end date includes the start date (October 8 through October 12, for example).
The request still only needs `startDate`; duration is assigned by the backend.

Migration V3 adds the persisted duration and gives existing registrations five days.

HU03.3 updates the last day of an existing period:

```bash
curl -X PATCH http://localhost:8080/api/periods/7 \
  -H "Content-Type: application/json" \
  -d '{"endDate":"2026-10-10"}'
```

Returns `200` with the updated period. The duration includes both dates; ending
on the start date gives one day. Missing dates or an end before the start return
`400`; periods not belonging to the demo patient return `404`. The update persists
the duration without creating a new period or changing symptom records.

## Database migrations

Database schema changes are managed with Flyway and run automatically when the backend starts.
The first migration creates a technical `database_status` table used by the health endpoint.

To inspect the applied migrations:

```bash
docker exec cicla-postgres psql -U cicla -d cicla -c "select * from flyway_schema_history;"
docker exec cicla-postgres psql -U cicla -d cicla -c "select * from database_status;"
```

## Symptoms API (HU04.1)

Symptoms use the same demo patient (`id = 1`) as periods. Each record stores a date
and a symptom as free text (1–100 characters, trimmed). Several symptoms can be
registered on the same date; a period is not required.

```bash
curl -X POST http://localhost:8080/api/symptoms \
  -H "Content-Type: application/json" \
  -d '{"date":"2026-10-08","symptom":"Dolor de cabeza"}'
curl 'http://localhost:8080/api/symptoms?date=2026-10-08'
curl http://localhost:8080/api/symptoms
```

POST returns `201` with `id`, `patientId`, `date`, and `symptom`. Missing/invalid
dates, blank symptoms, or text longer than 100 characters return `400`.
GET returns records newest first, optionally filtered by date. Migration V4 adds
the symptoms table without changing saved periods.

## Patient registration (HU01.1)

`POST /api/auth/register` creates a patient and credentials atomically. Example:

```bash
curl -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"firstName":"Ana","lastName":"Pérez","email":"ana@example.com","birthDate":"2000-03-15","password":"example-password"}'
```

Returns `201` with `id`, `firstName`, `lastName`, `email`, `birthDate`, and
`status: "PENDING_VERIFICATION"`. No session or access token is issued.
Names are trimmed (1–100 characters); email is trimmed and lowercased (up to
254 characters, with a conventional dotted domain). Birth date must be a real
ISO date on or before today in Buenos Aires; no minimum age is required. Passwords
must contain 8–128 characters and cannot consist solely of whitespace. Password
whitespace is preserved, and only a salted PBKDF2 hash is persisted, using
PBKDF2-HMAC-SHA256 with a 16-byte random salt and 600,000 iterations. New hashes
include `{pbkdf2-sha256-600k}` so the parameters are identifiable. Existing
unprefixed Spring 5.8 hashes remain verifiable; they cannot be strengthened
without the original password (a future login can rehash them). A small local
blocklist rejects common passwords, case-insensitively for screening only.
It is not a complete database of leaked passwords.

Validation failures return `400` with `code`, `message` and `fieldErrors`, keyed
by request field name. Invalid JSON/date formats use `INVALID_REQUEST`.
Duplicate emails return `409` with `EMAIL_ALREADY_EXISTS` and an email field
error. The unique database constraint handles concurrent requests; unsuccessful
registrations roll back both inserts.

Registration requests are limited to 5 per IP per 15 minutes and 100 globally
per minute, including invalid requests. Rejections return `429`, code
`RATE_LIMITED`, empty `fieldErrors` and `Retry-After` seconds. Responses use
`Cache-Control: no-store`. Limits are configurable through
`cicla.registration.per-ip-limit` and `cicla.registration.global-limit`.
The bounded limiter lives in memory, resets on restart and is per backend
instance. It uses the direct peer address and ignores forwarded headers. Behind
a proxy or across multiple instances, configure trusted client IP handling and
shared rate limits at the gateway before exposing the service.

### HTTPS configuration

The local debug demo uses HTTP. Flutter release builds refuse to submit
registration credentials to a non-HTTPS URL. For direct backend TLS, activate
`SPRING_PROFILES_ACTIVE=tls` and supply `TLS_KEY_STORE` (Spring resource location,
e.g. `file:/run/secrets/cicla.p12`) and `TLS_KEY_STORE_PASSWORD` through deployment
secrets. The PKCS12 keystore must contain a private key and valid certificate
matching the API hostname; port defaults to 8443 (`TLS_PORT` overrides it).
TLS 1.2 and 1.3 are enabled. Missing certificate configuration prevents startup.
Build Flutter with `--dart-define=API_BASE_URL=https://<api-host>:8443`.
No production certificate is bundled or installed by this change. This TLS
profile does not complete authentication or make the demo clinical endpoints
suitable for real patients.

The minimum remains the agreed 8 characters; before production, review a
15-character minimum without MFA and add a maintained compromised-password
blocklist. The existing duplicate-email response reveals whether an email is
registered, as required by this story; review that tradeoff with the verification
flow. Never send passwords to a third-party checking service in plain text.

Migration V5 preserves the demo patient and existing periods/symptoms, generates
new IDs above all existing patient IDs, adds birth dates and a separate
`patient_accounts` table. `email_verified_at` remains null for new accounts.
Email verification (HU01.2), login (HU01.3), recovery (HU01.4) and logout (HU01.5)
are separate future increments of RF01 from the first-cycle report. This
increment does not complete RF01 or RNF01/RNF02: the existing period/symptom
endpoints remain a local demo for patient 1 and must not be used for real
patient data or exposed as the registered patient's personal space.

The registration PostgreSQL integration tests use Testcontainers and require
Docker to be running. They test persistence, transaction rollback, concurrent
email uniqueness and migration over existing data. On Docker Desktop for macOS,
if auto-detection fails, run:

```bash
DOCKER_HOST="unix://$HOME/.docker/run/docker.sock" ./mvnw test
```
