# Cicla Mobile

Flutter application for Cicla.

## Requirements

- Flutter 3.47.6 or compatible
- Backend running locally on port `8080`

## Run locally

Example local values are provided in `.env.example`.

From this directory:

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

The `http` client is used by the Flutter app on mobile and also when running it in Chrome.
Chrome is only a convenient development target; it does not mean the app is a website.

Use the backend URL that matches the target where the app is running:

- Chrome on the same computer: `http://127.0.0.1:8080`
- iOS Simulator: `http://127.0.0.1:8080`
- Android emulator: `http://10.0.2.2:8080`
- Physical phone: use the computer IP in the same Wi-Fi network, for example `http://192.168.x.x:8080`

Do not commit real environment files or credentials. Pass local values with `--dart-define`
or the configuration mechanism used by the target environment.

For Android emulator:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

For Chrome:

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

The backend must be running before starting or retrying the diagnostic:

```bash
cd ../backend
docker compose up -d
./mvnw spring-boot:run
```

The backend allows local CORS requests from `localhost` and `127.0.0.1` so the Flutter
diagnostic can call the API when running in Chrome.

The first screen is a development diagnostic that calls:

```text
GET /api/health
```

and shows whether the backend and database are available.

## DEV04 verification

This diagnostic checks the full local connection:

```text
Flutter -> Spring Boot -> PostgreSQL
```

The backend health endpoint queries the `database_status` table in PostgreSQL.
When everything is available, the app should show:

```text
Backend conectado
Aplicación: UP
Base de datos: UP
```

If the backend responds but PostgreSQL is not available, the same screen should show the
database as `DOWN` instead of treating the backend as completely unavailable.

## Period registration

The same development screen includes the first periods feature:

```text
HU03.1: register that a period started on a selected date.
```

For now it stores the date for the local demo patient created by the backend migrations.

## Checks

```bash
flutter analyze
flutter test
```
