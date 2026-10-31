# Cicla Mobile

Flutter application for Cicla.

## Interface conventions

The shared theme defines input borders, focus states, button hierarchy and
feedback messages. Filled buttons identify primary actions; outlined buttons
provide secondary actions, including cancel. App bar titles are
centered consistently across platforms.

Empty/error panels share `CiclaFeedbackPanel`, while personal-information screens and their editors
use `CiclaPageBody` to preserve readable widths on larger displays. Forms dismiss
the keyboard when scrolled, and validation messages may wrap across lines.

API failures retain their HTTP status, stable `code`, message and `fieldErrors`
when the backend provides them. Forms can therefore attach validation to the
correct controls and distinguish conflicts or expired sessions from connection
failures. Blood-analysis edits and confirmation send the last loaded `version`;
a `STALE_ANALYSIS_VERSION` conflict is shown without overwriting the newer record.

## Requirements

- Flutter 3.47.7 (pinned in the repository's `.flutter-version`)
- Backend running locally on port `8080`

## Run locally

To start PostgreSQL, the backend and the iPhone simulator together, from this directory:

```bash
python3 ../scripts/dev.py ios
```

On Linux (or macOS for Android): `python3 ../scripts/dev.py android`.
On Windows: `py -3 ../scripts/dev.py android`.
Create an Android virtual device in Android Studio once; the launcher reuses a running
emulator or starts the sole configured AVD. Select among multiple AVDs with
`--emulator NAME`, or among running instances with `--device ID`. The launcher checks
the Flutter version and installs dependencies from `pubspec.lock` before starting.
See the root README for prerequisites, Xcode setup, ports and stopping the services.

Example local values are provided in `.env.example`.

From this directory:

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

The Flutter app uses the `http` client to communicate with the backend.

Use the backend URL that matches the target where the app is running:

- iOS Simulator: `http://127.0.0.1:8080`
- Android emulator: `http://10.0.2.2:8080`
- Physical phone: use the computer IP in the same Wi-Fi network, for example `http://192.168.x.x:8080`

## Contraceptive method (HU06.1 / SCRUM-32)

Open **Perfil → Anticonceptivos** to select a method and review previous
selections. Its card appears above personal information and shows the current
method and name/variant, refreshing after returning from the method screen.
The current method can be changed with the pencil button. The
selector loads the active catalog from the backend; it does not assume a default
or treat missing information as “Sin método anticonceptivo”.

An optional name/variant distinguishes products within the same method. “Otro”
requires a name; “Sin método anticonceptivo” hides it and sends no name. Changing
only the name is supported and retains the previous selection in history.
Dates shown as registered/replaced refer to when the information was recorded,
not clinical dates of contraceptive use.

Cancel leaves saved information unchanged. Saving blocks duplicate submissions,
updates the current method and reloads history. Connection/validation errors
preserve the draft and allow retry; unavailable options can be reloaded. Requests
use the shared authenticated API client, including its session-expiry handling.

The separate `contraception_screen.dart` and `contraceptive_editor.dart` widgets
use the app's typography, palette and rounded cards. `CiclaApiClient` remains the
single public API facade. Its internal Dart parts group account/history,
tracking, periods and studies while sharing one transport, session, error and
upload-deadline policy. Models remain available through the same public import.

```bash
flutter analyze
flutter test
```

## Run on an iPhone simulator

On macOS with Xcode and an iOS simulator runtime installed, run:

```bash
bash scripts/run_ios_simulator.sh
```

This starts an available iPhone simulator, opens its window, and runs Flutter on that
specific simulator. It prefers an already booted iPhone, then an iPhone 17 Pro.
It uses `http://127.0.0.1:8080` and does not need a physical phone or a Wi-Fi connection
to one. Start PostgreSQL and the backend first using the commands below.

Xcode 27 uses **Device Hub** instead of `Simulator.app`, so `open -a Simulator` fails
on that version. The script locates Device Hub in the selected Xcode installation and
also supports the older Simulator app. The pinned Flutter version supports Device Hub.

To choose a specific simulator or backend:

```bash
xcrun simctl list devices available
IOS_SIMULATOR_UDID=<simulator-uuid> API_BASE_URL=http://127.0.0.1:8080 bash scripts/run_ios_simulator.sh
```

The simulator tested locally is **iPhone 17 Pro / iOS 26.3.1**. Flutter supports hot reload
with `r` and hot restart with `R` in the running terminal.

When running this through a sandboxed development agent, CoreSimulator access and Flutter
cache writes may require permission to run outside the sandbox. A sandbox error such as
`CoreSimulatorService connection became invalid` does not by itself mean the runtime is missing.

## Other development targets

Do not commit real environment files or credentials. Pass local values with `--dart-define`
or the configuration mechanism used by the target environment.

For Android emulator:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

The backend must be running before starting the app:

```bash
cd ../backend
./scripts/run_local.sh
```

The app opens at **Iniciar sesión**, or restores a saved mobile session after server
validation. After verified login, navigate calendar months with the arrows or a horizontal
swipe. **Registrar período** or **Editar período** opens the full period editor;
the calendar itself selects days for consultation. Saved menstruation days are
highlighted and loaded from `GET /api/periods` when the app opens. The outlined
day is today. This screen does not display predicted cycle phases.

## Recent completed cycles (HU05.1 / SCRUM-29)

The calendar shows up to three cycles, newest first, including the current cycle
and up to two completed cycles when a current cycle exists. The current cycle starts at the latest recorded period start on or
before today and is shown as ongoing, without an end date or predicted duration.
Its review covers registered days up to today and initially selects today.
Completed cycles use the dates
returned by authenticated `GET /api/cycles/recent`. A cycle runs from a period's
start to the day before the following period starts; the current cycle is excluded.
These dates are distinct from the recorded menstruation dates and durations.

The section refreshes after registering, editing or deleting a period. Loading,
empty history and recoverable errors have separate states, with an independent
retry action. Flutter displays the server's ranges without recalculating them.
Tap a cycle card to review its inclusive dates and duration in a monthly calendar.
Menstruation days use a strong pink fill; a green dot indicates recorded symptoms,
including on menstruation days. Select a day to read all its symptoms below the
calendar. Navigation stays within the cycle's months and days outside its range
cannot be selected. Loading records can be retried without losing the cycle dates.

## Symptoms grouped by cycle (HU05.2 / SCRUM-30, HU05.3 / SCRUM-31)

The cycle detail requests `GET /api/cycles/{startDate}/symptoms`, using the selected
cycle start. It displays the dates, observation cutoff, symptoms and ranking from
that response rather than loading the patient's full symptom history. The calendar
and daily card share that cycle's records; current cycles use the backend's date
in Buenos Aires and initially select that day.

Below the daily detail, `Síntomas más frecuentes` shows up to three symptoms with
their number of recorded days. `Ver todos` expands the remaining symptoms and
`Ver menos` collapses them. Counts and order are provided by the server, including
stable ties and case/whitespace normalization. An empty cycle has an explicit
message. Loading failures offer retry without displaying another cycle's summary.
The calendar keeps its existing period colors, symptom dots and app typography.

## DEV04 verification

Check the full local connection through the technical endpoint:

```bash
curl http://localhost:8080/api/health
```

This endpoint checks:

```text
Flutter -> Spring Boot -> PostgreSQL
```

The backend health endpoint queries the `database_status` table in PostgreSQL.
When everything is available, the endpoint returns `UP` for the application and
database. If PostgreSQL is unavailable, the database status is `DOWN` and the
response uses HTTP `503`.

## Period registration

**Registrar período** or **Editar período** opens a scrolling calendar containing
the complete saved history. Tap dates to mark or unmark menstruation days, then
press **Guardar** once. A lone date starts a five-day range; a nearby date extends
the closest range and fills the gap. Unmarking an edge shortens a range, while
unmarking a middle day ends that range on the previous day so it never splits.
Future dates are disabled and ranges cannot overlap.

Saving sends the final set of contiguous ranges in one `PUT /api/periods` request.
The backend reconciles creates, edits, merges and deletions atomically; Flutter
does not coordinate a sequence of POST, PATCH and DELETE requests. Failed loads
and saves can be retried. Closing with unsaved changes asks before discarding them.
Period changes never delete symptoms because symptoms belong to their calendar
date independently of a period. A newly registered account starts with both
histories empty.

## Checks

```bash
flutter analyze
flutter test
```

## Register symptoms (HU04.1)

From the calendar, choose **Registrar síntoma** or **Administrar síntomas**. The
screen starts on the selected date and provides a weekly strip for changing days.
Mark one or more predefined symptoms and save them together. Marking a symptom
adds it; unmarking one already saved for that date deletes it. Loading and saving
failures can be retried, and leaving or changing the day with unsaved selections
requires confirmation.

The backend rejects the same symptom on the same date, ignoring case and
whitespace differences. A concurrent duplicate is resolved by reloading the
saved history, while ordinary failures keep the pending selection and the active
session. Recording the same symptom on another date remains allowed.

## Predefined symptoms (HU04.2)

The symptom selector offers headache, abdominal pain, back pain, fatigue,
bloating, nausea, breast tenderness, and mood changes. Its Spanish labels are
maintained in `lib/src/symptoms/symptom_options.dart`. New records can only use
these predefined options.
Existing free-text records remain visible on their saved day and can be unmarked
to delete them, but the app does not offer them for new registrations.

The selector orders symptoms by the number of successful registrations across
all dates, using the saved backend history. Ties keep the original list order.
The order updates after saving and is reconstructed when reopening the screen,
so it does not depend on local device preferences.

## Symptoms in period history (HU04.3)

Open **Historial de períodos** and tap a period to see each of its assigned days
and the symptoms recorded on that date. Days without symptoms show only their date; empty symptom sections are hidden.
Tapping a calendar day also shows that day's saved symptoms in the period sheet,
even outside a registered period. Both views support retrying failed reads;
the period detail can be refreshed by pulling down. Symptoms outside a period
remain available through their calendar date.

## Patient registration (HU01.1)

Choose **Registrarme** on the login screen. Complete name, surname, email,
birth date, password and matching confirmation. Required fields are marked with `*`. Tapping the birth date field opens
the Cicla calendar directly without the keyboard. Dates display as `DD/MM/YYYY`; the calendar also lets you choose a
year directly and disables future dates; they must be real dates on or before
today, with no minimum age. Names accept 1–100 trimmed characters, email up to
254 characters, and passwords 8–128 characters (not whitespace-only). Passwords
and confirmation have independent visibility controls.

The form validates input before sending `POST /api/auth/register`; the backend
also validates it. While submitting, fields, navigation and the submit button
are disabled. Validation messages distinguish missing fields, invalid values and exceeded
limits without displaying limits as hints. Server errors appear next to their fields. Connection failures
preserve the form and allow a retry. If the first request succeeded but its
response was lost, a retry may report the already registered email.

Success replaces the form with **Tu cuenta fue creada**, stating that the account
is pending email verification and has no access to a personal space yet. With
SMTP enabled, HU01.2 attempts the initial email after persisting the account.
If that attempt fails, the same confirmation remains visible and offers resend;
the patient does not need to register again. **Ir a iniciar sesión** returns to login with the email prefilled and no
password transferred. Verification itself does not sign the patient in.
The calendar demo and its public navigation have been removed.

Registration also displays structured `429` errors without discarding the form.
Release builds require an HTTPS API URL before sending registration credentials.
Local debug builds continue to support HTTP. Common-password checks
are enforced by the backend and appear beside the password field.


With SMTP configured, successful registration identifies the destination mailbox
and offers **Reenviar correo de verificación**. Resend preserves the confirmation
screen and disables the button while sending; structured rate-limit/send errors
allow retry. The email opens a backend confirmation page in the browser. This
version does not automatically log in or display private calendar data after
verification. When `verificationEmailSent` is false (SMTP failure or local mode
without SMTP), the app keeps the account-created confirmation, explains that
sending was not confirmed and offers the same resend button. Without SMTP,
resend errors remain recoverable on that screen. The existing backend cooldown
is 60 seconds after token preparation, including a failed initial attempt; an
immediate resend may acknowledge the request without sending another email.
Registration and resend use a 30-second network timeout. Verification resend
acknowledges the request generically even if delivery fails, so the UI says it
will attempt sending rather than promising receipt. If no email arrives, retry
after a minute; the newest reserved link supersedes the previous one, even after
a failed send. Mailbox arrival order can differ from request order.


## Login and session restoration (HU01.3)

Login requires `Email *` and `Contraseña *`. Both fields have specific required,
format/maximum-length errors, and password visibility can be toggled. The email is
normalized; password whitespace is preserved. Submission is disabled while pending.
Connection failures and server errors preserve input for retry. Correct credentials
with an unverified email display the verification notice and existing resend option.

After login, **MI CALENDARIO** loads only the patient's periods and symptoms; a new
account starts empty. All clinical calls and `GET /api/auth/me` carry the Bearer
credential. No account IDs are sent to choose whose records to access.

On iOS and Android, `flutter_secure_storage` stores only the credential and expiry,
never the password or clinical data. iOS uses device-only Keychain entries accessible
while unlocked; Android uses the package's encrypted storage. Android backup is
disabled to avoid restoring device-bound session material. iOS Keychain entitlements
are included in all Runner build configurations.

The server session lasts 30 days from login, including when the app is closed.
At startup, a loading screen reads storage and validates `/api/auth/me` before showing
personal data. Offline restoration offers **Reintentar** without erasing the credential.
Expiry or a protected API `401` clears the stored credential and all personal routes,
then shows **Tu sesión venció. Volvé a iniciar sesión.** The app checks the deadline
while open and on returning from the background. Ordinary network failures do not
end an active session. Flutter web is a development target and keeps its credential
only in memory; page reload asks for login again. Release API calls require HTTPS.

### Profile and logout (HU01.5)

The profile icon at the top right of the calendar opens **Perfil**, which shows
the authenticated patient's first name, last name, email and birth date
(`DD/MM/YYYY`) from the server-validated session. These fields are read-only,
remain in memory and are removed on logout or expiry. **Cerrar sesión**
appears only there. It calls `POST /api/auth/logout` to revoke the current server
credential, clears secure storage and personal routes, then returns to login.
Other sessions and saved patient records remain intact. While submitting, actions
are disabled; connection failures preserve the session and allow retrying.

### Password recovery (HU01.4)

**Olvidé mi contraseña** opens a recovery form with the login email prefilled.
The form validates required email, format, and the 254-character limit before
calling `POST /api/auth/forgot-password`, without a Bearer credential. Successful
requests show the same generic confirmation for all emails and explain how to
open the email link, choose a password in the browser, and return to Cicla.
The link expires in 30 minutes. No session is created by requesting recovery.

The confirmation offers resend after 60 seconds and allows using another email.
Sending disables duplicate requests; connection, validation, rate-limit, and
mail errors preserve the email and allow retry. Returning to login from the
confirmation prefills the requested email. Opening recovery clears the previous
login password. Recovery requests use a 30-second timeout and require HTTPS in
release builds. Recovery emails use the backend's existing `smtp` profile and
the same credentials as email verification. A `202` acknowledges the request,
including failed SMTP attempts, without disclosing account existence or promising
delivery. The generic confirmation retains the 60-second resend countdown. The
backend commits the new token/cooldown before sending; a failed or delayed send
does not restore older links. If no email arrives, request a new one after the
countdown. Without that profile, requests
display the controlled mail-unavailable error.

Widget/client tests cover validation, password visibility, normalized requests,
single submission, server/network errors, resend, login-to-empty-calendar,
restoration across app instances, offline retry, stored/server expiry, nested route
removal, Bearer headers and discarding stale responses from an earlier session.

### Native integration check with local captured email

The optional `integration_test/login_flow_test.dart` runs against a local backend
and Mailpit, never a real mailbox. Start a capture inbox bound to loopback:

```bash
docker run --rm -d --name cicla-login-mailpit \
  -p 127.0.0.1:1025:1025 -p 127.0.0.1:8025:8025 axllent/mailpit:v1.27.8
```

In a separate terminal, from `backend/`, launch the test backend on port 8081:

```bash
SPRING_PROFILES_ACTIVE=smtp MAIL_USERNAME=test@example.com MAIL_PASSWORD=local-test \
./scripts/run_local.sh -Dspring-boot.run.arguments='--server.port=8081 --spring.mail.host=127.0.0.1 --spring.mail.port=1025 --spring.mail.properties.mail.smtp.auth=false --spring.mail.properties.mail.smtp.starttls.enable=false --spring.mail.properties.mail.smtp.starttls.required=false --cicla.mail.from=cicla@example.com --cicla.mail.verification-base-url=http://127.0.0.1:8081'
```

These overrides disable SMTP authentication/TLS **only for the loopback capture**;
the normal Gmail profile keeps both required. If `.env` defines active profiles,
its values override inherited environment variables: ensure `smtp` is enabled.
Use a disposable test database if synthetic account retention is undesirable;
this check creates two accounts and clinical test records without deleting existing data.

From `mobile/`, with a booted iPhone simulator:

```bash
flutter test integration_test/login_flow_test.dart -d <simulator-uuid> \
  --dart-define=API_BASE_URL=http://127.0.0.1:8081 \
  --dart-define=MAILPIT_URL=http://127.0.0.1:8025
```

This checks registration, pending-login rejection, the actual captured email link,
verification, login through the UI, native Keychain persistence across fresh app/client
instances, saved clinical data and a second account's empty history. It preserves
any earlier simulator credential. Without `MAILPIT_URL`, the integration check is skipped.
Stop the test backend and run `docker stop cicla-login-mailpit` when finished.

## Medical history integration check

From `mobile/`, with a booted iPhone simulator:

```bash
flutter test --no-pub integration_test/medical_history_flow_test.dart -d <simulator-uuid>
```

This runs the history scenarios with synthetic API responses and PDFs,
using the native document viewer. It checks the four sections, combined date/type
filters, measurement and study navigation, source PDF contents and rendering,
filter persistence, and the exclusion of drafts. The combined scenario saves a
contraceptive change, adjusts a day's symptoms and a biomarker's source analysis,
and edits/deletes another study, checking the refreshed history and filters on return.
It also checks reconciling periods, adding/removing symptoms and editing/deleting
confirmed analyses through their existing screens, including
cancellation, failed requests and retry. Delayed history reloads also verify that
active filters and scroll position survive updates and a failed reload followed
by retry. Deletion scenarios cover the measurement table and chart, the last
measurement, and returning to the calendar and existing study lists.
Saved accounts and clinical records are
not read or changed. The same scenarios run in the widget suite.

History reuses each record's existing actions:

| Record | Available actions |
| --- | --- |
| Current contraceptive | Choose or change through the existing editor. Previous selections are read-only in Anticonceptivos. |
| Period | Open the complete period editor and reconcile marked ranges. Symptoms of removed days are kept. |
| Symptom | Open its day from the daily summary; add or remove selections in **Administrar síntomas**. |
| Measurement | Consult its value and source analysis/PDF; changes belong to the source analysis. |
| Confirmed blood analysis | Edit or delete from Detalle del estudio. Its PDF viewer only consults the original document. |
| Other study | Edit metadata from its card; delete with confirmation from the original PDF viewer. |

## Editing periods

Period actions open the same complete-history calendar described above. Marked
days are grouped into inclusive contiguous ranges, and **Guardar** submits their
final state atomically. This single operation can create, shorten, extend, merge
or remove ranges. Closing with changes requires confirmation; a failed save keeps
the selection for retry. Removing period days keeps symptoms registered on those
dates.

## Editing and deleting symptoms

The calendar day sheet and period detail show saved symptoms as pills. Tapping a
pill, **Registrar síntoma** or **Administrar síntomas** opens the same screen for
that date. There are no per-record pencil or trash actions in the current mobile
interface: saving compares the final selection with the stored records, sends
`POST /api/symptoms` for newly marked options and `DELETE /api/symptoms/{id}` for
unmarked ones, then reloads the history. Controls are disabled while saving.

The backend and API client retain `PATCH /api/symptoms/{id}` support, but the
current productive screen does not invoke it. Canceling or discarding pending
changes leaves saved data unchanged; errors preserve the selections for retry.

## Period day summary

The period detail shows a horizontal summary, ordered from the inclusive start
to the end date. Swipe left to move forward through its daily cards; each card
shows the date and symptoms for that day, with an explicit empty state when none
were registered. Dates outside that period are not included. The first and last
days are marked. Each card offers `Administrar síntomas`, opening the
multi-selection screen with that day's date selected and refreshing the summary
on return. Tapping a symptom pill opens that same screen; the horizontal position
is preserved after saving.
Changing the period dates resets the summary to its new first day.


## Carga de otros estudios (HU15.1 / SCRUM-63)

Desde **Estudios médicos → +** se elige **Análisis de sangre** u
**Otro estudio** en un menú. Cada opción abre la carga correspondiente.
La segunda opción permite elegir un PDF, ver su nombre y tamaño, y guardarlo sin
pasar por extracción o revisión de resultados. Reutiliza el límite de 10 MB, la
sesión autenticada y el manejo de errores de la carga de sangre.

La carga usa `POST /api/other-studies`. Cada archivo seleccionado recibe una
clave de idempotencia que se conserva al reintentar; elegir otro archivo genera
una nueva clave. La confirmación indica que el PDF quedó guardado en la cuenta.
Los PDFs guardados aparecen en **Otros estudios**, dentro de **Estudios médicos**,
y se pueden tocar para consultar el documento original. No requieren confirmar
resultados.

### Fecha y categoría (HU15.2 / SCRUM-64)

La carga de **Otro estudio** requiere elegir la fecha en la que se realizó
(sin fechas futuras) y una categoría: Ecografía, Mamografía, Papanicolaou (PAP),
Colposcopía, Resonancia magnética, Tomografía, Radiografía u Otro. No se propone
la fecha de carga como fecha del estudio. El historial muestra ambos datos y se
ordena por la fecha del estudio. Los PDFs anteriores conservan sus datos originales
y muestran fecha y categoría sin informar hasta que la paciente las complete
desde la edición.
El formulario pide primero el PDF y después muestra fecha y categoría, con errores
junto a cada campo. Si falla la conexión y no se conoce el resultado del envío,
el PDF y los datos quedan bloqueados hasta resolverlo con **Reintentar**. Se repiten
los mismos bytes, datos y clave para recuperar la carga original sin duplicarla.
Un rechazo definitivo del archivo permite elegir otro PDF. La carga de sangre
mantiene su flujo.


### Edición de otros estudios (HU15.3 / SCRUM-65)

El lápiz de cada tarjeta de **Otros estudios** abre **Editar estudio**, con
nombre, fecha y categoría precargados. La fecha usa el calendario de Cicla y
el formato abreviado; cada categoría mantiene su ícono. **Guardar cambios**
actualiza los datos y refresca el historial; **Cancelar** vuelve sin guardar.
El documento original sigue abriéndose al tocar la tarjeta.

El nombre debe tener 1–255 caracteres, y fecha y categoría son obligatorias.
Los estudios anteriores sin esos datos pueden completarse desde esta pantalla.
Si falla la conexión se conserva el borrador para reintentar; durante el guardado
se bloquean envíos duplicados. Un estudio que dejó de estar disponible muestra
una acción para volver y actualizar la lista. La edición utiliza
`PATCH /api/other-studies/{id}` y no reemplaza ni vuelve a subir el PDF.

Los nombres de otros estudios no se pueden repetir dentro de una misma cuenta,
aunque cambien mayúsculas o espacios de los extremos. Al editar, el conflicto se
muestra junto al nombre y conserva el borrador para corregirlo. En una nueva carga,
si el nombre inicial está ocupado se agrega un sufijo como **(2)**; el nombre del
PDF original no cambia. Los duplicados anteriores se conservan para corregirlos.


### Consulta del documento original (HU15.4 / SCRUM-66)

Al tocar cualquier parte de una tarjeta de **Otros estudios**, salvo el lápiz
de edición, se abre el PDF original dentro de la app. El título muestra el nombre editable del estudio;
el archivo conserva su nombre original. El visor compartido con análisis de
sangre permite ampliar y desplazar el documento y muestra **Página X de Y**,
con controles anterior/siguiente deshabilitados en los extremos.

La descarga utiliza la sesión autenticada y `GET /api/other-studies/{id}/document`.
Si el estudio ya no está disponible, se ofrece **Volver a estudios**;
los errores de descarga permiten **Reintentar**. Los fallos al abrir el PDF
muestran un mensaje propio y permiten volver a cargarlo.


### Eliminación de otros estudios (HU15.5 / SCRUM-67)

Al abrir el documento de **Otro estudio**, la papelera del encabezado permite
eliminarlo. Primero se muestra una confirmación con el nombre del estudio y
se aclara que se eliminará también el PDF original de forma permanente.
**Cancelar** conserva el estudio. Tras confirmar, se bloquean nuevos envíos
y la salida mientras se procesa la eliminación.

La app usa `DELETE /api/other-studies/{id}`. Al terminar vuelve al historial,
actualiza la lista y muestra **Eliminamos el estudio.** Si falla la conexión,
conserva la pantalla y permite volver a intentarlo; un `404` al reintentar se
considera resuelto porque el estudio ya no está disponible.

### PDF processing rejection (M-14, step 07)

The backend may reject a PDF with HTTP 422 and code
`PDF_PROCESSING_LIMIT_EXCEEDED`. Both upload types preserve the server message
and treat it as a definitive rejection: choose a shorter/different document;
this is not a connection failure to retry with the same rejected bytes. The
existing upload UI already implements that behavior, with specific API/widget
regressions added. Original PDFs remain unchanged. Page limits apply to both
types; text/result budgets apply only to blood-analysis extraction. Thresholds
are configured on the backend and are not duplicated as mobile clinical rules.

### Recoverable PDF processing failures (M-14, step 08)

Both multipart upload types preserve the backend code/message for 503
`PDF_PROCESSING_BUSY`, 504 `PDF_PROCESSING_TIMEOUT` and 503
`PDF_PROCESSING_UNAVAILABLE`. They are retryable: the existing screen keeps the PDF,
UUID and original metadata and shows the explicit retry action. No automatic retry
loop or asynchronous jobs protocol is introduced. A retry can recover an upload
already saved before a lost response. Structural 422 remains definitive and asks for
another PDF. API/widget regressions cover the three operational codes, unchanged
bytes/key on retry and the existing 422 behavior.

### Complete upload deadline (M-18)

Both multipart upload types use one 60-second client budget for sending the PDF,
waiting for response headers and reading the complete response body. When that
deadline expires, the abortable request releases its own transport resources
without closing the shared HTTP client or interrupting another upload.

A timeout or broken response stream remains an uncertain, retryable result: the
screen reuses the same UUID, PDF bytes, filename and original metadata. The
backend may already have persisted the first attempt, so the retry relies on the
existing idempotency contract instead of generating a new upload identity.
