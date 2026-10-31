# Cicla

Proyecto final Cicla.

## Componentes

- PostgreSQL local con Docker Compose.
- Backend Java/Spring Boot en `backend/`.
- Aplicacion mobile Flutter en `mobile/`.

## Lecturas de historial y estudios

La app obtiene el resumen mediante `GET /api/medical-history/summary`: conserva
las agregaciones clínicas completas y muestra tres estudios con su cantidad total.
Las listas de Estudios e Historia → Ver todos usan
`GET /api/medical-history/studies?limit=20&cursor=...` y cargan más al desplazarse,
con reintento y filtros conservados. El máximo es 100; `nextCursor: null` indica
el final. Orden: fecha clínica DESC, null al final, tipo e ID DESC dentro del tipo.
Los parámetros `from`/`to` y `categories` se aplican antes del límite.

Los endpoints anteriores conservan su contrato. Los gráficos no se calculan con
la página visible: `/api/biomarkers/{code}/evolution` conserva la serie completa y
acepta un intervalo `from`/`to`. El cursor de estudios fija los IDs máximos del
inicio del recorrido; altas posteriores con IDs mayores aparecen al actualizar.
No mantiene un snapshot entre requests: ediciones, bajas, confirmaciones y commits
retrasados de IDs previos pueden cambiar el recorrido. Después de editar/eliminar,
la app reinicia la consulta conservando filtros y recupera la posición disponible.

El resumen y la evolución de biomarcadores comparten la misma evaluación canónica
de mediciones: asociación, normalización de unidad, clasificación y aptitud para
graficar no se recalculan de manera distinta en cada pantalla. Las ediciones y la
confirmación de análisis envían su `version`; una escritura sobre una versión
anterior se rechaza con `409 STALE_ANALYSIS_VERSION` en vez de sobrescribir cambios.

Los errores JSON de la API usan `{code, message, fieldErrors}`. Flutter conserva
el código, el estado HTTP y los errores por campo para mostrar una recuperación
acorde sin convertir conflictos, validaciones y sesiones vencidas en el mismo caso.

## Arranque automatico (recomendado)

Desde la raiz del repositorio, en macOS:

```bash
bash scripts/dev.sh ios
```

Un solo comando comprueba el entorno, instala las dependencias Flutter usando
`pubspec.lock`, construye el backend Java dentro de Docker, inicia PostgreSQL,
espera a que `/api/health` confirme aplicacion y base en `UP`, abre el iPhone
simulado y ejecuta Cicla. Las migraciones Flyway se aplican automaticamente.
No hace falta instalar Java ni Maven en la computadora para este flujo.

Si ya tenias el backend ejecutado con Maven en otra terminal, detenelo con
Ctrl+C antes de usar el script: ambos necesitan el puerto `8080`.
La base conserva los registros existentes en el volumen de Docker.

### Requisitos en una computadora nueva

- Git y Python 3.9 o posterior (el script usa solamente la biblioteca estandar).
- Docker con Compose v2.20 o posterior y el motor iniciado. En Windows, usar
  contenedores Linux; Docker Desktop con WSL2 es una opcion.
