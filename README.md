# installer

The estate's host installer. One command puts an estate app on a fresh Laravel host, as a backend, a frontend, or
both in one host (standalone):

```bash
bash install.sh <app> <host folder>        # standalone bash: a blank server, or any folder
php artisan rointa:install <app>           # from a fresh Laravel app that requires rointa/installer
```

```bash
# a dev machine: the backend, then its frontend (each folder made when missing)
bash path/to/installer/install.sh asfram C:/Users/me/Api/back-asfram
bash path/to/installer/install.sh asfram C:/Herd/front-asfram

# one host holding both: the frontend calls its own API (APP_URL/api/v1)
bash path/to/installer/install.sh asfram /var/www/asfram --side=standalone

# from a fresh Laravel app (laravel/laravel: a backend; the blank React kit: a frontend or standalone)
composer require rointa/installer --dev
php artisan rointa:install asfram

# later: a new release of the estate, installed over the host
php artisan rointa:upgrade               # or: bash install.sh --upgrade --host=<folder>
```

The same works for `nexus`, `ora`, `ngonbe` and any app with the two packages `kx-<app>` (backend) and `ko-<app>`
(frontend).

| What | How the installer decides |
|---|---|
| The side | Asked, with a default: an existing Laravel's blank React kit is a frontend (standalone when it already requires a `rointa/kx-*`), any other Laravel host a backend (asked nothing: the other sides need the React kit). A host still to make: its folder's name (`back*`, `api*`: backend; `front*`, `web*`, `site*`, `www*`: frontend). `--side=backend\|frontend\|standalone` answers it. |
| The host | A missing or empty folder is made with the side's kit: `composer create-project laravel/laravel` (at the Laravel the estate requires) or `laravel/blank-react-starter-kit --stability=dev` (asked: yes). |
| The app | `<app>` is `rointa/kx-<app>` on a backend, `rointa/ko-<app>` on a frontend, both on a standalone host. Its `scripts/install-host.sh` says what it is (see "Apps"). `<org>/<app>` (or `--github-org`) reads the repositories from another GitHub organization than `rointa` (a fork). |
| Laravel | The `laravel/framework` constraint of the app's base packages (`x-assistants`, `o-bases`): an existing host whose Laravel does not meet it is refused before anything changes (a fresh host and `--from` carry it over); a host made by the run is checked once made. |
| The other side | The host's name with back and front swapped (`back-asfram` and `front-asfram`, `backnexus` and `frontnexus`), else `back-<app>` / `front-<app>`. The backend's `FRONTEND_URL` defaults to it. The frontend finds the backend's `.env` beside it, in Herd's parked folders or among Herd's links, and takes from it the API's address, the realtime key, testing mode, the name and the locales. |
| Herd (dev) | A host whose folder is not parked is linked (`herd link`). Herd's nginx is sent to Octane by the installers (`x-bases:install`; the frontend's `o-bases:install --herd-octane --herd-proxy`), which isolate a site Herd has no nginx file for yet. On Windows, a `.test` name missing from the hosts file is added after the install (asked: yes; Windows asks for an administrator). |

It is one standalone bash file. It needs no rointa package, no `vendor/` and no access to the estate before it runs:
it sets that access up itself. It knows the estate and the sides, never an app.

The repository is also a small Laravel package (`rointa/installer`, PHP 8.2+, Laravel 11 to 13) for the artisan path:
`rointa:install` and `rointa:upgrade` run `install.sh` with bash for the app they run in (`--host` is that app's
folder). They are thin:

- the script runs from a copy in the system's temporary folder, since the install's `composer update` replaces
  `vendor/`, this package included;
- the child's environment leaves out the host's `.env` keys, which Laravel had put in the process' environment
  and which `artisan` would prefer over the `.env` the script writes;
- bash is `ROINTA_BASH`, else Git Bash on Windows (never `System32\bash.exe`, which is WSL), else `/bin/bash`;
- the terminal is handed over as it is, so the questions work the same.

