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
./scripts/run_local.sh
```

El script levanta PostgreSQL con Docker, carga `backend/.env` si existe,
valida las variables necesarias para los perfiles activos e inicia el backend.
Docker debe estar abierto y Java 21 instalado. Sin `.env`, se utilizan las
variables del entorno y los valores locales por defecto.

### Levantar backend con envio de correo (HU01.2)

Para probar la verificacion de email, crear el archivo local de configuracion
si todavia no existe (macOS/Linux):

```bash
cd backend
cp -n .env.example .env
```

Completar `backend/.env` con el correo del proyecto y una contraseña de
aplicacion de Google, sin espacios. Activar el perfil `smtp` quitando el `#`
de `SPRING_PROFILES_ACTIVE`:

```env
SPRING_PROFILES_ACTIVE=smtp
MAIL_HOST=smtp.gmail.com
MAIL_PORT=587
MAIL_USERNAME=CORREO_DEL_PROYECTO
MAIL_FROM=CORREO_DEL_PROYECTO
MAIL_PASSWORD=CONTRASEÑA_DE_APLICACION
VERIFICATION_BASE_URL=http://127.0.0.1:8080
```

Estos son marcadores: reemplazarlos por los valores reales en el `.env` local.
Usar una contraseña de aplicacion, no la contraseña de acceso a Google.
El archivo `.env` esta excluido de Git; compartir las credenciales del proyecto
por un canal privado, nunca en el repositorio.

Desde `backend/`, con Docker abierto, ejecutar:

```bash
./scripts/run_local.sh
```

El script carga el `.env` automaticamente sin mostrar las credenciales.
Si falta una variable SMTP o quedan valores de ejemplo, indica cual completar.

Mantener esta terminal abierta y levantar Flutter en otra terminal como se
indica abajo. Registrarse con un email propio y abrir el correo en la misma
computadora donde corre el backend: `127.0.0.1` apunta al dispositivo que abre
el enlace. Tocar **Verificar email** y confirmar en la pagina que se abre.
El enlace vence en 24 horas; verificar el correo no inicia sesion y el
calendario sigue utilizando datos demo.

Para un despliegue, configurar `VERIFICATION_BASE_URL` con una direccion HTTPS
accesible para las destinatarias. Ver mas detalles de SMTP en
[backend/README.md](backend/README.md#outgoing-email-configuration-hu012).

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
datos no se asignan a la cuenta creada. Con el perfil SMTP activo, se envía un correo con un enlace de verificación
(HU01.2); al confirmarlo se verifica la cuenta sin iniciar sesión. El inicio de
sesión queda para HU01.3, según RF01 del informe del primer ciclo. Ver contratos y validaciones en `backend/README.md` y `mobile/README.md`.
Las pruebas de integración del registro requieren Docker activo.