- Flutter **3.47.7**, fijado en `.flutter-version`, agregado al `PATH`.
  Descargar ese SDK desde el [archivo oficial de Flutter](https://docs.flutter.dev/install/archive).
  Si hay varios SDK, indicar el ejecutable con `FLUTTER_BIN`.
- Acceso a internet para descargar SDK, imagenes y dependencias la primera vez.
- Para iOS: macOS, Xcode compatible con el sistema y un runtime de simulador iOS.
  Para Android: Android Studio/SDK, licencias aceptadas y un dispositivo virtual
  creado en Device Manager. El script puede iniciarlo automaticamente.

Despues de clonar el repositorio y cumplir los requisitos, ejecutar el comando
del destino elegido. El script usa rutas relativas a su propia ubicacion;
no contiene rutas de una computadora ni identificadores de simulador fijos.

| Sistema | Destino | Comando desde la raiz |
| --- | --- | --- |
| macOS | iPhone simulado | `bash scripts/dev.sh ios` |
| macOS / Linux | Emulador Android | `python3 scripts/dev.py android` |
| Windows (PowerShell) | Emulador Android | `py -3 scripts/dev.py android` |
| macOS / Linux | Solo API y PostgreSQL | `python3 scripts/dev.py backend` |
| Windows (PowerShell) | Solo API y PostgreSQL | `py -3 scripts/dev.py backend` |

iOS solo se puede compilar y ejecutar en macOS con Xcode; el flujo reproducible
en Windows/Linux usa un emulador Android. No se necesita un celular fisico.
Sin indicar destino, el script elige iOS en macOS y Android en Windows/Linux.

### Preparar Xcode una sola vez

Abrir Xcode desde Aplicaciones, aceptar la licencia e instalar los componentes
iniciales. Luego ejecutar, uno por uno:

```bash
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -runFirstLaunch
xcodebuild -downloadPlatform iOS
flutter doctor -v
```

Si Xcode esta instalado en otra ruta, usar esa ruta en `xcode-select`.
Tambien se puede descargar el runtime desde Xcode > Settings > Components
(Platforms en versiones anteriores). El script admite Simulator y Device Hub.
Referencia: [configuracion oficial de Flutter para iOS](https://docs.flutter.dev/platform-integration/ios/setup).

### Preparar Android una sola vez (Windows, Linux o macOS)

1. Instalar Android Studio y completar su asistente de instalacion del SDK.
2. En SDK Manager, instalar Android SDK Platform, Build-Tools, Command-line Tools,
   Platform-Tools y Android Emulator, junto con los componentes NDK/CMake que
   requiera Flutter. En Linux, completar las bibliotecas indicadas por Android Studio.
3. En Device Manager, crear un dispositivo virtual (AVD) con una imagen de Android
   adecuada a la arquitectura de la computadora. Habilitar la aceleracion por
   virtualizacion requerida por el emulador.
4. Ejecutar en la terminal:

```bash
flutter doctor --android-licenses
flutter doctor -v
```

Revisar y aceptar las licencias, y resolver los errores de Android toolchain que
indique `flutter doctor`. Para un SDK instalado en una ruta personalizada,
configurar `ANDROID_HOME` con esa ruta. Flutter y el script deben usar ese mismo SDK.
Referencia: [configuracion oficial de Flutter para Android](https://docs.flutter.dev/platform-integration/android/setup).

Al ejecutar `android`, el script reutiliza un emulador ya iniciado. Si no hay
ninguno iniciado y hay un solo AVD configurado, lo abre automaticamente. Si hay
varios, muestra sus nombres y pide elegir uno con `--emulator NOMBRE_AVD`.
Espera a que Android termine de arrancar antes de instalar Cicla.

```bash
python3 scripts/dev.py android --emulator Pixel_9
```

Reemplazar `Pixel_9` por un nombre de `flutter emulators`. En Windows:

```powershell
py -3 scripts/dev.py android --emulator Pixel_9
```

### Verificar, detener y configurar

```bash
# Comprobar requisitos y puertos sin iniciar los servicios.
python3 scripts/dev.py ios --check
python3 scripts/dev.py android --check

# Elegir un simulador; tambien se admite IOS_SIMULATOR_UDID.
python3 scripts/dev.py ios --device <simulator-uuid>

# Elegir un emulador Android que ya este iniciado (ID de flutter devices).
python3 scripts/dev.py android --device emulator-5554

# Dar mas tiempo al primer inicio de Android en una computadora lenta.
python3 scripts/dev.py android --boot-timeout 300

# Detener backend y base, conservando los datos.
python3 scripts/dev.py stop

# Ver logs de los servicios.
docker compose -f backend/docker-compose.yml --profile app logs -f backend postgres
```

En Windows, reemplazar `python3` por `py -3`. Ctrl+C o `q` termina Flutter;
los servicios Docker siguen disponibles hasta ejecutar `stop`.
No se borran volumenes automaticamente.

Puertos predeterminados: API `8080`, PostgreSQL `55432`.
Para cambiar los puertos en macOS/Linux:

```bash
CICLA_API_PORT=8081 CICLA_DB_PORT=55433 python3 scripts/dev.py ios
```

En PowerShell:

```powershell
$env:CICLA_API_PORT = "8081"
$env:CICLA_DB_PORT = "55433"
py -3 scripts/dev.py android
```

El script ajusta la URL de Flutter al destino: `127.0.0.1` para iOS,
`10.0.2.2` para el emulador Android de Android Studio.
Las imagenes oficiales de PostgreSQL y Java se fijan por digest y admiten
ARM64 y x86-64. Maven se fija con el wrapper, Flutter con `.flutter-version`
y los paquetes Dart con `pubspec.lock`; las actualizaciones son explicitas.
Los SDK nativos y el runtime del simulador siguen siendo requisitos del sistema.
Los puertos Docker se publican en loopback para desarrollo local.

Si aparece `ShaderCompilerException` con `impellerc` y codigo `-9`, revisar
el mensaje de Flutter: puede ser cuarentena de macOS o falta de memoria.
Para cuarentena, usar el comando `xattr -d com.apple.quarantine ...` con
la ruta exacta del compilador que muestra Flutter y volver a ejecutar el script.

## Configuracion local

El backend y Docker Compose incluyen valores predeterminados de desarrollo local;
`mobile/.env.example` documenta la URL local de la API. No es necesario crear un `.env`
para el arranque automatico. Si en otro entorno se necesitan
credenciales reales, deben configurarse como variables de entorno locales o secrets del entorno,
no commitearse al repositorio.

## Alternativa con Java instalado en la computadora

Este flujo ejecuta el backend con Maven y carga `backend/.env` para probar SMTP.
El arranque con Docker de la seccion anterior usa la configuracion local predeterminada
y no carga ese archivo dentro del contenedor.
Requiere Java 21 instalado y utiliza los pasos siguientes para iniciar backend
y Flutter en terminales separadas. Sin SMTP no se envían correos de verificación.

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

Para probar la verificacion de email, crear `backend/.env` si todavia no existe
y completar las siguientes variables con el correo del proyecto y una contraseña
de aplicacion de Google, sin espacios:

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
bash scripts/run_ios_simulator.sh
```

Para Android emulator, con un emulador iniciado, usar:

```bash
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Reemplazar `emulator-5554` por el ID que muestre `flutter devices`.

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
Si falla la conexión, permite reintentar. **Olvidé mi contraseña** inicia la
recuperación por correo sin revelar si la cuenta existe; el enlace permite elegir
una nueva contraseña y vence a los 30 minutos.

## Checks

El backend es un proyecto Maven con cinco modulos: `model`, `interfaces`,
`persistence`, `services` y `webapp`. El POM de `backend/` construye todos;
`webapp` contiene la API y genera el JAR ejecutable. Ver la division y dependencias
en [backend/README.md](backend/README.md#backend-modules).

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

Scripts de arranque (sin dependencias externas):

```bash
python3 -m unittest discover -s scripts/tests
```

## Registro de pacientes (HU01.1)

Desde **Registrarme** en la pantalla de inicio de sesión, la paciente puede crear
una cuenta con nombre, apellido, email, fecha de nacimiento y contraseña.
La cuenta queda pendiente de verificación (`PENDING_VERIFICATION`), sin sesión.
Con el perfil SMTP activo se intenta enviar el correo de verificación después de
confirmar el alta en la base. Si el envío falla, la cuenta sigue creada y la pantalla
permite reenviar sin registrarse de nuevo (respetando el intervalo de un minuto).
Al verificar el correo, la paciente puede iniciar sesión (HU01.3). Verificar el correo no inicia sesión automáticamente.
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
