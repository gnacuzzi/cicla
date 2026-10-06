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

The default local database connection is:

- URL: `jdbc:postgresql://127.0.0.1:55432/cicla`
- Username: `cicla`
- Password: `cicla`

These values can be overridden with:

- `SPRING_DATASOURCE_URL`
- `SPRING_DATASOURCE_USERNAME`
- `SPRING_DATASOURCE_PASSWORD`

## Tests

```bash
cd backend
./mvnw test
```

## Database migrations

Database schema changes are managed with Flyway and run automatically when the backend starts.
The first migration creates a technical `database_status` table used by the health endpoint.

To inspect the applied migrations:

```bash
docker exec cicla-postgres psql -U cicla -d cicla -c "select * from flyway_schema_history;"
docker exec cicla-postgres psql -U cicla -d cicla -c "select * from database_status;"
```
