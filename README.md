# installer

The estate's host installer. One command puts an estate app on a fresh Laravel host, either side:

```bash
bash install.sh <app> <host folder>
```

```bash
# a dev machine: the backend, then its frontend (each folder made when missing)
bash ~/Rointa/Repos/installer/install.sh asfram C:/Users/me/Api/back-asfram
bash ~/Rointa/Repos/installer/install.sh asfram C:/Herd/front-asfram
```

The same works for `nexus`, `ora`, `ngonbe` and any app with the two packages `kx-<app>` (backend) and `ko-<app>`
(frontend).

| What | How the installer decides |
|---|---|
| The side | An existing host: Laravel's blank React kit (or a host requiring `rointa/ko-*`) is a frontend; any other Laravel host is a backend. A host still to make: its folder's name (`back*`, `api*`: backend; `front*`, `web*`, `site*`, `www*`: frontend), else `--side=backend\|frontend`. |
| The host | A missing or empty folder is made with the side's kit: `composer create-project laravel/laravel` or `laravel/blank-react-starter-kit --stability=dev` (asked: yes). |
| The app | `<app>` is `rointa/kx-<app>` on a backend, `rointa/ko-<app>` on a frontend. Its `scripts/install-host.sh` says what it is (see "Apps"). |
| The other side | The host's name with back and front swapped (`back-asfram` and `front-asfram`, `backnexus` and `frontnexus`), else `back-<app>` / `front-<app>`. The backend's `FRONTEND_URL` defaults to it. The frontend finds the backend's `.env` beside it, in Herd's parked folders or among Herd's links, and takes from it the API's address, the realtime key, testing mode, the name and the locales. |
| Herd (dev) | A host whose folder is not parked is linked (`herd link`). Herd's nginx is sent to Octane by the installers (`x-bases:install`; the frontend's `o-bases:install --herd-octane --herd-proxy`), which isolate a site Herd has no nginx file for yet. On Windows, a `.test` name missing from the hosts file is added after the install (asked: yes; Windows asks for an administrator). |

It is one standalone bash file. It needs no rointa package, no `vendor/` and no access to the estate before it runs:
it sets that access up itself. It knows the estate and the sides, never an app. This repository is not a Laravel
package and has no `composer.json`.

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

An app whose install differs keeps a full script instead, with its own steps, through the contract below; the
installer runs it the same way.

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
# 1. the script, either by cloning this repository (git asks for the token; nothing is written to git's config):
git clone --depth 1 https://github.com/rointa/installer.git /tmp/rointa-installer
#    or by downloading the one file, the token in a header given on stdin (never in the URL, never in git's config):
printf 'Authorization: token %s\n' "$GITHUB_TOKEN" | curl -fsSL -H @- -H 'Accept: application/vnd.github.raw' \
    -o /tmp/install.sh 'https://api.github.com/repos/rointa/installer/contents/install.sh?ref=main'

# 2. the prerequisites alone (apt: PHP 8.5 or 8.4 with the estate's extensions, Composer, and for a frontend Node 24)
sudo bash /tmp/install.sh --side=backend --prerequisites-only

# 3. the app, its host made in /var/www/back-nexus, then the server provisioned (the hand-off, asked: yes)
sudo GITHUB_TOKEN=github_pat_... bash /tmp/install.sh nexus /var/www/back-nexus --mode=prod \
    --url=https://api.nexus.6ixin.com --frontend-url=https://nexus.6ixin.com
