# Railway Remote Control System

This is a Railway-ready version of the Discord bot + backend + AHK client.

## Polling rules

The backend controls the client delay:

| User state | Poll delay |
|---|---:|
| Free idle | 75 seconds |
| Premium idle | 15 seconds |
| Active remote session | 3 seconds |

These are environment variables:

```env
FREE_POLL_SECONDS=75
PREMIUM_POLL_SECONDS=15
ACTIVE_REMOTE_POLL_SECONDS=3
REMOTE_SESSION_SECONDS=600
```

`REMOTE_SESSION_SECONDS=600` means every remote command opens or extends a 10-minute active session.

## Railway services

Use one GitHub repo, but create two Railway services from it.

### Service 1: backend web service

Start command:

```bash
uvicorn app.main:app --host 0.0.0.0 --port $PORT
```

Set variables:

```env
BACKEND_API_KEY=make-this-long-and-random
LICENSE_KEY_PEPPER=make-this-long-and-random-too
DATABASE_URL=${{Postgres.DATABASE_URL}}
FREE_POLL_SECONDS=75
PREMIUM_POLL_SECONDS=15
ACTIVE_REMOTE_POLL_SECONDS=3
REMOTE_SESSION_SECONDS=600
DEVICE_LIMIT_FREE=1
DEVICE_LIMIT_PREMIUM=1
```

### Service 2: Discord bot worker

Start command:

```bash
python -m app.bot
```

Set variables:

```env
DISCORD_BOT_TOKEN=your-token
DEV_GUILD_ID=optional-test-server-id
BACKEND_BASE_URL=https://your-backend-url.up.railway.app
BACKEND_API_KEY=same-as-backend
```

### Service 3: PostgreSQL

Add a Railway PostgreSQL database to the project.

The backend service should use:

```env
DATABASE_URL=${{Postgres.DATABASE_URL}}
```

## Discord commands

- `/freekey` — user gets a free license
- `/resetkey` — user resets their own key
- `/mystatus` — user checks license + poll state
- `/remote action` — queue start/pause/resume/stop/status/screenshot
- `/endremote` — ends the fast 3-second active session
- `/grantpremium member` — admin-only premium grant

## AHK setup

Open:

```text
remote_control_client_public.ahk
```

Change this line before giving it to users:

```ahk
ServerUrl := "https://YOUR-RAILWAY-BACKEND-URL"
```

to your real Railway backend URL.

Then distribute that AHK file.

## Local test

1. Copy `.env.example` to `.env`
2. Fill `DISCORD_BOT_TOKEN`
3. Run:

```powershell
python -m pip install -r requirements.txt
.\start_backend_local.bat
```

4. Open a second terminal:

```powershell
.\start_bot_local.bat
```

5. Visit:

```text
http://127.0.0.1:8000/health
```

## Scaling note

This is much better than fixed 3-second polling because the backend controls delays. For 10,000 clients:

- 10,000 free idle clients at 75s ≈ 134 req/sec
- 10,000 premium idle clients at 15s ≈ 667 req/sec
- Active sessions at 3s should be temporary and limited

For a real 10,000-user launch, add Redis or a queue/cache before pushing heavy usage.
