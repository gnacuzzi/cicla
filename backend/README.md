# Cicla Backend

Backend API for Cicla, built with Java 21, Spring Boot and PostgreSQL.

## Backend modules

`pom.xml` is the parent Maven project. Each layer has its own module, POM and
source/test directories:

| Module | Responsibility |
| --- | --- |
| `model` | Domain records, business exceptions and period date rules; no Spring, JDBC or HTTP dependencies. |
| `interfaces` | Service, DAO, password hashing and email contracts; depends only on `model`. |
| `persistence` | JDBC implementations and the existing Flyway migrations. |
| `services` | Business use cases and transaction boundaries; depends on contracts and domain types. |
| `webapp` | REST controllers, request/response DTOs, authentication filters, SMTP/password adapters and Spring Boot configuration. |

Packages remain grouped by feature (`auth`, `period`, `symptom`, `health`) inside
each layer. Services never import persistence implementations or web DTOs.
Controllers obtain the patient from the authenticated session and pass that
identity to services; it is not selected from request data.

Only `webapp` produces an executable Spring Boot JAR:
`webapp/target/cicla-webapp-0.0.1-SNAPSHOT.jar`. Docker and the local launcher
build all five modules before starting this application.

## Requirements

- Docker and Docker Compose v2.20 or newer, with Linux containers
- Python 3.9 or newer for the automatic launcher
- Java 21 only when running Maven directly outside Docker

## Run with Docker (recommended)

From this directory:

```bash
python3 ../scripts/dev.py backend
```

On Windows, use `py -3 ../scripts/dev.py backend`. The Docker build uses the pinned
Java 21 image and Maven wrapper, runs the unit tests and packages the app.
Integration tests need access to Docker and run separately with `./mvnw test`
on the host, rather than inside the image build.
Compose waits for PostgreSQL before starting the backend, then waits for API health.
Flyway creates and migrates the schema without manual SQL commands.

Stop services while keeping data:

```bash
python3 ../scripts/dev.py stop
```

The root README describes starting Flutter together with these services.

## Run locally with Java and Maven

The local launcher loads `backend/.env`. Docker Compose also forwards the SMTP
profile, credentials, sender, and email link origins from that file to the backend
container. After editing `.env`, recreate the container; restarting alone keeps
its previous environment. With no configured profile, both launchers use local defaults.

```bash
cd backend
./scripts/run_local.sh
```

The script starts local PostgreSQL with Docker Compose, loads `.env` if present,
validates required SMTP/TLS variables for the active profiles and runs Maven.
Docker must be running and Java 21 installed. Without `.env`, environment
variables and the local defaults are used. The script works from any directory;
the path above assumes the current directory is `backend/`.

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

Local defaults are defined in `webapp/src/main/resources/application.yml` and `docker-compose.yml`.

The default local database connection is:

- URL: `jdbc:postgresql://127.0.0.1:55432/cicla`
- Username: `cicla`
- Password: `cicla`

These values can be overridden with:

- `SPRING_DATASOURCE_URL`
- `SPRING_DATASOURCE_USERNAME`
- `SPRING_DATASOURCE_PASSWORD`

Expired database sessions are removed by a bounded scheduled job. It is enabled
by default, starts five minutes after application startup, runs one day after
the previous execution finishes, and deletes at most 10 batches of 500 rows per
run. Each batch locks only its selected expired rows, so concurrent application
instances can share the cleanup safely. Valid sessions are never selected.

The schedule and workload can be adjusted with:

- `SESSION_PURGE_ENABLED` (`true` by default)
- `SESSION_PURGE_INITIAL_DELAY` (`PT5M` by default)
- `SESSION_PURGE_FIXED_DELAY` (`P1D` by default)
- `SESSION_PURGE_BATCH_SIZE` (`500` by default)
- `SESSION_PURGE_MAX_BATCHES` (`10` by default)

Delays use ISO-8601 duration syntax. Set `SESSION_PURGE_ENABLED=false` to disable
the job for a specific process. Successful runs only log the number of deleted
rows; tokens and patient identities are never logged.

Do not commit real environment files or credentials. Use local environment variables or
deployment secrets for non-local values.

## Tests

```bash
cd backend
./mvnw test
```

## API errors and concurrent analysis edits

JSON errors use the single `ApiError(code, message, fieldErrors)` envelope.
Validation, binding and domain failures preserve stable codes; protected `401`
responses include `WWW-Authenticate: Bearer`. Clients should branch on status and
code rather than matching translated messages.

Blood-analysis update and confirmation requests must include the `version` returned
by the latest read. Each successful write increments it atomically. If another
write already changed the record, the stale request returns
`409 STALE_ANALYSIS_VERSION` and does not overwrite the newer state.

## Outgoing email configuration (HU01.2)

The optional `smtp` profile configures Spring's `JavaMailSender` for Gmail SMTP
on port 587. STARTTLS is mandatory, server certificate identity is checked, and
connection/read/write timeouts are five seconds. Mail debug logging is disabled.
Tests use a mocked mail transport and do not need SMTP credentials. Local end-to-end registration and verification require SMTP.

