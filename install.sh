#!/usr/bin/env bash
# =====================================================================================================================
# rointa/installer: an estate app on a fresh Laravel host, in one run. One file, standalone: it needs no rointa package,
# no vendor/ and no access to the estate before it runs. The same file installs every side:
#
#   bash install.sh <app> [<host folder>] [options]
#   php artisan rointa:install <app> [options]      # the same, from a fresh Laravel host requiring rointa/installer
#
#   bash Repos/installer/install.sh asfram C:/Users/me/Api/back-asfram    # a backend; the host is made when missing
#   bash Repos/installer/install.sh asfram C:/Herd/front-asfram           # its frontend; the backend's .env is found
#   bash install.sh asfram /srv/asfram --side=standalone                  # both in one host: the frontend calls its own API
#   cd backnexus && GITHUB_TOKEN=... bash install.sh nexus --mode=prod    # inside an existing fresh host
#   bash install.sh --upgrade --host=/srv/asfram                          # an installed host: a new release, installed over
#
# The side: a backend is a laravel/laravel host (the kx-<app> package), a frontend Laravel's blank React kit (ko-<app>),
# a standalone host the React kit holding both (kx-<app> and ko-<app>; BACKEND_API_URL is its own APP_URL/api/v1).
# Asked, its default read from the host (a React kit host: frontend, or standalone when it requires a kx-*), or for a
# host still to make from the folder's name (back*, api*: backend; front*, web*, site*: frontend); --side says it. A
# folder that is missing or empty is made with the side's kit (asked: yes), at the Laravel the estate requires.
#
# It knows the estate and the side, never an app. The app's package carries `scripts/install-host.sh`, which says what
# the app is (`describe`: its title, its .env prefix, every estate package it reaches). An app whose script says
# `steps=standard` is installed by this file's own steps (the standard backend: kx-<app>:install; the standard frontend:
# o-bases:install, ko-<app>:install --skip-estate, o-bases:env, migrate, npm run build). Another app's script runs its
# own steps through a small contract (--help, "The contract"; README.md).
#
# What it does, in order (each step said, timed and logged):
#   1. the side (asked), then the prerequisites: PHP 8.4.1 or newer with the estate's extensions, Composer 2 (a
#      frontend or standalone host: Node 24.11+ and npm too). What is missing is installed when chosen (asked: yes;
#      --skip-prerequisites checks only): on Linux with apt (PHP 8.5, else 8.4, from Ubuntu or Ondřej Surý's PPA: the
#      server scripts' logic; Composer from getcomposer.org, its checksum checked; Node 24 from NodeSource), on macOS
#      and Windows PHP and Composer from php.new (Herd Lite). Herd's PHP, Composer and nvm's newest Node are found;
#   2. the answers: the host (one that already requires rointa/* only with --rerun or --upgrade), the mode, the GitHub
#      token (prod: asked first, checked with GitHub, before anything is fetched), the app, the old host (--from,
#      after a Laravel upgrade), the estate's folder (dev) or the release (prod), the hand-off (prod, Ubuntu, root);
#   3. the app's script: dev, `<estate>/<package>/scripts/install-host.sh`; prod, fetched from github.com/<org> (rointa,
#      or --github-org) at the release's tag (the token in a header, never a URL nor git's config); `--script` names
#      another. Asked to `describe` itself, then its answers (the standard steps' questions, or its own `configure`),
#      the Laravel the estate requires held to the host's, then the plan, and "Go on". Nothing changes before that
#      answer. A standalone host takes both sides' scripts, each with steps=standard;
#   4. the host made when missing (`composer create-project` with the side's kit, at the estate's Laravel) and, on a dev
#      machine with Herd, served by Herd (a parked folder already is; else `herd link`);
#   5. the host's .env: with --from, the old host's .env (its APP_KEY: the encrypted columns stay readable), auth.json,
#      public/brand, and when chosen storage/app and the SQLite database; then the app's values and --env's;
#   6. composer.json: the estate's access (dev: one symlinked path repository `<estate>/*`, minimum-stability dev with
#      prefer-stable; prod: one VCS repository per package the app lists, `composer config --auth` for the token: the
#      host's auth.json, 0600, never composer.json or a URL, for the run only: removed once it is through unless
#      --keep-token), and with --from the old host's own packages. Each edit
#      through `composer config`, and only what is missing: a repository already there, under any name, stays;
#   7. the app's install: its requires, the ONE `composer update`, then its installer (with the hand-off, the
#      resolution only: the server script runs the installer). Standalone: both sides' requires, the one update, the
#      backend's installer, then the frontend's;
#   8. prod, on Ubuntu, as root, when chosen: the hand-off to the estate's server script from the host's vendor (the
#      release just installed), with APP_PACKAGE, APP_DIR, ROINTA_CONSTRAINT, GITHUB_TOKEN, KEEP_GITHUB_TOKEN,
#      ALERT_EMAIL (--alert-email), APP_ENV_EXTRA and the app's own values (its domains...); without it, the summary
#      gives its command;
#   9. dev on Windows with Herd: the site's name in Windows' hosts file, which Herd writes for the sites it knows only
#      (asked: yes; Windows asks for an administrator);
#  10. the host's record, `.rointa-install` (its side, mode, app, release, org, estate; nothing secret), which --upgrade
#      reads; then a summary: the steps and their times, the .env values written (a secret's hidden), what to run next.
#
# A failure after step 4 puts the host's composer.json, composer.lock, .env and auth.json back as they were before the
# run (vendor/ then follows with `composer install`); the old host of --from is never written to. --dry-run prints every
# command and runs none (it still reads: the app's script is fetched and asked). A failure names its step and exits
# non-zero; 0 means everything worked. GITHUB_TOKEN is never printed nor logged. Serve the host through Octane only.
# =====================================================================================================================
set -Eeuo pipefail
# What it makes is readable by the web server's group whatever umask its caller ran under: a strict one (077) made the
# host's folder 700, and nginx then reached none of the files under it. Secrets are chmodded where they are written.
umask 022

CONTRACT=1
# This file, by its absolute path: a copy is held to the estate's installer in dev (an old copy stops).
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
# The estate's Composer vendor (its packages' names), and the GitHub organization holding their repositories by default.
NAMESPACE=rointa
DEFAULT_ORG=rointa
# The host's record of its install, which --upgrade reads (KEY=VALUE lines; nothing secret).
RECORD_FILE=.rointa-install
# The estate's release is never fixed here: ^ the newest vX.Y.Z tag of the app's package (prod: its GitHub repository;
# dev: its folder in the estate), else this repository's, is offered (--constraint, or the question, takes another).
RELEASE_REPO_FALLBACK=air
APP_SCRIPT_PATH=scripts/install-host.sh
BACKEND_KIT=laravel/laravel
FRONTEND_KIT=laravel/blank-react-starter-kit

# ---------------------------------------------------------------------------------------------------------------------
# The side: what a backend, a frontend and a standalone host need (nothing here names an app). Set once the side is
# known. PARTS: the sides whose packages the host takes (standalone: both, the backend first); FRAMEWORK_PACKAGES: the
# estate packages whose laravel/framework constraint the host must meet.
# ---------------------------------------------------------------------------------------------------------------------
part_prefix() { if [ "$1" = backend ]; then echo kx; else echo ko; fi; }
side_settings() {
    PARTS=$SIDE
    if [ "$SIDE" = standalone ]; then
        # The React kit, holding the backend's packages too: one host, one Octane, the frontend calling its own API.
        PARTS="backend frontend"
        PREFIX=kx
        KIT=$FRONTEND_KIT
        KIT_ARGS=(--stability=dev)
        KIT_FILE=resources/js/app.tsx
        KIT_REFUSED='"laravel/fortify"[[:space:]]*:|"name"[[:space:]]*:[[:space:]]*"laravel/react-starter-kit"'
        BASE_PACKAGE="x-assistants o-bases"
        FRAMEWORK_PACKAGES="x-assistants o-bases"
        # The server scripts provision one side each: no hand-off for a standalone host.
        SERVER_SCRIPT=""
        SERVER_REQUIRES=""
        # One Octane serves the pages and the API they call (a page holds a worker while its API call takes another):
        # more workers than a backend's 2.
        SERVE="php artisan x-bases:serve --workers=8"
        CHECK="php artisan x-bases:check && php artisan o-bases:check"
        NEEDS_NODE=yes
        PHP_NEEDED="ctype curl dom fileinfo iconv intl mbstring openssl pdo_sqlite simplexml tokenizer xmlwriter zip bcmath gd"
        PHP_WANTED="gmp pdo_pgsql redis igbinary msgpack readline soap opcache imagick swoole"
        APT_PHP="cli common mbstring xml curl zip intl gd bcmath gmp pgsql sqlite3 redis igbinary msgpack readline soap opcache
imagick swoole"
    elif [ "$SIDE" = backend ]; then
        PREFIX=kx
        FRAMEWORK_PACKAGES=x-assistants
        KIT=$BACKEND_KIT
        KIT_ARGS=()
        KIT_FILE=artisan
        KIT_REFUSED=""
        BASE_PACKAGE=x-assistants
        SERVER_SCRIPT=vendor/rointa/x-assistants/scripts/server/ubuntu-26.04-backend.sh
        # What the server script adds to the app (its runtime): required in this run's one resolution when it hands off,
        # so the server script finds them in composer.lock and resolves nothing again. Kept equal to its \`requires+=\` line.
        SERVER_REQUIRES="laravel/octane laravel/horizon laravel/reverb minishlink/web-push"
        SERVE="php artisan x-bases:serve"
        CHECK="php artisan x-bases:check"
        NEEDS_NODE=no
        PHP_NEEDED="ctype curl dom fileinfo iconv intl mbstring openssl pdo_sqlite simplexml tokenizer xmlwriter zip bcmath gd"
        PHP_WANTED="gmp pdo_pgsql redis igbinary msgpack readline soap opcache imagick swoole"
        APT_PHP="cli common mbstring xml curl zip intl gd bcmath gmp pgsql sqlite3 redis igbinary msgpack readline soap opcache
imagick swoole"
    else
        PREFIX=ko
        FRAMEWORK_PACKAGES=o-bases
        KIT=$FRONTEND_KIT
        KIT_ARGS=(--stability=dev)
        KIT_FILE=resources/js/app.tsx
        # The React kit with its own login (laravel/react-starter-kit: Fortify, its settings pages and dashboard): the
        # estate's front ends sign in through the backend (o-access), and its pages import routes the app's install removes.
        KIT_REFUSED='"laravel/fortify"[[:space:]]*:|"name"[[:space:]]*:[[:space:]]*"laravel/react-starter-kit"'
        BASE_PACKAGE=o-bases
        SERVER_SCRIPT=vendor/rointa/o-bases/scripts/server/ubuntu-26.04-frontend.sh
        SERVER_REQUIRES="laravel/octane"
        SERVE="php artisan o-bases:serve"
        CHECK="php artisan o-bases:check"
        NEEDS_NODE=yes
        PHP_NEEDED="ctype curl dom fileinfo iconv intl mbstring openssl pdo_sqlite simplexml tokenizer xmlwriter zip bcmath gd"
        PHP_WANTED="redis igbinary readline opcache swoole"
        APT_PHP="cli common mbstring xml curl zip intl gd bcmath sqlite3 redis igbinary readline opcache swoole"
    fi
    KIT_CREATE="composer create-project $KIT <folder>${KIT_ARGS[*]:+ ${KIT_ARGS[*]}}"
}

# ---------------------------------------------------------------------------------------------------------------------
# Settings: each an environment variable, each also a flag (--help). Taken out of the environment once read, so that
# artisan, which prefers the process' variables to the .env, never sees them, nor the app's script the token.
# ---------------------------------------------------------------------------------------------------------------------
HOST_SIDE="${HOST_SIDE:-}"                  # backend | frontend | standalone (asked; default: the host's, or its folder's name)
HOST_MODE="${HOST_MODE:-}"                  # dev | prod
APP_ENVIRONMENT="${APP_ENVIRONMENT:-}"      # prod: production | staging; dev: local | testing (APP_ENV; asked: production / local)
APP="${APP:-}"                              # the app: its name (nexus: kx-nexus / ko-nexus), its package's, or <org>/<name>
GITHUB_ORG="${GITHUB_ORG:-}"                # prod: the GitHub organization holding the estate's repositories (default: rointa)
UPGRADE="${UPGRADE:-}"                      # yes: an installed host, a new release installed over it (its record's answers)
INSTALL_PREREQUISITES="${INSTALL_PREREQUISITES:-}"  # yes | no: install what is missing (asked: yes); no checks only
APP_SCRIPT="${APP_SCRIPT:-}"                # the app's install script, a path or an http(s) address (else found)
HOST_DIR="${HOST_DIR:-}"                    # the host (default: the current folder); made when missing or empty
CREATE_HOST="${CREATE_HOST:-}"              # yes | no: make a missing host with the side's kit (asked: yes)
FROM_DIR="${FROM_DIR:-}"                    # the old host, after a Laravel upgrade: .env, auth.json, brand, data carried
ESTATE_DIR="${ESTATE_DIR:-}"                # dev: the estate's folder (Repos); default: the one holding this file, or a path repository
ROINTA_CONSTRAINT="${ROINTA_CONSTRAINT:-}"  # the estate's release: a constraint or a tag (default: ^ the newest release's tag)
GITHUB_TOKEN="${GITHUB_TOKEN:-}"            # prod: reads github.com/<org>/* (else asked, hidden: the host's or Composer's offered)
APP_ENV_EXTRA="${APP_ENV_EXTRA:-}"          # more .env keys, KEY=VALUE separated by ';' (the server scripts' setting)
RERUN="${RERUN:-}"                          # yes: the host already requires rointa/* and is installed over again
CARRY_DATA="${CARRY_DATA:-}"                # --from: yes | no, storage/app and the SQLite database (asked; yes)
CARRY_PACKAGES="${CARRY_PACKAGES:-yes}"     # --from: yes | no, the old composer.json's own packages required again
PROVISION="${PROVISION:-}"                  # prod on Ubuntu as root: yes | no, the hand-off to the server script (asked; yes)
KEEP_TOKEN="${KEEP_TOKEN:-no}"              # prod: yes keeps the GitHub token in the host's auth.json after the run (and on
                                            # the server: KEEP_GITHUB_TOKEN=yes); no (default): removed once the run is through
ALERT_EMAIL="${ALERT_EMAIL:-}"              # prod, the hand-off: who the server's alerts go to (the server script's ALERT_EMAIL);
                                            # a placeholder (your@example.com) is refused
HOSTS_ENTRY="${HOSTS_ENTRY:-}"              # dev on Windows with Herd: yes | no, the site's name in the hosts file (asked; yes)
PHP_BIN="${PHP_BIN:-}"                      # the PHP to use (else Herd's 8.5 / 8.4, else `php` on the PATH)
COMPOSER_BIN="${COMPOSER_BIN:-}"            # Composer (a composer.phar is run with that PHP; a .bat shim never)
NODE_DIR="${NODE_DIR:-}"                    # frontend: the folder holding the Node to use (else the PATH's, else nvm's newest)
LOG_FILE="${LOG_FILE:-}"
STOP_AFTER="${STOP_AFTER:-}"                # composer | update: stop after composer.json, or after the resolution
PREREQUISITES_ONLY="${PREREQUISITES_ONLY:-no}"
ASSUME_YES="${ASSUME_YES:-no}"
DRY_RUN="${DRY_RUN:-no}"
# How this file is run, for the lines that say it again: set by the artisan command (php artisan rointa:install), which
# runs a copy of it (ROINTA_INSTALLER_SOURCE: the package's own file, for the dev estate holding it).
INSTALLER_COMMAND="${ROINTA_INSTALLER_COMMAND:-}"
INSTALLER_SOURCE="${ROINTA_INSTALLER_SOURCE:-}"
export -n HOST_SIDE HOST_MODE APP_ENVIRONMENT APP GITHUB_ORG UPGRADE INSTALL_PREREQUISITES APP_SCRIPT HOST_DIR CREATE_HOST FROM_DIR ESTATE_DIR \
    ROINTA_CONSTRAINT GITHUB_TOKEN APP_ENV_EXTRA RERUN CARRY_DATA CARRY_PACKAGES PROVISION HOSTS_ENTRY PHP_BIN COMPOSER_BIN \
    NODE_DIR LOG_FILE STOP_AFTER PREREQUISITES_ONLY ASSUME_YES DRY_RUN ROINTA_INSTALLER_COMMAND ROINTA_INSTALLER_SOURCE \
    KEEP_TOKEN ALERT_EMAIL 2> /dev/null || true

