# Cicla

Cicla es una app móvil de seguimiento menstrual desarrollada en equipo como proyecto final de Ingeniería Informática del ITBA. Reúne el registro del ciclo y el historial de estudios en una misma aplicación.

**Estado: en desarrollo.** El repositorio contiene la app móvil y su backend.

## Funcionalidades implementadas

- Registro de períodos, síntomas y métodos anticonceptivos, con calendario e historial del ciclo.
- Carga de análisis de sangre en PDF, extracción de resultados y revisión de los datos antes de confirmarlos.
- Consulta de estudios y visualización de la evolución de biomarcadores.

## Tecnologías

La app está hecha con Flutter y Dart para Android e iOS. Consume una API REST en Java 21 y Spring Boot 3.5.16. El backend usa PostgreSQL 17 con JDBC, gestiona las migraciones con Flyway y procesa los PDF con PDFBox. Docker Compose permite levantar la API y la base para desarrollo local.

## Requisitos e instalación

- **Base y API**. Git, Python 3.9 o posterior y Docker con Compose v2.20 o posterior, con el motor iniciado y contenedores Linux. La primera ejecución descarga imágenes y dependencias. Docker incluye Java para este flujo.
- **App móvil**. Flutter **3.47.7**, fijado en [`.flutter-version`](.flutter-version), con Dart 3.13.5. Agregá el SDK al `PATH` y comprobalo con `flutter --version`. [Archivo de versiones de Flutter](https://docs.flutter.dev/install/archive).
- **iOS**. macOS con Xcode configurado y un iPhone simulado disponible. Completá la instalación inicial de Xcode, instalá un runtime iOS y revisá `flutter doctor -v`. [Preparación de iOS](https://docs.flutter.dev/platform-integration/ios/setup).
- **Android**. Android Studio con el SDK, las herramientas de línea de comandos y el emulador. Creá un AVD en Device Manager, aceptá las licencias con `flutter doctor --android-licenses` y revisá `flutter doctor -v`. [Preparación de Android](https://docs.flutter.dev/platform-integration/android/setup).
- **Backend fuera de Docker y tests Maven**. Instalá un JDK 21. El wrapper descarga Maven 3.9.11.

Cloná el repositorio desde GitHub:

```bash
git clone https://github.com/gnacuzzi/cicla.git
cd cicla
```

## Arranque local

Desde la raíz, elegí un destino. En PowerShell usá `py -3` en lugar de `python3`.

| Destino | Comando |
| --- | --- |
| iPhone simulado en macOS | `python3 scripts/dev.py ios` |
| Emulador Android en macOS, Linux o Windows | `python3 scripts/dev.py android` |
| Solo API y PostgreSQL | `python3 scripts/dev.py backend` |

El lanzador construye el backend, inicia PostgreSQL, aplica las migraciones al arrancar Spring y espera a que `/api/health` confirme que la API y la base están disponibles. Para iOS o Android también instala las dependencias desde `pubspec.lock`, elige el simulador o emulador y ejecuta Flutter.

Para trabajar con el backend fuera de Docker, ejecutá `./scripts/run_local.sh` desde `backend/` con Bash y JDK 21. El script inicia PostgreSQL con Compose y ejecuta Spring Boot con Maven. Detené antes cualquier backend local que ya esté usando el puerto de la API.

Para conectar Flutter a un backend que ya está levantado, ejecutá desde `mobile/`:

```bash
flutter pub get --enforce-lockfile
flutter devices
```

- **iOS**. Ejecutá `bash scripts/run_ios_simulator.sh`.
- **Android**. Con el emulador iniciado, ejecutá `flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8080` y reemplazá `emulator-5554` por el ID de `flutter devices`.

## Configuración local

El arranque básico funciona con los valores predeterminados y sin archivos `.env`. Compose publica la API en `127.0.0.1:8080` y PostgreSQL en `127.0.0.1:55432`.

| Variable | Uso |
| --- | --- |
| `CICLA_API_PORT`, `CICLA_DB_PORT` | Puertos publicados por Compose. Exportalos en la terminal antes de ejecutar `scripts/dev.py` para que el lanzador también use esos valores. |
| `FLUTTER_BIN`, `ANDROID_HOME` | Ruta al ejecutable de Flutter o al SDK de Android si usás instalaciones personalizadas. Para comandos directos de Flutter, usá el mismo SDK. |
| `API_BASE_URL` | Pasala a Flutter con `--dart-define` al arrancar manualmente. En iOS usá `http://127.0.0.1:8080` y en el emulador Android `http://10.0.2.2:8080`. El lanzador lo configura automáticamente. [Ejemplo](mobile/.env.example). |
| `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`, `SPRING_DATASOURCE_PASSWORD` | Conexión de Spring al ejecutar con Maven. Si cambiás el puerto local de PostgreSQL, ajustá también la URL JDBC. [Valores predeterminados](backend/webapp/src/main/resources/application.yml). |

### Correo para verificar cuentas

Para crear y usar una cuenta de prueba desde la app necesitás completar la verificación por correo. Configurá `backend/.env` con estas asignaciones y reemplazá los marcadores por credenciales de desarrollo:

```dotenv
SPRING_PROFILES_ACTIVE=smtp
MAIL_USERNAME=CORREO_DEL_PROYECTO
MAIL_PASSWORD=CONTRASEÑA_DE_APLICACION
VERIFICATION_BASE_URL=http://127.0.0.1:8080
```

El perfil usa Gmail con STARTTLS por defecto. `MAIL_HOST` y `MAIL_PORT` permiten elegir otro servidor compatible. Para Gmail, usá una contraseña de aplicación sin espacios. `MAIL_FROM` toma el valor de `MAIL_USERNAME` y `PASSWORD_RESET_BASE_URL` el de `VERIFICATION_BASE_URL`, salvo que los configures explícitamente. [Configuración SMTP](backend/webapp/src/main/resources/application-smtp.yml).

Compose pasa estas variables al contenedor y el lanzador Maven carga el archivo como asignaciones de Bash. Volvé a ejecutar el comando de arranque después de editarlo. Ajustá `VERIFICATION_BASE_URL` al puerto publicado y abrí el enlace en la computadora que ejecuta la API. Confirmá el correo en el navegador y volvé a la app para iniciar sesión. Mantené las credenciales fuera de Git.

## Pruebas

**Backend**, desde `backend/` con JDK 21:

```bash
./mvnw '-Dtest=*Test,!*IntegrationTest' test  # Unitarias
./mvnw test                                 # Suite completa con Docker activo
./mvnw -pl webapp -am test                   # Un módulo y sus dependencias
```

Las integraciones usan PostgreSQL en Testcontainers. En `-pl` podés elegir `model`, `services`, `persistence` o `webapp`. `interfaces` contiene contratos y carece de suite propia. En PowerShell usá `.\mvnw.cmd` en lugar de `./mvnw`.

**Mobile**, desde `mobile/`, después de `flutter pub get --enforce-lockfile`:

```bash
flutter analyze
flutter test --no-pub
```

Para probar el visor PDF nativo con datos sintéticos, iniciá un simulador iOS y reemplazá `SIMULATOR_UDID` por su ID de `flutter devices`:

```bash
flutter test --no-pub integration_test/medical_history_flow_test.dart -d SIMULATOR_UDID
flutter test --no-pub integration_test/evolution_flow_test.dart -d SIMULATOR_UDID
```

La integración de registro, verificación y sesión usa un backend local y una bandeja de captura. [Prueba de login con Mailpit](mobile/integration_test/LOGIN_CON_MAILPIT.md).

**Scripts**, desde la raíz:

```bash
python3 -m unittest discover -s scripts/tests
```

## Estructura del proyecto

| Ruta | Responsabilidad |
| --- | --- |
| [`backend/model/`](backend/model/) y [`backend/interfaces/`](backend/interfaces/) | Tipos de dominio y contratos de servicios y persistencia. |
| [`backend/services/`](backend/services/) | Casos de uso, validaciones y extracción de resultados de PDFs. |
| [`backend/persistence/`](backend/persistence/) | Implementaciones JDBC y [migraciones Flyway](backend/persistence/src/main/resources/db/migration/). |
| [`backend/webapp/`](backend/webapp/) | API REST, seguridad, adaptadores SMTP y configuración de Spring Boot. Genera el JAR ejecutable. |
| [`mobile/`](mobile/) | App Flutter. `lib/src/` se organiza por funcionalidad, con pruebas en `test/` e `integration_test/`. |
| [`scripts/`](scripts/) | Lanzador de desarrollo y sus pruebas. |

Para trabajar sobre la extracción de análisis, consultá el [catálogo de PDFs sintéticos](backend/services/src/test/resources/analysis/lab-reports/FIXTURES.md).

## Scripts y comandos útiles

| Script | Uso |
| --- | --- |
| [`scripts/dev.py`](scripts/dev.py) | Arranque integrado y detención. Ejecutá `python3 scripts/dev.py --help` para ver destinos y opciones. |
| [`scripts/dev.sh`](scripts/dev.sh) | Wrapper Bash del lanzador. Por ejemplo, `bash scripts/dev.sh ios` desde la raíz. |
| [`backend/scripts/run_local.sh`](backend/scripts/run_local.sh) | Ejecuta la API con Maven y PostgreSQL con Docker. Usalo desde `backend/` para trabajar sobre Java. |
| [`mobile/scripts/run_ios_simulator.sh`](mobile/scripts/run_ios_simulator.sh) | Inicia un iPhone simulado y ejecuta Flutter contra una API existente. Desde `mobile/` admite `IOS_SIMULATOR_UDID` y `API_BASE_URL` como variables de entorno. |

Desde la raíz:

```bash
python3 scripts/dev.py backend --check
curl -f http://127.0.0.1:8080/api/health
docker compose -f backend/docker-compose.yml --profile app logs -f backend postgres
docker compose -f backend/docker-compose.yml exec postgres psql -U cicla -d cicla -c 'SELECT version, description, success FROM flyway_schema_history ORDER BY installed_rank;'
python3 scripts/dev.py stop
```

`--check` valida requisitos y puertos sin iniciar servicios. Si hay varios emuladores, elegí un AVD con `android --emulator NOMBRE_AVD` o un dispositivo iniciado con `--device ID`. La API responde con `status`, `application` y `database` en `UP` cuando está lista. Para liberar los puertos, detené Flutter o Maven con Ctrl+C y usá `stop` para los servicios de Compose. El volumen de PostgreSQL se conserva.
