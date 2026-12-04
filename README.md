# LCRiQ Reader Flutter

Flutter app communicates with the FastAPI backend in `../lcr_iq_phase8`; the
backend remains responsible for TCP/LCP communication with the physical LCR.iQ.

## Backend routes used by the app

- `GET /health` checks that the Python API is reachable.
- `GET /api/v1/device/dashboard` reads measurements, delivery state, and last
  delivery summary and the device serial ID through one device session.
- `GET /api/v1/logs/system?device_id=<serial>` and
  `GET /api/v1/logs/device?device_id=<serial>` show database-backed request
  history filtered to the connected LCR.iQ serial ID.
- `POST /api/delivery/preset` sends `{ "value": 12.34, "field_number": 5 }`.
- `POST /api/delivery/start`, `/stop`, `/pause`, and `/end` send a UUID
  `command_id`. Repeated requests with the same ID are not redispatched within
  24 hours; `/stop` and `/pause` refer to the same Pause action.

The app refreshes the values every five seconds after connecting. Commands are
not automatically retried. If a response is lost, the app retains the command
ID and uses it if the operator repeats that action; after an uncertain result
or reconnection it reads the device dashboard to synchronize actual state.
API/device errors are shown in the app log.

The Python Server settings page links to the local command history, including
the command ID, device, send time, and backend response for each START, STOP,
or END attempt. The history is stored on the phone. Clearing pending command
IDs removes only the app's saved IDs; it does not cancel or clear backend
idempotency records. A new ID may be treated as a new physical command, so
verify device state before using that action.

The separate database-log screen is available while connected. The backend
stores API request activity in `system_logs` and device API interactions in
`device_logs` in SQLite (`LCR_LOG_DATABASE_PATH`, default
`../lcr_iq_phase8/lcr_logs.sqlite3`). These entries are not the device's
internal Audit Trail; the currently reviewed LCP protocol does not expose an
Audit Trail read operation.

## Configure and run

1. Start the Python server in `../lcr_iq_phase8` with the LCR.iQ device address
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
4. Press **CONNECT**. The app checks `/health`, then reads current temperature,
   Gross Quantity, Gross
   Preset, delivery state, and documented last-delivery fields, then refreshes
   them periodically. Set Preset, Start, Stop, and End send the matching
   control API request.

The latest-delivery panel shows flow, gross quantity, start/end readings,
timestamps, average temperature, and product metadata. LCP Revision L does
not confirm a product-name field for LCR.iQ, the Field 128 flow time-base
mapping is unresolved, and Field 17 is a cumulative totalizer rather than a
confirmed last-delivery end reading; those limits are shown as UNKNOWN or
explained in the UI.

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

The current Python API has no authentication and includes device-control
routes. Binding to `0.0.0.0` makes it reachable from the LAN; use only on a
trusted development network and restrict the firewall rule. Do not expose it
to the Internet or an untrusted LAN. HTTP cleartext is enabled in the Android
app for local development; use HTTPS and add backend
authentication/authorization before production deployment.