usage() {
    cat <<EOF
An estate app on a fresh Laravel host (rointa/installer), any side:

  bash install.sh <app> [<host folder>] [options] [the app's options]
  php artisan rointa:install <app> [options]     (a Laravel host requiring rointa/installer: this host)
  php artisan rointa:upgrade [options]           (= --upgrade)

  <app>                    the app: nexus, ora, asfram, ngonbe... (rointa/kx-<app> on a backend, rointa/ko-<app> on a
                           frontend, both on a standalone host; or the package's own name; <org>/<name>: --github-org too)
  <host folder>            the host (default: the current folder). Missing or empty: made with the side's kit, at the
                           estate's Laravel (backend: composer create-project $BACKEND_KIT; frontend and standalone:
                           $FRONTEND_KIT --stability=dev)

  bash install.sh asfram C:/Users/me/Api/back-asfram          then   bash install.sh asfram C:/Herd/front-asfram
  bash install.sh asfram /srv/asfram --side=standalone        (one host: the frontend calls its own API)

The answers (asked when not given; --yes takes the defaults):
  --app=NAME               APP                 the app, as <app> above
  --host=PATH              HOST_DIR            the host, as <host folder> above
  --side=backend|frontend|standalone  HOST_SIDE  the side (asked; default: the host's kit, a React kit requiring a kx-*
                                               being standalone; a host to make: back*/api* or front*/web*/site*)
  --create | --no-create   CREATE_HOST         a missing or empty host: made with the side's kit (asked: yes)
  --script=PATH|URL        APP_SCRIPT          the app's install script instead (else dev: <estate>/<package>/$APP_SCRIPT_PATH,
                                               prod: fetched from github.com/<org>/<package> at the release's tag)
  --mode=dev|prod          HOST_MODE           dev: the estate's folders, symlinked; prod: github.com/<org>
  --environment=NAME       APP_ENVIRONMENT     APP_ENV: prod production (default) or staging (the demo rows and testing mode
                                               offered); dev local (default) or testing
  --github-org=NAME        GITHUB_ORG          prod: the organization holding the estate's repositories ($DEFAULT_ORG)
                           GITHUB_TOKEN        prod: asked first, hidden (empty: the host's auth.json, else Composer's
                                               global one, when there), and checked with GitHub before anything is read
  --estate=PATH            ESTATE_DIR          dev: the estate's folder (default: the one holding this installer, else a
                                               path repository the host has already)
  --constraint=C           ROINTA_CONSTRAINT   the estate's release, a constraint or a tag; asked, offering ^ the newest
                                               tag of the app's package (prod: on GitHub; dev: in the estate's folder)
  --from=PATH              FROM_DIR            the old host (after a Laravel upgrade): its .env, auth.json, public/brand
                                               and packages carried into this one; it is never written to
  --carry-data | --no-carry-data  CARRY_DATA   --from: storage/app and the SQLite database too (asked: yes)
  --no-carry-packages      CARRY_PACKAGES=no   --from: the old composer.json's own packages are not required again
  --rerun                  RERUN=yes           the host already requires rointa/*: install over it again
  --upgrade                UPGRADE=yes         an installed host: its side, mode, app and org from its $RECORD_FILE (else
                                               read from composer.json), the release asked again, then installed over
  --provision | --no-provision    PROVISION    prod on Ubuntu as root: hand off to the server script (asked: yes; not
                                               for a standalone host, nor an upgrade)
  --hosts-entry | --no-hosts-entry HOSTS_ENTRY dev on Windows with Herd: the site's name in the hosts file (asked: yes)
  --keep-token             KEEP_TOKEN=yes      prod: the GitHub token stays in the host's auth.json after the run (and on
                                               the server, KEEP_GITHUB_TOKEN=yes); by default it is removed once the run
                                               is through, and the server's rointa-deploy asks for one
  --alert-email=ADDRESS    ALERT_EMAIL         prod, the hand-off: who the server's alerts (rointa-health) are mailed to;
                                               a placeholder (your@example.com) is refused
  --env=KEY=VALUE (repeatable)  APP_ENV_EXTRA  any .env key, before the installer (KEY=VALUE;KEY=VALUE in the variable);
                                               --set=KEY=VALUE the same (artisan takes every --env* option as its own)

The run:
  --php=PATH, --composer=PATH, --node-dir=PATH PHP_BIN, COMPOSER_BIN, NODE_DIR (the frontend's Node)
  --skip-prerequisites | --install-prerequisites  INSTALL_PREREQUISITES=no|yes: what is missing is installed (asked:
                                               yes; Linux: apt; macOS, Windows: PHP and Composer from php.new) or only said
  --prerequisites-only                         a blank server: PHP, Composer (and Node) installed, then stop
  --stop-after=composer|update                 STOP_AFTER: stop after composer.json, or after the resolution
  --log=FILE                                   LOG_FILE
  --yes, -y                                    the defaults for every question left
  --dry-run                                    print every command, run none (the app's script is still read)
  --help, -h                                   this; with <app> (and the dev estate, or --script), the app's options too

Any other option is the app's: passed to its script as given (after -- too).

The standard steps (an app whose script says steps=standard: nexus, ora, asfram, ngonbe), their options:
  both sides               --url=URL (APP_URL; dev: http://<folder>.test), --name=NAME and --locales=LIST (the app's
                           <PREFIX>_NAME and <PREFIX>_LOCALES), --testing | --no-testing (dev: asked, yes), --without=LIST,
                           --installer-args='...', --skip-estate
  backend                  --frontend-url=URL (FRONTEND_URL; dev: http://<the frontend's folder>.test), --demo
  frontend                 --backend=URL (BACKEND_API_URL, ending in /api/v1), --backend-env=FILE (the backend's .env,
                           for its realtime key; dev: found beside the host or in Herd's folders), --realtime-key=KEY,
                           --octane=SERVER, --herd | --no-herd, --build | --no-build
  standalone               both sides' options but --frontend-url, --backend, --backend-env and --realtime-key: the
                           host is both (FRONTEND_URL is APP_URL, BACKEND_API_URL APP_URL/api/v1, its own .env the
                           backend's); --demo, --octane, --herd, --build as above
  The other side's folder is the host's name with back and front swapped (back-asfram, front-asfram; backnexus,
  frontnexus), else back-<app> / front-<app>.

The contract with an app's script (contract $CONTRACT; the script is executed with bash, never sourced):
  bash <script> describe        prints KEY=VALUE lines: contract=$CONTRACT, side=backend|frontend, package=kx-<name>|ko-<name>,
                                title=<Name>, packages=<every estate package it reaches, itself included> (prod's VCS
                                repositories); steps=standard (this file's steps install it) with env=<PREFIX> (its
                                .env keys' prefix: <PREFIX>_NAME, <PREFIX>_LOCALES)
  bash <script> help            prints its options
  bash <script> configure ARGS  its questions (on ROINTA_TTY) and its flags, checked; nothing changes. Writes its
                                answers to ROINTA_STATE and its lines to ROINTA_REPORT
  bash <script> install         reads ROINTA_STATE: its requires (composer require --no-update), the one composer update
                                (ROINTA_UPDATE_ARGS, scripts off), composer dump-autoload \$ROINTA_DUMP_ARGS, then its
                                installer unless ROINTA_HANDOFF=yes; lines to ROINTA_REPORT
  Exported to it: ROINTA_CONTRACT, ROINTA_SIDE, ROINTA_MODE (dev|prod), ROINTA_HOST (the host's folder), ROINTA_NAME
  (its folder's name), ROINTA_OS (linux|mac|windows), ROINTA_ESTATE (dev), ROINTA_CONSTRAINT, ROINTA_PHP, ROINTA_COMPOSER
  (a bash script running Composer: bash "\$ROINTA_COMPOSER" ARGS), ROINTA_NODE (frontend), ROINTA_UPDATE_ARGS, ROINTA_FROM
  (the old host, or empty), ROINTA_DEFAULTS_ENV (the .env its defaults come from), ROINTA_ENV_EXTRA (--env's pairs,
  KEY=VALUE;...), ROINTA_PACKAGE (its package, from describe), ROINTA_RERUN, ROINTA_HANDOFF,
  ROINTA_STOP_AFTER, ROINTA_ASSUME_YES, ROINTA_DRY_RUN, ROINTA_TTY (yes: ask on /dev/tty), ROINTA_LOG, ROINTA_STATE,
  ROINTA_REPORT. Never GITHUB_TOKEN: Composer reads the host's auth.json.
  ROINTA_REPORT lines: "plan TEXT", "require NAME:CONSTRAINT", "env KEY=VALUE" (.env), "extra KEY=VALUE" (.env and the
  hand-off's APP_ENV_EXTRA), "handoff KEY=VALUE" (the server script's environment), "show PREFIX" (.env keys the
  summary shows), "next TEXT", "time SECONDS LABEL", "stopped STEP".
  Exit codes: 0 done; 1 failed (this script rolls the host back); 2 a bad option or answer; 3 not this contract or side.

  A standalone host runs both sides' scripts, each of which must say steps=standard (ROINTA_SIDE is each script's own,
  ROINTA_STANDALONE=yes).

A new app: its kx-<name> and ko-<name> packages each get scripts/install-host.sh, copied from another app's (kx-ora's,
ko-ora's): its title, its .env prefix and its packages, with steps=standard. Nothing changes here.
EOF
}

# ---------------------------------------------------------------------------------------------------------------------
# Arguments: this script's own, two words (the app, then the host), the rest the app's (in order)
# ---------------------------------------------------------------------------------------------------------------------
VALUE_OPTIONS=" --mode --environment --app --script --host --side --from --estate --constraint --env --set --php --composer --node-dir --log --stop-after --github-org --alert-email "
APP_ARGS=()
EXTRA_ARGS=""
SHOW_HELP=no
WORDS=0
while [ $# -gt 0 ]; do
    arg=$1
    shift
    if [ "$arg" = -- ]; then APP_ARGS+=("$@"); break; fi
    case "$arg" in
        --*=*) option=${arg%%=*} value=${arg#*=} ;;
        *) option=$arg value="" ;;
    esac
    if [[ "$arg" != *=* && "$VALUE_OPTIONS" == *" $option "* ]]; then
        [ $# -gt 0 ] || { echo "ERROR: $option needs a value (see --help)" >&2; exit 2; }
        value=$1
        shift
    fi
    case "$option" in
        --mode) HOST_MODE=$value ;;
        --environment) APP_ENVIRONMENT=$value ;;
        --app) APP=$value ;;
        --script) APP_SCRIPT=$value ;;
        --host) HOST_DIR=$value ;;
        --side) HOST_SIDE=$value ;;
        --from) FROM_DIR=$value ;;
        --estate) ESTATE_DIR=$value ;;
        --constraint) ROINTA_CONSTRAINT=$value ;;
        --env | --set) EXTRA_ARGS="${EXTRA_ARGS};${value}" ;;
        --php) PHP_BIN=$value ;;
        --composer) COMPOSER_BIN=$value ;;
        --node-dir) NODE_DIR=$value ;;
        --log) LOG_FILE=$value ;;
        --stop-after) STOP_AFTER=$value ;;
        --create) CREATE_HOST=yes ;;
        --no-create) CREATE_HOST=no ;;
        --carry-data) CARRY_DATA=yes ;;
        --no-carry-data) CARRY_DATA=no ;;
        --no-carry-packages) CARRY_PACKAGES=no ;;
        --github-org) GITHUB_ORG=$value ;;
        --rerun) RERUN=yes ;;
        --upgrade) UPGRADE=yes ;;
        --skip-prerequisites) INSTALL_PREREQUISITES=no ;;
        --install-prerequisites) INSTALL_PREREQUISITES=yes ;;
        --provision) PROVISION=yes ;;
        --no-provision) PROVISION=no ;;
        --hosts-entry) HOSTS_ENTRY=yes ;;
        --no-hosts-entry) HOSTS_ENTRY=no ;;
        --keep-token) KEEP_TOKEN=yes ;;
        --alert-email) ALERT_EMAIL=$value ;;
        --prerequisites-only) PREREQUISITES_ONLY=yes ;;
        --yes | -y) ASSUME_YES=yes ;;
        --dry-run) DRY_RUN=yes ;;
        --help | -h) SHOW_HELP=yes ;;
        -*) APP_ARGS+=("$arg") ;;
        *)
            # The two words: the app, then the host (each unless its option was given); any further word is the app's.
            WORDS=$((WORDS + 1))
            if [ "$WORDS" -eq 1 ] && [ -z "$APP" ]; then APP=$arg
            elif [ "$WORDS" -le 2 ] && [ -z "$HOST_DIR" ]; then HOST_DIR=$arg
            else APP_ARGS+=("$arg"); fi
            ;;
    esac
done
APP_ENV_EXTRA="${APP_ENV_EXTRA}${EXTRA_ARGS}"
case "$STOP_AFTER" in "" | composer | update) ;; *) echo "ERROR: --stop-after=$STOP_AFTER: composer or update" >&2; exit 2 ;; esac
case "$HOST_SIDE" in "" | backend | frontend | standalone) ;; *) echo "ERROR: --side=$HOST_SIDE: backend, frontend or standalone" >&2; exit 2 ;; esac
case "$UPGRADE" in "" | no) UPGRADE=no ;; yes) RERUN=yes ;; *) echo "ERROR: UPGRADE=$UPGRADE: yes or no" >&2; exit 2 ;; esac
case "$INSTALL_PREREQUISITES" in "" | yes | no) ;; *) echo "ERROR: INSTALL_PREREQUISITES=$INSTALL_PREREQUISITES: yes or no" >&2; exit 2 ;; esac
case "$KEEP_TOKEN" in yes | no) ;; *) echo "ERROR: KEEP_TOKEN=$KEEP_TOKEN: yes or no" >&2; exit 2 ;; esac
# The alerts' address: a real one, the server script's own rule (a placeholder takes every alert nowhere, unnoticed).
ALERT_EMAIL=${ALERT_EMAIL//[[:space:]]/}
if [ -n "$ALERT_EMAIL" ]; then
    [[ "$ALERT_EMAIL" =~ ^[^@,\'\"\\]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || { echo "ERROR: --alert-email=${ALERT_EMAIL:0:60}: one email address" >&2; exit 2; }
    if [[ "$(printf '%s' "$ALERT_EMAIL" | tr '[:upper:]' '[:lower:]')" =~ (@|\.)example\.(com|org|net)$|^(your|you|user|admin|test)@(domain|email|mail)\.|@localhost$|\.(test|invalid|example)$ ]]; then
        echo "ERROR: --alert-email=$ALERT_EMAIL: a placeholder, not an address anyone reads (alerts would go nowhere)" >&2
        exit 2
    fi
fi
# The app as <org>/<name>: its repositories' organization with it.
if [[ "$APP" == */* ]]; then
    [ -z "$GITHUB_ORG" ] || [ "$GITHUB_ORG" = "${APP%%/*}" ] || { echo "ERROR: --app=$APP and --github-org=$GITHUB_ORG name two organizations" >&2; exit 2; }
    GITHUB_ORG=${APP%%/*}
    APP=${APP#*/}
fi
ORG=${GITHUB_ORG:-$DEFAULT_ORG}
[[ "$ORG" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$ ]] || { echo "ERROR: --github-org=$ORG: a GitHub organization's name" >&2; exit 2; }

# ---------------------------------------------------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------------------------------------------------
case "$(uname -s)" in
    Linux*) OS=linux ;;
    Darwin*) OS=mac ;;
    MINGW* | MSYS* | CYGWIN*) OS=windows ;;
    *) OS=other ;;
esac
# Paths: bash's own (/c/Users/...) for the shell, the native one (C:/Users/...) for PHP, Composer and their files.
to_unix() { if [ "$OS" = windows ] && [ -n "$1" ]; then cygpath -u "$1"; else printf '%s' "$1"; fi; }
native() { if [ "$OS" = windows ]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
absolute() {
    local path
    path=$(to_unix "$1")
    case "$path" in /*) ;; *) path="$PWD/$path" ;; esac
    path=${path%/}
    # . and .. resolved where the folder exists (the shell's own view of it).
    if [ -d "$path" ]; then (cd "$path" && pwd); else printf '%s' "$path"; fi
}
HOST=$(absolute "${HOST_DIR:-$PWD}")
NAME=$(basename "$HOST")
# A host to make: missing, or an empty folder.
host_missing() { [ ! -e "$HOST" ] || { [ -d "$HOST" ] && [ -z "$(ls -A "$HOST" 2> /dev/null)" ]; }; }
# The side, from the host: the React kit (or a ko-* app) is a frontend, standalone when it requires a kx-* app too; any
# other Laravel host a backend; a host to make, from its folder's name. Empty when neither says.
detect_side() {
    local json="$HOST/composer.json"
    if [ -f "$json" ]; then
        if [ -f "$HOST/resources/js/app.tsx" ] || grep -Eq '"(laravel/(blank-)?react-starter-kit|rointa/ko-[a-z0-9-]+)"' "$json"; then
            if grep -Eq '"rointa/kx-[a-z0-9-]+"[[:space:]]*:' "$json"; then echo standalone; else echo frontend; fi
        elif [ -f "$HOST/artisan" ]; then echo backend; fi
        return 0
    fi
    case "$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]')" in
        back* | api*) echo backend ;;
        front* | web* | site* | www*) echo frontend ;;
    esac
}
is_url() { [[ "$1" =~ ^https?:// ]]; }
# The estate holding this installer (dev: Repos/installer/install.sh), when it is one; run by the artisan command, the
# package's own file (a path repository's symlink, resolved).
estate_of_self() {
    local folder
    folder=$(dirname "$(dirname "$(to_unix "${INSTALLER_SOURCE:-$SELF}")")")
    [ ! -f "$folder/air/composer.json" ] || printf '%s' "$folder"
}
# This installer, as the lines that say to run it again show it.
installer_shown() { if [ -n "$INSTALLER_COMMAND" ]; then printf '%s' "$INSTALLER_COMMAND"; else printf 'bash %s' "$(native "$SELF")"; fi; }

# The host's record (--upgrade): one value, read without running the file.
record_get() { [ -f "$HOST/$RECORD_FILE" ] && sed -n "s/^$1=//p" "$HOST/$RECORD_FILE" | tr -d '\r' | tail -1 || true; }
if [ "$UPGRADE" = yes ] && [ "$SHOW_HELP" != yes ]; then
    [ -f "$HOST/artisan" ] && [ -f "$HOST/composer.json" ] || { echo "ERROR: --upgrade: $(native "$HOST") is not an installed host" >&2; exit 2; }
    # The record's answers, else what composer.json says: the app's packages and the estate's repositories.
    [ -n "$HOST_SIDE" ] || HOST_SIDE=$(record_get side)
    [ -n "$HOST_MODE" ] || HOST_MODE=$(record_get mode)
    [ -n "$GITHUB_ORG" ] || { GITHUB_ORG=$(record_get org); ORG=${GITHUB_ORG:-$ORG}; }
    [ -n "$ESTATE_DIR" ] || ESTATE_DIR=$(record_get estate)
    if [ -z "$APP" ] && [ -z "$APP_SCRIPT" ]; then
        APP=$(record_get app)
        [ -n "$APP" ] || APP=$(grep -Eo '"rointa/k[xo]-[a-z0-9-]+"[[:space:]]*:' "$HOST/composer.json" | head -1 | sed -E 's/^"rointa\/k[xo]-([a-z0-9-]+)".*/\1/' || true)
    fi
    if [ -z "$HOST_MODE" ]; then
        if grep -Eq '"type"[[:space:]]*:[[:space:]]*"path"' "$HOST/composer.json"; then HOST_MODE=dev
        elif grep -Eq '"url"[[:space:]]*:[[:space:]]*"https://github\.com/' "$HOST/composer.json"; then HOST_MODE=prod; fi
    fi
    [ -n "$APP$APP_SCRIPT" ] || { echo "ERROR: --upgrade: $(native "$HOST") requires no rointa/kx-* or ko-* app (--app)" >&2; exit 2; }
fi

SIDE=$HOST_SIDE
DETECTED_SIDE=$(detect_side)
[ -n "$SIDE" ] || [ "$UPGRADE" != yes ] || SIDE=$DETECTED_SIDE
if [ "$SHOW_HELP" = yes ]; then
    SIDE=${SIDE:-$DETECTED_SIDE}
    usage
    # The app's own options, when its script is on this machine and runs its own steps (prod's is fetched: --script).
    help_estate=${ESTATE_DIR:-$(estate_of_self)}
    help_script=""
    if [ -n "$APP_SCRIPT" ] && ! is_url "$APP_SCRIPT"; then
        help_script=$(to_unix "$APP_SCRIPT")
    elif [ -n "$APP" ] && [ -n "$help_estate" ]; then
        for side_prefix in kx ko; do
            case "$SIDE:$side_prefix" in backend:ko | frontend:kx) continue ;; esac
            candidate="$(to_unix "$help_estate")/${side_prefix}-${APP#k[xo]-}/$APP_SCRIPT_PATH"
            if [ -f "$candidate" ]; then
                printf '\n%s (%s):\n' "${side_prefix}-${APP#k[xo]-}" "$candidate"
                bash "$candidate" help || true
            fi
        done
    fi
    if [ -n "$help_script" ] && [ -f "$help_script" ]; then
        printf '\nThe app'"'"'s options (%s):\n' "$help_script"
        bash "$help_script" help || true
    fi
    exit 0
fi
# The app's package for a prefix (kx, ko) by the naming rule: <name> is <prefix>-<name>; a package's own name is kept
# (on a standalone host either side's package names the app).
app_package() {
    case "$1" in
        "") ;;
        "$2"-*) printf '%s' "$1" ;;
        kx-* | ko-*) [ "$SIDE" = standalone ] || return 1; printf '%s-%s' "$2" "${1#k[xo]-}" ;;
        *) printf '%s-%s' "$2" "$1" ;;
    esac
}

STAMP=$(date +%Y%m%d-%H%M%S)
START=$SECONDS
SUDO=""
if [ "$(id -u 2> /dev/null || echo 1)" -eq 0 ]; then IS_ROOT=yes; else IS_ROOT=no; fi
[ "$IS_ROOT" = yes ] || ! command -v sudo > /dev/null 2>&1 || SUDO=sudo

if [ -z "$LOG_FILE" ]; then
    if [ "$OS" = linux ] && [ "$IS_ROOT" = yes ] && [ "$DRY_RUN" != yes ]; then
        LOG_FILE=/var/log/rointa-install-${SIDE:-host}.log
    else
        LOG_FILE="${TMPDIR:-/tmp}/rointa-install-${SIDE:-host}-${STAMP}.log"
    fi
fi
mkdir -p "$(dirname "$LOG_FILE")"
exec > >(tee -a "$LOG_FILE") 2>&1
printf '\n# %s %s (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$0" "$SIDE" >> "$LOG_FILE"
# The run's own files: the app's script when fetched, its state and report, Composer's launcher, the host's snapshot.
WORK=$(mktemp -d "${TMPDIR:-/tmp}/rointa-install-XXXXXX")
chmod 700 "$WORK"

STEP="starting"
STEP_START=$SECONDS
TIMES=""
step() {
    [ "$STEP" = starting ] || TIMES="${TIMES}    $(printf '%-58s %5ss' "$STEP" $((SECONDS - STEP_START)))"$'\n'
    STEP=$*
    STEP_START=$SECONDS
    LAST_SHOWN=""
    printf '\n\033[1;34m==> %s\033[0m\n' "$*"
}
note() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33m    ! %s\033[0m\n' "$*"; }
# The token never reaches the terminal or the log.
mask() {
    local text=$1
    [ -z "$GITHUB_TOKEN" ] || text=${text//"$GITHUB_TOKEN"/***}
    printf '%s' "$text"
}
# Arguments as a shell reads them: bare when plain, else in single quotes.
quote_args() {
    local arg out="" q="'"
    for arg in "$@"; do
        if [[ "$arg" =~ ^[A-Za-z0-9_./:=@%^,+-]+$ ]]; then out="$out $arg"; else out="$out $q${arg//$q/$q\\$q$q}$q"; fi
    done
    printf '%s' "${out# }"
}
# A command said (the token hidden), and kept until it succeeds: a failure names it.
LAST_SHOWN=""
say_command() {
    local shown=("$@")
    [ "${shown[0]}" != "${PHP:-}" ] || shown[0]=php
    LAST_SHOWN=$(mask "$(quote_args "${shown[@]}")")
    printf '    \033[0;90m$ %s\033[0m\n' "$LAST_SHOWN"
}

# The rollback: from the moment the host changes, its composer.json, composer.lock, .env and auth.json as they were.
SNAPSHOT="$WORK/snapshot"
SNAPSHOT_FILES="composer.json composer.lock .env auth.json"
CHANGED=no
snapshot_host() {
    local file
    mkdir -p "$SNAPSHOT"
    for file in $SNAPSHOT_FILES; do
        if [ -f "$HOST/$file" ]; then cp -p "$HOST/$file" "$SNAPSHOT/$file"; else : > "$SNAPSHOT/$file.absent"; fi
    done
    CHANGED=yes
}
rollback() {
    local file ok=yes
    for file in $SNAPSHOT_FILES; do
        if [ -f "$SNAPSHOT/$file" ] && [ -f "$HOST/$file" ]; then
            # The content as it was, the owner and mode as they are now: a server script that ran meanwhile handed the
            # host to its deploy user (a .env put back as root's alone would stop the app and the next run reading it).
            cat "$SNAPSHOT/$file" > "$HOST/$file" || ok=no
        elif [ -f "$SNAPSHOT/$file" ]; then
            cp -p "$SNAPSHOT/$file" "$HOST/$file" || ok=no
        elif [ -f "$SNAPSHOT/$file.absent" ]; then
            rm -f "$HOST/$file" || ok=no
        fi
    done
    if [ "$ok" = yes ]; then
        note "rolled back: the host's $SNAPSHOT_FILES as before the run"
        note "vendor/ may still hold this run's packages: composer install (in $(native "$HOST")) brings it back to the lock"
        [ -z "$FROM_DIR" ] || note "the old host $(native "$FROM" 2> /dev/null || echo "$FROM_DIR") was never written to"
        rm -rf "$WORK"
    else
        warn "the rollback could not put every file back: the copies are in $(native "$SNAPSHOT")"
    fi
}
fail() {
    local code=$1 message=$2
    trap - ERR INT TERM
    # In a subshell (a command substitution, a `(cd ...)`), only its own exit: the main shell decides.
    [ "${BASH_SUBSHELL:-0}" -eq 0 ] || exit "$code"
    printf '\033[1;31mERROR in step "%s": %s (exit %s)\033[0m\n' "$STEP" "$(mask "$message")" "$code"
    if [ "$CHANGED" = yes ] && [ "$DRY_RUN" != yes ]; then rollback; else rm -rf "$WORK"; fi
    note "log: $(native "$LOG_FILE")"
    exit "$code"
}
die() { fail 1 "$*"; }
# A bad answer or option: exit 2 (as the app's script's), nothing changed yet.
bad() { fail 2 "$*"; }
trap 'fail $? "${LAST_SHOWN:-line $LINENO: $BASH_COMMAND}"' ERR
trap 'fail 130 "interrupted"' INT TERM

# A command, said and run; with --dry-run said only. Its status is the function's (`run mv ... || die` works).
run() {
    say_command "$@"
    [ "$DRY_RUN" = yes ] && return 0
    "$@" && LAST_SHOWN=""
}

# The dialog: read from the terminal (never stdin: the script may arrive through a pipe); with --yes, or without a
# terminal, every question takes its default, and one without a default stops the run naming its flag.
TTY=no
if [ "$ASSUME_YES" != yes ] && { exec 3< /dev/tty; } 2> /dev/null; then TTY=yes; fi
ask() {
    local var=$1 question=$2 default=${3:-} flag=${4:-} answer=""
    if [ -n "${!var:-}" ]; then note "$question: ${!var}"; return 0; fi
    if [ "$TTY" = yes ]; then
        read -r -u 3 -p "  ? ${question}${default:+ [$default]}: " answer || true
    fi
    answer=${answer:-$default}
    [ -n "$answer" ] || bad "$question: no answer${flag:+ (pass $flag)}"
    printf -v "$var" '%s' "$answer"
    [ "$TTY" = yes ] || note "$question: $answer"
}
ask_yes_no() {
    local var=$1 question=$2 default=$3 answer=""
    case "${!var:-}" in yes | no) note "$question: ${!var}"; return 0 ;; "") ;; *) bad "$var=${!var}: yes or no" ;; esac
    if [ "$TTY" = yes ]; then
        read -r -u 3 -p "  ? ${question} [$([ "$default" = yes ] && echo Y/n || echo y/N)]: " answer || true
    fi
    case "${answer:-$default}" in [Yy]*) printf -v "$var" yes ;; *) printf -v "$var" no ;; esac
    [ "$TTY" = yes ] || note "$question: ${!var}"
}

