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
also supports the older Simulator app. Flutter 3.47.6 supports Device Hub.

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

For Chrome:

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

The backend must be running before starting the app:

```bash
cd ../backend
docker compose up -d
./mvnw spring-boot:run
```

The backend allows local CORS requests from `localhost` and `127.0.0.1` so the Flutter
app can call the API when running in Chrome.

The first screen is the Cicla calendar. Navigate months with the arrows or a horizontal
swipe, then tap a day to confirm a period start. The assigned menstruation days are
highlighted and loaded from `GET /api/periods` when the app opens. The outlined day is
today. This screen does not display predicted cycle phases.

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

The calendar includes the first periods feature:

```text
HU03.1: register that a period started on a selected date.
```

For now it stores the date for the local demo patient created by the backend migrations.
HU03.2 assigns an initial duration of five days, including the start date. The calendar
marks all assigned days, including when a period crosses a month or year boundary.
Tapping any day in that range shows its saved start, duration, and inclusive end date
rather than offering another daily registration.

HU03.3 adds **Modificar finalización** to registered calendar days and the period
detail in history. Choose the last real day, review the inclusive duration, and
save. Dates before the start cannot be selected. Canceling preserves the record;
failed saves can be retried. The calendar and history reflect the saved duration,
and symptoms outside the updated range remain available on their calendar dates.

## Checks

```bash
flutter analyze
flutter test
```

## Register symptoms (HU04.1)

From the calendar, choose **Registrar síntoma**. The form starts with the selected
calendar date; tap the date to change it. Choose a predefined symptom and save.
Choose **Otro** to enter a symptom not in the list (up to 100 characters). The screen lists saved symptoms for that date and allows retrying a
failed load or save. A failed save preserves the entered text. Successful saves
use the palette's baby pink confirmation.

## Predefined symptoms (HU04.2)

The symptom selector offers headache, abdominal pain, back pain, fatigue,
bloating, nausea, breast tenderness, and mood changes. Its Spanish labels are
maintained in `lib/src/symptoms/symptom_options.dart`. It saves one choice per
registration through the existing symptoms API. Failed saves keep the selection;
a successful save clears it for the next entry. Existing free-text records remain
visible in the daily history.

The selector orders symptoms by the number of successful registrations across
all dates, using the saved backend history. Ties keep the original list order.
Previously entered custom symptoms are offered again; **Otro** always stays
last. The order updates after saving and is reconstructed when reopening the
screen, so it does not depend on local device preferences.

## Symptoms in period history (HU04.3)

Open **Historial de períodos** and tap a period to see each of its assigned days
and the symptoms recorded on that date. Days without symptoms show only their date; empty symptom sections are hidden.
Tapping a calendar day also shows that day's saved symptoms in the period sheet,
even outside a registered period. Both views support retrying failed reads;
the period detail can be refreshed by pulling down. Symptoms outside a period
remain available through their calendar date.

## Patient registration (HU01.1)

Choose **Registrarme** in the calendar header. Complete name, surname, email,
birth date, password and matching confirmation. Required fields are marked with `*`. Birth dates can be typed as
`DD/MM/YYYY` or selected from the Cicla calendar, which also lets you choose a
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
SMTP enabled, HU01.2 sends the verification email and offers resend as described
below. Login remains for HU01.3 from the first-cycle report.
**Volver al calendario demo** returns to
the existing calendar, clearly identified as demonstration data, independently
of the created account. Do not enter real patient information in this demo.

Registration also displays structured `429` errors without discarding the form.
Release builds require an HTTPS API URL before sending registration credentials.
Local debug builds continue to support the HTTP demo. Common-password checks
are enforced by the backend and appear beside the password field.


With SMTP configured, successful registration identifies the destination mailbox
and offers **Reenviar correo de verificación**. Resend preserves the confirmation
screen and disables the button while sending; structured rate-limit/send errors
allow retry. The email opens a backend confirmation page in the browser. This
version does not automatically log in or display private calendar data after
verification. Without SMTP, the app explicitly reports that sending is unavailable
in the local demo. Registration and resend use a 30-second network timeout.
