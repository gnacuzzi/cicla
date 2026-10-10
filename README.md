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

Para un iPhone simulado en macOS, desde `mobile/`:

```bash
bash scripts/run_ios_simulator.sh
```

El script inicia un iPhone simulado, abre Device Hub (Xcode 27) o Simulator (Xcode anterior)
y ejecuta Cicla con el backend en `http://127.0.0.1:8080`. PostgreSQL y el backend deben
estar iniciados. No hace falta conectar un celular. Ver más detalles en `mobile/README.md`.

Para un celular fisico, usar la IP de la computadora en la misma red Wi-Fi:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8080
```

La primera pantalla muestra el calendario de Cicla: permite navegar entre meses y tocar
un dia para registrar el inicio del periodo. Los inicios guardados se recuperan del backend
al abrir la app y aparecen marcados en el calendario.

El calendario permite registrar una fecha de inicio de periodo para la
paciente demo local. Las APIs de periodos son:

```text
POST /api/periods
GET /api/periods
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

## Registro de pacientes (HU01.1)

Desde **Registrarme** en la cabecera del calendario, la paciente puede crear
una cuenta con nombre, apellido, email, fecha de nacimiento y contraseña.
La cuenta queda pendiente de verificación (`PENDING_VERIFICATION`), sin sesión
ni acceso a información personal. El calendario continúa como demo local y sus
datos no se asignan a la cuenta creada. La verificación por email y el inicio
de sesión se implementarán en HU01.2 y HU01.3, según RF01 del informe del primer
ciclo. Ver contratos y validaciones en `backend/README.md` y `mobile/README.md`.
Las pruebas de integración del registro requieren Docker activo.