Every option is the script's, passed as given, except `--env=KEY=VALUE`. Artisan takes every option starting with
`--env` as its own environment, so write `--set=KEY=VALUE` instead. In production (`--no-dev`), a dev-required
`rointa/installer` leaves `vendor/` with the install: run `bash install.sh` for the next upgrade there.

`install-backend.sh` and `install-frontend.sh` are the former names, kept as two-line wrappers:
`bash install-frontend.sh --app=nexus` runs `bash install.sh --side=frontend --app=nexus`.

## Apps

Each app's packages carry `scripts/install-host.sh`. For the estate's apps it is a short manifest: its `describe`
prints the package, its title, `steps=standard`, its `.env` prefix and every estate package it reaches. The installer
then runs its own **standard steps** for the side:

- **backend:** `composer require rointa/kx-<app>`, the one `composer update`, then
  `php artisan kx-<app>:install --frontend-url=... [--testing] [--demo]`;
- **frontend:** `composer require rointa/ko-<app>` with Octane (RoadRunner's packages on Windows), the one
  `composer update`, then the frontend server script's order: `o-bases:install` (Octane, Herd, the realtime key),
  `ko-<app>:install --skip-estate`, `o-bases:env`, `migrate` and `npm run build`.

Their options:

| Side | Options |
|---|---|
| both | `--url=URL` (`APP_URL`; dev: `http://<folder>.test`), `--name=NAME` and `--locales=LIST` (`<PREFIX>_NAME`, `<PREFIX>_LOCALES`), `--testing` / `--no-testing` (dev; asked), `--without=LIST`, `--installer-args='...'`, `--skip-estate` |
| backend | `--frontend-url=URL` (`FRONTEND_URL`), `--demo` |
| frontend | `--backend=URL` (`BACKEND_API_URL`, ending in `/api/v1`), `--backend-env=FILE`, `--realtime-key=KEY`, `--octane=SERVER`, `--herd` / `--no-herd`, `--build` / `--no-build` |
| standalone | both sides' options, but `--frontend-url`, `--backend`, `--backend-env` and `--realtime-key`: the host is both |

An app whose install differs keeps a full script instead, with its own steps, through the contract below; the
installer runs it the same way.

### Standalone: one host, both sides

A standalone host is Laravel's blank React kit requiring both `rointa/kx-<app>` and `rointa/ko-<app>`. One address
serves the site, and its API at `/api/v1`: `FRONTEND_URL` is `APP_URL`, and `BACKEND_API_URL` is `APP_URL/api/v1`.
Both sides' scripts must say `steps=standard`. The installer runs their phases across the two:

1. both requires;
2. the one `composer update`;
3. the backend's installer (`kx-<app>:install`: its `.env`, migrations and Reverb's key);
4. the frontend's: `o-bases:install` with `--backend-env` set to the host's own `.env` (its realtime key),
   `ko-<app>:install --skip-estate`, `o-bases:env` and `npm run build`.

There is no `migrate` for the frontend. The database is the backend's: `x-bases:migrate` builds the framework tables
the drivers use, and the kit's `0001_01_01_*` migrations would build them again.

