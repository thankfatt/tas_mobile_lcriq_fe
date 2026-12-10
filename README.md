# LCRiQ Reader Flutter

Flutter app communicates with the FastAPI backend `tas_mobile_lcriq_be`
(phase-9 dashboard build); the backend remains responsible for
TCP/LCP communication with the physical LCR.iQ.

## Backend routes used by the app

- `POST /api/v1/auth/token` with JSON `{"username", "password"}` returns
  `{access_token, token_type, expires_in, role, username}` (`role` is `ADMIN`
  or `OPERATOR`; default lifetime 60 minutes, no refresh token).
  `GET /api/v1/auth/me` validates the saved token and returns `{id, username,
  role}`. Authenticated requests send `Authorization: Bearer <token>`.
- When any protected route answers `401` (expired/invalid token, or the account
  was deactivated) the app deletes the saved token and returns to the login
  screen. `403` means the account lacks the role for that action.
- Error responses use `{"success": false, "error": {"code", "message"}}`.
  Control commands rejected with 401/403/422 or with `DEVICE_BUSY`,
  `DEVICE_NOT_CONNECTED`, `DELIVERY_PRECONDITION_FAILED` and similar codes are
  recorded as FAILED (nothing reached the device). Timeouts, 5xx and
  `COMMAND_OUTCOME_UNKNOWN` are recorded as UNKNOWN.
- The backend does not provide self-registration, password reset, or logout.
  An ADMIN must create accounts (`python -m scripts.create_admin --username
  admin` for the first one). The debug-only local test login `admin` /
  `admin123` is used only when the backend cannot be reached; if the backend
  answers, the credentials are always verified by the backend.
- **Ghi nhớ mật khẩu** uses Android/iOS secure storage rather than
  SharedPreferences.
- `GET /health` checks that the Python API is reachable.
- `GET /api/v1/dashboard`, `/api/v1/device/status`, and
  `/api/v1/device/delivery-details` read dashboard measurements, delivery state,
  and preset details. The home screen also shows the dashboard's
  `delivery.latest_transaction` fields when a transaction is available.
- `GET /api/v1/measurements/sessions?skip=0&limit=100` lists stored
  measurement sessions (`items[]` with `session_code`, `status`,
  `capture_status`, `preset`, `target_quantity`, `started_at`, `completed_at`
  ...). ADMIN sees all sessions; OPERATOR sees only their own. The previous
  database log endpoints are not available in this backend.
- `POST /api/delivery/preset` sends `{ "value": 12.34, "field_number": 5 }`
  (the value is rounded to 4 decimals, the maximum the backend accepts).
- `POST /api/delivery/start`, `/stop`, and `/end` control delivery. These
  routes do not accept `command_id`, do not provide idempotency, and require
  the ADMIN role. The app does not expose a pause action.

Values are read on connect or when **REFRESH** is pressed. Commands are not
automatically retried. If a command response is lost, verify the device state
before deciding whether to send it again. API/device errors are shown in the
app log.

The Python Server settings page links to a local history of START, STOP, and
END request attempts. This history is stored on the phone; it is not a backend
command log or a confirmation that the physical device executed the request.

## Configure and run

1. Start the Python server from the `tas_mobile_lcriq_be` project with the LCR.iQ device address
   configured on the backend. For Android Emulator, keep the default localhost
   bind:

   ```powershell
   .\.venv\Scripts\python.exe -m api --host 127.0.0.1 --port 5001 --lcr-host <LCR_DEVICE_IP> --lcr-port <LCR_DEVICE_PORT>
   ```

2. In the app's Python Server settings, enter the HTTP API host and port.
   Android Emulator reaches the development computer at `10.0.2.2:5001`.
   For a physical Android phone, either:
   - use USB with debugging enabled, run `adb reverse tcp:5001 tcp:5001`, and
     enter `127.0.0.1:5001`; or
   - connect phone and computer to the same trusted Wi-Fi, start the API with
     `--host 0.0.0.0 --port 5001`, and enter the computer's LAN IPv4 address
     (find it with `ipconfig`), not `10.0.2.2`.
3. If using Wi-Fi, allow inbound TCP port 5001 only on the computer's Private
   network profile. Test `http://<COMPUTER_LAN_IP>:5001/health` in the phone's
   browser before connecting in the app. If that URL does not open, check the
   bind address, same-network/Wi-Fi client isolation, and firewall.
4. Sign in with an account created in the backend, then press **CONNECT**.
   The app checks `/health` and reads the dashboard, including the latest
   transaction when available. Press **REFRESH** to read it again. Set Preset,
   Start, Stop, and End require an ADMIN account.

The app's host/port fields are the Python HTTP API address, not the physical
LCR.iQ address. The physical device IP/port are currently configured when the
Python server starts; this backend does not expose a runtime endpoint to change
them.

## Android app icon and splash screen

Replace these sample images with your own PNG files:

- `assets/branding/app_icon.png`: square 1024x1024 app icon.
- `assets/branding/app_icon_foreground.png`: transparent adaptive-icon
  foreground; keep the logo centered with clear margins for Android icon masks.
- `assets/branding/splash_logo.png`: transparent centered logo for the launch
  screen.

Then regenerate Android resources from the project root:

```powershell
dart run flutter_launcher_icons
dart run flutter_native_splash:create
flutter clean
flutter pub get
flutter build apk
```

Android 12 and newer show the system splash layout (background color plus a
centered icon); older Android versions use the configured centered splash image.
The splash is visible only while Android starts Flutter, then disappears when
the app draws its first frame.

All protected backend routes require a valid account session; control routes
additionally require ADMIN. Binding to `0.0.0.0` makes the API reachable from
the LAN; use only on a trusted development network and restrict the firewall
rule. Do not expose it to the Internet or an untrusted LAN. HTTP cleartext is
enabled in the Android app for local development; use HTTPS before production
deployment.