secret_key() { [[ "$1" =~ (PASS|SECRET|TOKEN|KEY|PRIVATE|CREDENTIAL|AUTH|DSN|SALT|CERT) ]]; }

# .env pairs (APP_ENV_EXTRA, --env, the app's), each KEY=VALUE, checked before anything changes (the server scripts' rules).
EXTRA_KEYS=()
EXTRA_VALUES=()
check_pair() {
    local entry=$1 source=$2 key
    [[ "$entry" == *=* ]] || bad "$source: \"${entry:0:40}\" has no '=' (KEY=VALUE)"
    key=${entry%%=*}
    [[ "$key" =~ ^[A-Z][A-Z0-9_]*$ ]] || bad "$source: \"${key:0:40}\" is not a .env key (A-Z, 0-9 and _, a letter first)"
}
read_env_extra() {
    local entry
    while IFS= read -r entry || [ -n "$entry" ]; do
        entry=${entry%$'\r'}
        entry=${entry#"${entry%%[![:space:]]*}"}
        entry=${entry%"${entry##*[![:space:]]}"}
        [ -n "$entry" ] || continue
        check_pair "$entry" "APP_ENV_EXTRA / --env"
        EXTRA_KEYS+=("${entry%%=*}")
        EXTRA_VALUES+=("${entry#*=}")
    done < <(printf '%s\n' "$APP_ENV_EXTRA" | tr ';' '\n')
}

# PHP code read from stdin, with arguments (php -- args...).
php_code() { "$PHP" -d display_errors=stderr -d error_reporting=E_ALL -- "$@"; }

# ---------------------------------------------------------------------------------------------------------------------
# Prerequisites: found, else installed (Linux), else said
# ---------------------------------------------------------------------------------------------------------------------
PHP=""
COMPOSER_CMD=()
php_ok() { "$1" -r 'exit(PHP_VERSION_ID >= 80401 ? 0 : 1);' > /dev/null 2>&1; }
php_candidates() {
    [ -z "$PHP_BIN" ] || to_unix "$PHP_BIN"
    echo
    if [ "$OS" = windows ]; then
        printf '%s\n' "$HOME/.config/herd/bin/php85/php.exe" "$HOME/.config/herd/bin/php84/php.exe"
    elif [ "$OS" = mac ]; then
        printf '%s\n' "$HOME/Library/Application Support/Herd/bin/php85" "$HOME/Library/Application Support/Herd/bin/php84"
    fi
    command -v php 2> /dev/null || true
    # php.new's (Herd Lite), installed by this run or before: not on this shell's PATH until a new terminal.
    [ "$OS" = linux ] || printf '%s\n' "$HOME/.config/herd-lite/bin/php.exe" "$HOME/.config/herd-lite/bin/php"
}
find_php() {
    local candidate
    while IFS= read -r candidate; do
        [ -n "$candidate" ] && [ -f "$candidate" ] && php_ok "$candidate" && { PHP=$candidate; return 0; }
    done < <(php_candidates)
    [ -z "$PHP_BIN" ] || die "--php / PHP_BIN: $PHP_BIN is not PHP 8.4.1 or newer"
    return 1
}
# The modules of $PHP missing from a list (opcache under its own name).
php_missing() {
    # shellcheck disable=SC2016
    "$PHP" -r '$have = array_map("strtolower", array_merge(get_loaded_extensions(), get_loaded_extensions(true)));
        $have[] = in_array("zend opcache", $have, true) ? "opcache" : "";
        echo implode(" ", array_diff(array_slice($argv, 1), $have));' -- "$@"
}
composer_candidates() {
    [ -z "$COMPOSER_BIN" ] || to_unix "$COMPOSER_BIN"
    echo
    [ "$OS" != windows ] || echo "$HOME/.config/herd/bin/composer.phar"
    [ "$OS" != mac ] || echo "$HOME/Library/Application Support/Herd/bin/composer.phar"
    command -v composer 2> /dev/null || true
    [ "$OS" = linux ] || printf '%s\n' "$HOME/.config/herd-lite/bin/composer.phar" "$HOME/.config/herd-lite/bin/composer"
}
# Composer, run with $PHP: a phar (or a command with composer.phar beside it, as Herd and Composer's Windows setup ship
# it) as `$PHP composer.phar`, so the PHP chosen is the one that runs it and no .bat shim mangles an argument.
find_composer() {
    local candidate phar
    while IFS= read -r candidate; do
        [ -n "$candidate" ] && [ -f "$candidate" ] || continue
        phar=""
        case "$candidate" in
            *.phar) phar=$candidate ;;
            *) if [ -f "$(dirname "$candidate")/composer.phar" ]; then phar="$(dirname "$candidate")/composer.phar"
               elif head -c 200 "$candidate" 2> /dev/null | grep -q -e '^#!.*php' -e '__HALT_COMPILER'; then phar=$candidate; fi ;;
        esac
        if [ -n "$phar" ]; then COMPOSER_CMD=("$PHP" "$(native "$phar")"); elif [[ "$candidate" != *.bat && "$candidate" != *.cmd ]]; then COMPOSER_CMD=("$candidate"); else continue; fi
        "${COMPOSER_CMD[@]}" --version --no-ansi > /dev/null 2>&1 && return 0
    done < <(composer_candidates)
    [ -z "$COMPOSER_BIN" ] || die "--composer / COMPOSER_BIN: $COMPOSER_BIN does not run"
    COMPOSER_CMD=()
    return 1
}

APT_UPDATED=no
apt_has() { apt-cache show "$1" > /dev/null 2>&1; }
apt_update() { [ "$APT_UPDATED" = yes ] || { run $SUDO apt-get update -q; APT_UPDATED=yes; }; }
apt_install() { apt_update; run $SUDO env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get install -y -q --no-install-recommends "$@"; }
linux_only() {
    command -v apt-get > /dev/null 2>&1 || die "$1 is missing and this Linux has no apt: install it, then run again"
    [ "$IS_ROOT" = yes ] || [ -n "$SUDO" ] || die "$1 is missing: run as root (or with sudo) to install it"
}
# PHP 8.5, else 8.4 (the server scripts' logic): Ubuntu's, else Ondřej Surý's PPA; the packages missing only.
linux_php() {
    local version=${PHP_VERSION:-8.5} candidate packages=() extension
    linux_only PHP
    apt_update
    command -v add-apt-repository > /dev/null 2>&1 || apt_install software-properties-common
    if ! apt_has "php${version}-cli"; then
        run $SUDO add-apt-repository -y ppa:ondrej/php || true
        if ! run $SUDO apt-get update -q; then
            warn "the PHP PPA has no build for this release: Ubuntu's own PHP"
            run $SUDO add-apt-repository -y --remove ppa:ondrej/php || true
            run $SUDO apt-get update -q
        fi
    fi
    if ! apt_has "php${version}-cli"; then
        for candidate in 8.5 8.4; do if apt_has "php${candidate}-cli"; then version=$candidate; break; fi; done
    fi
    [ "$DRY_RUN" = yes ] || apt_has "php${version}-cli" || die "no PHP 8.4 or 8.5 package found (the estate needs PHP 8.4 or newer)"
    for extension in $APT_PHP; do
        if [ "$DRY_RUN" = yes ] || apt_has "php${version}-${extension}"; then packages+=("php${version}-${extension}"); else note "php${version}-${extension}: not packaged (built in, or left out)"; fi
    done
    apt_install "${packages[@]}"
    run $SUDO update-alternatives --set php "/usr/bin/php${version}" || true
    PHP=/usr/bin/php${version}
}
linux_composer() {
    local expected actual setup
    linux_only Composer
    setup=$(mktemp)
    note "Composer from getcomposer.org, its checksum checked"
    if [ "$DRY_RUN" = yes ]; then say_command php composer-setup.php --install-dir=/usr/local/bin --filename=composer; return 0; fi
    expected=$(curl -fsSL https://composer.github.io/installer.sig)
    curl -fsSL https://getcomposer.org/installer -o "$setup"
    # shellcheck disable=SC2016
    actual=$("$PHP" -r 'echo hash_file("sha384", $argv[1]);' -- "$setup")
    [ "$expected" = "$actual" ] || die "Composer's installer failed its checksum"
    run $SUDO "$PHP" "$setup" --quiet --install-dir=/usr/local/bin --filename=composer
    rm -f "$setup"
    COMPOSER_CMD=("$PHP" /usr/local/bin/composer)
}
how_to_get() {
    if [ "$OS" = windows ]; then
        note "php.new (https://php.new) installs PHP 8.5 and Composer (Herd Lite); Herd for Windows (https://herd.laravel.com/windows)"
        note "ships PHP 8.4 and 8.5, Composer and Node (nvm). Or point this script at them: --php=<php.exe> --composer=<composer.phar>"
    else
        note "php.new (https://php.new) installs PHP 8.5 and Composer (Herd Lite); Herd for macOS (https://herd.laravel.com) ships"
        note "PHP 8.4 and 8.5, Composer and Node (nvm); or Homebrew: brew install php composer (and pecl for the extensions it lacks)"
    fi
}
# What is missing, installed when chosen: asked once (yes), INSTALL_PREREQUISITES (--skip-prerequisites: never, what is
# missing is said and the run goes on while it can).
may_install() {
    [ -n "$INSTALL_PREREQUISITES" ] || ask_yes_no INSTALL_PREREQUISITES "Missing: $1. Install what is missing" yes
    [ "$INSTALL_PREREQUISITES" = yes ]
}
# macOS and Windows: PHP 8.5 and Composer from php.new (Herd Lite, in ~/.config/herd-lite/bin), as Laravel documents it.
php_new() {
    note "PHP 8.5 and Composer from php.new (Herd Lite: ~/.config/herd-lite/bin; a new terminal has them on its PATH)"
    if [ "$OS" = windows ]; then
        say_command powershell.exe "iex ((New-Object System.Net.WebClient).DownloadString('https://php.new/install/windows/8.5'))"
        [ "$DRY_RUN" = yes ] && return 0
        MSYS_NO_PATHCONV=1 powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \
            "[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object System.Net.WebClient).DownloadString('https://php.new/install/windows/8.5'))" \
            || warn "php.new's installer failed (its lines above)"
    else
        say_command /bin/bash -c '"$(curl -fsSL https://php.new/install/mac/8.5)"'
        [ "$DRY_RUN" = yes ] && return 0
        /bin/bash -c "$(curl -fsSL https://php.new/install/mac/8.5)" || warn "php.new's installer failed (its lines above)"
    fi
    LAST_SHOWN=""
}

prerequisites() {
    local needed wanted tools=()
    step "Prerequisites: PHP 8.4.1+ and its extensions, Composer"
    if [ "$OS" = linux ]; then
        for tool in curl unzip git; do command -v "$tool" > /dev/null 2>&1 || tools+=("$tool"); done
        if [ ${#tools[@]} -gt 0 ]; then
            if may_install "${tools[*]}"; then linux_only "${tools[*]}"; apt_install ca-certificates "${tools[@]}"
            else warn "${tools[*]} missing: Composer and GitHub's releases need them"; fi
        fi
    fi
    if ! find_php; then
        if [ "$OS" = linux ] && may_install "PHP 8.4.1 or newer (apt)"; then
            linux_php
        elif [ "$OS" != linux ] && may_install "PHP 8.4.1 or newer, Composer (php.new)"; then
            php_new
            [ "$DRY_RUN" = yes ] && { PHP="$HOME/.config/herd-lite/bin/php"; note "PHP: to be installed"; COMPOSER_CMD=(composer); return 0; }
            find_php || { how_to_get; die "PHP 8.4.1 or newer is still missing after php.new"; }
        else
            warn "no PHP 8.4.1 or newer (on the PATH, Herd's, php.new's)"
            how_to_get
            die "PHP is missing: nothing runs without it"
        fi
    fi
    [ "$DRY_RUN" = yes ] && [ ! -x "$PHP" ] && { note "PHP: $PHP (to be installed)"; COMPOSER_CMD=(composer); return 0; }
    note "PHP $("$PHP" -r 'echo PHP_VERSION;') ($PHP)"
    # The lists are words: split on purpose (here and below).
    # shellcheck disable=SC2086
    needed=$(php_missing $PHP_NEEDED)
    # shellcheck disable=SC2086
    wanted=$(php_missing $PHP_WANTED)
    # shellcheck disable=SC2086
    [ "$OS" != windows ] || wanted=$(printf '%s\n' $wanted | grep -v -x -e swoole | tr '\n' ' ' || true)
    wanted=${wanted% }
    if [ -n "$needed$wanted" ] && [ "$OS" = linux ] && may_install "PHP's extensions ($(echo $needed $wanted))"; then
        local version packages=() module
        version=$("$PHP" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')
        linux_only "PHP's extensions ($needed $wanted)"
        for module in $needed $wanted; do
            case "$module" in
                dom | simplexml | xmlwriter) module=xml ;; pdo_sqlite) module=sqlite3 ;; pdo_pgsql) module=pgsql ;;
                ctype | fileinfo | iconv | tokenizer | openssl) module=common ;;
            esac
            [[ " ${packages[*]-} " == *" php${version}-${module} "* ]] || packages+=("php${version}-${module}")
        done
        apt_update
        local available=()
        for module in "${packages[@]}"; do if [ "$DRY_RUN" = yes ] || apt_has "$module"; then available+=("$module"); else note "$module: not packaged"; fi; done
        [ ${#available[@]} -eq 0 ] || apt_install "${available[@]}"
        # shellcheck disable=SC2086
        [ "$DRY_RUN" = yes ] || needed=$(php_missing $PHP_NEEDED)
        wanted=""
    fi
    [ -z "$wanted" ] || warn "PHP lacks ${wanted// /, }: used by the estate when there (production installs them); the install goes on"
    if [ -n "$needed" ]; then
        warn "PHP lacks ${needed// /, }: the install needs them"
        [ "$OS" = linux ] || how_to_get
        # Skipped by choice: the run goes on, and Composer's platform check says what fails.
        [ "$INSTALL_PREREQUISITES" = no ] || die "PHP's extensions are missing: ${needed}"
        warn "the prerequisites were skipped: the install goes on without them"
    fi
    if ! find_composer; then
        if [ "$OS" = linux ] && may_install "Composer (getcomposer.org)"; then linux_composer
        elif [ "$OS" != linux ] && may_install "Composer (php.new)"; then
            php_new
            [ "$DRY_RUN" = yes ] && COMPOSER_CMD=(composer)
            [ "$DRY_RUN" = yes ] || find_composer || { how_to_get; die "Composer is still missing after php.new"; }
        else warn "no Composer"; how_to_get; die "Composer is missing: nothing installs without it"; fi
    fi
    [ "$DRY_RUN" = yes ] && [ ${#COMPOSER_CMD[@]} -eq 0 ] && COMPOSER_CMD=(composer)
    note "$("${COMPOSER_CMD[@]}" --version --no-ansi 2> /dev/null | head -1 || echo Composer)"
    # The PHP chosen first on the PATH: what the installers spawn (Composer, artisan) runs with it too.
    PATH="$(dirname "$PHP"):$PATH"
    if [ "${COMPOSER_CMD[1]:-}" != "" ] && [ "$(basename "${COMPOSER_CMD[1]}")" = composer.phar ]; then PATH="$(dirname "$(to_unix "${COMPOSER_CMD[1]}")"):$PATH"; fi
    export PATH
}

# Node 24.11 or newer (the React kit's vite-plus asks for it) with its npm: NODE_DIR's, else the PATH's, else nvm's
# newest (NVM_HOME on Windows, Herd's, ~/.nvm), put first on the PATH; on Linux NodeSource's 24 (the frontend server
# script's). The frontend only.
NODE=""
node_version() { "$1" -p 'process.versions.node' 2> /dev/null || true; }
node_recent() {
    local major=${1%%.*} minor=${1#*.}
    minor=${minor%%.*}
    [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]] && { [ "$major" -gt 24 ] || { [ "$major" -eq 24 ] && [ "$minor" -ge 11 ]; }; }
}
node_candidates() {
    local root candidate folder
    [ -z "$NODE_DIR" ] || printf '%s\n' "$(to_unix "$NODE_DIR")/node.exe" "$(to_unix "$NODE_DIR")/node" "$(to_unix "$NODE_DIR")/bin/node"
    command -v node 2> /dev/null || true
    for root in "$(to_unix "${NVM_HOME:-}")" "$HOME/.config/herd/bin/nvm" "$HOME/.nvm/versions/node" \
        "$HOME/Library/Application Support/Herd/config/nvm/versions/node"; do
        [ -n "$root" ] && [ -d "$root" ] || continue
        for candidate in "$root"/v*/node.exe "$root"/v*/bin/node; do
            [ -f "$candidate" ] || continue
            folder=${candidate%/node.exe}
            folder=${folder%/bin/node}
            printf '%s %s\n' "${folder##*/v}" "$candidate"
        done | sort -t. -k1,1nr -k2,2nr -k3,3nr | cut -d' ' -f2-
    done
}
# Windows: on some builds (10.0.26300 here), cmd.exe gives a batch file started by a quoted bare name the current folder
# as its own folder (%~dp0). That quoted form is how cross-spawn, and so the shadcn CLI, starts npm: npm.cmd then looks
# for npm in the host's node_modules and fails. Where this cmd.exe does so, an npm.cmd and npx.cmd naming Node and npm
# by their full paths go first on the PATH, for this run alone (the run's work folder).
windows_npm_shims() {
    local probe folder dir node_win cli
    folder=$(dirname "$NODE")
    probe=$(cd "$WORK" && "$NODE" -e "const r = require('child_process').spawnSync(process.env.comspec || 'cmd.exe', ['/d', '/s', '/c', '\"\"npm\" \"--version\"\"'], { windowsVerbatimArguments: true, encoding: 'utf8' }); process.stdout.write(String(r.status))" 2> /dev/null || true)
    [ "$probe" != 0 ] || return 0
    if [ ! -f "$folder/node_modules/npm/bin/npm-cli.js" ] || [ ! -f "$folder/node.exe" ]; then
        warn "cmd.exe misplaces npm.cmd started by a quoted name (the shadcn CLI does), and Node's folder holds no npm to name: the shadcn steps may fail"
        return 0
    fi
    dir="$WORK/node-shims"
    mkdir -p "$dir"
    node_win=$(cygpath -w "$folder/node.exe")
    for cli in npm npx; do
        printf '@ECHO OFF\r\n"%s" "%s" %%*\r\n' "$node_win" "$(cygpath -w "$folder/node_modules/npm/bin/$cli-cli.js")" > "$dir/$cli.cmd"
    done
    PATH="$dir:$PATH"
    export PATH
    note "cmd.exe misplaces npm.cmd started by a quoted name (the shadcn CLI does): npm and npx by their full paths for this run"
}
node_prerequisites() {
    local candidate version
    step "Prerequisites: Node 24.11+ and npm"
    while IFS= read -r candidate; do
        [ -n "$candidate" ] && [ -f "$candidate" ] || continue
        version=$(node_version "$candidate")
        if node_recent "$version"; then NODE=$candidate; break; fi
        [ -z "$version" ] || note "Node $version ($candidate): older than 24.11"
    done < <(node_candidates)
    if [ -z "$NODE" ]; then
        if [ "$OS" = linux ] && may_install "Node 24.11 or newer (NodeSource)"; then
            linux_only "Node 24"
            note "Node 24 from NodeSource"
            if [ "$DRY_RUN" = yes ]; then say_command curl -fsSL https://deb.nodesource.com/setup_24.x '|' $SUDO bash -
            else curl -fsSL https://deb.nodesource.com/setup_24.x | $SUDO bash - > /dev/null 2>&1 || warn "NodeSource unavailable: Ubuntu's Node"; fi
            apt_install nodejs
            NODE=$(command -v node || echo /usr/bin/node)
            [ "$DRY_RUN" = yes ] || node_recent "$(node_version "$NODE")" || die "Node $(node_version "$NODE") is older than 24.11"
        else
            warn "no Node 24.11 or newer (the PATH's, NODE_DIR's, nvm's)"
            if [ "$OS" = windows ]; then
                note "Herd for Windows' nvm: nvm install 24 then nvm use 24 (a standalone Node in C:\Program Files\nodejs stays first"
                note "on the PATH until removed), or --node-dir=<a folder holding node.exe 24.11+>"
            else
                note "Herd's nvm (Herd > Settings > Node), or nvm install 24, or brew install node; or --node-dir=<a folder holding node>"
            fi
            # Skipped by choice: the run goes on (the frontend's npm steps need it).
            [ "$INSTALL_PREREQUISITES" = no ] || die "Node 24.11 or newer is missing"
            warn "the prerequisites were skipped: the frontend's npm steps fail without Node"
            return 0
        fi
    fi
    PATH="$(dirname "$NODE"):$PATH"
    export PATH
    if [ "$DRY_RUN" = yes ] && [ ! -f "$NODE" ]; then note "Node: to be installed"; return 0; fi
    command -v npm > /dev/null 2>&1 || die "npm is not beside Node ($NODE)"
    note "Node $(node_version "$NODE") ($NODE), npm $(npm --version 2> /dev/null || echo '?')"
    [ "$OS" != windows ] || windows_npm_shims
}

# Composer, said as `composer ...`, run in the host's folder, non-interactively (as root on a blank server too: the
# server script hands the folder to its deploy user). COMPOSER_ROOT_VERSION spares it a git probe of the skeleton.
composer_run() {
    LAST_SHOWN="composer $(mask "$(quote_args "$@")")"
    printf '    \033[0;90m$ %s\033[0m\n' "$LAST_SHOWN"
    [ "$DRY_RUN" = yes ] && return 0
    (
        trap - ERR
        cd "$HOST"
        COMPOSER_NO_INTERACTION=1 COMPOSER_ROOT_VERSION=1.0.0 COMPOSER_ALLOW_SUPERUSER=$([ "$IS_ROOT" = yes ] && echo 1 || echo 0) \
            "${COMPOSER_CMD[@]}" "$@"
    ) && LAST_SHOWN=""
}
# The same, for the app's script: a launcher it runs as `bash "$ROINTA_COMPOSER" ARGS` in the host's folder.
composer_launcher() {
    local file="$WORK/composer"
    {
        echo '#!/usr/bin/env bash'
        printf 'export COMPOSER_NO_INTERACTION=1 COMPOSER_ROOT_VERSION=1.0.0 COMPOSER_ALLOW_SUPERUSER=%s\n' "$([ "$IS_ROOT" = yes ] && echo 1 || echo 0)"
        printf 'exec'; printf ' %q' "${COMPOSER_CMD[@]}"; printf ' "$@"\n'
    } > "$file"
    printf '%s' "$file"
}
PLATFORM_FLAGS=()
[ "$OS" != windows ] || PLATFORM_FLAGS=(--ignore-platform-req=ext-pcntl --ignore-platform-req=ext-posix)

# ---------------------------------------------------------------------------------------------------------------------
# The side (asked), then the prerequisites (a blank server: those alone, so that the fresh host can be made)
# ---------------------------------------------------------------------------------------------------------------------
printf '\033[1mThe estate'"'"'s installer (rointa/installer)%s\033[0m\n' "$([ "$DRY_RUN" = yes ] && echo ': dry run, nothing changes')"
note "log: $(native "$LOG_FILE")"
step "The side"
if [ -z "$SIDE" ] && [ "$DETECTED_SIDE" = backend ] && ! host_missing; then
    # A laravel/laravel host is a backend: the frontend and a standalone host are the React kit.
    SIDE=backend
    note "side: backend ($(native "$HOST") is a laravel/laravel host)"
else
    ask SIDE "The side: backend (the API), frontend (the React site) or standalone (both in one host)" "$DETECTED_SIDE" --side
fi
case "$SIDE" in backend | frontend | standalone) ;; *) bad "--side=$SIDE: backend, frontend or standalone" ;; esac
if [ "$SIDE" = backend ] && ! host_missing && [ -n "$DETECTED_SIDE" ] && [ "$DETECTED_SIDE" != backend ]; then
    bad "$(native "$HOST") is the React kit: a frontend or standalone host (a backend is $BACKEND_KIT)"
fi
side_settings
note "packages: $(for part in $PARTS; do printf '%s-<app> ' "$(part_prefix "$part")"; done)($SIDE)"

prerequisites
[ "$NEEDS_NODE" != yes ] || node_prerequisites
if [ "$PREREQUISITES_ONLY" = yes ]; then
    step "Next"
    note "then the app, its host made by the installer:"
    note "  $(installer_shown) <app> <folder>"
    rm -rf "$WORK"
    exit 0
fi

# ---------------------------------------------------------------------------------------------------------------------
# The answers
# ---------------------------------------------------------------------------------------------------------------------
step "The answers"
read_env_extra
[[ "$NAME" =~ ^[A-Za-z0-9._-]+$ ]] || bad "the host's folder name \"$NAME\": letters, digits, '.', '_' and '-' only"
# The host: a fresh Laravel host of the side's kit, or a folder to make it in (after "Go on").
CREATE=no
if host_missing; then
    [ "$UPGRADE" != yes ] || bad "--upgrade: $(native "$HOST") holds no host"
    [ ! -e "$HOST" ] || [ -d "$HOST" ] || bad "$(native "$HOST") is a file, not a folder"
    ask_yes_no CREATE_HOST "$(native "$HOST") holds no host: make a fresh $SIDE host there ($KIT)" yes
    [ "$CREATE_HOST" = yes ] || bad "no host in $(native "$HOST"): make it with ${KIT_CREATE}, or run again with --create"
    CREATE=yes
    note "host: $(native "$HOST") (to make: $SIDE, $KIT)"
else
    if [ ! -f "$HOST/artisan" ] || [ ! -f "$HOST/composer.json" ]; then
        bad "$(native "$HOST") is not a Laravel host (no artisan or composer.json) and not empty: give an empty or new folder (the host is made there), or a fresh host"
    fi
    [ -f "$HOST/$KIT_FILE" ] || bad "$(native "$HOST") is not the $SIDE's starter (no $KIT_FILE): make it with ${KIT_CREATE}"
    if [ -n "$KIT_REFUSED" ] && grep -Eq "$KIT_REFUSED" "$HOST/composer.json"; then
        bad "$(native "$HOST") is the React kit with its own login (laravel/react-starter-kit, Fortify): the estate's front ends sign in through the backend. Make the host with ${KIT_CREATE}"
    fi
    note "host: $(native "$HOST") ($SIDE)"
fi

# Read before PHP is known: grep is enough for "requires rointa/*" and a path repository's address. The installer's
# own package (php artisan rointa:install) is not the estate's.
ESTATE_REQUIRED=""
[ "$CREATE" = yes ] || ESTATE_REQUIRED=$({ grep -o '"rointa/[a-z0-9-]*"[[:space:]]*:' "$HOST/composer.json" || true; } | grep -v '"rointa/installer"' | head -3 | tr -d '":' | tr -s ' \n' ' ' || true)
if [ -n "$ESTATE_REQUIRED" ]; then
    if [ "$UPGRADE" = yes ]; then
        note "upgrade: the host requires ${ESTATE_REQUIRED% }: installed over, at the release chosen"
    else
        ask_yes_no RERUN "The host already requires ${ESTATE_REQUIRED% }: install over it again" no
        [ "$RERUN" = yes ] || bad "the host already requires rointa/* and is left as it is (--upgrade for a new release, --rerun to install over it; a Laravel upgrade: a fresh host and --from=<this one>)"
    fi
else
    [ "$UPGRADE" != yes ] || bad "--upgrade: the host requires no rointa/* package yet (install it first)"
    RERUN=no
fi
[ "$UPGRADE" != yes ] || [ -z "$FROM_DIR" ] || bad "--upgrade installs over this host; --from is for a fresh host after a Laravel upgrade"

DEFAULT_MODE=dev
[ "$OS" != linux ] || [ "$IS_ROOT" != yes ] || DEFAULT_MODE=prod
ask HOST_MODE "Mode: dev (the estate's folders, symlinked) or prod (github.com/$ORG)" "$DEFAULT_MODE" --mode
case "$HOST_MODE" in dev | prod) ;; *) bad "--mode=$HOST_MODE: dev or prod" ;; esac
# The environment (APP_ENV): what the app's script seeds and turns on, and the server script's (production or staging).
if [ "$HOST_MODE" = prod ]; then ENVIRONMENTS="production staging"; else ENVIRONMENTS="local testing"; fi
DEFAULT_ENVIRONMENT=${ENVIRONMENTS%% *}
[ "$UPGRADE" != yes ] || [ -z "$(record_get environment)" ] || DEFAULT_ENVIRONMENT=$(record_get environment)
ask APP_ENVIRONMENT "Environment: ${ENVIRONMENTS// / or }" "$DEFAULT_ENVIRONMENT" --environment
[[ " $ENVIRONMENTS " == *" $APP_ENVIRONMENT "* ]] || bad "--environment=$APP_ENVIRONMENT: ${ENVIRONMENTS// / or } in $HOST_MODE mode"

