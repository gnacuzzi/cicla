# Integración de login con Mailpit

La prueba cubre registro, verificación por correo, login y restauración de sesión en el llavero de iOS. Crea dos cuentas sintéticas y registros de prueba. Usá un simulador iOS iniciado y un JDK 21 para ejecutar el backend en el host. [Código de la prueba](login_flow_test.dart).

## Infraestructura descartable

Desde `backend/`, iniciá un PostgreSQL con un proyecto Compose separado y un capturador SMTP local:

```bash
CICLA_DB_PORT=55433 docker compose --env-file /dev/null -p cicla-login-test up -d --wait postgres
docker run --rm -d --name cicla-login-mailpit \
  -p 127.0.0.1:1025:1025 -p 127.0.0.1:8025:8025 axllent/mailpit:v1.27.8
```

Desde el mismo directorio, prepará los módulos y ejecutá Spring Boot con el puerto de prueba. Maven se invoca directamente para configurar las credenciales y la base descartable desde el entorno.

```bash
./mvnw -DskipTests install
SPRING_PROFILES_ACTIVE=smtp \
SPRING_DATASOURCE_URL=jdbc:postgresql://127.0.0.1:55433/cicla \
SPRING_DATASOURCE_USERNAME=cicla SPRING_DATASOURCE_PASSWORD=cicla \
MAIL_HOST=127.0.0.1 MAIL_PORT=1025 MAIL_USERNAME=test@example.com \
MAIL_PASSWORD=local-test MAIL_FROM=cicla@example.com \
VERIFICATION_BASE_URL=http://127.0.0.1:8081 \
./mvnw -pl webapp spring-boot:run \
  -Dspring-boot.run.arguments='--server.port=8081 --spring.mail.properties.mail.smtp.auth=false --spring.mail.properties.mail.smtp.starttls.enable=false --spring.mail.properties.mail.smtp.starttls.required=false'
```

## Ejecutar la prueba

Desde `mobile/`, con las dependencias instaladas, reemplazá `SIMULATOR_UDID` por el ID del simulador que muestra `flutter devices`:

```bash
flutter test --no-pub integration_test/login_flow_test.dart -d SIMULATOR_UDID \
  --dart-define=API_BASE_URL=http://127.0.0.1:8081 \
  --dart-define=MAILPIT_URL=http://127.0.0.1:8025
```

La prueba se omite si `MAILPIT_URL` está vacío. Al terminar, detené Maven con Ctrl+C y ejecutá desde `backend/`:

```bash
docker stop cicla-login-mailpit
CICLA_DB_PORT=55433 docker compose --env-file /dev/null -p cicla-login-test down --volumes
```

`down --volumes` elimina la base descartable del proyecto `cicla-login-test`.
