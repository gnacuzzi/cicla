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

## Levantar todo con un comando

Desde la raíz del repositorio:

```bash
./run.sh
```

En macOS abre Docker Desktop si hace falta, prepara las dependencias de Flutter,
levanta PostgreSQL y el backend, espera a que la API esté lista y abre Cicla en
un iPhone simulado. Requiere Java 21, Docker, Flutter, Python 3 y Xcode con un
simulador de iPhone instalado. El backend carga `backend/.env`, incluyendo SMTP
si está configurado. Sin SMTP no se envían correos de verificación.

Para usar Chrome: `./run.sh chrome`. Para un emulador Android ya iniciado:
`./run.sh android`. También acepta un ID de dispositivo y opciones adicionales
de `flutter run`; consultá `./run.sh --help`. En otros sistemas usa Chrome por defecto.

Con `Ctrl+C` o al salir de Flutter, detiene el backend que inició. Si el backend
ya estaba disponible, lo reutiliza y lo deja encendido. PostgreSQL queda activo
y conserva los datos; para detenerlo, ejecutar `docker compose -f backend/docker-compose.yml stop`.
El log del backend se guarda en un archivo temporal cuya ruta muestra el script.
Si el backend usa otro puerto o HTTPS, configurar `BACKEND_HEALTH_URL` y `API_BASE_URL`
con las URLs correspondientes; la comprobación de salud requiere un certificado confiable.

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
El enlace vence en 24 horas. Después de verificar el correo, volver a Cicla
e iniciar sesión con el email y la contraseña elegidos.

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

La primera pantalla muestra **Iniciar sesión**. Después de ingresar con una cuenta
verificada, el calendario carga únicamente los períodos y síntomas de esa paciente.
Las cuentas nuevas empiezan con un calendario vacío; ya no hay acceso al calendario demo.

En iOS y Android, la sesión se guarda en almacenamiento protegido y dura **30 días**
desde el login, incluso al cerrar la app. Al abrirla se valida contra el backend.
Flutter web de desarrollo conserva la sesión únicamente en memoria: recargar requiere
volver a ingresar. No se guarda la contraseña. El ícono de perfil, arriba a la derecha,
abre una pantalla con nombre, apellido, email y fecha de nacimiento de la paciente,
en modo consulta. Allí está **Cerrar sesión** (HU01.5): revoca la sesión actual,
borra la credencial local y vuelve al login. Los registros de la paciente se conservan.
Si falla la conexión, permite reintentar. Recuperación queda para HU01.4.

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

Desde **Registrarme** en la pantalla de inicio de sesión, la paciente puede crear
una cuenta con nombre, apellido, email, fecha de nacimiento y contraseña.
La cuenta queda pendiente de verificación (`PENDING_VERIFICATION`), sin sesión.
Con el perfil SMTP activo se envía un correo de verificación (HU01.2); al confirmarlo,
la paciente puede iniciar sesión (HU01.3). Verificar el correo no inicia sesión automáticamente.
Ver contratos y validaciones en `backend/README.md` y `mobile/README.md`.
Las pruebas de integración requieren Docker activo.

## Inicio de sesión (HU01.3)

`POST /api/auth/login` acepta email y contraseña y devuelve una credencial Bearer
válida por 30 días. `GET /api/auth/me` permite validar la sesión guardada.
Todas las APIs de períodos y síntomas requieren `Authorization: Bearer <credencial>`;
sin sesión responden `401`. La paciente se obtiene de la sesión, nunca de un ID enviado
por Flutter. Los registros de otra cuenta no pueden leerse ni modificarse.

Para probar: registrarse → verificar el correo → iniciar sesión → guardar un período
y un síntoma → cerrar y volver a abrir la app móvil → comprobar que siguen disponibles.
Usar una segunda cuenta verificada para comprobar que su calendario está vacío.
Las versiones de distribución requieren un backend HTTPS.