# The token (prod), asked before anything is read with it, never shown: GITHUB_TOKEN, else asked (hidden; empty takes
# the one this host's auth.json holds, else the old host's, else Composer's global one), then checked with GitHub.
TOKEN_SOURCE=""
# auth.json's GitHub token (empty when none).
auth_token() {
    [ -f "$1" ] || return 0
    # shellcheck disable=SC2016
    php_code "$(native "$1")" <<< '<?php $j = json_decode((string) file_get_contents($argv[1]), true); $t = $j["github-oauth"]["github.com"] ?? null; echo is_string($t) ? $t : "";' 2> /dev/null || true
}
# GitHub's answer to the token: 200 taken, 401 refused; anything else (no network) said, and the run goes on.
github_check() {
    local code
    code=$(printf 'Authorization: token %s\n' "$GITHUB_TOKEN" | curl -sS -o /dev/null -w '%{http_code}' -H @- https://api.github.com/rate_limit 2> /dev/null || true)
    case "$code" in
        200) note "token: accepted by GitHub ($TOKEN_LABEL)" ;;
        401) bad "the GitHub token ($TOKEN_LABEL) is refused by GitHub (bad credentials): one with read access to github.com/$ORG/*" ;;
        *) warn "GitHub did not answer (${code:-no network}): the token ($TOKEN_LABEL) is not checked" ;;
    esac
}
if [ "$HOST_MODE" = prod ]; then
    TOKEN_LABEL=""
    if [ -n "$GITHUB_TOKEN" ]; then
        TOKEN_SOURCE=env
        TOKEN_LABEL="GITHUB_TOKEN"
    else
        OFFERED="" OFFERED_SOURCE="" OFFERED_LABEL=""
        if [ "$CREATE" != yes ]; then OFFERED=$(auth_token "$HOST/auth.json"); OFFERED_SOURCE=host OFFERED_LABEL="the host's auth.json"; fi
        if [ -z "$OFFERED" ] && [ -n "$FROM_DIR" ]; then OFFERED=$(auth_token "$(absolute "$FROM_DIR")/auth.json"); OFFERED_SOURCE=from OFFERED_LABEL="the old host's auth.json"; fi
        if [ -z "$OFFERED" ] && [ ${#COMPOSER_CMD[@]} -gt 0 ]; then
            OFFERED=$("${COMPOSER_CMD[@]}" config --global github-oauth.github.com 2> /dev/null || true)
            OFFERED_SOURCE=global OFFERED_LABEL="Composer's global auth"
        fi
        [ -n "$OFFERED" ] || OFFERED_LABEL=""
        if [ "$TTY" = yes ]; then
            read -r -s -u 3 -p "  ? GitHub token, read access to github.com/$ORG/* (hidden${OFFERED_LABEL:+; empty: the one in $OFFERED_LABEL}): " GITHUB_TOKEN || true
            echo
        fi
        if [ -n "$GITHUB_TOKEN" ]; then
            TOKEN_SOURCE=asked
            TOKEN_LABEL="given"
        elif [ -n "$OFFERED" ]; then
            GITHUB_TOKEN=$OFFERED
            TOKEN_SOURCE=$OFFERED_SOURCE
            TOKEN_LABEL=$OFFERED_LABEL
        fi
    fi
    # A token has no whitespace: a pasted or Windows-written one's CR or newline would break git's Basic header.
    GITHUB_TOKEN=${GITHUB_TOKEN//[[:space:]]/}
    if [ -n "$GITHUB_TOKEN" ]; then
        github_check
    elif [ "$DRY_RUN" = yes ]; then
        warn "no GitHub token: the real run needs one"
    else
        bad "no GitHub token (GITHUB_TOKEN, or the question; none in the host's or Composer's auth): Composer cannot read github.com/$ORG/*"
    fi
fi

if [ -z "$APP_SCRIPT" ]; then
    if [ "$SIDE" = standalone ]; then
        ask APP "The app (its name: <name> for rointa/kx-<name> and rointa/ko-<name>)" "" --app
    else
        ask APP "The app (its name: <name> for rointa/$PREFIX-<name>; or --script=<its install script>)" "" --app
    fi
elif [ "$SIDE" = standalone ]; then
    bad "--script names one side's script: a standalone host takes both sides' (the estate's, or the release's), each with steps=standard"
fi
# The app's package for each part (standalone: the backend's, then the frontend's); PACKAGE: the host's own (the first).
PART_PACKAGES=()
if [ -n "$APP" ]; then
    for part in $PARTS; do
        prefix=$(part_prefix "$part")
        package=$(app_package "$APP" "$prefix") || bad "--app=$APP: $(native "$HOST") is a $SIDE host, whose packages are $PREFIX-<name> (give the app's name alone: ${APP#k[xo]-})"
        [[ "$package" =~ ^$prefix-[a-z0-9]+(-[a-z0-9]+)*$ ]] || bad "--app=$APP: a name of letters, digits and '-'"
        PART_PACKAGES+=("$package")
    done
fi
PACKAGE=${PART_PACKAGES[0]:-}

FROM=""
if [ -n "$FROM_DIR" ]; then
    FROM=$(absolute "$FROM_DIR")
    [ -f "$FROM/artisan" ] && [ -f "$FROM/composer.json" ] || bad "--from=$FROM_DIR: not a Laravel host"
    [ "$FROM" != "$HOST" ] || bad "--from=$FROM_DIR is this host: a Laravel upgrade makes a fresh host and runs this in it"
    note "the old host: $(native "$FROM") (read only)"
    ask_yes_no CARRY_DATA "Carry its storage/app and SQLite database over" yes
fi
DEFAULTS_ENV="$HOST/.env"
[ -z "$FROM" ] || DEFAULTS_ENV="$FROM/.env"

# A path repository `<folder>/*` already in the host's (or the old host's) composer.json: the estate's folder.
estate_from() {
    local url
    [ -f "$1" ] || return 0
    { grep -o '"url"[[:space:]]*:[[:space:]]*"[^"]*/\*"' "$1" || true; } | sed -e 's/.*"\([^"]*\)\/\*"$/\1/' | while IFS= read -r url; do
        url=${url//\\\\//}
        if [ -f "$(to_unix "$url")/air/composer.json" ]; then printf '%s\n' "$url"; break; fi
    done
}
# GitHub, read with the token in a header: given on curl's stdin (never its arguments, a URL or a file), or to git
# through GIT_CONFIG_* variables of that one command (never a config file).
github_get() {
    local url=$1 out=$2
    if [ -n "$GITHUB_TOKEN" ]; then
        printf 'Authorization: token %s\n' "$GITHUB_TOKEN" | curl -fsSL -H @- -H 'Accept: application/vnd.github.raw' -o "$out" "$url"
    else
        curl -fsSL -H 'Accept: application/vnd.github.raw' -o "$out" "$url"
    fi
}
github_tags() {
    local basic=""
    [ -z "$GITHUB_TOKEN" ] || basic=$(printf 'x-access-token:%s' "$GITHUB_TOKEN" | base64 | tr -d '\n')
    if [ -n "$basic" ]; then
        GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader \
            GIT_CONFIG_VALUE_0="Authorization: Basic $basic" git ls-remote --tags --refs "https://github.com/$ORG/$1.git"
    else
        GIT_TERMINAL_PROMPT=0 git ls-remote --tags --refs "https://github.com/$ORG/$1.git"
    fi
}
# The newest vX.Y.Z among tag lines (git ls-remote's "<sha> refs/tags/<tag>", or git tag's names), as X.Y.Z.
newest_version() { tr -d '\r' | sed -nE 's#^(.*refs/tags/)?v?([0-9]+\.[0-9]+\.[0-9]+)$#\2#p' | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1; }
# The release offered: ^ the newest tag of RELEASE_REPO (the app's package, else RELEASE_REPO_FALLBACK), read from its
# GitHub repository (prod) or its folder in the estate (dev); empty when none is read.
RELEASE_REPO=${PACKAGE:-$RELEASE_REPO_FALLBACK}
RELEASE=""
newest_release() {
    local version=""
    if [ "$HOST_MODE" = dev ]; then
        version=$(git -C "$ESTATE_DIR/$RELEASE_REPO" tag --list 2> /dev/null | newest_version || true)
    elif command -v git > /dev/null 2>&1; then
        version=$(github_tags "$RELEASE_REPO" 2> /dev/null | newest_version || true)
    fi
    [ -z "$version" ] || printf '^%s' "$version"
}

if [ "$HOST_MODE" = dev ]; then
    # The estate holding this installer (Repos/installer/install.sh), else a path repository the host already has.
    DEFAULT_ESTATE=$(estate_of_self)
    [ -n "$DEFAULT_ESTATE" ] || DEFAULT_ESTATE=$(estate_from "$HOST/composer.json")
    [ -n "$DEFAULT_ESTATE" ] || [ -z "$FROM" ] || DEFAULT_ESTATE=$(estate_from "$FROM/composer.json")
    [ -z "$DEFAULT_ESTATE" ] || DEFAULT_ESTATE=$(native "$DEFAULT_ESTATE")
    ask ESTATE_DIR "The estate's folder (Repos: one folder per package)" "$DEFAULT_ESTATE" --estate
    ESTATE_DIR=$(absolute "$ESTATE_DIR")
    [ -f "$ESTATE_DIR/air/composer.json" ] || bad "$(native "$ESTATE_DIR") holds no air/: not the estate's folder"
    # A copy of this script (one put in the host earlier) runs what it held then: the estate's own is the current one.
    if [ -f "$ESTATE_DIR/installer/install.sh" ] && ! cmp -s "$SELF" "$ESTATE_DIR/installer/install.sh"; then
        bad "this copy ($(native "$SELF")) differs from the estate's installer: run bash $(native "$ESTATE_DIR")/installer/install.sh instead"
    fi
    # What installs is each folder's branch (dev-main, aliased 0.1.x-dev): the constraint only has to admit it.
    [ -e "$ESTATE_DIR/$RELEASE_REPO/.git" ] || RELEASE_REPO=$RELEASE_REPO_FALLBACK
    [ -n "$ROINTA_CONSTRAINT" ] || RELEASE=$(newest_release)
    [ -n "$ROINTA_CONSTRAINT" ] || [ -n "$RELEASE" ] || warn "no vX.Y.Z tag in $(native "$ESTATE_DIR")/$RELEASE_REPO: the release is asked without a default"
    ask ROINTA_CONSTRAINT "The estate's release (a constraint, or a release's tag${RELEASE:+; the newest in the estate: $RELEASE})" "$RELEASE" --constraint
    note "installed from: each package's branch (dev-main, aliased 0.1.x-dev)"
else
    # ^ the newest release, else (an upgrade) the one recorded: a pinned release (a tag, an exact version) stays
    # offered, a range moves up to the newest. A dry run that cannot read the tags goes on with '*'.
    if [ -z "$ROINTA_CONSTRAINT" ]; then
        RELEASE=$(newest_release)
        DEFAULT_CONSTRAINT=$RELEASE
        if [ "$UPGRADE" = yes ]; then
            RECORDED=$(record_get constraint)
            [ -z "$RECORDED" ] || note "installed at: $RECORDED"
            if [ -n "$RECORDED" ] && { [ -z "$RELEASE" ] || ! [[ "$RECORDED" =~ ^[\^~] ]]; }; then DEFAULT_CONSTRAINT=$RECORDED; fi
        fi
        if [ -z "$RELEASE" ]; then
            warn "the newest release of github.com/$ORG/$RELEASE_REPO was not read (the token's access, git, or the network)"
            [ -n "$DEFAULT_CONSTRAINT" ] || [ "$DRY_RUN" != yes ] || DEFAULT_CONSTRAINT='*'
        fi
    fi
    ask ROINTA_CONSTRAINT "The estate's release (a constraint, or a release's tag${RELEASE:+; the newest: $RELEASE})" "${DEFAULT_CONSTRAINT:-}" --constraint
fi

HANDOFF=no
if [ "$HOST_MODE" = prod ] && [ "$OS" = linux ] && grep -q '^ID=ubuntu' /etc/os-release 2> /dev/null; then
    if [ -z "$SERVER_SCRIPT" ] || [ "$UPGRADE" = yes ]; then
        [ "$PROVISION" != yes ] || bad "--provision: $([ -z "$SERVER_SCRIPT" ] && echo "the server scripts provision a backend or a frontend, not a standalone host" || echo "an upgrade installs over a provisioned host (its server's rointa-deploy is the other way)")"
    elif [ "$IS_ROOT" = yes ]; then
        ask_yes_no PROVISION "Then provision this server with the estate's $SIDE server script (nginx, Redis, certificate, service...)" yes
        HANDOFF=$PROVISION
    elif [ "$PROVISION" = yes ]; then
        bad "--provision: run as root (the server script provisions the whole server)"
    fi
fi
[ "$HANDOFF" != yes ] || [ -z "$STOP_AFTER" ] || HANDOFF=no

# ---------------------------------------------------------------------------------------------------------------------
step "The app's script"
# ---------------------------------------------------------------------------------------------------------------------
# The release's tag for a constraint: a tag named as given, else the highest tag the constraint takes (^ ~ * x >= <
# and their combinations: a space or a comma for and, || for or); a branch constraint (dev-main, 0.1.x-dev) its branch.
pick_ref() {
    local constraint=$1 tags=$2
    cat > "$WORK/pick-ref.php" <<'PHP'
<?php
$constraint = trim($argv[1]);
$tags = [];
foreach (preg_split('/\R/', stream_get_contents(STDIN)) as $line) {
    if (preg_match('#refs/tags/(\S+)$#', $line, $m)) $tags[] = $m[1];
}
if (str_starts_with($constraint, 'dev-')) { echo substr($constraint, 4); exit; }
if (str_ends_with($constraint, '-dev')) { echo 'main'; exit; }
foreach ($tags as $tag) if ($tag === $constraint || ltrim($tag, 'vV') === ltrim($constraint, 'vV')) { echo $tag; exit; }
$parse = fn (string $v): ?array => preg_match('/^v?(\d+)(?:\.(\d+|[x*]))?(?:\.(\d+|[x*]))?$/i', trim($v), $m)
    ? [(int) $m[1], isset($m[2]) && is_numeric($m[2]) ? (int) $m[2] : null, isset($m[3]) && is_numeric($m[3]) ? (int) $m[3] : null] : null;
$cmp = fn (array $a, array $b): int => [$a[0], $a[1] ?? 0, $a[2] ?? 0] <=> [$b[0], $b[1] ?? 0, $b[2] ?? 0];
$range = function (string $c) use ($parse): ?array {      // [lower, lower inclusive, upper (exclusive)] or a comparison
    if (preg_match('/^(\^|~)(.+)$/', $c, $m)) {
        if (! $v = $parse($m[2])) return null;
        $low = [$v[0], $v[1] ?? 0, $v[2] ?? 0];
        if ($m[1] === '^') $up = $v[0] > 0 || $v[1] === null ? [$v[0] + 1, 0, 0] : ($v[1] > 0 || $v[2] === null ? [0, $v[1] + 1, 0] : [0, 0, $v[2] + 1]);
        else $up = $v[1] === null || $v[2] === null ? [$v[0] + 1, 0, 0] : [$v[0], $v[1] + 1, 0];
        return [['>=', $low], ['<', $up]];
    }
    if (preg_match('/^(>=|<=|>|<|==|=|!=)?(.+)$/', $c, $m)) {
        if (! $v = $parse($m[2])) return null;
        $op = $m[1] ?: '=';
        if ($v[1] === null || $v[2] === null) {                 // 1.2.* / 1.* / 1.2 as a wildcard when bare
            if ($op === '=' || $op === '==') return [['>=', [$v[0], $v[1] ?? 0, 0]], ['<', $v[1] === null ? [$v[0] + 1, 0, 0] : [$v[0], $v[1] + 1, 0]]];
        }
        return [[$op, [$v[0], $v[1] ?? 0, $v[2] ?? 0]]];
    }
    return null;
};
$best = null;
foreach ($tags as $tag) {
    if (! $v = $parse($tag)) continue;
    if ($v[1] === null || $v[2] === null) continue;
    foreach (preg_split('/\s*\|\|\s*/', $constraint) as $alternative) {
        $ok = true;
        foreach (preg_split('/[\s,]+/', trim($alternative)) as $part) {
            if ($part === '' || $part === '*') continue;
            if (! $checks = $range($part)) { $ok = false; break; }
            foreach ($checks as [$op, $bound]) {
                $c = $cmp($v, $bound);
                $ok = $ok && match ($op) { '>=' => $c >= 0, '>' => $c > 0, '<=' => $c <= 0, '<' => $c < 0, '!=' => $c !== 0, default => $c === 0 };
            }
        }
        if ($ok) { if ($best === null || $cmp($v, $best[0]) > 0) $best = [$v, $tag]; break; }
    }
}
echo $best[1] ?? '';
PHP
    "$PHP" -d display_errors=stderr -d error_reporting=E_ALL "$(native "$WORK/pick-ref.php")" "$constraint" <<< "$tags"
}

# The standard steps, for an app whose script says steps=standard: written to the run's folder and run through the
# contract like an app's own script (shellcheck them as separate files: they are plain bash).
standard_backend() {
    cat <<'STANDARD_BACKEND'
#!/usr/bin/env bash
# The standard backend's steps (rointa/installer's install.sh, for an app whose script says steps=standard), run
# through the contract like an app's own script: configure, then install. The app comes from the environment:
# ROINTA_PACKAGE (kx-<app>), ROINTA_APP_TITLE, ROINTA_APP_ENV (its .env prefix: <PREFIX>_NAME, <PREFIX>_LOCALES).
set -Eeuo pipefail

CONTRACT=1
SIDE=backend
APP=${ROINTA_PACKAGE:-}
TITLE=${ROINTA_APP_TITLE:-$APP}
ENV_PREFIX=${ROINTA_APP_ENV:-}
SHORT=${APP#kx-}
# A standalone host (ROINTA_STANDALONE=yes): this side's part of one host holding both; FRONTEND_URL is APP_URL.
STANDALONE=${ROINTA_STANDALONE:-no}
# The install's phases (a standalone host runs them across both sides' scripts: both requires, the one update, then
# each side's installers), all three by default.
phase() { [[ " ${ROINTA_PHASES:-require update installers} " == *" $1 "* ]]; }

COMMAND=${1:-}
[ $# -eq 0 ] || shift
case "$COMMAND" in
    help | --help | -h) echo "The standard backend's options: bash install.sh --help"; exit 0 ;;
    configure | install) ;;
    *) echo "The standard backend's steps, run by rointa/installer's install.sh only" >&2; exit 2 ;;
esac
if [ "${ROINTA_CONTRACT:-}" != "$CONTRACT" ] || [ "${ROINTA_SIDE:-}" != "$SIDE" ] || [ -z "$APP" ] || [ -z "$ENV_PREFIX" ]; then
    echo "ERROR: the standard backend's steps need install.sh's contract $CONTRACT ($SIDE), ROINTA_PACKAGE and ROINTA_APP_ENV" >&2
    exit 3
fi

# ---------------------------------------------------------------------------------------------------------------------
# Helpers (install.sh logs, times and rolls back around them)
# ---------------------------------------------------------------------------------------------------------------------
note() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33m    ! %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m    ERROR (%s): %s\033[0m\n' "$APP" "$*"; exit 1; }
bad() { printf '\033[1;31m    ERROR (%s): %s\033[0m\n' "$APP" "$*"; exit 2; }
report() { printf '%s\n' "$*" >> "$ROINTA_REPORT"; }
STEP=""
STEP_START=$SECONDS
step_done() { [ -z "$STEP" ] || report "time $((SECONDS - STEP_START)) $STEP"; STEP=""; }
step() { step_done; STEP=$*; STEP_START=$SECONDS; printf '\n\033[1;36m  -> %s\033[0m\n' "$*"; }
trap step_done EXIT
trap 'die "line $LINENO: $BASH_COMMAND"' ERR
# A command, said (`php` for ROINTA_PHP) and run from the host's folder; --dry-run: said only.
run() {
    local shown=("$@")
    [ "${shown[0]}" != "$ROINTA_PHP" ] || shown[0]=php
    printf '    \033[0;90m$ %s\033[0m\n' "${shown[*]}"
    [ "$ROINTA_DRY_RUN" = yes ] && return 0
    (trap - ERR; cd "$ROINTA_HOST" && "$@") || die "failed: ${shown[*]}"
}
composer() {
    printf '    \033[0;90m$ composer %s\033[0m\n' "$*"
    [ "$ROINTA_DRY_RUN" = yes ] && return 0
    (trap - ERR; cd "$ROINTA_HOST" && bash "$ROINTA_COMPOSER" "$@") || die "failed: composer $*"
}
TTY=no
if [ "$ROINTA_TTY" = yes ] && { exec 3< /dev/tty; } 2> /dev/null; then TTY=yes; fi
ask() {
    local var=$1 question=$2 default=${3:-} flag=${4:-} answer=""
    if [ -n "${!var:-}" ]; then note "$question: ${!var}"; return 0; fi
    if [ "$TTY" = yes ]; then read -r -u 3 -p "  ? ${question}${default:+ [$default]}: " answer || true; fi
    answer=${answer:-$default}
    [ -n "$answer" ] || bad "$question: no answer${flag:+ (pass $flag)}"
    printf -v "$var" '%s' "$answer"
    [ "$TTY" = yes ] || note "$question: $answer"
}
ask_yes_no() {
    local var=$1 question=$2 default=$3 answer=""
    case "${!var:-}" in yes | no) note "$question: ${!var}"; return 0 ;; "") ;; *) bad "$var=${!var}: yes or no" ;; esac
    if [ "$TTY" = yes ]; then read -r -u 3 -p "  ? ${question} [$([ "$default" = yes ] && echo Y/n || echo y/N)]: " answer || true; fi
    case "${answer:-$default}" in [Yy]*) printf -v "$var" yes ;; *) printf -v "$var" no ;; esac
    [ "$TTY" = yes ] || note "$question: ${!var}"
}
# .env: one value, as written (quotes taken off). A missing file reads as empty.
env_get() {
    [ -f "$1" ] || return 0
    sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*//p" "$1" | tail -1 | tr -d '\r' | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}
# A key given with the installer's --env (or APP_ENV_EXTRA).
env_extra() { printf '%s\n' "${ROINTA_ENV_EXTRA:-}" | tr ';' '\n' | sed -n "s/^[[:space:]]*$1=//p" | tail -1; }
url_host() { local url=${1#*://}; url=${url%%/*}; printf '%s' "${url%%:*}"; }
valid_url() { [[ "$1" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?(/[^[:space:]]*)?$ ]]; }
# The frontend's folder: this host's name with back made front (back-asfram: front-asfram; backnexus: frontnexus).
partner_name() { case "$ROINTA_NAME" in *back*) printf '%s' "${ROINTA_NAME/back/front}" ;; *) printf 'front-%s' "$SHORT" ;; esac; }
# kx-<app>:install's options, from the answers.
installer_args() {
    local more=()
    INSTALL_ARGS=(--frontend-url="$FRONTEND_URL" --no-interaction)
    [ "$TESTING_MODE" != yes ] || INSTALL_ARGS+=(--testing)
    [ "$DEMO" != yes ] || INSTALL_ARGS+=(--demo)
    [ -z "$INSTALL_WITHOUT" ] || INSTALL_ARGS+=(--without="$INSTALL_WITHOUT")
    [ "$SKIP_ESTATE" != yes ] || INSTALL_ARGS+=(--skip-estate)
    if [ -n "$INSTALLER_ARGS" ]; then read -r -a more <<< "$INSTALLER_ARGS"; INSTALL_ARGS+=("${more[@]}"); fi
}

# ---------------------------------------------------------------------------------------------------------------------
# configure: the answers, checked, kept in ROINTA_STATE; install.sh's lines in ROINTA_REPORT
# ---------------------------------------------------------------------------------------------------------------------
if [ "$COMMAND" = configure ]; then
    APP_URL="" FRONTEND_URL="" TESTING_MODE="" DEMO="" NAME_GIVEN="" LOCALES_GIVEN="" INSTALL_WITHOUT="" INSTALLER_ARGS="" SKIP_ESTATE=no
    VALUE_OPTIONS=" --url --frontend-url --name --locales --without --installer-args "
    while [ $# -gt 0 ]; do
        arg=$1
        shift
        case "$arg" in --*=*) option=${arg%%=*} value=${arg#*=} ;; *) option=$arg value="" ;; esac
        if [[ "$arg" != *=* && "$VALUE_OPTIONS" == *" $option "* ]]; then
            [ $# -gt 0 ] || bad "$option needs a value (install.sh --help)"
            value=$1
            shift
        fi
        case "$option" in
            --url) APP_URL=$value ;;
            --frontend-url) FRONTEND_URL=$value ;;
            --name) NAME_GIVEN=$value ;;
            --locales) LOCALES_GIVEN=$value ;;
            --without) INSTALL_WITHOUT=$value ;;
            --installer-args) INSTALLER_ARGS=$value ;;
            --testing) TESTING_MODE=yes ;;
            --no-testing) TESTING_MODE=no ;;
            --demo) DEMO=yes ;;
            --no-demo) DEMO=no ;;
            --skip-estate) SKIP_ESTATE=yes ;;
            # A standalone host: the frontend's options are its script's.
            --backend | --backend-env | --realtime-key | --octane | --herd | --no-herd | --build | --no-build)
                [ "$STANDALONE" = yes ] || bad "unknown option $arg (install.sh --help: the standard backend's options)" ;;
            *) bad "unknown option $arg (install.sh --help: the standard backend's options)" ;;
        esac
    done

    DEFAULT_URL=$(env_get "$ROINTA_DEFAULTS_ENV" APP_URL)
    [[ "$DEFAULT_URL" != *localhost* && "$DEFAULT_URL" != *127.0.0.1* ]] || DEFAULT_URL=""
    [ -n "$DEFAULT_URL" ] || [ "$ROINTA_MODE" != dev ] || DEFAULT_URL="http://$(printf '%s' "$ROINTA_NAME" | tr '[:upper:]' '[:lower:]').test"
    if [ "$STANDALONE" = yes ]; then
        # One host: the site and its API at one address.
        [ -z "$FRONTEND_URL" ] || bad "--frontend-url: a standalone host is its own frontend (--url only)"
        ask APP_URL "This host's address (APP_URL: the site, and its API at /api/v1)" "$DEFAULT_URL" --url
        FRONTEND_URL=${APP_URL%/}
    else
        ask APP_URL "This API's address (APP_URL)" "$DEFAULT_URL" --url
        DEFAULT_FRONTEND=$(env_get "$ROINTA_DEFAULTS_ENV" FRONTEND_URL)
        [[ "$DEFAULT_FRONTEND" != *localhost* && "$DEFAULT_FRONTEND" != *127.0.0.1* ]] || DEFAULT_FRONTEND=""
        [ -n "$DEFAULT_FRONTEND" ] || [ "$ROINTA_MODE" != dev ] || DEFAULT_FRONTEND="http://$(partner_name | tr '[:upper:]' '[:lower:]').test"
        ask FRONTEND_URL "The frontend's address (FRONTEND_URL)" "$DEFAULT_FRONTEND" --frontend-url
    fi
    APP_URL=${APP_URL%/}
    FRONTEND_URL=${FRONTEND_URL%/}
    valid_url "$APP_URL" || bad "APP_URL=$APP_URL: an http(s) address"
    valid_url "$FRONTEND_URL" || bad "FRONTEND_URL=$FRONTEND_URL: an http(s) address"
    # The environment (install.sh --environment): production seeds the app's rows only and fakes nothing; staging, local
    # and testing offer the demo rows and testing mode.
    ENVIRONMENT=${ROINTA_ENVIRONMENT:-}
    [ -n "$ENVIRONMENT" ] || { [ "$ROINTA_MODE" = dev ] && ENVIRONMENT=local || ENVIRONMENT=production; }
    if [ "$ENVIRONMENT" = production ]; then
        [ "$TESTING_MODE" != yes ] || bad "--testing is refused in production (--environment=staging)"
        [ "$DEMO" != yes ] || bad "--demo is refused in production: the demo admin's password is known (--environment=staging)"
        TESTING_MODE=no
        DEMO=no
    else
        # Installed over (--rerun, --upgrade): the host's own choice is the default; a staging server fakes nothing unless asked.
        DEFAULT_TESTING=yes
        [ "$ENVIRONMENT" != staging ] || DEFAULT_TESTING=no
        case "$(env_get "$ROINTA_DEFAULTS_ENV" X_TESTING_MODE)" in false | 0) DEFAULT_TESTING=no ;; true | 1) DEFAULT_TESTING=yes ;; esac
        ask_yes_no TESTING_MODE "Testing mode (providers without live keys faked; the doctor warns instead of failing)" "$DEFAULT_TESTING"
        ask_yes_no DEMO "Seed the demo rows too (sample content; the demo admin's password is known)" yes
    fi

    installer_args
    for key in APP_URL FRONTEND_URL TESTING_MODE DEMO INSTALL_WITHOUT INSTALLER_ARGS SKIP_ESTATE; do
        printf '%s=%q\n' "$key" "${!key}" >> "$ROINTA_STATE"
    done

    report "require rointa/$APP:$ROINTA_CONSTRAINT"
    report "env APP_ENV=$ENVIRONMENT"
    report "env APP_URL=$APP_URL"
    report "env FRONTEND_URL=$FRONTEND_URL"
    [ -z "$NAME_GIVEN" ] || report "extra ${ENV_PREFIX}_NAME=$NAME_GIVEN"
    [ -z "$LOCALES_GIVEN" ] || report "extra ${ENV_PREFIX}_LOCALES=$LOCALES_GIVEN"
    TITLE_GIVEN=${NAME_GIVEN:-$(env_extra "${ENV_PREFIX}_NAME")}
    report "handoff API_DOMAIN=$(url_host "$APP_URL")"
    report "handoff FRONT_DOMAIN=$(url_host "$FRONTEND_URL")"
    report "handoff APP_NAME=${TITLE_GIVEN:-$TITLE}"
    report "handoff APP_ENVIRONMENT=$ENVIRONMENT"
    report "handoff SEED_DEMO=$DEMO"
    report "handoff TESTING_MODE=$TESTING_MODE"
    report "show ${ENV_PREFIX}_"
    report "plan APP_ENV:   $ENVIRONMENT (demo rows: $DEMO, testing mode: $TESTING_MODE)"
    report "plan APP_URL:   $APP_URL"
    [ "$STANDALONE" = yes ] || report "plan FRONTEND:  $FRONTEND_URL"
    [ "$ROINTA_HANDOFF" = yes ] || report "plan installer: php artisan $APP:install ${INSTALL_ARGS[*]}"
    report "next php artisan $APP:doctor   (the app's own checks)"
    if [ "$STANDALONE" = yes ]; then :
    elif [ "$ROINTA_MODE" = dev ]; then
        [ -n "${ROINTA_HERD:-}" ] || report "next no Herd: a proxy to Octane's port (OCTANE_PORT), or the API at http://127.0.0.1:<OCTANE_PORT>/api/v1"
        report "next then the frontend: ${ROINTA_INSTALLER_SHOWN:-bash install.sh} $SHORT <its folder>/$(partner_name)"
    else
        report "next then the frontend, on its server: bash install.sh $SHORT --mode=prod --url=$FRONTEND_URL --backend=$APP_URL/api/v1"
    fi
    exit 0
