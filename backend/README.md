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

## Database migrations

Database schema changes are managed with Flyway and run automatically when the backend starts.
The first migration creates a technical `database_status` table used by the health endpoint.

To inspect the applied migrations:

```bash
docker exec cicla-postgres psql -U cicla -d cicla -c "select * from flyway_schema_history;"
docker exec cicla-postgres psql -U cicla -d cicla -c "select * from database_status;"
```