```

The production tutorials, `Repos/docs/tutorials/launch-ora-production.md` and `launch-asfram-production.md`, give
every step for the two apps run without Nexus.

## Usage

`--help` lists every option. With `<app>` on a dev machine, it also shows the app's script's own help. Every answer
is also an environment variable, and `--yes` takes the defaults.

| Option | Variable | What it is |
|---|---|---|
| `<app>`, `--app=NAME` | `APP` | the app: `<name>` is `rointa/kx-<name>` (backend) or `rointa/ko-<name>` (frontend) |
| `<host folder>`, `--host=PATH` | `HOST_DIR` | the host (default: the current folder); made when missing or empty |
| `--side=backend\|frontend` | `HOST_SIDE` | the side, when neither the host nor its name says it |
| `--create`, `--no-create` | `CREATE_HOST` | a missing or empty host: made with the side's kit (asked: yes) |
| `--script=PATH\|URL` | `APP_SCRIPT` | the app's install script, instead of the one found |
| `--mode=dev\|prod` | `HOST_MODE` | dev: the estate's folders, symlinked; prod: github.com/rointa (default: prod as root on Linux, else dev) |
| `--estate=PATH` | `ESTATE_DIR` | dev: the estate's folder (default: the one holding this installer, else a `<folder>/*` path repository the host already has) |
| `--constraint=C` | `ROINTA_CONSTRAINT` | prod: the release, `^0.1.10` or a tag (dev: `^0.1.5`) |
| | `GITHUB_TOKEN` | prod: from the environment only; else Composer's global auth; else asked, hidden |
| `--from=PATH` | `FROM_DIR` | the old host, after a Laravel upgrade (see "Laravel upgrades") |
| `--carry-data`, `--no-carry-data` | `CARRY_DATA` | `--from`: storage/app and the SQLite database too (asked: yes) |
| `--no-carry-packages` | `CARRY_PACKAGES=no` | `--from`: the old composer.json's own packages are not required again |
| `--rerun` | `RERUN=yes` | the host already requires rointa/*: install over it again |
| `--provision`, `--no-provision` | `PROVISION` | prod, on Ubuntu, as root: hand off to the estate's server script (asked: yes) |
| `--hosts-entry`, `--no-hosts-entry` | `HOSTS_ENTRY` | dev on Windows with Herd: the site's name in the hosts file (asked: yes) |
| `--env=KEY=VALUE` | `APP_ENV_EXTRA` | any .env key, before the installer (repeatable; `KEY=VALUE;KEY=VALUE` in the variable) |
| `--php`, `--composer`, `--node-dir` | `PHP_BIN`, `COMPOSER_BIN`, `NODE_DIR` | the tools to use (else Herd's, else the `PATH`'s; the frontend's Node 24.11+ also from nvm's folders) |
| `--prerequisites-only` | | install PHP, Composer (and Node), then stop: a blank server |
| `--stop-after=composer\|update` | `STOP_AFTER` | stop after composer.json, or after the resolution |
| `--log=FILE`, `--yes`, `--dry-run` | `LOG_FILE`, `ASSUME_YES`, `DRY_RUN` | the run (`--dry-run` still reads and asks the app's script) |

Any other option belongs to the app (the standard steps' options above) and is passed as given; so is everything
after `--`.

What a run does, in order:

1. **Prerequisites**: PHP 8.4.1+ with the side's extensions and Composer 2; the frontend also needs Node 24.11+ with
   npm. On Linux, what is missing is installed with apt (the server scripts' logic). On macOS and Windows, what is
   missing is reported, with where to get it (Herd), and the run stops. Herd's PHP, `composer.phar` and nvm's newest
   Node are found by themselves; on Windows `composer update` runs without `ext-pcntl` and `ext-posix`.
2. **The answers**: the host and its side (a host to make, or a fresh one of the side's kit; one that already requires
   rointa/* only with `--rerun`), the mode, the app, `--from`, the estate or the release, the token and the hand-off.
3. **The app's script**: it is found (see below) and asked to `describe` itself. Then the questions (the standard
   steps', or its own `configure`), the plan, and "Go on". Nothing changes before that answer.
4. **The host**, when missing: `composer create-project` with the side's kit. Dev with Herd: `herd link` when its
   folder is not parked.
5. **The .env**: with `--from`, the old host's `.env`, `auth.json`, `public/brand` and, when chosen, `storage/app` and
   the SQLite database. Then the app's values and `--env`'s.
6. **composer.json**, each edit made through `composer config` and only where something is missing:
   - dev: one symlinked path repository, `<estate>/*`, with `minimum-stability` dev and `prefer-stable`;
   - prod: one VCS repository per package the app lists, `preferred-install` dist, and the token through
     `composer config --auth` (the host's `auth.json`, 0600);
   - with `--from`, the old host's own packages.
7. **The app's install**: its requires, the one `composer update` (`--no-scripts`; prod also `--no-dev`), then
   `composer dump-autoload` (prod: `--no-dev --optimize`), then its installers. The host's own `post-update-cmd` does
   not run: a fresh skeleton's runs `boost:update`, which fails until you run `php artisan boost:install`. The autoload
   dump still runs `package:discover`.
8. **Prod, on Ubuntu, as root**, when chosen: the hand-off to the side's server script from the host's own vendor
   (`x-assistants/scripts/server/ubuntu-26.04-backend.sh`, `o-bases/scripts/server/ubuntu-26.04-frontend.sh`). It gets
   `APP_PACKAGE`, `APP_DIR`, `ROINTA_CONSTRAINT`, `GITHUB_TOKEN`, `APP_ENV_EXTRA` and the app's values (its domains,
   `APP_NAME`, the frontend's `REVERB_APP_KEY`). The app's steps then stop after the resolution, and the server script
   runs the installers. Without the hand-off, the summary prints the server script's command.
   - **One resolution:** with the hand-off, step 7 also requires the server script's runtime (`SERVER_REQUIRES`: the
     backend's Octane, Horizon, Reverb and web push, the frontend's Octane; RoadRunner's packages when
     `OCTANE_SERVER=roadrunner`). The hand-off passes `ROINTA_RESOLVED=yes`, and the server script then requires only
     what composer.lock lacks, which is nothing. Keep `SERVER_REQUIRES` equal to the server scripts' `requires+=` lines.
9. **Dev on Windows with Herd**: the site's name in the hosts file, when Herd's app has not written it.
10. **The summary**: the steps and their times (the app's steps too), the `.env` values written (secrets hidden), and
    what to run next: the side's check and serve commands, the app's doctor, the other side's install command.

## Where the app's script comes from

- `--script=PATH` or `--script=URL` names it. For an address on `api.github.com` or `raw.githubusercontent.com`, the
  token is sent in a header.
- **dev**: `<estate>/<package>/scripts/install-host.sh`, read in place.
- **prod**: fetched from `github.com/rointa/<package>` at the release's tag. The tags come from
  `git ls-remote --tags`, with the token passed in `GIT_CONFIG_*` variables of that one command, never written to a
  config file. The script picks the tag the constraint names, or else the highest tag the constraint takes (`^`, `~`,
  `*`, comparisons, `||`). A branch constraint (`dev-main`, `0.1.x-dev`) takes its branch. The file itself is read from
  the contents API, with the token in a header given on curl's stdin, into the run's own temporary folder.

## Laravel upgrades

Make a new fresh host, then run the script inside it with `--from=<the old host>`. The old host's `.env` (its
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
| `describe` | Prints `KEY=VALUE` lines: `contract=1`, `side=backend\|frontend`, `package=kx-<name>\|ko-<name>`, `title=<Name>`, `packages=<every estate package it reaches, itself included>`. In prod, the installer makes one VCS repository per package in that list. With `steps=standard` and `env=<PREFIX>`, the installer's standard steps install the app, and the script is asked nothing else. |
| `help` | Prints its options. |
| `configure ARGS` | Asks its questions (on `/dev/tty` when `ROINTA_TTY=yes`) and reads its options, checks them, and changes nothing. Writes its answers to `ROINTA_STATE` and its lines to `ROINTA_REPORT`. |
| `install` | Reads `ROINTA_STATE`. Runs its requires (`composer require --no-update`), then the one `composer update $ROINTA_UPDATE_ARGS`, then `composer dump-autoload $ROINTA_DUMP_ARGS`, then its installer unless `ROINTA_HANDOFF=yes`. Honours `ROINTA_STOP_AFTER` and `ROINTA_DRY_RUN`. |

Run by itself (with any other sub-command, or no contract in the environment), an app's script points at this
repository and exits 2. It answers `describe` and `help` by itself.

**Exported to the app's script:**

| Variable | What it holds |
|---|---|
| `ROINTA_CONTRACT` | `1` |
| `ROINTA_SIDE` | `backend` or `frontend` |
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
| `ROINTA_INSTALLER` | this installer's path, for the "next" lines |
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