fi

# ---------------------------------------------------------------------------------------------------------------------
# install: the require, the one resolution, the installer
# ---------------------------------------------------------------------------------------------------------------------
[ -s "$ROINTA_STATE" ] || die "no answers in ROINTA_STATE: the installer runs configure first"
# shellcheck disable=SC1090
. "$ROINTA_STATE"

if phase require; then
    step "composer.json: rointa/$APP"
    composer require --no-update "rointa/$APP:$ROINTA_CONSTRAINT"
    if [ "$ROINTA_STOP_AFTER" = composer ]; then report "stopped composer"; exit 0; fi
fi

if phase update; then
    step "composer update: the one resolution"
    # shellcheck disable=SC2086
    composer update $ROINTA_UPDATE_ARGS
    # The update runs without the host's scripts (ROINTA_UPDATE_ARGS): the dump runs package:discover.
    # shellcheck disable=SC2086
    composer dump-autoload ${ROINTA_DUMP_ARGS:-}
    if [ "$ROINTA_STOP_AFTER" = update ]; then report "stopped update"; exit 0; fi
fi
# The hand-off: the server script runs the installer.
[ "$ROINTA_HANDOFF" != yes ] || exit 0

if phase installers; then
    step "The app: php artisan $APP:install"
    installer_args
    run "$ROINTA_PHP" artisan "$APP:install" "${INSTALL_ARGS[@]}"
fi
STANDARD_BACKEND
}
standard_frontend() {
    cat <<'STANDARD_FRONTEND'
#!/usr/bin/env bash
# The standard frontend's steps (rointa/installer's install.sh, for an app whose script says steps=standard), run
# through the contract like an app's own script: configure, then install (the frontend server script's order:
# o-bases:install, ko-<app>:install --skip-estate, o-bases:env, migrate, npm run build). The app comes from the
# environment: ROINTA_PACKAGE (ko-<app>), ROINTA_APP_TITLE, ROINTA_APP_ENV (its .env prefix).
set -Eeuo pipefail

CONTRACT=1
SIDE=frontend
APP=${ROINTA_PACKAGE:-}
TITLE=${ROINTA_APP_TITLE:-$APP}
ENV_PREFIX=${ROINTA_APP_ENV:-}
SHORT=${APP#ko-}
# A standalone host (ROINTA_STANDALONE=yes): this side's part of one host holding both; the backend is the host itself.
STANDALONE=${ROINTA_STANDALONE:-no}
# The install's phases (a standalone host runs them across both sides' scripts: both requires, the one update, then
# each side's installers), all three by default.
phase() { [[ " ${ROINTA_PHASES:-require update installers} " == *" $1 "* ]]; }
# Octane's versions, as o-bases and x-bases require them (HostSetup / HostInstaller RELEASES).
OCTANE_PACKAGES="laravel/octane:^2.22"
ROADRUNNER_PACKAGES="spiral/roadrunner-http:^4.1 spiral/roadrunner-cli:^2.7"

COMMAND=${1:-}
[ $# -eq 0 ] || shift
case "$COMMAND" in
    help | --help | -h) echo "The standard frontend's options: bash install.sh --help"; exit 0 ;;
    configure | install) ;;
    *) echo "The standard frontend's steps, run by rointa/installer's install.sh only" >&2; exit 2 ;;
esac
if [ "${ROINTA_CONTRACT:-}" != "$CONTRACT" ] || [ "${ROINTA_SIDE:-}" != "$SIDE" ] || [ -z "$APP" ] || [ -z "$ENV_PREFIX" ]; then
    echo "ERROR: the standard frontend's steps need install.sh's contract $CONTRACT ($SIDE), ROINTA_PACKAGE and ROINTA_APP_ENV" >&2
    exit 3
fi