- **Serving:** `php artisan x-bases:serve --workers=8`. One Octane serves the pages and the API they call. A page
  holds one worker while its API call needs another, so two workers (a backend's default) can leave pages waiting on
  their own API.
- **Production:** the server scripts provision either a backend or a frontend, so a standalone host gets no
  hand-off. Its server (nginx to Octane, Reverb's `/_ws/` proxy, the services) is set up by hand.
- **Known limits:**
  - the two sides' `check_getPlatformContact()` and `getPlatformContact()` helpers share their names. Whichever
    package loads first answers for both: the backend's reads the database, the frontend's the backend's settings.
  - o-bases' secure headers (a CSP on the `web` group) also reach Horizon's and Pulse's dashboards.

### A new app

1. Copy `scripts/install-host.sh` from `kx-ora` into `kx-<name>`, and from `ko-ora` into `ko-<name>`.
2. In each, set `package=`, `title=`, `env=` (the prefix of its `<PREFIX>_NAME` and `<PREFIX>_LOCALES` keys) and
   `packages=` (its closure of rointa/* requires, itself last). A dev run warns when that list has drifted from the
   estate on disk.
3. Give the package's `.gitattributes` the line `*.sh text eol=lf`.

Its `kx-<name>:install` takes the standard backend's options (`--frontend-url`, `--testing`, `--demo`, `--without`,
`--skip-estate`) and its `ko-<name>:install` the frontend's (`--skip-estate`, `--backend`, `--url`). Nothing changes in
this repository: `bash install.sh <name> <folder>` finds it, in dev and in prod alike.

## A blank server (prod)

First PHP, Composer (and Node for a frontend), then the install. The host is made by the installer.

```bash
# 1. the script (this repository is public):
curl -fsSL -o /tmp/install.sh https://raw.githubusercontent.com/rointa/installer/main/install.sh

# 2. the prerequisites alone, if you like (apt: PHP 8.5 or 8.4 with the estate's extensions, Composer, and for a
#    frontend Node 24); the full run checks them too, and asks before installing what is missing
sudo bash /tmp/install.sh --side=backend --prerequisites-only

# 3. the app, its host made in /var/www/back-nexus, then the server provisioned (the hand-off, asked: yes). The
#    GitHub token, which reads the estate's private repositories, is asked first (hidden), or given in GITHUB_TOKEN
sudo bash /tmp/install.sh nexus /var/www/back-nexus --mode=prod \
    --url=https://api.example.com --frontend-url=https://example.com
```

The server script then asks, on the terminal, each of its own settings the installer did not hand off. Enter keeps
the value shown, and `-` leaves it empty. It asks for:

- the certificate's email;
- the other server's addresses;
- the super admin (a password is generated when none is given, and shown once);
- the time zone, swap and ffmpeg;
- the CDN and the certificate method;
- the alert address (`ALERT_EMAIL`), the off-site backup bucket (`BACKUP_S3_*`) and WAL archiving;
- the frontend's www alias (`WWW_ALIAS`).

With `--yes` it asks nothing and keeps its defaults. Set the backend up first, then the frontend: the backend's last
lines give the `REVERB_APP_KEY` the frontend asks for.

### The GitHub token (prod)

Asked right after the mode, before anything is read from GitHub, hidden. Pressing enter takes the token already
found, said in the question: the host's `auth.json`, else the old host's (`--from`), else Composer's global auth.
`GITHUB_TOKEN` in the environment skips the question. The token is then checked with GitHub (`/rate_limit`): a
refused token stops the run before anything changes. A failure to reach GitHub only warns.

It travels only in headers: curl's, given on its stdin; git's, through `GIT_CONFIG_*` variables of one command. It is
never put in a URL or a git config, never printed or logged. Composer gets it through `composer config --auth` (the
host's `auth.json`, 0600). It needs read access to the organization's repositories (`contents: read` for a
fine-grained token).

It is not kept on the server: once the run has finished, the token is removed from the host's `auth.json` (the file
too, when nothing else is in it), and the server script removes it from the deploy user's Composer auth and git
credentials. `rointa-deploy` and `rointa-rollback` then take it from `GITHUB_TOKEN`, else ask for it on a terminal.
`--keep-token` (`KEEP_TOKEN=yes`, handed off as `KEEP_GITHUB_TOKEN=yes`) keeps the old behaviour: the token stays in
`auth.json` and the deploy user's auth, for deploys with nobody at a terminal.

## Usage

`--help` lists every option. With `<app>` on a dev machine, it also shows the app's script's own help. Every answer
is also an environment variable, and `--yes` takes the defaults.

| Option | Variable | What it is |
|---|---|---|
| `<app>`, `--app=NAME` | `APP` | the app: `<name>` is `rointa/kx-<name>` (backend) or `rointa/ko-<name>` (frontend) |
| `<host folder>`, `--host=PATH` | `HOST_DIR` | the host (default: the current folder); made when missing or empty |
| `--side=backend\|frontend\|standalone` | `HOST_SIDE` | the side (asked; its default from the host or its name) |
| `--create`, `--no-create` | `CREATE_HOST` | a missing or empty host: made with the side's kit (asked: yes) |
| `--script=PATH\|URL` | `APP_SCRIPT` | the app's install script, instead of the one found |
| `--mode=dev\|prod` | `HOST_MODE` | dev: the estate's folders, symlinked; prod: github.com/rointa (default: prod as root on Linux, else dev) |
| `--environment=NAME` | `APP_ENVIRONMENT` | `APP_ENV`. prod: `production` (default) or `staging`; dev: `local` (default) or `testing`. Production seeds the app's own rows and fakes nothing (`--demo` and `--testing` refused); the others ask about demo rows and testing mode. Handed off to the server script |
| `--github-org=NAME`, `<org>/<app>` | `GITHUB_ORG` | prod: the organization holding the repositories (default `rointa`; the Composer packages stay `rointa/*`) |
| `--estate=PATH` | `ESTATE_DIR` | dev: the estate's folder (default: the one holding this installer, else a `<folder>/*` path repository the host already has) |
| `--constraint=C` | `ROINTA_CONSTRAINT` | the estate's release, a constraint or a tag. Asked, offering `^` the newest `vX.Y.Z` tag of the app's package (prod: on GitHub; dev: in the estate's folder); Enter keeps it, an answer overrides it |
| | `GITHUB_TOKEN` | prod: else asked first, hidden (enter: the host's, the old host's or Composer's global token), then checked with GitHub |
| `--keep-token` | `KEEP_TOKEN=yes` | prod: the token stays in the host's `auth.json` and the deploy user's auth (default: removed after the run) |
| `--alert-email=ADDRESS` | `ALERT_EMAIL` | prod: where the server's health and backup alerts go, handed off to the server script (a placeholder such as `you@example.com` is refused) |
| `--from=PATH` | `FROM_DIR` | the old host, after a Laravel upgrade (see "Laravel upgrades") |
| `--carry-data`, `--no-carry-data` | `CARRY_DATA` | `--from`: storage/app and the SQLite database too (asked: yes) |
| `--no-carry-packages` | `CARRY_PACKAGES=no` | `--from`: the old composer.json's own packages are not required again |
| `--rerun` | `RERUN=yes` | the host already requires rointa/*: install over it again |
| `--upgrade` | `UPGRADE=yes` | an installed host, a new release installed over it (see "Upgrades") |
| `--provision`, `--no-provision` | `PROVISION` | prod, on Ubuntu, as root: hand off to the estate's server script (asked: yes; not for a standalone host, nor an upgrade) |
| `--hosts-entry`, `--no-hosts-entry` | `HOSTS_ENTRY` | dev on Windows with Herd: the site's name in the hosts file (asked: yes) |
| `--env=KEY=VALUE`, `--set=KEY=VALUE` | `APP_ENV_EXTRA` | any .env key, before the installer (repeatable; `KEY=VALUE;KEY=VALUE` in the variable; `--set` under artisan) |
| `--php`, `--composer`, `--node-dir` | `PHP_BIN`, `COMPOSER_BIN`, `NODE_DIR` | the tools to use (else Herd's, else the `PATH`'s, else php.new's; the frontend's Node 24.11+ also from nvm's folders) |
| `--skip-prerequisites`, `--install-prerequisites` | `INSTALL_PREREQUISITES=no\|yes` | what is missing: installed (asked: yes) or only said |
| `--prerequisites-only` | | install PHP, Composer (and Node), then stop: a blank server |
| `--stop-after=composer\|update` | `STOP_AFTER` | stop after composer.json, or after the resolution |
| `--log=FILE`, `--yes`, `--dry-run` | `LOG_FILE`, `ASSUME_YES`, `DRY_RUN` | the run (`--dry-run` still reads and asks the app's script) |

Any other option belongs to the app (the standard steps' options above) and is passed as given; so is everything
after `--`.

What a run does, in order:

1. **The side, then the prerequisites**: PHP 8.4.1+ with the side's extensions and Composer 2; a frontend or a
   standalone host also needs Node 24.11+ with npm. What is missing is listed, and installed when you say so (asked:
   yes; `--skip-prerequisites` only reports it):
   - on Linux, with apt (the server scripts' logic);
   - on macOS and Windows, PHP 8.5 and Composer from [php.new](https://php.new) (Herd Lite). For Node, the run says
     where to get it.

   Declined, the run goes on while it can: without PHP or Composer it stops. Herd's PHP, `composer.phar` and nvm's
   newest Node are found by themselves. On Windows, `composer update` runs without `ext-pcntl` and `ext-posix`.
2. **The answers**: the host (a host to make, or a fresh one of the side's kit; one that already requires rointa/*
   only with `--rerun` or `--upgrade`), the mode, the GitHub token (prod), the app, `--from`, the estate or the
   release, and the hand-off.
3. **The app's script**: it is found (see below) and asked to `describe` itself; a standalone host takes both sides'.
   Then the Laravel check, the questions (the standard steps', or its own `configure`), the plan, and "Go on". Nothing
   changes before that answer.
4. **The host**, when missing: `composer create-project` with the side's kit, at the estate's Laravel. Dev with Herd:
   `herd link` when its folder is not parked.
5. **The .env**: with `--from`, the old host's `.env`, `auth.json`, `public/brand` and, when chosen, `storage/app` and
   the SQLite database. Then the app's values and `--env`'s.
6. **composer.json**, each edit made through `composer config` and only where something is missing:
   - dev: one symlinked path repository, `<estate>/*`, with `minimum-stability` dev and `prefer-stable`;
   - prod: one VCS repository per package the app lists, `preferred-install` dist, and the token through
     `composer config --auth` (the host's `auth.json`, 0600; removed again once the run has finished, unless
     `--keep-token`);
   - with `--from`, the old host's own packages.
7. **The app's install**: its requires, the one `composer update` (`--no-scripts`; prod also `--no-dev`), then
   `composer dump-autoload` (prod: `--no-dev --optimize`), then its installers. The host's own `post-update-cmd` does
   not run: a fresh skeleton's runs `boost:update`, which fails until you run `php artisan boost:install`. The autoload
   dump still runs `package:discover`.
8. **Prod, on Ubuntu, as root**, when chosen: the hand-off to the side's server script from the host's own vendor
   (`x-assistants/scripts/server/ubuntu-26.04-backend.sh`, `o-bases/scripts/server/ubuntu-26.04-frontend.sh`). It gets
   `APP_PACKAGE`, `APP_DIR`, `ROINTA_CONSTRAINT`, `GITHUB_TOKEN`, `KEEP_GITHUB_TOKEN`, `ALERT_EMAIL` (when given),
   `APP_ENV_EXTRA` and the app's values (its domains, `APP_NAME`, the frontend's `REVERB_APP_KEY`). The app's steps then stop after the resolution, and the server script
   runs the installers. Without the hand-off, the summary prints the server script's command.
   - **One resolution:** with the hand-off, step 7 also requires the server script's runtime (`SERVER_REQUIRES`: the
     backend's Octane, Horizon, Reverb and web push, the frontend's Octane; RoadRunner's packages when
     `OCTANE_SERVER=roadrunner`). The hand-off passes `ROINTA_RESOLVED=yes`, and the server script then requires only
     what composer.lock lacks, which is nothing. Keep `SERVER_REQUIRES` equal to the server scripts' `requires+=` lines.
9. **Dev on Windows with Herd**: the site's name in the hosts file, when Herd's app has not written it.
10. **The record and the summary**: the host's `.rointa-install` (its side, mode, app, packages, release,
    organization or estate folder, and the date; nothing secret), which `--upgrade` reads. Then the steps and their
    times (the app's steps too), the `.env` values written (secrets hidden), and what to run next: the side's check
    and serve commands, the app's doctor, the other side's install command.

## Where the app's script comes from

- `--script=PATH` or `--script=URL` names it. For an address on `api.github.com` or `raw.githubusercontent.com`, the
  token is sent in a header.
- **dev**: `<estate>/<package>/scripts/install-host.sh`, read in place.
- **prod**: fetched from `github.com/rointa/<package>` at the release's tag. The tags come from
  `git ls-remote --tags`, with the token passed in `GIT_CONFIG_*` variables of that one command, never written to a
  config file. The script picks the tag the constraint names, or else the highest tag the constraint takes (`^`, `~`,
  `*`, comparisons, `||`). A branch constraint (`dev-main`, `0.1.x-dev`) takes its branch. The file itself is read from
  the contents API, with the token in a header given on curl's stdin, into the run's own temporary folder.

## Upgrades

**A new release of the estate**: `php artisan rointa:upgrade`, or `bash install.sh --upgrade --host=<folder>`.

1. The host's side, mode, app, organization and estate folder come from its `.rointa-install`. A host installed
   before the record existed is read from its `composer.json`: the `rointa/kx-*` or `ko-*` it requires, a path
   repository (dev) or GitHub repositories (prod).
2. The release is asked again. Its default is the one recorded, and a range takes the newest release it allows.
3. The run is then the install over the host (`--rerun`), each answer defaulting to the host's `.env`, testing mode
   included. `--yes` makes it unattended.

A server provisioned by a server script upgrades with its own `rointa-deploy`, so an upgrade never hands off.

**Laravel itself**: make a new fresh host, then run the script inside it with `--from=<the old host>`. The old host's `.env` (its
`APP_KEY`, so encrypted columns stay readable), `auth.json` and `public/brand/` are copied in, and so are its
`storage/app` and SQLite database unless `--no-carry-data` is given. Its own packages in composer.json (laravel/boost,
pest...) are required again. If the skeleton has development packages that the old host had removed (Pest's installer
removes phpunit/phpunit), they are dropped. The old host is never written to. Stop its `x-bases:serve` or
`o-bases:serve` before switching the site over.

## Rollback

From the moment the host changes, a failure (or Ctrl-C) puts the host's `composer.json`, `composer.lock`, `.env` and
`auth.json` back as they were before the run. `vendor/` may still hold the run's packages; `composer install` brings it
back to the restored lock. Files carried over by `--from` stay, and so does a host the run made (delete its folder
to start over). A failure names its step and exits non-zero, and the log names its file.

## The contract (version 1)

The app's script is executed with bash, never sourced, from the host's folder (the run's own folder while the host is still to make). The standard steps are written to the run's folder and run through the same contract.

| Sub-command | What it does |
|---|---|
| `describe` | Prints `KEY=VALUE` lines (a standalone host asks both sides' scripts): `contract=1`, `side=backend\|frontend`, `package=kx-<name>\|ko-<name>`, `title=<Name>`, `packages=<every estate package it reaches, itself included>`. In prod, the installer makes one VCS repository per package in that list. With `steps=standard` and `env=<PREFIX>`, the installer's standard steps install the app, and the script is asked nothing else. |
| `help` | Prints its options. |
| `configure ARGS` | Asks its questions (on `/dev/tty` when `ROINTA_TTY=yes`) and reads its options, checks them, and changes nothing. Writes its answers to `ROINTA_STATE` and its lines to `ROINTA_REPORT`. |
| `install` | Reads `ROINTA_STATE`. Runs its requires (`composer require --no-update`), then the one `composer update $ROINTA_UPDATE_ARGS`, then `composer dump-autoload $ROINTA_DUMP_ARGS`, then its installer unless `ROINTA_HANDOFF=yes`. Honours `ROINTA_STOP_AFTER` and `ROINTA_DRY_RUN`. |

Run by itself (with any other sub-command, or no contract in the environment), an app's script points at this
repository and exits 2. It answers `describe` and `help` by itself.

**Exported to the app's script:**

| Variable | What it holds |
|---|---|
| `ROINTA_CONTRACT` | `1` |
| `ROINTA_SIDE` | `backend` or `frontend`: the script's own side (a standalone host runs one of each) |
| `ROINTA_STANDALONE` | `yes` on a standalone host: the standard steps then take `APP_URL` as `FRONTEND_URL` and `APP_URL/api/v1` as `BACKEND_API_URL` |
| `ROINTA_PHASES` | the standard steps' `install` only: `require`, `update`, `installers` (default all three; a standalone host runs them across both scripts) |
| `ROINTA_MODE` | `dev` or `prod` |
| `ROINTA_HOST`, `ROINTA_NAME` | the host's folder (the shell's path) and its name |
| `ROINTA_OS` | `linux`, `mac` or `windows` |
| `ROINTA_ESTATE` | dev: the estate's folder |
| `ROINTA_CONSTRAINT` | the estate's constraint |
| `ROINTA_PACKAGE` | its package (from `describe`) |
| `ROINTA_PHP` | the PHP binary |
| `ROINTA_COMPOSER` | a launcher script for Composer, run as `bash "$ROINTA_COMPOSER" ARGS` (the right PHP, non-interactive, root allowed as root) |
| `ROINTA_NODE` | the frontend's Node; its folder is first on the `PATH` |
| `ROINTA_UPDATE_ARGS` | the flags for `composer update` (always `--no-scripts`) |
| `ROINTA_DUMP_ARGS` | the flags for the `composer dump-autoload` that follows it (prod: `--no-dev --optimize`) |
| `ROINTA_FROM` | the old host, or empty |
| `ROINTA_DEFAULTS_ENV` | the `.env` its defaults come from (`--from`'s, else the host's) |
| `ROINTA_ENV_EXTRA` | `--env`'s pairs, `KEY=VALUE;...` |
| `ROINTA_RERUN`, `ROINTA_HANDOFF`, `ROINTA_ASSUME_YES`, `ROINTA_DRY_RUN`, `ROINTA_TTY` | `yes` or `no` |
| `ROINTA_STOP_AFTER` | empty, `composer` or `update` |
| `ROINTA_LOG` | the log, which the app's output also reaches |
| `ROINTA_STATE`, `ROINTA_REPORT` | the run's two files |
| `ROINTA_HERD` | dev: Herd's `valet` configuration folder (its `config.json` and `Sites/`), or empty |
| `ROINTA_INSTALLER`, `ROINTA_INSTALLER_SHOWN` | this installer's path, and how to run it again (`bash <path>`, or the artisan command), for the "next" lines |
| `ROINTA_APP_TITLE`, `ROINTA_APP_ENV` | with `steps=standard`: the title and the `.env` prefix from `describe` |

`GITHUB_TOKEN` is never passed: Composer reads the host's `auth.json`.

**`ROINTA_REPORT` lines**, one per line:

| Line | Meaning |
|---|---|
| `plan TEXT` | shown in the plan |
| `require NAME:CONSTRAINT` | what `install` requires (shown, and kept out of `--from`'s carried packages) |
| `env KEY=VALUE` | written to the `.env` before `install` |
| `extra KEY=VALUE` | written to the `.env`, and passed in the hand-off's `APP_ENV_EXTRA` |
| `handoff KEY=VALUE` | the server script's environment (`API_DOMAIN`, `FRONT_DOMAIN`, `APP_NAME`...) |
| `show PREFIX` | `.env` keys with this prefix are shown in the summary |
| `next TEXT` | the summary's "next" lines |
| `time SECONDS LABEL` | one of its steps, for the summary |
| `stopped STEP` | it stopped after `composer` or `update` (`--stop-after`) |

**Exit codes**, for the installer and an app's script:

| Code | Meaning |
|---|---|
| 0 | done |
| 1 | failed (the installer rolls the host back) |
| 2 | a bad option or answer (nothing changed) |
| 3 | not this contract or side |
| 130 | interrupted |


## Licence

MIT (see [LICENSE](LICENSE)). The installer alone: the estate's packages it installs keep their own licences.
