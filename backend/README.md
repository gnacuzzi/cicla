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