# ---------------------------------------------------------------------------------------------------------------------
# Helpers (install.sh logs, times and rolls back around them)
# ---------------------------------------------------------------------------------------------------------------------
note() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33m    ! %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m    ERROR (%s): %s\033[0m\n' "$APP" "$*"; exit 1; }
bad() { printf '\033[1;31m    ERROR (%s): %s\033[0m\n' "$APP" "$*"; exit 2; }
report() { printf '%s\n' "$*" >> "$ROINTA_REPORT"; }
STEP=""
STEP_START=$SECONDS
step_done() { [ -z "$STEP" ] || report "time $((SECONDS - STEP_START)) $STEP"; STEP=""; }
step() { step_done; STEP=$*; STEP_START=$SECONDS; printf '\n\033[1;36m  -> %s\033[0m\n' "$*"; }
trap step_done EXIT
trap 'die "line $LINENO: $BASH_COMMAND"' ERR
# A command, said (`php` for ROINTA_PHP) and run from the host's folder; --dry-run: said only.
run() {
    local shown=("$@")
    [ "${shown[0]}" != "$ROINTA_PHP" ] || shown[0]=php
    printf '    \033[0;90m$ %s\033[0m\n' "${shown[*]}"
    [ "$ROINTA_DRY_RUN" = yes ] && return 0
    (trap - ERR; cd "$ROINTA_HOST" && "$@") || die "failed: ${shown[*]}"
}
composer() {
    printf '    \033[0;90m$ composer %s\033[0m\n' "$*"
    [ "$ROINTA_DRY_RUN" = yes ] && return 0
    (trap - ERR; cd "$ROINTA_HOST" && bash "$ROINTA_COMPOSER" "$@") || die "failed: composer $*"
}
TTY=no
if [ "$ROINTA_TTY" = yes ] && { exec 3< /dev/tty; } 2> /dev/null; then TTY=yes; fi
ask() {
    local var=$1 question=$2 default=${3:-} flag=${4:-} answer=""
    if [ -n "${!var:-}" ]; then note "$question: ${!var}"; return 0; fi
    if [ "$TTY" = yes ]; then read -r -u 3 -p "  ? ${question}${default:+ [$default]}: " answer || true; fi
    answer=${answer:-$default}
    [ -n "$answer" ] || bad "$question: no answer${flag:+ (pass $flag)}"
    printf -v "$var" '%s' "$answer"
    [ "$TTY" = yes ] || note "$question: $answer"
}
ask_yes_no() {
    local var=$1 question=$2 default=$3 answer=""
    case "${!var:-}" in yes | no) note "$question: ${!var}"; return 0 ;; "") ;; *) bad "$var=${!var}: yes or no" ;; esac
    if [ "$TTY" = yes ]; then read -r -u 3 -p "  ? ${question} [$([ "$default" = yes ] && echo Y/n || echo y/N)]: " answer || true; fi
    case "${answer:-$default}" in [Yy]*) printf -v "$var" yes ;; *) printf -v "$var" no ;; esac
    [ "$TTY" = yes ] || note "$question: ${!var}"
}
# .env: one value, as written (quotes taken off). A missing file reads as empty.
env_get() {
    [ -f "$1" ] || return 0
    sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*//p" "$1" | tail -1 | tr -d '\r' | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}
# A key given with the installer's --env (or APP_ENV_EXTRA).
env_extra() { printf '%s\n' "${ROINTA_ENV_EXTRA:-}" | tr ';' '\n' | sed -n "s/^[[:space:]]*$1=//p" | tail -1; }
url_host() { local url=${1#*://}; url=${url%%/*}; printf '%s' "${url%%:*}"; }
url_authority() { local url=${1#*://}; printf '%s' "${url%%/*}"; }
url_scheme() { printf '%s' "${1%%://*}"; }
valid_url() { [[ "$1" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?(/[^[:space:]]*)?$ ]]; }
to_unix() { if [ "$ROINTA_OS" = windows ] && [ -n "$1" ]; then cygpath -u "$1"; else printf '%s' "$1"; fi; }
native() { if [ "$ROINTA_OS" = windows ]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
# The backend's folder: this host's name with front made back (front-asfram: back-asfram; frontnexus: backnexus).
partner_name() { case "$ROINTA_NAME" in *front*) printf '%s' "${ROINTA_NAME/front/back}" ;; *) printf 'back-%s' "$SHORT" ;; esac; }
# Herd's parked folders (dev), one per line.
# shellcheck disable=SC2016
herd_paths() {
    [ -n "${ROINTA_HERD:-}" ] && [ -f "$ROINTA_HERD/config.json" ] && [ -f "$ROINTA_PHP" ] || return 0
    "$ROINTA_PHP" -r '$c = json_decode((string) file_get_contents($argv[1]), true);
        foreach ((array) ($c["paths"] ?? []) as $p) if (is_string($p)) echo $p, "\n";' "$(native "$ROINTA_HERD/config.json")" 2> /dev/null || true
}
# The backend host's .env (dev): beside this host, in one of Herd's parked folders, or linked in Herd.
find_backend_env() {
    local name folder candidates=()
    name=$(partner_name)
    candidates+=("$(dirname "$ROINTA_HOST")/$name")
    while IFS= read -r folder; do [ -z "$folder" ] || candidates+=("$(to_unix "$folder")/$name"); done < <(herd_paths)
    [ -z "${ROINTA_HERD:-}" ] || candidates+=("$ROINTA_HERD/Sites/$name")
    for folder in "${candidates[@]}"; do
        if [ -f "$folder/.env" ] && [ -f "$folder/artisan" ]; then printf '%s' "$folder/.env"; return 0; fi
    done
}
# The requires, o-bases:install's options and ko-<app>:install's, from the answers.
answers_to_args() {
    local more=() left
    # shellcheck disable=SC2206
    REQUIRES=("rointa/$APP:$ROINTA_CONSTRAINT" $OCTANE_PACKAGES)
    # shellcheck disable=SC2206
    [ "$OCTANE_SERVER" != roadrunner ] || REQUIRES+=($ROADRUNNER_PACKAGES)
    OBASES_ARGS=(--backend="$BACKEND_URL" --octane="$OCTANE_SERVER" --no-interaction)
    # A standalone host's backend .env is its own, written by the backend's installer before this side's runs.
    [ "$STANDALONE" != yes ] || OBASES_ARGS+=(--backend-env="$(native "$ROINTA_HOST/.env")")
    [ -z "$BACKEND_ENV" ] || OBASES_ARGS+=(--backend-env="$BACKEND_ENV")
    [ -z "$REVERB_APP_KEY" ] || [ -n "$BACKEND_ENV" ] || OBASES_ARGS+=(--realtime-key="$REVERB_APP_KEY")
    [ "$HERD" != yes ] || OBASES_ARGS+=(--herd-octane --herd-proxy)
    [ "$TESTING_MODE" != yes ] || OBASES_ARGS+=(--testing)
    for left in ${INSTALL_WITHOUT//,/ }; do OBASES_ARGS+=(--without="$left"); done
    if [ -n "$INSTALLER_ARGS" ]; then read -r -a more <<< "$INSTALLER_ARGS"; OBASES_ARGS+=("${more[@]}"); fi
    APP_ARGS=(--skip-estate --backend="$BACKEND_URL" --url="$APP_URL" --no-interaction)
}

# ---------------------------------------------------------------------------------------------------------------------
# configure: the answers, checked, kept in ROINTA_STATE; install.sh's lines in ROINTA_REPORT
# ---------------------------------------------------------------------------------------------------------------------
if [ "$COMMAND" = configure ]; then
    APP_URL="" BACKEND_URL="" BACKEND_ENV="" REVERB_APP_KEY="" OCTANE_SERVER="" HERD="" TESTING_MODE="" BUILD=""
    NAME_GIVEN="" LOCALES_GIVEN="" INSTALL_WITHOUT="" INSTALLER_ARGS="" SKIP_ESTATE=no
    VALUE_OPTIONS=" --url --backend --backend-env --realtime-key --octane --name --locales --without --installer-args "
    while [ $# -gt 0 ]; do
        arg=$1
        shift
        case "$arg" in --*=*) option=${arg%%=*} value=${arg#*=} ;; *) option=$arg value="" ;; esac
        if [[ "$arg" != *=* && "$VALUE_OPTIONS" == *" $option "* ]]; then
            [ $# -gt 0 ] || bad "$option needs a value (install.sh --help)"
            value=$1
            shift
        fi
        case "$option" in
            --url) APP_URL=$value ;;
            --backend) BACKEND_URL=$value ;;
            --backend-env) BACKEND_ENV=$value ;;
            --realtime-key) REVERB_APP_KEY=$value ;;
            --octane) OCTANE_SERVER=$value ;;
            --name) NAME_GIVEN=$value ;;
            --locales) LOCALES_GIVEN=$value ;;
            --without) INSTALL_WITHOUT=$value ;;
            --installer-args) INSTALLER_ARGS=$value ;;
            --herd) HERD=yes ;;
            --no-herd) HERD=no ;;
            --testing) TESTING_MODE=yes ;;
            --no-testing) TESTING_MODE=no ;;
            --build) BUILD=yes ;;
            --no-build) BUILD=no ;;
            --skip-estate) SKIP_ESTATE=yes ;;
            # A standalone host: the backend's options are its script's.
            --frontend-url | --demo) [ "$STANDALONE" = yes ] || bad "unknown option $arg (install.sh --help: the standard frontend's options)" ;;
            *) bad "unknown option $arg (install.sh --help: the standard frontend's options)" ;;
        esac
    done
    if [ "$STANDALONE" = yes ] && [ -n "$BACKEND_URL$BACKEND_ENV$REVERB_APP_KEY" ]; then
        bad "--backend, --backend-env, --realtime-key: a standalone host is its own backend (its API at APP_URL/api/v1, its own .env)"
    fi

    # The backend host (dev): its .env gives the API's address, the realtime key, testing mode, the name and locales.
    if [ -z "$BACKEND_ENV" ] && [ -z "$REVERB_APP_KEY" ] && [ "$ROINTA_MODE" = dev ] && [ "$STANDALONE" != yes ]; then BACKEND_ENV=$(find_backend_env); fi
    if [ -n "$BACKEND_ENV" ]; then
        BACKEND_ENV=$(to_unix "$BACKEND_ENV")
        case "$BACKEND_ENV" in /*) ;; *) BACKEND_ENV="$ROINTA_HOST/$BACKEND_ENV" ;; esac
        [ -f "$BACKEND_ENV" ] || bad "--backend-env=$BACKEND_ENV: no such file"
        note "the backend: $(native "$(dirname "$BACKEND_ENV")")"
    fi

    DEFAULT_URL=$(env_get "$ROINTA_DEFAULTS_ENV" APP_URL)
    [[ "$DEFAULT_URL" != *localhost* && "$DEFAULT_URL" != *127.0.0.1* ]] || DEFAULT_URL=""
    [ -n "$DEFAULT_URL" ] || [ "$ROINTA_MODE" != dev ] || DEFAULT_URL="http://$(printf '%s' "$ROINTA_NAME" | tr '[:upper:]' '[:lower:]').test"
    ask APP_URL "This frontend's address (APP_URL)" "$DEFAULT_URL" --url
    DEFAULT_BACKEND=$(env_get "$ROINTA_DEFAULTS_ENV" BACKEND_API_URL)
    if [ -z "$DEFAULT_BACKEND" ] && [ -n "$BACKEND_ENV" ]; then
        DEFAULT_BACKEND=$(env_get "$BACKEND_ENV" APP_URL)
        DEFAULT_BACKEND=${DEFAULT_BACKEND:+${DEFAULT_BACKEND%/}/api/v1}
    fi
    [ -n "$DEFAULT_BACKEND" ] || [ "$ROINTA_MODE" != dev ] || DEFAULT_BACKEND="http://$(partner_name | tr '[:upper:]' '[:lower:]').test/api/v1"
    if [ "$STANDALONE" = yes ]; then
        # The frontend calls its own API.
        BACKEND_URL="${APP_URL%/}/api/v1"
        note "the backend: this host ($BACKEND_URL)"
    else
        ask BACKEND_URL "The backend's API (BACKEND_API_URL, ending in /api/v1)" "$DEFAULT_BACKEND" --backend
    fi
    APP_URL=${APP_URL%/}
    BACKEND_URL=${BACKEND_URL%/}
    valid_url "$APP_URL" || bad "APP_URL=$APP_URL: an http(s) address"
    valid_url "$BACKEND_URL" && [[ "$BACKEND_URL" == */api/v1 ]] || bad "--backend=$BACKEND_URL: the backend's http(s) address ending in /api/v1"
    # The environment (install.sh --environment): testing mode on offer everywhere but production.
    ENVIRONMENT=${ROINTA_ENVIRONMENT:-}
    [ -n "$ENVIRONMENT" ] || { [ "$ROINTA_MODE" = dev ] && ENVIRONMENT=local || ENVIRONMENT=production; }
    if [ "$ENVIRONMENT" != production ]; then
        DEFAULT_TESTING=yes
        [ "$ENVIRONMENT" != staging ] || DEFAULT_TESTING=no
        [ -z "$BACKEND_ENV" ] || case "$(env_get "$BACKEND_ENV" X_TESTING_MODE)" in true | 1) DEFAULT_TESTING=yes ;; *) DEFAULT_TESTING=no ;; esac
        # Installed over (--rerun, --upgrade): the host's own choice.
        case "$(env_get "$ROINTA_DEFAULTS_ENV" O_BASES_TESTING_MODE)" in false | 0) DEFAULT_TESTING=no ;; true | 1) DEFAULT_TESTING=yes ;; esac
        ask_yes_no TESTING_MODE "Testing mode (a \"Testing mode\" banner: for a backend installed with --testing)" "$DEFAULT_TESTING"
    else
        [ "$TESTING_MODE" != yes ] || bad "--testing is refused in production (--environment=staging)"
        TESTING_MODE=no
    fi
    ask_yes_no BUILD "Build the assets at the end (npm run build)" yes
    # The name and locales: given, else the backend's (the same order matters to the language menu).
    if [ -n "$BACKEND_ENV" ]; then
        [ -n "$NAME_GIVEN" ] || [ -n "$(env_extra "${ENV_PREFIX}_NAME")" ] || NAME_GIVEN=$(env_get "$BACKEND_ENV" "${ENV_PREFIX}_NAME")
        [ -n "$LOCALES_GIVEN" ] || [ -n "$(env_extra "${ENV_PREFIX}_LOCALES")" ] || LOCALES_GIVEN=$(env_get "$BACKEND_ENV" "${ENV_PREFIX}_LOCALES")
    fi

    if [ "$STANDALONE" = yes ]; then
        note "realtime key: this host's own (its backend's install writes it, before this side's)"
    elif [ -n "$BACKEND_ENV" ]; then
        BACKEND_ENV=$(native "$BACKEND_ENV")
        note "realtime key: from $BACKEND_ENV"
    elif [ -n "$REVERB_APP_KEY" ]; then
        note "realtime key: given"
    else
        note "realtime key: none (an operation's page reads again instead of following live; --backend-env or --realtime-key)"
    fi

    # Herd's nginx to Octane and its websocket proxy: dev, where Herd is.
    if [ "$ROINTA_MODE" = dev ]; then
        if [ -z "$HERD" ]; then if [ -n "${ROINTA_HERD:-}" ]; then HERD=yes; else HERD=no; fi; fi
    else
        HERD=no
    fi
    # Octane's server: o-bases' default (RoadRunner on Windows, Swoole elsewhere), Swoole only where PHP has it.
    if [ -z "$OCTANE_SERVER" ]; then
        if [ "$ROINTA_OS" = windows ]; then OCTANE_SERVER=roadrunner
        elif [ -f "$ROINTA_PHP" ] && "$ROINTA_PHP" -m 2> /dev/null | grep -q -i -x swoole; then OCTANE_SERVER=swoole
        # PHP about to be installed with apt (a dry run): its packages carry Swoole.
        elif [ "$ROINTA_OS" = linux ] && [ ! -f "$ROINTA_PHP" ]; then OCTANE_SERVER=swoole
        else OCTANE_SERVER=roadrunner; fi
    fi
    case "$OCTANE_SERVER" in roadrunner | swoole | frankenphp) ;; *) bad "--octane=$OCTANE_SERVER: roadrunner, swoole or frankenphp" ;; esac

    answers_to_args
    for key in APP_URL BACKEND_URL BACKEND_ENV REVERB_APP_KEY OCTANE_SERVER HERD TESTING_MODE BUILD INSTALL_WITHOUT INSTALLER_ARGS SKIP_ESTATE; do
        printf '%s=%q\n' "$key" "${!key}" >> "$ROINTA_STATE"
    done

    for entry in "${REQUIRES[@]}"; do report "require $entry"; done
    report "env APP_ENV=$ENVIRONMENT"
    report "env APP_URL=$APP_URL"
    report "env BACKEND_API_URL=$BACKEND_URL"
    [ -z "$NAME_GIVEN" ] || report "extra ${ENV_PREFIX}_NAME=$NAME_GIVEN"
    [ -z "$LOCALES_GIVEN" ] || report "extra ${ENV_PREFIX}_LOCALES=$LOCALES_GIVEN"
    TITLE_GIVEN=${NAME_GIVEN:-$(env_extra "${ENV_PREFIX}_NAME")}
    if [ "$ROINTA_HANDOFF" = yes ] && [[ "$BACKEND_URL" != "$(url_scheme "$BACKEND_URL")://$(url_authority "$BACKEND_URL")/api/v1" ]]; then
        warn "the server script reaches the backend at \$API_SCHEME://\$API_DOMAIN/api/v1: $BACKEND_URL is not that shape"
    fi
    report "handoff FRONT_DOMAIN=$(url_host "$APP_URL")"
    report "handoff API_DOMAIN=$(url_authority "$BACKEND_URL")"
    report "handoff API_SCHEME=$(url_scheme "$BACKEND_URL")"
    report "handoff REVERB_APP_KEY=$REVERB_APP_KEY"
    report "handoff APP_NAME=${TITLE_GIVEN:-$TITLE}"
    report "handoff APP_ENVIRONMENT=$ENVIRONMENT"
    report "handoff TESTING_MODE=$TESTING_MODE"
    report "show ${ENV_PREFIX}_"
    [ "$STANDALONE" = yes ] || report "plan APP_URL:   $APP_URL"
    report "plan backend:   $BACKEND_URL$([ "$STANDALONE" = yes ] && echo ' (this host)')"
    report "plan Octane:    $OCTANE_SERVER$([ "$HERD" = yes ] && echo ", Herd's nginx to it and its /_ws proxy")"
    if [ "$ROINTA_HANDOFF" = yes ]; then :
    elif [ "$SKIP_ESTATE" = yes ]; then report "plan installer: php artisan $APP:install ${APP_ARGS[*]}"
    else
        report "plan installers: php artisan o-bases:install ${OBASES_ARGS[*]}"
        report "plan             php artisan $APP:install ${APP_ARGS[*]}; o-bases:env$([ "$STANDALONE" = yes ] || echo '; migrate')$([ "$BUILD" = yes ] && echo '; npm run build')"
    fi
    [ "$STANDALONE" = yes ] || report "next the backend's php artisan x-bases:serve running too (the API, Reverb)"
    [ "$BUILD" = yes ] || report "next npm run build (or o-bases:serve's Vite in development)"
    if [ "$STANDALONE" = yes ]; then
        [ "$ROINTA_MODE" != dev ] || [ "$HERD" = yes ] || report "next no Herd: a proxy to Octane's port (OCTANE_PORT); open $APP_URL"
    elif [ "$ROINTA_MODE" = dev ]; then
        [ "$HERD" = yes ] || report "next no Herd: a proxy to Octane's port (OCTANE_PORT); open $APP_URL"
        [ -n "$BACKEND_ENV$REVERB_APP_KEY" ] || report "next live operations: php artisan o-bases:install --env-only --backend-env=<the backend's .env>"
    else
        report "next on the backend, FRONT_SERVER_IP naming this server's addresses"
    fi
    exit 0
fi

# ---------------------------------------------------------------------------------------------------------------------
# install: the requires, the one resolution, the installers
# ---------------------------------------------------------------------------------------------------------------------
[ -s "$ROINTA_STATE" ] || die "no answers in ROINTA_STATE: the installer runs configure first"
# shellcheck disable=SC1090
. "$ROINTA_STATE"
answers_to_args

if phase require; then
    step "composer.json: rointa/$APP, Octane ($OCTANE_SERVER)"
    composer require --no-update "${REQUIRES[@]}"
    if [ "$ROINTA_STOP_AFTER" = composer ]; then report "stopped composer"; exit 0; fi
fi

if phase update; then
    step "composer update: the one resolution"
    # shellcheck disable=SC2086
    composer update $ROINTA_UPDATE_ARGS
    # The update runs without the host's scripts (ROINTA_UPDATE_ARGS): the dump runs package:discover.
    # shellcheck disable=SC2086
    composer dump-autoload ${ROINTA_DUMP_ARGS:-}
    if [ "$ROINTA_STOP_AFTER" = update ]; then report "stopped update"; exit 0; fi
fi
# The hand-off: the server script runs the installers (npm install, o-bases:install, ko-<app>:install --skip-estate...).
[ "$ROINTA_HANDOFF" != yes ] || exit 0
phase installers || exit 0

if [ "$SKIP_ESTATE" = yes ]; then
    step "The app: php artisan $APP:install --skip-estate"
    run "$ROINTA_PHP" artisan "$APP:install" "${APP_ARGS[@]}"
    exit 0
fi
# o-bases:install wires the kit (and installs the npm tree, once), then the app's part puts its theme into what it
# wrote; ko-<app>:install alone would run o-bases:install without Octane.
step "The estate's frontend: php artisan o-bases:install"
run "$ROINTA_PHP" artisan o-bases:install "${OBASES_ARGS[@]}"
step "The app: php artisan $APP:install --skip-estate"
run "$ROINTA_PHP" artisan "$APP:install" "${APP_ARGS[@]}"
# A standalone host's database is the backend's (x-bases:migrate built the framework tables its drivers use): the kit's
# 0001_01_01 migrations would build users, sessions, cache and jobs over them.
if [ "$STANDALONE" = yes ]; then
    step "The packages' .env keys: o-bases:env (the database: the backend's)"
    run "$ROINTA_PHP" artisan o-bases:env --no-interaction
else
    step "The packages' .env keys and the kit's database: o-bases:env, migrate"
    run "$ROINTA_PHP" artisan o-bases:env --no-interaction
    run "$ROINTA_PHP" artisan migrate --force --no-interaction
fi
if [ "$BUILD" = yes ]; then
    step "The assets: npm run build"
    run npm run build
fi
STANDARD_FRONTEND
}