For development, create a dedicated Gmail account for Cicla. Enable two-step
verification and generate an app password named `Cicla backend` at
[Google App Passwords](https://myaccount.google.com/apppasswords). Use the app
password, not the normal Google account password. Some organization accounts or
Advanced Protection settings do not offer app passwords; see
[Google's requirements](https://support.google.com/mail/answer/185833).

Create `backend/.env` locally using the variables listed in the root README's
email setup section. Fill `MAIL_USERNAME`, `MAIL_PASSWORD` and `MAIL_FROM`.
For Gmail, use the same mailbox as username and sender. Set
`SPRING_PROFILES_ACTIVE=smtp` (or `tls,smtp` if also using the direct TLS profile).
Never commit the `.env` file or share the app password.
From `backend/`, launch with the local script:

```bash
./scripts/run_local.sh
```

The script loads `.env` automatically without displaying credentials and reports
missing variables or placeholder values before startup. It rejects spaces in
Gmail app passwords. `.env` values override matching inherited environment
variables. Running Maven directly does not load `.env`. To launch manually from
`backend/`, first run `./mvnw -DskipTests install`, then
`./mvnw --projects webapp spring-boot:run`.

The file uses shell assignment syntax. Enter the 16-character app password
without Google's display spaces, or quote values containing spaces. Credentials
stay on the backend; Flutter never receives them. For a deployment, provide
these variables through the platform's secrets manager instead of a file.

`MAIL_HOST` and `MAIL_PORT` can be changed for another authenticated STARTTLS SMTP
provider. `MAIL_FROM` defaults to `MAIL_USERNAME` if omitted. The SMTP profile
requires credentials; it does not send a test email or contact SMTP on startup.
The profile enables the registration verification email described below.
Gmail is intended here for project testing; production mail
delivery and sender-domain configuration need a separate deployment decision.

## Periods API

All period operations require a valid Bearer session. The patient ID comes exclusively
from the authenticated identity; no patient ID parameter can select another account.

Register a period start date:

```bash
curl -X POST http://localhost:8080/api/periods \
  -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"startDate":"2026-10-07"}'
```

Load saved starts for the calendar (ordered by date, newest first):

```bash
curl -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" http://localhost:8080/api/periods
```

This returns an array with `id`, `patientId`, `startDate`, `durationDays`, and `endDate`
for each registration. HU03.2 assigns five days automatically when creating a period;
the end date includes the start date (October 8 through October 12, for example).
The request still only needs `startDate`; duration is assigned by the backend.

The current mobile editor reconciles the complete history atomically with
`PUT /api/periods`:

```bash
curl -X PUT http://localhost:8080/api/periods \
  -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"periods":[{"startDate":"2026-10-07","endDate":"2026-10-11"}]}'
```

The body contains the final non-overlapping ranges for the authenticated patient.
The service locks that patient, validates every range and applies creates, updates,
merges and deletions in one transaction. The response is the complete saved list.
Empty lists are valid; null entries, overlaps, reversed ranges and future starts
return `400`. Individual POST, PATCH and DELETE routes remain available for
compatible clients and apply the same future/overlap rules.

Migration V3 adds the persisted duration and gives existing registrations five days.

HU03.3 updates the last day of an existing period:

```bash
curl -X PATCH http://localhost:8080/api/periods/7 \
  -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"endDate":"2026-10-10"}'
```

Returns `200` with the updated period. The duration includes both dates; ending
on the start date gives one day. Missing dates or an end before the start return
`400`; periods not belonging to the authenticated patient return `404`. The update persists
the duration without creating a new period.

HU03.4 also accepts `{"startDate":"2026-10-08"}` or both `startDate` and
`endDate` in the same PATCH request. Omitted dates retain their saved value.
A start correction keeps the end date and recalculates the inclusive duration.
Empty requests and reversed ranges return `400`. Single-day periods are valid.

HU03.5 deletes a period with `DELETE /api/periods/{id}` (Bearer session required),
returning `204`, or `404` for a missing period or one owned by another patient.

Symptoms are registered by date independently of periods. Replacing, correcting,
merging or deleting periods therefore preserves every symptom, including symptoms
on dates removed from a period. Period changes remain transactional and isolated
to the authenticated patient.

## Recent completed cycles (HU05.1 / SCRUM-29)

`GET /api/cycles/recent` returns up to three completed menstrual cycles, newest
first, using the authenticated patient's period history. A cycle starts on a
menstruation start date and ends on the day before the next distinct start date.
The current cycle is excluded. Menstruation duration does not determine cycle end.

```bash
curl -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" http://localhost:8080/api/cycles/recent
```

Example `200` response:

```json
[
  {"startDate":"2026-09-01","endDate":"2026-09-30"},
  {"startDate":"2026-08-01","endDate":"2026-08-31"},
  {"startDate":"2026-07-01","endDate":"2026-07-31"}
]
```

Three completed cycles require four distinct menstruation start dates. With less
history the endpoint returns the available cycles; with zero or one distinct start
it returns `[]`. Starts after today in Buenos Aires are excluded. Duplicate starts
do not create extra cycles. A start today closes the previous cycle yesterday.

Patient identity comes only from the Bearer session; `patientId` and `limit` query
parameters do not alter this fixed scope. Missing or invalid sessions return `401`.
The endpoint is read-only, preserves the session and derives dates on every request,
so corrections and deletions of periods are reflected without a migration or a
separate cycle table. Controller, service interface, implementation and model are
grouped under the `cycle` feature, reusing `PeriodDao` for patient-scoped reads.

## Cycle symptoms and frequency (HU05.2 / SCRUM-30, HU05.3 / SCRUM-31)

`GET /api/cycles/{startDate}/symptoms` returns the authenticated patient's symptoms
and frequencies for a cycle identified by its actual period start date. The server
derives its end from the following distinct period start, regardless of bleeding
duration. The last cycle remains open: `endDate` is `null` and `throughDate` is today
in Buenos Aires. Future symptoms are excluded from that ongoing cycle.

```bash
curl -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" \
  http://localhost:8080/api/cycles/2026-09-01/symptoms
```

Example `200` response:

```json
{
  "startDate": "2026-09-01",
  "endDate": "2026-09-30",
  "throughDate": "2026-09-30",
  "symptoms": [
    {"id": 9, "patientId": 1, "date": "2026-09-02", "symptom": "Cansancio"}
  ],
  "frequencies": [{"symptom": "Cansancio", "days": 1}]
}
```

Frequency counts distinct days per symptom, combining whitespace and case
differences with the same normalization used for duplicate validation. Legacy
duplicates on one day do not inflate counts and are not deleted. Results are
ordered by descending days, breaking ties by normalized symptom name; the display
label uses the latest matching record. Symptoms retain descending date/ID order.
A valid cycle without symptoms returns empty `symptoms` and `frequencies` arrays.

The start must belong to the authenticated patient's history on or before today.
Unknown, foreign or future starts return `404`; malformed dates return `400`.
Missing or invalid sessions return `401`. Patient IDs and custom end-date query
parameters cannot expand the range or change the patient. Successful reads and
recoverable errors preserve the session.

The cycle service reuses `PeriodDao` and a parameterized patient/date-range query
in `SymptomDao`. A read-only repeatable-read transaction keeps boundaries and
records in one database snapshot. Every request reflects saved period/symptom
edits and deletions; no migration, summary table or client-side ranking is needed.

## Database migrations

Database schema changes are managed with Flyway and run automatically when the backend starts.
The first migration creates a technical `database_status` table used by the health endpoint.
The unchanged migration files live in `persistence/src/main/resources/db/migration`
and are available on the application's runtime classpath.

To inspect the applied migrations:

```bash
docker compose exec postgres psql -U cicla -d cicla -c "select * from flyway_schema_history;"
docker compose exec postgres psql -U cicla -d cicla -c "select * from database_status;"
```

## Contraceptive method persistence (HU06.1 / SCRUM-32)

Stage 1 introduces migrations V17 and V18, without changing existing patient or
clinical records. `contraceptive_methods` offers the ordered catalog: Pastillas,
Anillo vaginal, DIU, Implante, Inyectable, Parche, Sin método anticonceptivo and Otro.
Stable codes identify options independently of their Spanish labels. V18 retires
Preservativo from the selector (`active = false`) while retaining its catalog code
and any historical references. This is a product scope choice, not a medical
classification of the method.
V19 updates the `NONE` display label to “Sin método anticonceptivo”, retaining
its code and all existing selections.

`patient_contraceptive_history` stores the patient, selected method, optional
`method_name` (brand, product name or variant), selection timestamp and optional
end timestamp. V18 renames V17's `custom_method` column without losing its values.
A change of name can create a new history entry even when `method_code` stays
unchanged, such as switching between two pill names.
These timestamps describe when a selection was recorded/replaced; they do not
claim a clinical start or stop date of contraceptive use.

An open entry (`ended_at IS NULL`) is the current selection. A partial unique
index permits at most one current entry per patient; closed entries remain in
history. Foreign keys reject unknown patients or method codes. End timestamps
cannot precede selection timestamps. Named methods accept an optional trimmed,
nonblank name of up to 100 characters; `OTHER` requires it and `NONE` rejects it.
These are patient-entered names, not a drug catalog or inferred formulations.

Existing and newly registered patients have no entry until they explicitly
choose an option. Missing information is distinct from selecting `NONE` (No uso
anticonceptivos). No default contraceptive method is assigned by this migration.

PostgreSQL integration tests verify the catalog, patient separation, current-entry
uniqueness, date and name constraints, changes of name within the same method,
transactional replacement rollback, and upgrades from V16/V17 while preserving
personal records and previously saved names.

Stage 2 adds `ContraceptiveDao` under `interfaces/contraception`, its JDBC
implementation under `persistence/contraception`, and the separate
`ContraceptiveMethod`/`ContraceptiveSelection` model records. The DAO offers:

- Active catalog options ordered by their configured position.
- Lookup by method code, including retired definitions for historical display.
- The current selection and full history scoped by patient, newest first.
- Atomic current-selection replacement, retaining previous entries and names.

`replaceCurrent` locks the patient's row even for the first selection, requires
an active catalog option and closes/inserts within one Spring transaction. An
identical method code and name returns the existing entry without changing its
ID or date; changing only the name creates history. Missing patients and unknown
or retired methods return empty without closing the current selection. Invalid
name constraints roll back the entire replacement.

Selection timestamps come from PostgreSQL after obtaining the patient lock;
the same instant closes the old entry and opens the new one. They are recording
timestamps, not clinical dates. Queries bind parameters and never change another
patient's records.

DAO integration tests invoke the Spring-managed transactional implementation
against PostgreSQL, covering rollback, patient isolation and concurrent first
or identical selections.

Stage 3 adds `ContraceptiveService` under `interfaces/contraception` and
`ContraceptiveServiceImpl` under `services/contraception`. The service exposes
the available catalog, the current selection, history and selection changes.
All patient-specific operations require a positive patient ID; missing current
information remains empty rather than assuming `NONE`.

Selection validation uses the catalog as the source of available methods,
including rejecting retired options. Codes are trimmed and uppercased; names
have surrounding/repeated whitespace removed while preserving case, accents
and punctuation. Optional blank names become absent. Names have a maximum of
100 Unicode characters, and remaining control characters are rejected. `OTHER`
requires a name; `NONE` rejects a nonblank name.

Invalid selection data raises `ContraceptiveValidationException` with errors
keyed by `methodCode`/`methodName`, before any write. Valid selections use the
DAO's atomic replacement and duplicate protection without inventing IDs, dates
or history in the service. A missing patient or method retired before the save
returns empty; persistence failures propagate instead of claiming success.
The service has a transactional save boundary, joining the DAO transaction.

Service tests cover normalization, required/optional names, Unicode length,
catalog availability, patient scope, empty state and persistence failures.
Stage 4 adds `ContraceptiveController` and separate request/response DTOs under
`webapp/contraception`. All routes require a valid bearer session:

| Method | Route | Response |
| --- | --- | --- |
| GET | `/api/contraception/methods` | `200`, ordered active options (`code`, `displayName`) |
| GET | `/api/contraception/current` | `200`, current selection; `204` if never selected |
| GET | `/api/contraception/history` | `200`, current and previous selections, newest first; `[]` when empty |
| PUT | `/api/contraception/current` | `200`, saved selection, including identical repeated selections |

Example selection body:

```json
{"methodCode":"PILL","methodName":"Nombre o variante"}
```

`methodCode` is required on every PUT. `methodName` is optional except for
`OTHER`; omitting it clears the name on the new selection. `NONE` is an explicit
selection with a `200` response, distinct from the initial `204` state.
Selection responses expose `id`, `patientId`, `methodCode`, `methodDisplayName`,
nullable `methodName`, `methodActive`, ISO-8601 `selectedAt`, nullable `endedAt`
and `current`. Retired methods remain readable in history.

Patient identity always comes from the session. Client-supplied IDs and timestamps
are ignored. A repeated identical selection preserves its ID and timestamp;
changing the method or name atomically retains the previous entry in history.
No period or symptom is modified.

Invalid fields return `400` with `code: VALIDATION_ERROR`, a Spanish `message`
and `fieldErrors` keyed by `methodCode`/`methodName`. Unreadable or missing JSON
returns `400` with `code: INVALID_REQUEST`. If the patient disappears or the
method becomes unavailable during the save, the API returns `404` with
`code: SELECTION_UNAVAILABLE`, allowing the client to reload options.
Missing/invalid sessions return `401`. Validation and persistence errors do not
revoke a valid session; failed writes roll back the complete replacement.

Controller tests verify HTTP contracts and delegation. Real HTTP/PostgreSQL
tests verify normalization, history, idempotency, isolation, authentication,
rollback on persistence failure and retry with the same session.
The Flutter integration is available under **Perfil → Anticonceptivos**, with
separate current/history and selection screens. It loads this catalog, preserves
selection drafts on recoverable errors and refreshes current/history after save.

```bash
./mvnw -pl persistence -am test
./mvnw -pl services -am test
./mvnw test
```

## Symptoms API (HU04.1, HU04.4, HU04.5)

Symptoms require the same authenticated patient identity as periods. Each record stores a date
and a symptom as free text (1–100 characters, trimmed, with repeated whitespace
collapsed). Several different symptoms can be registered on the same date; a
period is not required. The same patient cannot register the same symptom twice
on one date, ignoring case and whitespace differences. POST and PATCH return
`409` with `{"code":"DUPLICATE_SYMPTOM"}` on conflict, preserving the session.
The same symptom is allowed on different dates and for different patients.
Duplicate checks and writes share a transaction that locks the authenticated
patient's row, preventing concurrent creates or edits from introducing duplicates.
No migration or deletion of previously registered duplicate data is performed.

```bash
curl -X POST http://localhost:8080/api/symptoms \
  -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"date":"2026-10-08","symptom":"Dolor de cabeza"}'
curl -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" 'http://localhost:8080/api/symptoms?date=2026-10-08'
curl -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" http://localhost:8080/api/symptoms
```

POST returns `201` with `id`, `patientId`, `date`, and `symptom`. Missing/invalid
dates, blank symptoms, or text longer than 100 characters return `400`.
GET returns records newest first, optionally filtered by date. Migration V4 adds
the symptoms table without changing saved periods.

HU04.4 updates only the symptom text, preserving the record's ID, patient, date,
and creation timestamp:

```bash
curl -X PATCH http://localhost:8080/api/symptoms/9 \
  -H "Authorization: Bearer $CICLA_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"symptom":"Náuseas"}'
```

PATCH returns `200` with the updated record. The same text normalization and
1–100 character validation as POST applies; missing, null, blank or oversized
text returns `400`. The request contains only `symptom`; it cannot change the date.

HU04.5 deletes exactly one symptom by ID:

```bash
curl -X DELETE http://localhost:8080/api/symptoms/9 \
  -H "Authorization: Bearer $CICLA_ACCESS_TOKEN"
```

DELETE returns `204` with no body. PATCH and DELETE both return `404` for an
unknown record or one owned by another patient. Deletion does not modify periods
or other symptoms, including duplicate symptoms on the same date. Both operations
require a valid Bearer session and preserve that session.

## Patient registration (HU01.1)

`POST /api/auth/register` creates a patient and credentials atomically. Example:

```bash
curl -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"firstName":"Ana","lastName":"Pérez","email":"ana@example.com","birthDate":"2000-03-15","password":"example-password"}'
```

Returns `201` with `id`, `firstName`, `lastName`, `email`, `birthDate`, and
`status: "PENDING_VERIFICATION"` and `verificationEmailSent`. No session or
access token is issued. With `smtp` active, patient, account and verification-token
digest commit together before the server attempts the initial email. The HTTP
request still waits for that attempt. If SMTP fails, the account remains created:
`201`, `PENDING_VERIFICATION`, `verificationEmailSent: false`. The patient can use
resend instead of registering again. `true` means the transport returned
successfully, not guaranteed inbox delivery. Without SMTP, local development
still creates pending accounts with `verificationEmailSent: false`, without
issuing an unsendable token; the app does not claim that a message was sent.
Names are trimmed (1–100 characters); email is trimmed and lowercased (up to
254 characters, with a conventional dotted domain). Birth date must be a real
ISO date on or before today in Buenos Aires; no minimum age is required. Passwords
must contain 8–128 characters and cannot consist solely of whitespace. Password
whitespace is preserved, and only a salted PBKDF2 hash is persisted, using
PBKDF2-HMAC-SHA256 with a 16-byte random salt and 600,000 iterations. New hashes
include `{pbkdf2-sha256-600k}` so the parameters are identifiable. Existing
unprefixed Spring 5.8 hashes remain verifiable; they cannot be strengthened
without the original password; a successful verified login now rehashes them. A small local
blocklist rejects common passwords, case-insensitively for screening only.
It is not a complete database of leaked passwords.

Validation failures return `400` with `code`, `message` and `fieldErrors`, keyed
by request field name. Invalid JSON/date formats use `INVALID_REQUEST`.
Duplicate emails return `409` with `EMAIL_ALREADY_EXISTS` and an email field
error. The unique database constraint handles concurrent requests. Database
failures roll back patient, account and token together; a later SMTP failure does not.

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

Local debug builds support HTTP. Flutter release builds refuse to send registration,
login or personal API credentials to a non-HTTPS URL. For direct backend TLS, activate
`SPRING_PROFILES_ACTIVE=tls` and supply `TLS_KEY_STORE` (Spring resource location,
e.g. `file:/run/secrets/cicla.p12`) and `TLS_KEY_STORE_PASSWORD` through deployment
secrets. The PKCS12 keystore must contain a private key and valid certificate
matching the API hostname; port defaults to 8443 (`TLS_PORT` overrides it).
TLS 1.2 and 1.3 are enabled. Missing certificate configuration prevents startup.
Build Flutter with `--dart-define=API_BASE_URL=https://<api-host>:8443`.
No production certificate is bundled or installed. Deploy behind HTTPS or use
this TLS profile; authentication alone does not provide transport encryption.

The minimum remains the agreed 8 characters; before production, review a
15-character minimum without MFA and add a maintained compromised-password
blocklist. The existing duplicate-email response reveals whether an email is
registered, as required by this story; review that tradeoff with the verification
flow. Never send passwords to a third-party checking service in plain text.

Migration V5 preserves the demo patient and existing periods/symptoms, generates
new IDs above all existing patient IDs, adds birth dates and a separate
`patient_accounts` table. `email_verified_at` remains null for new accounts.
Email verification (HU01.2) is described below. Login (HU01.3) protects clinical
endpoints and isolates each patient's data, following RNF01/RNF02. Recovery
(HU01.4) uses expiring single-use links without disclosing whether an account
exists; logout (HU01.5) revokes the current session. Existing demo records are
preserved in PostgreSQL but have no public application access.

The registration PostgreSQL integration tests use Testcontainers and require
Docker to be running. They test persistence, transaction rollback, concurrent
email uniqueness and migration over existing data. On Docker Desktop for macOS,
if auto-detection fails, run:

```bash
DOCKER_HOST="unix://$HOME/.docker/run/docker.sock" ./mvnw test
```


## Email verification (HU01.2)

With `SPRING_PROFILES_ACTIVE=smtp`, each successful registration sends a Cicla
HTML email with a text alternative and a **Verificar email** button. The palette
and typography match the app. The sender is configured via `MAIL_FROM`.

Set `VERIFICATION_BASE_URL` to the backend's public origin, for example
`https://api.cicla.example`. It must be HTTPS; HTTP is only permitted on loopback
for the local development. URLs are never built from request Host/forwarded headers.
The default `http://127.0.0.1:8080` works when the email is opened on the computer
running the backend. It will not work from a separate phone. SMTP encryption
protects delivery to the mail provider; the verification site's HTTPS is configured
separately. Reverse proxies must avoid logging token query strings or form bodies.

Migration V6 adds a verification row per account. Each token contains 32 bytes
from `SecureRandom`, is URL-safe, expires in 24 hours, and is stored only as a
SHA-256 digest. Opening `GET /verify-email?token=...` displays a styled confirmation
page without consuming the token, so automatic email link scanners do not verify
accounts. Pressing the page's button sends `POST /verify-email` as a form and
atomically marks the token used and sets `patient_accounts.email_verified_at`.
Concurrent confirmations consume it once. Results include verified, already used,
expired (`410` on POST), and invalid (`400` on POST). Pages have no external assets,
use `no-store`, `no-referrer` and a restrictive CSP. No session is issued on verification; the patient must return to Cicla and log in
before accessing clinical data.

`POST /api/auth/resend-verification` accepts `{"email":"ana@example.com"}` and
returns `202` with the same message whether the account is unknown, verified,
cooling down or pending. Pending accounts may receive a new link after a
60-second cooldown; new links invalidate old links. The registration confirmation
screen offers resend whether or not the initial send succeeded. Expired/invalid web pages
also offer an email form (`POST /verify-email/resend`). These routes share the
existing IP/global registration rate limits. Unknown accounts are not emailed.
Response bodies are generic, but synchronous SMTP work can still expose timing
differences; stronger enumeration defenses and distributed limits remain production
work.

Initial SMTP failures are reported only through `verificationEmailSent: false`
on the successful creation response, without provider details. Registration uses
an explicit `TransactionTemplate` for account/token persistence; the outer
registration method and initial delivery reject an ambient transaction with
`Propagation.NEVER`. Token preparation requires the registration transaction
(`MANDATORY`). Thus DB rollback or commit failure prevents delivery, and SMTP
runs without a bound DB connection or account lock. The prepared email is held
only in memory with a redacted `toString`, never in a response, log or outbox.

The existing 60-second resend cooldown starts when the token is saved, including
an initial failed send. Retry after that interval; a new link replaces the old
one. A crash after DB commit and before sending can leave a pending account
without an email; explicit resend recovers it, without guaranteed queued delivery.
Without SMTP no token/cooldown is reserved.

M-13 step 06 extends the same explicit `TransactionTemplate` boundary to
verification resend and password-reset requests. Both outer methods use
`Propagation.NEVER`: account lock, latest cooldown read and token replacement
run inside the template; SMTP starts only after commit and resource cleanup.
There is no annotated self-call relied on to end a transaction.

A successful reservation replaces the prior token immediately, even if SMTP
fails or the process stops before sending. The new token and its 60-second
cooldown remain saved. There is no restoration of the prior link. After 60
seconds, explicitly request another email; it creates a fresh token and cooldown.
Expiration remains 24 hours for verification and 30 minutes for reset, measured
from reservation, not from completion of delivery. No cleartext token/link is
persisted, queued or logged; email payloads exist only in memory with redacted
representations.

API requests return their existing generic `202` for eligible, unknown,
already-verified (verification only), cooling-down and failed-SMTP cases. Bodies
and status do not disclose account existence or transport failure; acknowledgement
does not promise inbox delivery. Web verification resend likewise keeps its
generic `200`, and web reset requests keep generic `202`. An absent mailer still
returns global `503 MAIL_NOT_CONFIGURED`. Database/commit failures do not send
mail and roll back the reservation, preserving the previous token/cooldown.

SMTP completion never updates DB state. A slow older email may arrive after a
newer request or after its token was consumed, but cannot restore its old token,
reset cooldown or overwrite the current token/consumption. Only the most recently
reserved token is valid; mailbox arrival order is not authoritative. A process
crash after commit has no automatic delivery guarantee and recovers through the
same explicit retry. Synchronous SMTP can still affect response timing; this is
not a guarantee against timing-based enumeration.
Flutter allows 30 seconds for registration/resend to accommodate bounded SMTP
operations. Without SMTP, resend returns `503 MAIL_NOT_CONFIGURED`.

The verification integration tests use real PostgreSQL and a mocked mail transport;
they cover token hashing, expiry, one-time and concurrent use, GET safety, resend
cooldown/replacement (including concurrent resends), committed registration after
initial SMTP failure, subsequent recovery, local mode without SMTP, rollback at
DB commit without sending, and a slow initial send that holds no DB transaction
or account lock. Recovery integration tests cover both verification/reset:
failed SMTP followed by recovery, abandoned committed reservation, exact cooldown,
concurrent requests without holding the account lock during mail, delayed old
success/failure after a newer token is consumed, expiration/single use and commit
failure before delivery. Existing JDBC login/reset races and session revocation
remain covered. Mailer tests check MIME HTML/text alternatives, escaping and
sanitized errors.


## Patient login and persistent sessions (HU01.3)

`POST /api/auth/login` accepts `email` and `password`. Email is stripped and
lowercased; passwords are never trimmed. Missing fields, invalid email, emails
longer than 254 characters and passwords longer than 128 return `400` with
`code`, `message` and `fieldErrors`. Login does not enforce registration's
minimum length or common-password policy against previously created accounts.

Successful verified login returns `200`:

```json
{
  "accessToken": "<opaque-credential>",
  "tokenType": "Bearer",
  "expiresAt": "2026-11-09T12:00:00Z",
  "patient": {
    "id": 42,
    "firstName": "Ana",
    "lastName": "Pérez",
    "email": "ana@example.com",
    "birthDate": "2000-03-15",
    "status": "VERIFIED"
  }
}
```

Unknown email and incorrect password share `401 INVALID_CREDENTIALS` and
`El email o la contraseña son incorrectos.` Unknown accounts still perform a
password comparison against a dummy hash. Correct passwords on pending accounts
return `403 EMAIL_NOT_VERIFIED`; no session is created. Verified successful
login upgrades legacy password hashes using the existing PBKDF2 encoder.

Use `Authorization: Bearer <accessToken>` for `GET /api/auth/me` and every
period/symptom operation. `/me` returns `patient` and `expiresAt`, without a new
credential. API examples above assume `CICLA_ACCESS_TOKEN` was assigned the
login response's credential locally; never commit or share it. A missing,
malformed or expired credential returns structured `401 SESSION_EXPIRED`.
Editing another patient's period returns `404`; listing only returns own records.
Patient 1's old demo records remain in the database and have no public bypass.

Login and `/me` also return `patient.age`: completed years calculated from the
stored birth date using the configured Buenos Aires clock, or `null` when no
birth date is recorded. The value is recalculated on every request and is not
stored in the database. For February 29 births, it increases on March 1 in
non-leap years. `/me` always uses the authenticated patient's ID.

### Profile editing (SCRUM-16)

`PATCH /api/auth/me` requires the same Bearer credential and accepts all three
editable fields: `firstName`, `lastName`, and ISO `birthDate` (`YYYY-MM-DD`).
Names are trimmed and must contain 1–100 characters. Birth date must be a valid
date from year 1 through today according to the Buenos Aires clock.
Success returns `200` with the updated patient (`id`, names, email, birth date,
status, and recalculated `age`). Invalid fields return `400` with `fieldErrors`;
missing or expired credentials return `401`. The server chooses the patient ID
from the authenticated session. Email, password, sessions, and clinical records
are preserved. Flutter provides a pencil beside each editable profile field;
each form edits only the selected value, retaining the other profile values.
Entered values remain when saving fails; cancelling discards unsaved edits.

V7 creates `patient_sessions`, storing only SHA-256 digests of credentials made
from 32 cryptographically random bytes, together with the account, creation
and expiry timestamps. The absolute lifetime defaults to 30 days and is
configurable as `cicla.session.duration` (`CICLA_SESSION_DURATION=P30D`).
Requests do not extend it; there is no inactivity timeout or automatic renewal.
Deleting an account cascades its sessions. Spring Security uses a stateless
per-request context, without HTTP sessions, authentication cookies or form login.
CSRF tokens are unnecessary for explicit Bearer headers; CORS only permits
configured localhost development origins. Authentication and clinical responses
use `Cache-Control: no-store`. Do not enable request-body/Authorization logging
in proxies or application middleware.

Login has independent bounded process-local limits: 10 requests per direct IP
per 15 minutes and 100 globally per minute, including rejected credentials.
Configure `cicla.login.per-ip-limit` and `cicla.login.global-limit`; `429 RATE_LIMITED`
includes `Retry-After`. Limits run after CORS so Flutter web can read their errors.
Distributed deployments still require gateway limits/trusted client IP handling.
Password recovery is described below. Closing the app does not revoke the server
credential, which remains valid until expiry. Expired rows are retained;
operational pruning can remove rows whose `expires_at` is in the past.

### Password recovery persistence (HU01.4)

V10 adds `patient_password_resets`, with one token digest per account, creation
and expiry timestamps, and a consumption timestamp. `PasswordResetDao` supports
account lookup with a row lock, token replacement, inspection, and password reset.
The caller must invoke `lockAccount` and `save` in the same transaction, allowing
the service to enforce a resend cooldown using the latest creation timestamp.
Tokens and password hashes must be generated by the service before calling the DAO.

`resetPassword` locks the account, checks that the token is unused and strictly
unexpired, and atomically consumes it, updates the password hash, and deletes all
sessions for that account. Invalid, expired, replaced, or consumed tokens return
`false` without changes. Email verification status is preserved. The JDBC method
has a transaction boundary and joins an existing service transaction when present.
`PasswordResetService` implements request, inspection, and reset. Requests
normalize and validate the email, return no account details, and send only for
existing accounts outside a 60-second cooldown. Both pending and verified
accounts can reset their password; verification is still required for login.
Links contain 32 random bytes encoded as URL-safe Base64, expire in 30 minutes,
and are stored only as SHA-256 digests. Inspection does not consume a token.
Reset enforces registration's 8–128 character and common-password rules without
trimming the password, hashes it through `PasswordHasher`, and delegates to the
atomic DAO operation. Results distinguish pending, reset, used, expired, and
invalid tokens; invalid passwords produce `VALIDATION_ERROR` field errors.

Request uses a short explicit service transaction only for account lock,
cooldown and token replacement, followed by SMTP outside that transaction. A
transport failure preserves the committed replacement and returns the generic
request acknowledgement; retry after 60 seconds. Reset itself remains
transactional, atomically consuming the token, changing the hash and revoking
sessions. SMTP and the database cannot commit atomically. `PasswordResetMailer` is a separate adapter contract; without
an implementation requests return `MAIL_NOT_CONFIGURED`. The link origin is
configured through `cicla.mail.password-reset-base-url`, falling back to the
existing verification origin (default local `http://127.0.0.1:8080`);
production origins require HTTPS. The SMTP profile also accepts
`PASSWORD_RESET_BASE_URL` to override this origin. Synchronous mail
delivery can expose timing differences between known and unknown accounts.
With the existing `smtp` profile, `SmtpPasswordResetMailer` uses the same
`JavaMailSender`, credentials, and sender identity as email verification. Recovery
messages include HTML and plain-text alternatives, an escaped recovery link,
and the 30-minute lifetime. Adapters sanitize SMTP exceptions internally; request services keep the generic acknowledgement on delivery failure.

`POST /api/auth/forgot-password` accepts `{"email":"ana@example.com"}` and
returns `202 PASSWORD_RESET_REQUESTED` with a generic message for existing,
unknown, and cooling-down accounts. Validation errors return `400` with
`fieldErrors`; an absent mailer returns `503 MAIL_NOT_CONFIGURED`. SMTP delivery failure after reservation keeps generic `202`, without rolling back the new token.
`GET /api/auth/reset-password?token=...` inspects a token without consuming it.
`POST /api/auth/reset-password` accepts `token` and `password`, returning
`200 PASSWORD_RESET` after success, `400 INVALID_RESET_TOKEN` for an invalid
or replaced link, or `410 RESET_TOKEN_EXPIRED` / `RESET_TOKEN_USED`. Successful
reset does not issue a session; the patient must log in again. All recovery
responses use `Cache-Control: no-store`.

The public `GET /reset-password?token=...` displays a password form for a valid
token. `POST /reset-password` requires matching `password` and `confirmPassword`
form fields. Errors clear the password fields, and unusable links offer a form
to request a new email via `POST /reset-password/request`. Pages escape dynamic
values, use no external assets, and send `no-referrer`, a restrictive CSP, and
frame protection headers. Opening the email link does not change the password.

All four recovery POST routes share an independent process-local limit of
10 requests per direct IP per 15 minutes and 100 globally per minute. Configure
`cicla.password-reset.per-ip-limit` and `cicla.password-reset.global-limit`.
Rejected requests return `429 RATE_LIMITED` with `Retry-After`; API CORS lets
the local Flutter web client read the error. Recovery routes do not require
an authenticated session.

### Logout (HU01.5)

`POST /api/auth/logout` requires `Authorization: Bearer <accessToken>` and returns
`204 No Content` with `Cache-Control: no-store`. It deletes only the current token
hash from `patient_sessions`; other sessions, patient data, periods and symptoms
remain intact. Subsequent requests using that credential return `401 SESSION_EXPIRED`.
Missing, expired or already revoked credentials also return `401`. Flutter clears
its credential and authenticated routes after success; a connection error allows retry.

Testcontainers login tests cover migration over V6 data, normalized login,
unaltered password whitespace, generic credential failures, pending accounts,
hash upgrades, absolute expiry, CORS and clinical isolation between two accounts.


## PDF processing budgets (M-14, steps 07/08)

Uploads keep the existing 10 MiB byte limit, extension/MIME/signature checks and
password policy. The page limit applies to both blood analyses and other studies;
other studies do not extract text and do not consume extraction budgets.

Configure the following positive integers with Spring properties (for example,
`--cicla.pdf.max-pages=50`). Zero, negatives and nonnumeric values fail startup.
The policy is a framework-free `PdfProcessingLimits` in model, wired by webapp's
`PdfProcessingConfiguration`, which reads property overrides and takes absent values
from `PdfProcessingLimits.DEFAULT`; per-extraction counters live in services.

| Property | Default per document | Enforcement |
|---|---:|---|
| `cicla.pdf.max-pages` | 50 | Page-tree iteration in validation and page visits in extraction. |
| `cicla.pdf.max-characters` | 250000 | Decoded UTF-16 units before PDFBox buffers positions; minimum one per glyph even without Unicode. Independently caps normalized/positioned output, including inserted spaces. |
| `cicla.pdf.max-fragments` | 20000 | Before accumulating each positioned text run. |
| `cicla.pdf.max-cells` | 40000 | Before appending each classified cell, including splits. |
| `cicla.pdf.max-rows` | 10000 | Before accumulating lines, independently in the input/header and assembly passes; non-result lines also count. |
| `cicla.pdf.max-results` | 2000 | Before appending each candidate result, including a second absolute value. Final conversion is one result per row. |

Initial values are intentionally above the existing synthetic fixture set: its
maximum is 5 pages, 8525 decoded units, 440 fragments/cells and 44 results. This
leaves 10x the observed page maximum and roughly 29x the decoded-text maximum;
these are operational defaults, not clinical constraints or a performance claim.
Fixture measurements and generation notes live in the synthetic reports README.

Exceeding a processing limit returns **422** with the existing
`ApiError(code,message,fieldErrors)` envelope and code
`PDF_PROCESSING_LIMIT_EXCEEDED`. The service propagates that rejection instead
of turning it into a FAILED/PARTIAL draft. A rejected new upload saves neither
PDF nor results and does not consume its idempotency key; a later valid upload
can use the key. Accepted uploads/retries preserve original bytes and metadata.
PDDocument/owned outputs close on success and rejection. No PDF is rewritten or
truncated to fit a budget.

Flutter already treats HTTP 422 as a definitive upload rejection: it displays
the server message and allows another document, rather than retrying the rejected
bytes indefinitely. Specific API/widget regressions cover this code for both
upload types. Uncertain network retries retain their existing key/payload rules.

### Time, capacity and isolation

`PdfDocumentProcessor` is the service port for both upload types. Cheap byte/header
checks run in the parent; every new document is opened/validated in a disposable
Java process, with extraction enabled only for blood analyses. The deadline covers
queue wait, JVM startup, full PDF validation/opening, extraction and response reading.
Elapsed time uses an injectable monotonic source (`System.nanoTime`), independently
of the clinical `Clock`. The child receives a snapshot of that clock and its zone.

| Spring property | Default | Valid range |
|---|---:|---|
| `cicla.pdf.workers` | 2 | 1–16 simultaneous jobs/JVMs per backend instance |
| `cicla.pdf.queue` | 2 | 0–64 waiting jobs; zero rejects when all workers are busy |
| `cicla.pdf.timeout-ms` | 15000 | 1–60000 ms, including queue wait |
| `cicla.pdf.worker-heap-mib` | 256 | 64–1024 MiB of Java heap per child |

`PdfProcessingCapacity.DEFAULT` is the single source of defaults. Two workers and
two queue slots admit at most four processing jobs; additional jobs are rejected
immediately. A fixed executor has a bounded queue. A single supervisor checks the
admitted jobs every 10 ms; waiting HTTP threads also enforce their remaining deadline.
An expired job gets no result and its child is forcibly terminated. The worker slot
is reused only after `waitFor` confirms process exit; `Future` cancellation alone
never releases capacity. The request allows up to 2 additional seconds for cleanup.
OS scheduling/termination latency is not an exact millisecond guarantee. A child
that the OS has not reaped keeps its slot; no replacement increases the configured
concurrency. These limits cover application processing, not HTTP body transfer,
database commit latency, aggregate server RSS or OS failure.

The worker is an internal synchronous implementation detail, not a REST jobs API.
PDFs/results travel over binary pipes with bounded sizes (10 MiB input, 8 MiB text
response budget); no document temporary files or Java object deserialization are
used. Child stderr/log output is discarded and stdout is reserved for the protocol.
The worker receives no account/token or inherited DB/SMTP environment; it has no
persistence code path. The Java runtime must support launching/terminating child
JVMs. Maven/exploded classpaths and the executable Boot JAR are supported; the latter
uses `PropertiesLauncher` with the worker main class, without starting Spring.
`-Xmx` limits Java heap, not total native memory or a security sandbox.

| HTTP | ApiError code | Recovery |
|---|---|---|
| 503 | `PDF_PROCESSING_BUSY` | Explicit retry with the same UUID, original bytes and metadata. |
| 504 | `PDF_PROCESSING_TIMEOUT` | Same retry contract; a timed-out attempt cannot persist a late result. |
| 503 | `PDF_PROCESSING_UNAVAILABLE` | Worker startup/crash or shutdown; retry the unchanged upload. |
| 422 | `PDF_PROCESSING_LIMIT_EXCEEDED` | Structural rejection from step 07; choose another PDF. |

Every processor failure propagates from the service and never creates a draft;
the ordinary extraction-failure fallback exists only inside the worker, after full
PDF validation. The service separately handles inconsistent result positions from
an otherwise completed processor call. New failures consume no idempotency key;
already-persisted retries are recovered before requesting capacity. For other studies,
the optimistic lookup is rechecked under the patient lock in a short transaction
before comparing original metadata. A deletion that wins the lock leaves the key
available for a fully validated new upload, preserving the baseline behavior; it
must not become a false metadata-reuse conflict. Other-study
processing runs outside a write transaction. A short `TransactionTemplate` then
covers patient lock, a second idempotency check, name choice and insert. Existing
edit transactions/locks and blood-analysis atomic JDBC writes are preserved.
Spring shutdown stops admission, cancels queued jobs and terminates active children.
Finalization is centralized and remains separate from result availability.
Cancellation publishes its reason before terminating the child, so an EOF caused
by termination cannot replace a timeout with an unrelated unavailable response.
Unexpected operational failures log only stage, exception class and available exit
code; exception messages, documents and stderr are excluded. Tests enforce both the
log boundary and an occupied queue before Spring shutdown.

Synthetic evidence for both steps: 751 backend unit tests, 48 PostgreSQL/Testcontainers
integrations, 417 Flutter tests and clean Flutter analysis. With a 2000 ms processing
budget, HTTP rejection and verified child exit took 2033 ms (blood) and 2029 ms
(other studies), with zero document/clinical rows. Tests exercise CPU spin, blocked
output/input, queue saturation/deadline, crash, Spring shutdown, following requests
and all fields of the five existing synthetic reports. A Boot-JAR smoke check
round trip plus local comparison passed in 550 ms for the thyroid fixture.
These are local observations, not throughput or worst-case latency benchmarks.

## Other study PDF uploads (HU15.1 / SCRUM-63)

`POST /api/other-studies` requires the patient's Bearer session, an
`Idempotency-Key` UUID header and a multipart `document` containing the PDF.
HU15.2 / SCRUM-64 adds required multipart fields `studyDate` (`YYYY-MM-DD`,
no future dates) and `category` (one of `ULTRASOUND`, `MAMMOGRAPHY`, `PAP_SMEAR`,
`COLPOSCOPY`, `MRI`, `CT_SCAN`, `X_RAY`, `OTHER`).
The patient is always taken from the session. Client file paths are stripped,
and the remaining original filename becomes the initial study name.

The service accepts readable PDFs with at least one page and a maximum size of
10 MB. Passwords required to open the document are not supported. Validation
reuses the blood analysis PDF validator; no results are extracted or interpreted.

The response is `201 Created`, with `Location: /api/other-studies/{id}` and
`{id, name, document: {id, fileName, contentType, sizeBytes}, createdAt, studyDate, category}`.
`createdAt` is the upload timestamp, not the date of the study. Repeating a key
with identical PDF bytes, study date and category from the initial upload returns
the saved study with its current metadata and the same status; changing any of those fields with the same key returns `409 IDEMPOTENCY_KEY_REUSED`.

Errors follow the existing `{code, message, fieldErrors}` contract:
`400 INVALID_REQUEST`, `401 SESSION_EXPIRED`, `413 DOCUMENT_TOO_LARGE`,
`415 UNSUPPORTED_DOCUMENT_TYPE`, and `422 INVALID_PDF`,
`PASSWORD_PROTECTED_PDF` or `PDF_PROCESSING_LIMIT_EXCEEDED` (page budget).

`GET /api/other-studies` returns only the session patient's studies, ordered by
study date descending (legacy undated studies last), then upload timestamp and
id descending. No PDF bytes are included.
`GET /api/other-studies/{id}` returns one owned study with the same metadata and
document summary, without PDF bytes. Missing and foreign studies both return
`404 STUDY_NOT_FOUND`.
`GET /api/other-studies/{id}/document` returns the original `application/pdf`
with its filename, or `404 STUDY_NOT_FOUND` for missing or foreign studies.
Migration V21 preserves existing PDFs without inventing their study date or
category: both fields are null on legacy records. New uploads require both.
Studies and their original PDFs can be permanently deleted with
`DELETE /api/other-studies/{id}` (HU15.5 / SCRUM-67), as described below.


## Editing other studies (HU15.3 / SCRUM-65)

`PATCH /api/other-studies/{id}` accepts the complete set of editable metadata as
JSON: `{name, studyDate, category}`. It requires the patient's Bearer session
and returns `200` with the updated study. Names are trimmed and must contain
1–255 characters. Date and category remain required, with the same non-future
date and predefined category rules as uploads. Editing a legacy study also
allows completing its previously missing date and category.

The update only modifies the session patient's study row. Missing and foreign
studies both return `404 STUDY_NOT_FOUND`; invalid fields or malformed JSON
return `400 INVALID_REQUEST`. The original PDF, its filename, bytes, hash,
document identity and upload timestamp remain unchanged. Metadata corrections
replace previous values without maintaining a functional version history.

V22 captures the initial upload date and category separately from the editable
fields. Upload retries continue checking the initial request identity even after
an edit, returning the corrected record without creating a duplicate or undoing
the correction. This is upload deduplication metadata, not an edit history.


Other study names are unique per patient for new uploads and edits, ignoring case
and surrounding whitespace. Editing the current study excludes its own id from
the check. Duplicates return `409 STUDY_NAME_ALREADY_EXISTS` with a `name` field
error. Uploads whose initial filename is already used receive a bounded suffix
such as `report.pdf (2)`, keeping the original document filename unchanged.
Patient-row locking serializes the check and write, including concurrent uploads
and edits. Historical duplicate names are preserved for manual correction.

`OtherStudyServiceImpl` owns the naming policy and the transaction covering the
patient lock, availability check and write. `StudyNamePolicy` selects suffixes;
the DAO receives the chosen name and retains the existing PostgreSQL comparison
(`lower` and surrounding POSIX whitespace removal), without additional Unicode
normalization. Upload retries are resolved under the same lock before choosing
a name, so they reuse the study and document even after metadata edits.


## Deleting other studies (HU15.5 / SCRUM-67)

`DELETE /api/other-studies/{id}` requires the patient's Bearer session and
returns `204 No Content` after deleting both the study and its original PDF.
Missing studies and studies owned by another patient both return
`404 STUDY_NOT_FOUND`; the authenticated patient is always taken from the session.

The DAO deletes the owned document in a transaction; the existing foreign key
cascades to `other_studies`. No new migration is required. Other studies and
blood analyses keep their documents. A failed operation preserves both the
study and its PDF. Removal is permanent and releases the study's name.
