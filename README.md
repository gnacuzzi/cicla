# Cicla

Proyecto final Cicla.

## Componentes

- PostgreSQL local con Docker Compose.
- Backend Java/Spring Boot en `backend/`.
- Aplicacion mobile Flutter en `mobile/`.

## Configuracion local

El repositorio incluye archivos de ejemplo sin credenciales reales:

- `backend/.env.example`
- `mobile/.env.example`

Para desarrollo local se pueden usar esos valores tal cual. Si en otro entorno se necesitan
credenciales reales, deben configurarse como variables de entorno locales o secrets del entorno,
no commitearse al repositorio.

## Levantar PostgreSQL

```bash
cd backend
docker compose up -d
```

PostgreSQL queda publicado en `127.0.0.1:55432` para evitar conflictos con una instalacion
local en el puerto `5432`.

## Levantar backend

En otra terminal:

```bash
cd backend
./mvnw spring-boot:run
```

Comprobar que el backend consulto PostgreSQL correctamente:

```bash
curl http://127.0.0.1:8080/api/health
```

Respuesta esperada:

```json
{
  "status": "UP",
  "application": "UP",
  "database": "UP"
}
```

## Levantar Flutter

En otra terminal:

```bash
cd mobile
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

Para Android emulator, usar:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Para un celular fisico, usar la IP de la computadora en la misma red Wi-Fi:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8080
```

La primera pantalla muestra un diagnostico de desarrollo de la conexion:

```text
Flutter -> Spring Boot -> PostgreSQL
```

Tambien permite registrar una fecha de inicio de periodo para la paciente demo local.
La API usada por esa pantalla es:

```text
POST /api/periods
```

## Checks

Backend:

```bash
cd backend
./mvnw test
```

Mobile:

```bash
cd mobile
flutter analyze
flutter test
```
