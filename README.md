# Silah — Masjid Community App

Silah connects worshippers with their local masjid and gives masjid teams tools to manage prayer schedules, announcements, members, and community contributions.

## Project layout

- `app/` — Flutter app for Android, iOS, web, and desktop targets.
- `backend/` — NestJS REST API with Prisma and PostgreSQL.

## App features

- Phone sign-in, profile onboarding, and masjid administrator onboarding.
- Masjid search, QR connection, and saved primary masjid.
- Daily prayer and jama'ah schedules, announcements, and push notifications.
- Qibla compass, Quran chapter reader with Arabic and English text, and saved reading position.
- Sandha plan status and separate masjid and super administrator dashboards.

## Run the Flutter app

```sh
cd app
flutter pub get
flutter run
```

The app currently connects to the configured Silah API in `app/lib/core/network/api_service.dart`. Quran chapter and verse text is loaded from [AlQuran Cloud](https://alquran.cloud/api); the reader needs an internet connection.

## Run the backend locally

```sh
cd backend
npm install
cp .env.example .env
npm run prisma:generate
npm run start:dev
```

Set `DATABASE_URL` and the JWT secrets in `backend/.env` for your environment. The API uses the `/v1` prefix; Swagger is served at `/v1/docs` when the backend is running. Configure a real OTP provider and Firebase Admin credentials (`FIREBASE_SERVICE_ACCOUNT_JSON`, or Application Default Credentials) before using push notifications. Keep the service-account secret in your deployment secret manager, not in source control.

## Run the API and admin portal with Docker Compose

The default server configuration uses the existing PostgreSQL server. Silah
publishes two loopback ports. A reverse proxy on the same host can reach the
[admin portal](http://127.0.0.1:8180) at port 8180 and the
[API](http://127.0.0.1:8181/v1/docs) at port 8181. The portal proxies
`/v1/` to the API on the private `silah_network` bridge. PostgreSQL keeps its
existing port, normally 5432. On the target Linux server, check for listeners
with `sudo ss -ltn '( sport = :8180 or sport = :8181 )'` before starting.

### Create the server database

For a new installation, open `psql` as a PostgreSQL administrator on the
database server (for example, `sudo -u postgres psql -d postgres` on Linux).
Run the following commands. The password prompt keeps the password out of SQL history.

```sql
CREATE ROLE silah_user LOGIN;
\password silah_user
CREATE DATABASE silah_db OWNER silah_user;
```

From the repository root on the deployment server, copy `.env.example` to `.env`.
Set `POSTGRES_PASSWORD` to the role password and generate independent values for
`JWT_ACCESS_SECRET` and `JWT_REFRESH_SECRET` (run `openssl rand -hex 32` separately
for each secret). A hex database password also works directly in the generated
connection URLs. For an existing password with reserved URL characters, set
`DATABASE_URL` and `DIRECT_URL` explicitly using percent-encoded credentials.

`POSTGRES_HOST=host.docker.internal` reaches PostgreSQL on the Docker host via
the configured host gateway. If PostgreSQL is on another server, set
`POSTGRES_HOST` to its reachable DNS name or IP. PostgreSQL must listen on the
reachable interface, and its firewall and `pg_hba.conf` must allow connections
from the containers to `silah_db` as `silah_user`.

### Start the services

For a fresh, empty database, initialize its schema and roles once. Set
`BOOTSTRAP_SUPER_ADMIN_PHONE` in `.env` before the seed if provisioning an admin.

```sh
docker compose build
docker compose run --rm --no-deps -e RUN_DB_SYNC=true -e RUN_DB_SEED=true migrate
docker compose up --detach --wait --no-build
docker compose ps --all
curl -fsS http://127.0.0.1:8180/v1/health
```

For subsequent deployments from source, run `docker compose up --build --detach --wait`.
Normal server startups leave schema sync and seeding disabled. The one-shot
`migrate` service exits with code 0. The API readiness check queries PostgreSQL.
Use `docker compose logs migrate backend web` for startup errors. Docker retains
three 10 MB log files per container.

Set `DOCKERHUB_USERNAME` and `APP_VERSION` for the backend, migration and web
image tags. To use a different environment file on Linux, for example, run
`export ENV_FILE=.env.server.local` and use `docker compose --env-file "$ENV_FILE"`
in place of `docker compose` in the commands above. This selects the same file
for Compose interpolation and the backend container. The web container receives
only the public API base URL.

### Use a bundled PostgreSQL instance locally

For a fresh local install, set `COMPOSE_PROFILES=local-db`, `POSTGRES_HOST=postgres`,
`RUN_DB_SYNC=true` and `RUN_DB_SEED=true` in the root `.env`, then run
`docker compose up --build --detach --wait`. When reusing an existing local
volume, keep its database name, user and password. The previous local setup
uses `masjid_db`. `docker compose down` retains the volume. The optional
`redis` profile exposes no host port.

The current API supports direct phone sign-in, and the OTP service needs an SMS
transport for public deployment. Push delivery requires Firebase Admin credentials.
Media uploads require `SUPABASE_URL`, `SUPABASE_SECRET_KEY`, the public
`silah-media` bucket and the private `silah-private` bucket.

## Build checks

From `app/`, run `flutter analyze`. From `backend/`, run `npm run build`.