# The app's script, for each part (standalone: the backend's, then the frontend's): its file, where it came from, and
# the release's tag it was read at (prod).
PART_SCRIPTS=()
PART_SOURCES=()
PART_REFS=()
fetch_script() {
    local package=$1 file source ref=""
    if [ -n "$APP_SCRIPT" ]; then
        if is_url "$APP_SCRIPT"; then
            file="$WORK/app-install-host.sh"
            source=$APP_SCRIPT
            note "fetching $APP_SCRIPT"
            if [[ "$APP_SCRIPT" =~ ^https://(api\.github\.com|raw\.githubusercontent\.com)/ ]]; then
                github_get "$APP_SCRIPT" "$file" || die "could not read $APP_SCRIPT"
            else
                curl -fsSL -o "$file" "$APP_SCRIPT" || die "could not read $APP_SCRIPT"
            fi
        else
            file=$(absolute "$APP_SCRIPT")
            source=$(native "$file")
            [ -f "$file" ] || bad "--script=$APP_SCRIPT: no such file"
        fi
    elif [ "$HOST_MODE" = dev ]; then
        file="$ESTATE_DIR/$package/$APP_SCRIPT_PATH"
        source=$(native "$file")
        [ -d "$ESTATE_DIR/$package" ] || bad "--app=$APP: the estate has no $package/ ($(native "$ESTATE_DIR"))"
        [ -f "$file" ] || bad "$package has no $APP_SCRIPT_PATH: an app's script makes it installable here (--help: a new app)"
    else
        command -v git > /dev/null 2>&1 || die "git is missing: it lists the release's tags"
        TAGS=$(github_tags "$package") || die "could not list github.com/$ORG/$package's tags (the token's access, or the name)"
        ref=$(pick_ref "$ROINTA_CONSTRAINT" "$TAGS")
        [ -n "$ref" ] || die "github.com/$ORG/$package has no tag that $ROINTA_CONSTRAINT takes"
        file="$WORK/$package-install-host.sh"
        source="github.com/$ORG/$package@$ref:$APP_SCRIPT_PATH"
        note "release: $ref (for $ROINTA_CONSTRAINT)"
        github_get "https://api.github.com/repos/$ORG/$package/contents/$APP_SCRIPT_PATH?ref=$ref" "$file" \
            || die "could not read $source (the release may predate app scripts: --script=<path|url>)"
    fi
    note "script: $source"
    PART_SCRIPTS+=("$file")
    PART_SOURCES+=("$source")
    PART_REFS+=("$ref")
}
i=0
for part in $PARTS; do
    fetch_script "${PART_PACKAGES[$i]:-}"
    i=$((i + 1))
done

# The contract's environment, exported to the app's scripts alone (their children inherit it; nothing here is secret).
REPORT="$WORK/report"
: > "$REPORT"
UPDATE_ARGS=(--prefer-dist --no-progress ${PLATFORM_FLAGS[@]+"${PLATFORM_FLAGS[@]}"})
[ "$HOST_MODE" != prod ] || UPDATE_ARGS+=(--no-dev)
# --no-scripts: a fresh skeleton's post-update-cmd runs boost:update, which fails until boost:install (Laravel Boost is
# the developer's to set up). The app's script dumps the autoloader right after (ROINTA_DUMP_ARGS): package:discover.
UPDATE_ARGS+=(--no-scripts)
DUMP_ARGS=()
[ "$HOST_MODE" != prod ] || DUMP_ARGS+=(--no-dev --optimize)
STANDALONE=no
[ "$SIDE" != standalone ] || STANDALONE=yes
export ROINTA_CONTRACT=$CONTRACT ROINTA_MODE=$HOST_MODE ROINTA_ENVIRONMENT=$APP_ENVIRONMENT ROINTA_HOST=$HOST ROINTA_NAME=$NAME \
    ROINTA_OS=$OS ROINTA_ESTATE=${ESTATE_DIR:-} ROINTA_CONSTRAINT=$ROINTA_CONSTRAINT ROINTA_PHP=$PHP \
    ROINTA_COMPOSER ROINTA_NODE=$NODE ROINTA_UPDATE_ARGS="${UPDATE_ARGS[*]}" ROINTA_DUMP_ARGS="${DUMP_ARGS[*]}" ROINTA_FROM=$FROM \
    ROINTA_DEFAULTS_ENV=$DEFAULTS_ENV ROINTA_ENV_EXTRA=$APP_ENV_EXTRA ROINTA_RERUN=$RERUN ROINTA_HANDOFF=$HANDOFF ROINTA_STOP_AFTER=$STOP_AFTER \
    ROINTA_ASSUME_YES=$ASSUME_YES ROINTA_DRY_RUN=$DRY_RUN ROINTA_TTY=$TTY ROINTA_LOG=$LOG_FILE ROINTA_REPORT=$REPORT \
    ROINTA_STANDALONE=$STANDALONE
ROINTA_COMPOSER=$(composer_launcher)
# Herd's configuration (dev): its parked folders, its linked sites. Empty where Herd is not.
HERD_VALET=""
if [ "$HOST_MODE" = dev ]; then
    for candidate in "$HOME/.config/herd/config/valet" "$HOME/Library/Application Support/Herd/config/valet"; do
        if [ -d "$candidate" ]; then HERD_VALET=$candidate; break; fi
    done
fi
# This installer: its file (the package's own when the artisan command runs a copy), and how to run it again.
ROINTA_INSTALLER=$(native "${INSTALLER_SOURCE:-$SELF}")
ROINTA_INSTALLER_SHOWN=$(installer_shown)
export ROINTA_HERD=$HERD_VALET ROINTA_INSTALLER ROINTA_INSTALLER_SHOWN
# Herd's parked folders, one per line (its config.json, read with PHP).
herd_parked() {
    [ -f "$HERD_VALET/config.json" ] || return 0
    # shellcheck disable=SC2016
    php_code "$(native "$HERD_VALET/config.json")" <<< '<?php foreach ((array) ((json_decode((string) file_get_contents($argv[1]), true) ?: [])["paths"] ?? []) as $p) if (is_string($p)) echo $p, "\n";' 2> /dev/null || true
}
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
# The host is a Herd site: linked by its name, or its parent folder parked.
herd_serves() {
    local parked parent
    [ ! -e "$HERD_VALET/Sites/$NAME" ] || return 0
    parent=$(lower "$(dirname "$HOST")")
    while IFS= read -r parked; do
        [ -n "$parked" ] || continue
        [ "$(lower "$(to_unix "${parked%$'\r'}")")" != "$parent" ] || return 0
    done < <(herd_parked)
    return 1
}
# Herd's command, in the host's folder (Windows: herd.bat, through cmd.exe).
herd_run() {
    say_command herd "$@"
    [ "$DRY_RUN" = yes ] && return 0
    if [ "$OS" = windows ]; then
        (trap - ERR; cd "$HOST" && MSYS_NO_PATHCONV=1 cmd.exe /d /c herd "$@") && LAST_SHOWN=""
    else
        (trap - ERR; cd "$HOST" && herd "$@") && LAST_SHOWN=""
    fi
}
# Windows' hosts file names the site (any address, a comment after it allowed).
hosts_has() {
    tr -d '\r' < "$HOSTS_FILE" | tr '[:upper:]' '[:lower:]' | sed 's/#.*//' \
        | grep -Eq "^[[:space:]]*[0-9a-f.:]+([[:space:]]+[^[:space:]]+)*[[:space:]]+${1//./\\.}([[:space:]]|$)"
}
# The site's line added to it, through an elevated PowerShell (Windows asks for an administrator).
hosts_add() {
    local site=$1 script="$WORK/hosts-entry.ps1"
    say_command powershell.exe Start-Process -Verb RunAs "Add-Content hosts '127.0.0.1 $site'"
    [ "$DRY_RUN" = yes ] && return 0
    cat > "$script" <<PS1
\$hosts = Join-Path \$env:SystemRoot 'System32\\drivers\\etc\\hosts'
Add-Content -Path \$hosts -Value "\`r\`n127.0.0.1 $site" -Encoding ASCII
PS1
    MSYS_NO_PATHCONV=1 powershell.exe -NoProfile -Command \
        "Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','$(cygpath -w "$script")'" \
        > /dev/null 2>&1 || true
    LAST_SHOWN=""
    hosts_has "$site"
}
# A part's script (by its index in PARTS), run from the host's folder (the run's own while the host is still to make)
# with its arguments and the part's own contract values; its status is the function's.
PART_TITLES=()
PART_ENVS=()
PART_STATES=()
part_side() { printf '%s\n' $PARTS | sed -n "$(($1 + 1))p"; }
part_script() {
    local i=$1
    shift
    (
        trap - ERR
        export ROINTA_SIDE="$(part_side "$i")" ROINTA_PACKAGE="${PART_PACKAGES[$i]:-}" ROINTA_STATE="${PART_STATES[$i]:-$WORK/state-$i}" \
            ROINTA_APP_TITLE="${PART_TITLES[$i]:-}" ROINTA_APP_ENV="${PART_ENVS[$i]:-}"
        if [ -d "$HOST" ]; then cd "$HOST"; else cd "$WORK"; fi
        bash "${PART_SCRIPTS[$i]}" "$@"
    )
}

# Each part's script describes its app: the contract, the side, its package, title and estate packages, its steps.
PACKAGES=""
i=0
for part in $PARTS; do
    prefix=$(part_prefix "$part")
    DESCRIBE=$(part_script "$i" describe) || die "the app's script does not describe itself (bash ${PART_SOURCES[$i]} describe)"
    described() { printf '%s\n' "$DESCRIBE" | tr -d '\r' | sed -n "s/^$1=//p" | head -1; }
    [ "$(described contract)" = "$CONTRACT" ] || fail 3 "the app's script speaks contract $(described contract), this installer $CONTRACT: take the matching installer"
    [ "$(described side)" = "$part" ] || fail 3 "the app's script installs a $(described side), and $(native "$HOST") is a $SIDE host (--side, or the $(described side)'s folder)"
    package=$(described package)
    [[ "$package" =~ ^$prefix-[a-z0-9]+(-[a-z0-9]+)*$ ]] || fail 3 "the app's script names package \"$package\": not a $part app ($prefix-<name>)"
    [ -z "${PART_PACKAGES[$i]:-}" ] || [ "${PART_PACKAGES[$i]}" = "$package" ] || bad "--app=$APP is ${PART_PACKAGES[$i]}, but the script installs $package"
    PART_PACKAGES[$i]=$package
    title=$(described title)
    PART_TITLES[$i]=${title:-$package}
    listed=$(described packages)
    [ -n "$listed" ] || fail 3 "the app's script lists no packages (describe: packages=...)"
    for entry in $listed $package; do
        [[ "$entry" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || fail 3 "the app's script lists \"$entry\": not a package's name"
        [[ " $PACKAGES " == *" $entry "* ]] || PACKAGES="${PACKAGES:+$PACKAGES }$entry"
    done
    PART_STATES[$i]="$WORK/state-$i"
    : > "${PART_STATES[$i]}"
    note "app: ${PART_TITLES[$i]} ($NAMESPACE/$package, $(printf '%s' "$listed" | wc -w | tr -d ' ') estate packages)"
    # steps=standard: this file's own steps for the side install the app; its script only describes it.
    case "$(described steps)" in
        "")
            [ "$SIDE" != standalone ] || fail 3 "a standalone host runs both sides' standard steps, and $package's script has its own (steps=standard)"
            PART_ENVS[$i]=""
            ;;
        standard)
            PART_ENVS[$i]=$(described env)
            [[ "${PART_ENVS[$i]}" =~ ^[A-Z][A-Z0-9_]*$ ]] || fail 3 "the app's script says steps=standard without env=<PREFIX> (its .env keys' prefix, as NEXUS)"
            PART_SOURCES[$i]="the standard $part's steps (${PART_SOURCES[$i]} describes the app)"
            PART_SCRIPTS[$i]="$WORK/standard-$part.sh"
            "standard_$part" > "${PART_SCRIPTS[$i]}"
            note "steps: the standard $part's (.env prefix ${PART_ENVS[$i]}_)"
            ;;
        *) fail 3 "the app's script says steps=$(described steps): standard, or no steps line (its own)" ;;
    esac
    i=$((i + 1))
done
PACKAGE=${PART_PACKAGES[0]}
TITLE=${PART_TITLES[0]}

# ---------------------------------------------------------------------------------------------------------------------
step "Laravel: the estate's, held to the host's"
# ---------------------------------------------------------------------------------------------------------------------
# The laravel/framework constraints the app's packages carry (dev: their closure on disk; prod: the base packages'
# composer.json at the release's tag), each of which the host's Laravel must meet. None found: not checked.
LARAVEL_CONSTRAINTS=()
if [ "$DRY_RUN" = yes ] && [ ! -x "$PHP" ]; then
    note "not checked (PHP to be installed)"
elif [ "$HOST_MODE" = dev ]; then
    # shellcheck disable=SC2086
    while IFS= read -r entry || [ -n "$entry" ]; do [ -z "$entry" ] || LARAVEL_CONSTRAINTS+=("$entry"); done < <(php_code "$(native "$ESTATE_DIR")" ${PART_PACKAGES[@]} <<'PHP'
<?php
$root = $argv[1];
$seen = [];
$found = [];
$queue = array_slice($argv, 2);
while ($queue) {
    $name = array_shift($queue);
    if (isset($seen[$name]) || ! is_file("$root/$name/composer.json")) continue;
    $seen[$name] = true;
    $require = (array) (json_decode((string) file_get_contents("$root/$name/composer.json"), true)['require'] ?? []);
    if (is_string($require['laravel/framework'] ?? null)) $found[$require['laravel/framework']] = true;
    foreach (array_keys($require) as $package) if (str_starts_with($package, 'rointa/')) $queue[] = substr($package, 7);
}
echo implode("\n", array_keys($found));
PHP
)
else
    REF=""
    for entry in ${PART_REFS[@]+"${PART_REFS[@]}"}; do [ -n "$REF" ] || REF=$entry; done
    for framework in $FRAMEWORK_PACKAGES; do
        [ -n "$REF" ] || break
        if github_get "https://api.github.com/repos/$ORG/$framework/contents/composer.json?ref=$REF" "$WORK/$framework-composer.json" 2> /dev/null; then
            # shellcheck disable=SC2016
            entry=$(php_code "$(native "$WORK/$framework-composer.json")" <<< '<?php $r = (json_decode((string) file_get_contents($argv[1]), true) ?: [])["require"]["laravel/framework"] ?? null; echo is_string($r) ? $r : "";' 2> /dev/null || true)
            [ -z "$entry" ] || [[ " ${LARAVEL_CONSTRAINTS[*]-} " == *" $entry "* ]] || LARAVEL_CONSTRAINTS+=("$entry")
        else
            note "github.com/$ORG/$framework@$REF: composer.json not read"
        fi
    done
fi
# The host's Laravel, from its composer.lock (empty when it has none, or a branch).
host_laravel() {
    [ -f "$HOST/composer.lock" ] || return 0
    # shellcheck disable=SC2016
    php_code "$(native "$HOST/composer.lock")" <<< '<?php foreach ((array) ((json_decode((string) file_get_contents($argv[1]), true) ?: [])["packages"] ?? []) as $p) if (($p["name"] ?? "") === "laravel/framework") { echo ltrim((string) $p["version"], "vV"); break; }' 2> /dev/null || true
}
# Whether a Laravel version meets every constraint (pick_ref's matcher, the version as a tag).
laravel_meets() {
    local constraint
    for constraint in ${LARAVEL_CONSTRAINTS[@]+"${LARAVEL_CONSTRAINTS[@]}"}; do
        [ -n "$(pick_ref "$constraint" "refs/tags/v$1")" ] || return 1
    done
}
LARAVEL_WANTED=$(IFS=,; printf '%s' "${LARAVEL_CONSTRAINTS[*]-}")
KIT_SPEC=$KIT
if [ ${#LARAVEL_CONSTRAINTS[@]} -eq 0 ]; then
    [ "$DRY_RUN" = yes ] && [ ! -x "$PHP" ] || note "the estate names no laravel/framework constraint here: not checked"
elif [ "$CREATE" = yes ]; then
    # laravel/laravel's major is the framework's: the kit at the constraint's (the React kit has no releases: checked
    # once made).
    if [ "$KIT" = "$BACKEND_KIT" ] && [[ "${LARAVEL_CONSTRAINTS[0]}" =~ ^[\^~]?v?([0-9]+)(\.[0-9*x]+)*$ ]]; then KIT_SPEC="$KIT:^${BASH_REMATCH[1]}.0"; fi
    note "the estate requires laravel/framework $LARAVEL_WANTED: the host made with $KIT_SPEC$([ "$KIT_SPEC" = "$KIT" ] && echo ', then checked')"
else
    HOST_LARAVEL=$(host_laravel)
    if [[ ! "$HOST_LARAVEL" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        note "the host's Laravel (${HOST_LARAVEL:-no composer.lock}) is not a release: not checked against $LARAVEL_WANTED"
    elif laravel_meets "$HOST_LARAVEL"; then
        note "the host's Laravel $HOST_LARAVEL meets the estate's $LARAVEL_WANTED"
    else
        bad "the host runs Laravel $HOST_LARAVEL and the estate's release requires $LARAVEL_WANTED: give an empty folder (the host is made at that Laravel) with --from=$(native "$HOST") to carry this one over"
    fi
fi

# ---------------------------------------------------------------------------------------------------------------------
step "The app's answers: ${PART_PACKAGES[*]}"
# ---------------------------------------------------------------------------------------------------------------------
# A value a part's configure kept in its state (its own file, written with printf %q).
state_get() { (set +u; . "$1" > /dev/null 2>&1; printf '%s' "${!2:-}"); }
i=0
for part in $PARTS; do
    args=(${APP_ARGS[@]+"${APP_ARGS[@]}"})
    if [ "$STANDALONE" = yes ] && [ "$part" = frontend ]; then
        # The backend's answers, the host's: its one address, its testing mode.
        args+=(--url="$(state_get "${PART_STATES[0]}" APP_URL)")
        if [ "$(state_get "${PART_STATES[0]}" TESTING_MODE)" = yes ]; then args+=(--testing); else args+=(--no-testing); fi
    fi
    if part_script "$i" configure ${args[@]+"${args[@]}"}; then :; else
        code=$?
        fail "$code" "the app's script stopped while configuring (nothing changed)"
    fi
    i=$((i + 1))
done
# The app's lines, read once.
reported() { tr -d '\r' < "$REPORT" | sed -n "s/^$1 //p"; }
APP_PAIRS=()
while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    check_pair "$entry" "the app's env line"
    APP_PAIRS+=("${entry%%=*}" "${entry#*=}")
done < <(reported env)
while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    check_pair "$entry" "the app's extra line"
    EXTRA_KEYS+=("${entry%%=*}")
    EXTRA_VALUES+=("${entry#*=}")
done < <(reported extra)
HANDOFF_PAIRS=()
while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    check_pair "$entry" "the app's handoff line"
    # An empty value is not handed off: the server script asks it on a terminal (or keeps its own default).
    [ -n "${entry#*=}" ] || continue
    HANDOFF_PAIRS+=("$entry")
done < <(reported handoff)
# (read loops, not mapfile: macOS' bash is 3.2)
APP_REQUIRES=()
while IFS= read -r entry; do [ -z "$entry" ] || APP_REQUIRES+=("$entry"); done < <(reported require)
SHOW_PREFIXES=()
while IFS= read -r entry; do [ -z "$entry" ] || SHOW_PREFIXES+=("$entry"); done < <(reported show)
# APP_ENV_EXTRA for the server script: --env's and the app's extra lines, as written to the .env.
ENV_EXTRA_ALL=""
for i in ${EXTRA_KEYS[@]+"${!EXTRA_KEYS[@]}"}; do ENV_EXTRA_ALL="${ENV_EXTRA_ALL:+$ENV_EXTRA_ALL;}${EXTRA_KEYS[$i]}=${EXTRA_VALUES[$i]}"; done

step "The plan"
note "host:      $(native "$HOST") ($SIDE, $HOST_MODE)$([ "$RERUN" = yes ] && echo ', installed over again')$([ "$CREATE" = yes ] && echo ", made first: composer create-project $KIT${KIT_ARGS[*]:+ ${KIT_ARGS[*]}}")"
[ -z "$HERD_VALET" ] || note "Herd:      $(herd_serves && echo "serves $(native "$(dirname "$HOST")")" || echo "herd link $NAME (its folder is not parked)")"
[ -z "$FROM" ] || note "from:      $(native "$FROM"): .env, auth.json, public/brand$([ "$CARRY_DATA" = yes ] && echo ', storage/app, SQLite')$([ "$CARRY_PACKAGES" = yes ] && echo ', its own packages') (read only)"
if [ "$HOST_MODE" = dev ]; then note "estate:    $(native "$ESTATE_DIR")/* symlinked, at $ROINTA_CONSTRAINT"
else note "estate:    github.com/$ORG ($(printf '%s' "$PACKAGES" | wc -w | tr -d ' ') repositories) at $ROINTA_CONSTRAINT, token: ${TOKEN_SOURCE:-none yet}"; fi
[ ${#APP_REQUIRES[@]} -eq 0 ] || note "requires:  ${APP_REQUIRES[*]}"
while IFS= read -r line; do note "$line"; done < <(reported plan)
[ ${#EXTRA_KEYS[@]} -eq 0 ] || note ".env:      ${EXTRA_KEYS[*]}"
if [ "$HANDOFF" = yes ]; then note "then:      the server script ($SERVER_SCRIPT), which installs the app"; fi
[ -z "$STOP_AFTER" ] || note "stops:     after the $STOP_AFTER step"
# Windows' hosts file (dev, Herd): Herd's app writes it for the sites it knows; a site new to it does not resolve until
# then. Asked here, written after the install (Windows asks for an administrator).
HOSTS_FILE=""
HOSTS_SITE=""
if [ -n "$HERD_VALET" ] && [ "$OS" = windows ]; then
    HOSTS_FILE="$(to_unix "${SYSTEMROOT:-C:\\Windows}")/System32/drivers/etc/hosts"
    for ((i = 0; i < ${#APP_PAIRS[@]}; i += 2)); do [ "${APP_PAIRS[$i]}" != APP_URL ] || HOSTS_SITE=${APP_PAIRS[$((i + 1))]}; done
    HOSTS_SITE=${HOSTS_SITE#*://}
    HOSTS_SITE=${HOSTS_SITE%%/*}
    HOSTS_SITE=$(lower "${HOSTS_SITE%%:*}")
    if [[ "$HOSTS_SITE" == *.test ]] && [ -f "$HOSTS_FILE" ] && ! hosts_has "$HOSTS_SITE"; then
        ask_yes_no HOSTS_ENTRY "Add 127.0.0.1 $HOSTS_SITE to Windows' hosts file after the install (Herd's app has not)" yes
        [ "$HOSTS_ENTRY" = yes ] || HOSTS_SITE=""
    else
        HOSTS_SITE=""
    fi
fi
if [ "$TTY" = yes ] && [ "$DRY_RUN" != yes ]; then
    GO=""
    ask_yes_no GO "Go on" yes
    [ "$GO" = yes ] || { note "stopped: nothing changed"; rm -rf "$WORK"; exit 0; }
fi

# ---------------------------------------------------------------------------------------------------------------------
if [ "$CREATE" = yes ]; then
    step "The host: composer create-project $KIT_SPEC"
    # ---------------------------------------------------------------------------------------------------------------------
    # Made from its parent folder (an empty folder is taken out first: create-project wants a new or empty one, and some
    # Composer releases refuse an existing one on Windows).
    run mkdir -p "$(dirname "$HOST")"
    [ ! -d "$HOST" ] || run rmdir "$HOST"
    say_command composer create-project "$KIT_SPEC" "$NAME" ${KIT_ARGS[@]+"${KIT_ARGS[@]}"} --prefer-dist --no-interaction
    if [ "$DRY_RUN" != yes ]; then
        (
            trap - ERR
            cd "$(dirname "$HOST")"
            COMPOSER_NO_INTERACTION=1 COMPOSER_ALLOW_SUPERUSER=$([ "$IS_ROOT" = yes ] && echo 1 || echo 0) \
                "${COMPOSER_CMD[@]}" create-project "$KIT_SPEC" "$NAME" ${KIT_ARGS[@]+"${KIT_ARGS[@]}"} --prefer-dist --no-interaction \
                ${PLATFORM_FLAGS[@]+"${PLATFORM_FLAGS[@]}"}
        ) || die "composer create-project $KIT_SPEC failed (its lines above)"
        LAST_SHOWN=""
        HOST=$(absolute "$HOST")
        [ -f "$HOST/$KIT_FILE" ] && [ -f "$HOST/artisan" ] || die "$(native "$HOST") was made, but holds no $KIT_FILE: not the $SIDE's kit"
        # The kit's Laravel (the React kit has no releases to pin), held to the estate's before anything is installed.
        if [ ${#LARAVEL_CONSTRAINTS[@]} -gt 0 ]; then
            HOST_LARAVEL=$(host_laravel)
            if [[ "$HOST_LARAVEL" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && ! laravel_meets "$HOST_LARAVEL"; then
                die "the kit made $(native "$HOST") with Laravel $HOST_LARAVEL, and the estate's release requires $LARAVEL_WANTED: $KIT has moved on from the estate (remove the folder; an older release of the estate, or a newer one)"
            fi
            note "Laravel ${HOST_LARAVEL:-?}: meets the estate's $LARAVEL_WANTED"
        fi
    fi
fi

# Herd (dev): the host served when its folder is parked or linked; else `herd link` in it (its nginx file follows
# from the installers' Octane block).
if [ -n "$HERD_VALET" ] && ! herd_serves; then
    step "Herd: herd link $NAME"
    herd_run link "$NAME" || warn "herd link failed: run it in $(native "$HOST") (or park $(native "$(dirname "$HOST")") in Herd)"
fi

# ---------------------------------------------------------------------------------------------------------------------
step "The host's .env$([ -n "$FROM" ] && echo ': the old host'"'"'s carried over')"
# ---------------------------------------------------------------------------------------------------------------------
[ "$DRY_RUN" = yes ] || snapshot_host
ENV_SNAPSHOT="$WORK/env-before.json"
: > "$ENV_SNAPSHOT"
if [ -n "$FROM" ]; then
    [ ! -f "$FROM/.env" ] || run cp -p "$FROM/.env" "$HOST/.env"
    [ ! -f "$FROM/auth.json" ] || run cp -p "$FROM/auth.json" "$HOST/auth.json"
    # The pictures that replaced an app's placeholders (its installer never copies over them).
    [ ! -d "$FROM/public/brand" ] || { run mkdir -p "$HOST/public/brand" && run cp -R "$FROM/public/brand/." "$HOST/public/brand/"; }
    if [ "$CARRY_DATA" = yes ]; then
        [ ! -d "$FROM/storage/app" ] || run cp -R "$FROM/storage/app/." "$HOST/storage/app/"
        for database in "$FROM"/database/*.sqlite; do [ ! -f "$database" ] || run cp -p "$database" "$HOST/database/"; done
    fi
fi
[ -f "$HOST/.env" ] || [ ! -f "$HOST/.env.example" ] || run cp "$HOST/.env.example" "$HOST/.env"
# .env: KEY VALUE pairs set (a value quoted as the server scripts quote it), APP_KEY made when empty, the SQLite file
# made when the connection is SQLite on its default file; the values before kept as hashes, for the summary.
env_write() {
    say_command env-write .env "$@"
    [ "$DRY_RUN" = yes ] && return 0
    php_code "$(native "$HOST/.env")" "$(native "$ENV_SNAPSHOT")" "$@" <<'PHP'
<?php
[$file, $snapshot] = [$argv[1], $argv[2]];
$content = is_file($file) ? (string) file_get_contents($file) : '';
$eol = str_contains($content, "\r\n") ? "\r\n" : "\n";
$lines = $content === '' ? [] : preg_split('/\R/', rtrim($content, "\r\n"));
$parse = function (array $lines): array {
    $values = [];
    foreach ($lines as $line) {
        if (preg_match('/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/', $line, $m)) {
            $values[$m[1]] = preg_replace('/^"(.*)"$|^\'(.*)\'$/', '$1$2', trim($m[2]));
        }
    }
    return $values;
};
if ($snapshot !== '' && filesize($snapshot) === 0) {
    file_put_contents($snapshot, json_encode(array_map('sha1', $parse($lines))));
}
$quote = function (string $value): string {
    if (preg_match('/^[A-Za-z0-9_.,:\/@+=-]*$/', $value)) return $value;
    if (! str_contains($value, "'")) return "'".$value."'";
    return '"'.addcslashes($value, '"\\$').'"';
};
$set = function (string $key, string $value) use (&$lines, $quote): void {
    foreach ($lines as $i => $line) {
        if (preg_match('/^\s*(?:export\s+)?'.preg_quote($key, '/').'\s*=/', $line)) { $lines[$i] = $key.'='.$quote($value); return; }
    }
    $lines[] = $key.'='.$quote($value);
};
$pairs = array_slice($argv, 3);
for ($i = 0; $i + 1 < count($pairs); $i += 2) $set($pairs[$i], $pairs[$i + 1]);
$values = $parse($lines);
if (($values['APP_KEY'] ?? '') === '') $set('APP_KEY', 'base64:'.base64_encode(random_bytes(32)));
if (($values['DB_CONNECTION'] ?? 'sqlite') === 'sqlite' && ($values['DB_DATABASE'] ?? '') === '') {
    $sqlite = dirname($file).'/database/database.sqlite';
    is_file($sqlite) || touch($sqlite);
}
file_put_contents($file, implode($eol, $lines).$eol);
PHP
    LAST_SHOWN=""
}
PAIRS=(${APP_PAIRS[@]+"${APP_PAIRS[@]}"})
for i in ${EXTRA_KEYS[@]+"${!EXTRA_KEYS[@]}"}; do PAIRS+=("${EXTRA_KEYS[$i]}" "${EXTRA_VALUES[$i]}"); done
env_write ${PAIRS[@]+"${PAIRS[@]}"}

# ---------------------------------------------------------------------------------------------------------------------
step "composer.json: the estate's $HOST_MODE access$([ -n "$FROM" ] && echo ', the old host'"'"'s packages')"
# ---------------------------------------------------------------------------------------------------------------------
# What composer.json lacks, read once: each repository wanted whose address it has under no name, its stability, and
# with --from the old composer.json's own packages (neither PHP, an extension nor an estate package, nor the skeleton's).
composer_state() {
    php_code "$(native "$HOST/composer.json")" "$(native "${FROM:-$WORK/none}/composer.json")" "$@" <<'PHP'
<?php
$json = json_decode((string) file_get_contents($argv[1]), true) ?: [];
$norm = function (string $url): string {
    $url = strtolower(str_replace('\\', '/', trim($url)));
    $url = preg_replace('#^git@github\.com:#', 'https://github.com/', $url);
    return preg_replace('#\.git$#', '', rtrim($url, '/'));
};
$have = [];
foreach ((array) ($json['repositories'] ?? []) as $repository) {
    if (is_array($repository) && is_string($repository['url'] ?? null)) $have[$norm($repository['url'])] = true;
}
$wanted = array_slice($argv, 3);
for ($i = 0; $i + 1 < count($wanted); $i += 2) {
    if (! isset($have[$norm($wanted[$i + 1])])) echo 'repository ', $wanted[$i], ' ', $wanted[$i + 1], "\n";
}
echo 'stability ', $json['minimum-stability'] ?? 'stable', "\n";
echo 'prefer-stable ', empty($json['prefer-stable']) ? 'false' : 'true', "\n";
echo 'preferred-install ', is_string($json['config']['preferred-install'] ?? null) ? $json['config']['preferred-install'] : 'none', "\n";
$old = is_file($argv[2]) ? (json_decode((string) file_get_contents($argv[2]), true) ?: []) : [];
foreach (['require' => 'require', 'require-dev' => 'dev'] as $section => $label) {
    foreach ((array) ($old[$section] ?? []) as $package => $constraint) {
        if ($package === 'php' || str_starts_with($package, 'ext-') || str_starts_with($package, 'rointa/')
            || isset($json['require'][$package]) || isset($json['require-dev'][$package])) continue;
        echo $label, ' ', $package, ':', $constraint, "\n";
    }
}
// The skeleton's development packages the old host had removed (Pest's installer removes phpunit/phpunit, which Pest
// then requires at its own version): the old host's choice of tooling wins, or the two would conflict.
if ($old) {
    foreach (array_keys((array) ($json['require-dev'] ?? [])) as $package) {
        if (! isset($old['require'][$package]) && ! isset($old['require-dev'][$package])) echo 'drop ', $package, "\n";
    }
}
PHP
}
WANTED=()
if [ "$HOST_MODE" = dev ]; then
    WANTED=(estate "$(native "$ESTATE_DIR")/*")
else
    for package in $PACKAGES; do WANTED+=("$package" "https://github.com/$ORG/$package.git"); done
fi
if [ "$DRY_RUN" = yes ]; then
    STATE_LINES=$(for ((i = 0; i < ${#WANTED[@]}; i += 2)); do echo "repository ${WANTED[$i]} ${WANTED[$((i + 1))]}"; done; echo "stability stable"; echo "prefer-stable false"; echo "preferred-install dist")
else
    STATE_LINES=$(composer_state "${WANTED[@]}")
fi
ADDED=0
while read -r kind name url; do
    [ "$kind" = repository ] || continue
    if [ "$HOST_MODE" = dev ]; then
        composer_run config "repositories.$name" "{\"type\": \"path\", \"url\": \"$url\", \"options\": {\"symlink\": true}}"
    else
        composer_run config "repositories.$name" vcs "$url"
    fi
    ADDED=$((ADDED + 1))
done <<< "$STATE_LINES"
note "repositories: $ADDED added, $(( ${#WANTED[@]} / 2 - ADDED )) already there"
state() { printf '%s\n' "$STATE_LINES" | sed -n "s/^$1 //p" | head -1; }
if [ "$HOST_MODE" = dev ]; then
    [ "$(state stability)" = dev ] || composer_run config minimum-stability dev
    [ "$(state prefer-stable)" = true ] || composer_run config prefer-stable true
    # The app's list (prod's repositories), held to the estate on disk: its closure of rointa/* requires. The server
    # script the hand-off runs is the base package's: every app reaches it.
    # shellcheck disable=SC2086
    # A standalone host: both apps' closures, both base packages.
    DRIFT=$(php_code "$(native "$ESTATE_DIR")" "${PART_PACKAGES[*]}" "$BASE_PACKAGE" $PACKAGES <<'PHP'
<?php
[$root, $starts, $bases] = [$argv[1], $argv[2], $argv[3]];
$seen = [];
$queue = preg_split('/\s+/', trim($starts));
while ($queue) {
    $name = array_shift($queue);
    if (isset($seen[$name]) || ! is_file("$root/$name/composer.json")) continue;
    $seen[$name] = true;
    foreach (array_keys((array) (json_decode((string) file_get_contents("$root/$name/composer.json"), true)['require'] ?? [])) as $package) {
        if (str_starts_with($package, 'rointa/')) $queue[] = substr($package, 7);
    }
}
$listed = array_slice($argv, 4);
$missing = array_diff(array_keys($seen), $listed);
$extra = array_diff($listed, array_keys($seen));
echo trim(($missing ? 'missing: '.implode(' ', $missing).' ' : '').($extra ? 'not reached: '.implode(' ', $extra).' ' : '')
    .implode(' ', array_map(fn ($base) => "the base package $base not reached", array_filter(preg_split('/\s+/', trim($bases)), fn ($base) => ! isset($seen[$base])))));
PHP
)
    [ -z "$DRIFT" ] || warn "the app's package list (describe) differs from ${PART_PACKAGES[*]}'s closure on disk ($DRIFT): update its script"
else
    [ "$(state preferred-install)" = dist ] || composer_run config preferred-install dist
    # The constraint names a branch: Composer may take it only with dev stability.
    if [[ "$ROINTA_CONSTRAINT" == *dev* ]]; then
        [ "$(state stability)" = dev ] || composer_run config minimum-stability dev
        [ "$(state prefer-stable)" = true ] || composer_run config prefer-stable true
    fi
    if [ "$TOKEN_SOURCE" = env ] || [ "$TOKEN_SOURCE" = asked ]; then
        composer_run config --auth github-oauth.github.com "$GITHUB_TOKEN"
        run chmod 600 "$HOST/auth.json"
    fi
fi
# The old host's own packages, but those the app requires itself (at its own constraints).
# One per line, `name:constraint` (a constraint may hold spaces: `^1.0 || ^2.0`).
if [ -n "$FROM" ] && [ "$CARRY_PACKAGES" = yes ]; then
    CARRIED=()
    CARRIED_DEV=()
    DROPPED=()
    app_names=" "
    for entry in ${APP_REQUIRES[@]+"${APP_REQUIRES[@]}"}; do app_names+="${entry%%:*} "; done
    while IFS=' ' read -r kind entry; do
        [ -n "$entry" ] || continue
        case "$kind" in
            require | dev) [[ "$app_names" != *" ${entry%%:*} "* ]] || continue
                if [ "$kind" = require ]; then CARRIED+=("$entry"); else CARRIED_DEV+=("$entry"); fi ;;
            drop) DROPPED+=("$entry") ;;
        esac
    done <<< "$STATE_LINES"
    [ ${#DROPPED[@]} -eq 0 ] || { note "the skeleton's development packages the old host had removed: ${DROPPED[*]}"; composer_run remove --dev --no-update "${DROPPED[@]}"; }
    [ ${#CARRIED[@]} -eq 0 ] || { note "the old host's own packages: ${CARRIED[*]}"; composer_run require --no-update "${CARRIED[@]}"; }
    [ ${#CARRIED_DEV[@]} -eq 0 ] || { note "and for development: ${CARRIED_DEV[*]}"; composer_run require --dev --no-update "${CARRIED_DEV[@]}"; }
fi

# The server script's runtime packages, in this run's one resolution (its OCTANE_SERVER: swoole unless set).
if [ "$HANDOFF" = yes ]; then
    # shellcheck disable=SC2206
    RUNTIME=($SERVER_REQUIRES)
    [ "${OCTANE_SERVER:-swoole}" != roadrunner ] || RUNTIME+=(spiral/roadrunner-http spiral/roadrunner-cli)
    note "the server script's runtime: ${RUNTIME[*]}"
    composer_run require --no-update "${RUNTIME[@]}"
fi

# ---------------------------------------------------------------------------------------------------------------------
# (its requires, the one composer update, then its installer unless the server script runs it)
step "The app's install: ${PART_PACKAGES[*]}"
# ---------------------------------------------------------------------------------------------------------------------
# One part: its install. A standalone host, its phases across both scripts (ROINTA_PHASES): both requires, the one
# update (the frontend's), then the backend's installers (its .env, migrations, Reverb's key), then the frontend's.
APP_START=$SECONDS
if [ "$STANDALONE" = yes ]; then SEQUENCE=("0:require" "1:require update" "0:installers" "1:installers"); else SEQUENCE=("0:"); fi
k=0
for entry in "${SEQUENCE[@]}"; do
    i=${entry%%:*}
    if ROINTA_PHASES=${entry#*:} part_script "$i" install; then :; else
        code=$?
        fail "$code" "the app's install failed (${PART_SOURCES[$i]}: its lines above)"
    fi
    # --stop-after: after both requires (composer), or the update.
    [ "$k" -eq 0 ] || [ -z "$(reported stopped)" ] || break
    k=$((k + 1))
done
APP_SECONDS=$((SECONDS - APP_START))
APP_TIMES=$(reported time | while read -r seconds label; do printf '      %-56s %5ss\n' "$label" "$seconds"; done)
STOPPED=$(reported stopped | tail -1)

# The host's record, which --upgrade reads again (nothing secret), once the install went through.
if [ -z "$STOPPED" ] && [ "$DRY_RUN" != yes ]; then
    {
        echo "# rointa/installer: how this host was installed. php artisan rointa:upgrade (install.sh --upgrade) reads it."
        echo "contract=$CONTRACT"
        echo "side=$SIDE"
        echo "mode=$HOST_MODE"
        echo "environment=$APP_ENVIRONMENT"
        echo "app=${PACKAGE#k[xo]-}"
        echo "packages=${PART_PACKAGES[*]}"
        echo "constraint=$ROINTA_CONSTRAINT"
        [ "$HOST_MODE" != prod ] || echo "org=$ORG"
        [ "$HOST_MODE" != dev ] || echo "estate=$(native "$ESTATE_DIR")"
        echo "installed=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    } > "$HOST/$RECORD_FILE" || warn "$RECORD_FILE not written: --upgrade then reads composer.json"
fi

# ---------------------------------------------------------------------------------------------------------------------
if [ -z "$STOPPED" ] && [ "$HANDOFF" = yes ]; then
    step "The server script: provisioning, then the app's install (APP_PACKAGE=$PACKAGE)"
    [ "$DRY_RUN" = yes ] || [ -f "$HOST/$SERVER_SCRIPT" ] || die "$SERVER_SCRIPT is not in this release's vendor"
    # ROINTA_RESOLVED: composer.lock was just resolved with every package the server script requires: none again there.
    # KEEP_GITHUB_TOKEN: the server script keeps no token unless --keep-token (and removes the host's auth.json one).
    run env APP_PACKAGE="$PACKAGE" APP_DIR="$HOST" ROINTA_CONSTRAINT="$ROINTA_CONSTRAINT" GITHUB_TOKEN="$GITHUB_TOKEN" \
        KEEP_GITHUB_TOKEN="$KEEP_TOKEN" ${ALERT_EMAIL:+"ALERT_EMAIL=$ALERT_EMAIL"} \
        ROINTA_RESOLVED=yes ASK="$([ "$ASSUME_YES" = yes ] && echo no || echo auto)" APP_ENV_EXTRA="$ENV_EXTRA_ALL" ${HANDOFF_PAIRS[@]+"${HANDOFF_PAIRS[@]}"} bash "$HOST/$SERVER_SCRIPT"
fi
CHANGED=finished

# prod: the GitHub token is the run's only. The host's auth.json held it for the run's Composer (and the app's script);
# once the run is through it is removed (the file too when nothing else is left in it), so a host copied, backed up or
# broken into carries no token that reads the organization's repositories. --keep-token (KEEP_TOKEN=yes) keeps it; a run
# stopped early (--stop-after) keeps it for the run that finishes it. An upgrade asks for the token again.
if [ "$HOST_MODE" = prod ] && [ "$KEEP_TOKEN" != yes ] && [ -z "$STOPPED" ] && [ -f "$HOST/auth.json" ]; then
    if [ "$DRY_RUN" = yes ]; then
        note "would remove the GitHub token from $(native "$HOST/auth.json")"
    elif FORGOTTEN=$(php_code "$(native "$HOST/auth.json")" <<'PHP'
<?php
$file = $argv[1];
$auth = json_decode((string) file_get_contents($file), true);
if (! is_array($auth) || ! isset($auth['github-oauth']['github.com'])) { echo 'none'; exit; }
unset($auth['github-oauth']['github.com']);
if ($auth['github-oauth'] === []) unset($auth['github-oauth']);
if ($auth === []) { unlink($file); echo 'file'; exit; }
file_put_contents($file, json_encode($auth, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES)."\n");
echo 'key';
PHP
); then
        case "$FORGOTTEN" in
            file) note "the GitHub token removed: $(native "$HOST/auth.json") deleted (it held nothing else; --keep-token keeps it)" ;;
            key) note "the GitHub token removed from $(native "$HOST/auth.json") (--keep-token keeps it)" ;;
        esac
    else
        warn "the GitHub token could not be removed from $(native "$HOST/auth.json"): remove its github-oauth entry by hand"
    fi
fi

if [ -n "$HOSTS_SITE" ] && [ -z "$STOPPED" ]; then
    step "Windows' hosts file: $HOSTS_SITE"
    if hosts_add "$HOSTS_SITE"; then [ "$DRY_RUN" = yes ] || note "$HOSTS_SITE resolves to this machine"
    elif [ "$DRY_RUN" != yes ]; then warn "not written (the administrator's prompt refused?): add '127.0.0.1 $HOSTS_SITE' to $(native "$HOSTS_FILE"), or open Herd"; fi
fi

# ---------------------------------------------------------------------------------------------------------------------
step "Summary"
# ---------------------------------------------------------------------------------------------------------------------
# The .env keys this run wrote or changed (this script's and the installers'), against the hashes kept when the .env was
# first written. Shown with their values (a secret's hidden): the run's own, the app's (its `show` prefixes), how the
# host serves and queues; the packages' own defaults are counted.
SHOWN_KEYS=" APP_URL FRONTEND_URL BACKEND_API_URL APP_NAME APP_KEY DB_CONNECTION QUEUE_CONNECTION CACHE_STORE SESSION_DRIVER "
SHOWN_KEYS+="BROADCAST_CONNECTION MAIL_MAILER OCTANE_SERVER OCTANE_PORT REVERB_SERVER_HOST REVERB_SERVER_PORT REVERB_APP_KEY "
SHOWN_KEYS+="X_TESTING_MODE ${EXTRA_KEYS[*]-} "
for ((i = 0; i < ${#APP_PAIRS[@]}; i += 2)); do SHOWN_KEYS+="${APP_PAIRS[$i]} "; done
shown_key() {
    local prefix
    [[ "$SHOWN_KEYS" != *" $1 "* ]] || return 0
    [[ "$1" != O_BASES_* ]] || return 0
    for prefix in ${SHOW_PREFIXES[@]+"${SHOW_PREFIXES[@]}"}; do [[ "$1" != "$prefix"* ]] || return 0; done
    return 1
}
env_summary() {
    local key value own=0 others=0 names=""
    note ".env values written (beside the skeleton's or the old host's):"
    while IFS=$'\t' read -r key value; do
        [ -n "$key" ] || continue
        if shown_key "$key"; then
            if secret_key "$key"; then value="(hidden)"; elif [ ${#value} -gt 70 ]; then value="${value:0:67}..."; fi
            printf '      %s=%s\n' "$key" "$value"
            own=$((own + 1))
        else
            others=$((others + 1))
            [ "$others" -gt 12 ] || names="$names $key"
        fi
    done < <(php_code "$(native "$HOST/.env")" "$(native "$ENV_SNAPSHOT")" <<'PHP'
<?php
$before = json_decode((string) file_get_contents($argv[2]), true) ?: [];
foreach (preg_split('/\R/', (string) file_get_contents($argv[1])) as $line) {
    if (preg_match('/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/', $line, $m)) {
        $value = preg_replace('/^"(.*)"$|^\'(.*)\'$/', '$1$2', trim($m[2]));
        if (($before[$m[1]] ?? null) !== sha1($value)) echo $m[1], "\t", $value, "\n";
    }
}
PHP
)
    [ $((own + others)) -gt 0 ] || note "  none: the .env had every value already"
    [ "$others" -eq 0 ] || note "  and $others more by the installers (the packages' .env.example keys, Redis, Octane, Reverb...):${names}$([ "$others" -gt 12 ] && echo ' ...')"
}
TIMES="${TIMES%$'\n'}"
note "steps:"
printf '%s\n' "$TIMES"
[ -z "$APP_TIMES" ] || { note "  the app's steps (within its install, ${APP_SECONDS}s):"; printf '%s\n' "$APP_TIMES"; }
note "total: $((SECONDS - START))s"
[ "$DRY_RUN" = yes ] || [ -n "$STOPPED" ] || env_summary
[ -z "$STOPPED" ] || note "stopped after the $STOPPED step (--stop-after=$STOPPED): composer.json$([ "$STOPPED" = update ] && echo ' and vendor/') as left, the installer not run"
[ -z "$FROM" ] || [ "$DRY_RUN" = yes ] || note "the old host: $(native "$FROM"), untouched (retire it once this one is checked; stop its serve first)"
note "next:"
if [ "$HANDOFF" = yes ] && [ -z "$STOPPED" ]; then
    note "  the server script's last lines (the secrets it shows once, the values the other side needs)"
    note "  later releases: rointa-deploy (rointa-rollback to go back); a Laravel upgrade: a fresh host and this script, --from=$(native "$HOST")"
else
    note "  cd $(native "$HOST") && $CHECK"
    note "  $SERVE   (Octane: never php artisan serve)"
    [ "$STANDALONE" != yes ] || note "  (one Octane for the pages and the API they call: keep several workers, or pages wait on their own API)"
    while IFS= read -r line; do note "  $line"; done < <(reported next)
    if [ "$HOST_MODE" = prod ] && [ -z "$STOPPED" ]; then
        shown_pairs=""
        for entry in ${HANDOFF_PAIRS[@]+"${HANDOFF_PAIRS[@]}"}; do
            if secret_key "${entry%%=*}"; then shown_pairs+=" ${entry%%=*}=..."; else shown_pairs+=" $(quote_args "$entry")"; fi
        done
        note "  provision the server with the estate's script, which finds this host and finishes the install:"
        note "  sudo APP_PACKAGE=$PACKAGE APP_DIR=$HOST${shown_pairs} \\"
        note "    ROINTA_CONSTRAINT='$ROINTA_CONSTRAINT' GITHUB_TOKEN=... APP_ENV_EXTRA='$(mask "$ENV_EXTRA_ALL")' LETSENCRYPT_EMAIL=... \\"
        note "    ALERT_EMAIL=${ALERT_EMAIL:-...}$([ "$KEEP_TOKEN" = yes ] && echo ' KEEP_GITHUB_TOKEN=yes') \\"
        note "    bash $HOST/$SERVER_SCRIPT"
    fi
fi
rm -rf "$WORK"
note "log: $(native "$LOG_FILE")"
