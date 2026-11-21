# installer

The estate's two generic host installers: an estate app on a fresh Laravel host, in one run.

| Script | The host it runs in | The app's package |
|---|---|---|
| `install-backend.sh` | `composer create-project laravel/laravel <folder>` | `kx-<app>` (rointa/kx-nexus...) |
| `install-frontend.sh` | `composer create-project laravel/blank-react-starter-kit <folder> --stability=dev` | `ko-<app>` (rointa/ko-nexus...) |

Each is one standalone bash file. It needs no rointa package, no `vendor/` and no access to the estate before it runs:
it sets that access up itself. The two files are twins and differ only in their `SIDE=` line; keep them that way (edit
one, then copy it over the other and put its `SIDE` line back).

They know the estate and the side, never an app. The app is named with `--app=<name>`: by the naming rule, `nexus` is
`kx-nexus` on the backend and `ko-nexus` on the frontend. Or its script is given with `--script=<path|url>`. Each app
keeps its own part in its packages, as `scripts/install-host.sh`: its package list, its questions, its requires and its
installer. The generic script runs that part through the contract below.

This is not a Laravel package and has no `composer.json`. It is not required by any host.

## Get the scripts

**A dev machine:** take them from the estate's folder (`Repos/installer`). Run one by its path from inside the host,
or copy it there first.

**A blank server:** first install PHP, Composer (and Node for a frontend) so that the fresh host can be made. Then make
the host, and run the script inside it.

```bash
# 1. the script, either by cloning this repository (git asks for the token; nothing is written to git's config):
git clone --depth 1 https://github.com/rointa/installer.git /tmp/rointa-installer
#    or by downloading one file, the token in a header (never in the URL, never in git's config):
curl -fsSL -H "Authorization: token $GITHUB_TOKEN" -H 'Accept: application/vnd.github.raw' \
    -o /tmp/install-backend.sh 'https://api.github.com/repos/rointa/installer/contents/install-backend.sh?ref=main'

# 2. the prerequisites alone (apt: PHP 8.5 or 8.4 with the estate's extensions, Composer, and for a frontend Node 24)
sudo bash /tmp/install-backend.sh --prerequisites-only

# 3. the fresh host, then the install inside it
cd /var/www && composer create-project laravel/laravel backnexus && cd backnexus
sudo GITHUB_TOKEN=github_pat_... bash /tmp/install-backend.sh --app=nexus --mode=prod
```

To fetch and run it in one line once the host exists (the token is read from the environment and sent as a header):

```bash
curl -fsSL -H "Authorization: token $GITHUB_TOKEN" -H 'Accept: application/vnd.github.raw' -o /tmp/install-backend.sh 'https://api.github.com/repos/rointa/installer/contents/install-backend.sh?ref=main' && bash /tmp/install-backend.sh --app=nexus --mode=prod
```

The token in that header shows briefly in the server's process list, as with any `curl -H`. On a shared server, pipe
the header in instead: `printf 'Authorization: token %s\n' "$GITHUB_TOKEN" | curl -fsSL -H @- ...`. This is what the
script itself does.

## Usage

```bash
cd backnexus                                                             # a fresh laravel/laravel host
bash ../Repos/installer/install-backend.sh --app=nexus                   # asks the rest
bash install-backend.sh --app=nexus --mode=dev --estate=C:/Rointa/Repos --yes
GITHUB_TOKEN=github_pat_... bash install-backend.sh --app=nexus --mode=prod \
    --url=https://api.nexus.6ixin.com --frontend-url=https://nexus.6ixin.com --yes

cd frontnexus                                                            # a fresh blank React kit
bash install-frontend.sh --app=nexus --mode=dev --estate=C:/Rointa/Repos --backend-env=../backnexus/.env --yes
```

`--help` lists the options. With `--app` and `--estate` (dev), or with `--script`, it also lists the app's own options.
Every answer is also an environment variable, and `--yes` takes the defaults.

| Option | Variable | What it is |
|---|---|---|
| `--app=NAME` | `APP` | the app: `<name>` is `rointa/kx-<name>` (backend) or `rointa/ko-<name>` (frontend) |
| `--script=PATH\|URL` | `APP_SCRIPT` | the app's install script, instead of the one found |
| `--mode=dev\|prod` | `HOST_MODE` | dev: the estate's folders, symlinked; prod: github.com/rointa |
| `--estate=PATH` | `ESTATE_DIR` | dev: the estate's folder (default: a `<folder>/*` path repository the host, or `--from`'s, already has) |
| `--constraint=C` | `ROINTA_CONSTRAINT` | prod: the release, `^0.1.10` or a tag (dev: `^0.1.5`) |
| | `GITHUB_TOKEN` | prod: from the environment only; else Composer's global auth; else asked, hidden |
| `--from=PATH` | `FROM_DIR` | the old host, after a Laravel upgrade (see "Laravel upgrades") |
| `--carry-data`, `--no-carry-data` | `CARRY_DATA` | `--from`: storage/app and the SQLite database too (asked: yes) |
| `--no-carry-packages` | `CARRY_PACKAGES=no` | `--from`: the old composer.json's own packages are not required again |
| `--rerun` | `RERUN=yes` | the host already requires rointa/*: install over it again |
| `--provision`, `--no-provision` | `PROVISION` | prod, on Ubuntu, as root: hand off to the estate's server script (asked: yes) |
| `--env=KEY=VALUE` | `APP_ENV_EXTRA` | any .env key, before the installer (repeatable; `KEY=VALUE;KEY=VALUE` in the variable) |
| `--host=PATH` | `HOST_DIR` | the host (default: the current folder) |
| `--php`, `--composer`, `--node-dir` | `PHP_BIN`, `COMPOSER_BIN`, `NODE_DIR` | the tools to use (else Herd's, else the `PATH`'s; the frontend's Node 24.11+ also from nvm's folders) |
| `--prerequisites-only` | | install PHP, Composer (and Node), then stop: a blank server, before the host |
| `--stop-after=composer\|update` | `STOP_AFTER` | stop after composer.json, or after the resolution |
| `--log=FILE`, `--yes`, `--dry-run` | `LOG_FILE`, `ASSUME_YES`, `DRY_RUN` | the run (`--dry-run` still fetches and asks the app's script) |

Any other option belongs to the app and is passed to its script as given (so is everything after `--`). Nexus'
options are `--url`, `--frontend-url`, `--testing`, `--name`, `--locales`, `--without`, `--installer-args` and
`--skip-estate` on the backend. The frontend adds `--backend`, `--backend-env`, `--realtime-key`, `--octane`, `--herd`
and `--build`.

What a run does, in order:

1. **Prerequisites**: PHP 8.4.1+ with the side's extensions and Composer 2; the frontend also needs Node 24.11+ with
   npm. On Linux, what is missing is installed with apt (the server scripts' logic). On macOS and Windows, what is
   missing is reported, with where to get it (Herd), and the run stops. On Windows, Herd's PHP and `composer.phar` are
   found by themselves, and `composer update` runs without `ext-pcntl` and `ext-posix`.
2. **The answers**: the host is the current folder. If it is not a Laravel host (or, for the frontend, not the React
   kit), the run stops and names the `create-project` command to run. If it already requires rointa/*, the run needs
   `--rerun`. Then the mode, the app, `--from`, the estate or the release, the token and the hand-off.
3. **The app's script**: it is found (see below), asked to `describe` itself, then to `configure` (its own questions
   and options). Then the plan is shown, with "Go on".
4. **The .env**: with `--from`, the old host's `.env`, `auth.json`, `public/brand` and, when chosen, `storage/app` and
   the SQLite database. Then the app's values and `--env`'s.
5. **composer.json**, each edit made through `composer config` and only where something is missing:
   - dev: one symlinked path repository, `<estate>/*`, with `minimum-stability` dev and `prefer-stable`;
   - prod: one VCS repository per package the app lists, `preferred-install` dist, and the token through
     `composer config --auth` (the host's `auth.json`, 0600);
   - with `--from`, the old host's own packages.
6. **The app's `install`**: its requires, the one `composer update` (`--no-scripts`; prod also `--no-dev`), then
   `composer dump-autoload` (prod: `--no-dev --optimize`), then its installer. The host's own `post-update-cmd` does
   not run: a fresh skeleton's runs `boost:update`, which fails until you run `php artisan boost:install`. The autoload
   dump still runs `package:discover`.
7. **Prod, on Ubuntu, as root**, when chosen: the hand-off to the side's server script from the host's own vendor
   (`x-assistants/scripts/server/ubuntu-26.04-backend.sh`, `o-bases/scripts/server/ubuntu-26.04-frontend.sh`). It gets
   `APP_PACKAGE`, `APP_DIR`, `ROINTA_CONSTRAINT`, `GITHUB_TOKEN`, `APP_ENV_EXTRA` and the app's values (its domains,
   `APP_NAME`, the frontend's `REVERB_APP_KEY`). The app's script then stops after the resolution, and the server script
   runs the installer. Without the hand-off, the summary prints the server script's command.
   - **One resolution:** with the hand-off, step 6 also requires the server script's runtime (`SERVER_REQUIRES`: the
     backend's Octane, Horizon, Reverb and web push, the frontend's Octane; RoadRunner's packages when
     `OCTANE_SERVER=roadrunner`). The hand-off passes `ROINTA_RESOLVED=yes`, and the server script then requires only
     what composer.lock lacks, which is nothing. Keep `SERVER_REQUIRES` equal to the server scripts' `requires+=` lines.
8. **The summary**: the steps and their times (the app's steps too), the `.env` values written (secrets hidden), and
   what to run next.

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
back to the restored lock. Files carried over by `--from` stay. A failure names its step and exits non-zero, and the
log names its file.

## The contract (version 1)

The app's script is executed with bash, never sourced, from the host's folder.

| Sub-command | What it does |
|---|---|
| `describe` | Prints `KEY=VALUE` lines: `contract=1`, `side=backend\|frontend`, `package=kx-<name>\|ko-<name>`, `title=<Name>`, `packages=<every estate package it reaches, itself included>`. In prod, the generic script makes one VCS repository per package in that list. |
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

**Exit codes**, for both scripts:

| Code | Meaning |
|---|---|
| 0 | done |
| 1 | failed (the generic script rolls the host back) |
| 2 | a bad option or answer (nothing changed) |
| 3 | not this contract or side |
| 130 | interrupted |

## A new app

For ora, asfram, ngonbe or any other app, add `scripts/install-host.sh` to its `kx-<name>` and `ko-<name>` packages,
copied from kx-nexus' and ko-nexus'. Then:

1. Set `APP`, `TITLE`, `SIDE` and `PACKAGES`: its closure of rointa/* requires, itself included. A dev run warns when
   the list has drifted from the estate on disk.
2. Write its options and questions in `configure`, and its `env`, `extra`, `handoff`, `plan` and `next` lines.
3. Write its requires and installer steps in `install`, in the order the side's server script uses.
4. Add `.gitattributes` `*.sh text eol=lf` to the package.

Nothing changes here: `--app=<name>` finds it, in dev and in prod alike.
