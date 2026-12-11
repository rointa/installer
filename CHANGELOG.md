# Changelog

## 2026-12-10: no token left on the server, an alert address

- **The GitHub token is removed from the host once the run has finished** (prod): from its `auth.json`, the file too
  when nothing else is in it. The server script removes it from the deploy user's Composer auth and git credentials,
  and `rointa-deploy` takes it from `GITHUB_TOKEN` or asks for it. `--keep-token` (`KEEP_TOKEN=yes`, handed off as
  `KEEP_GITHUB_TOKEN=yes`) keeps it, as before.
- **`--alert-email`** (`ALERT_EMAIL`): where the server's health and backup alerts go, handed off to the server script.
  A placeholder address (`your@example.com`, `@localhost`, a `.test` domain) stops the run.

## 2026-12-09: the caller's umask

- **The installer sets `umask 022` at its start**, as the server scripts do. Run under a strict umask (077), it made the
  host with `composer create-project` as a 700 folder, before the server script's own umask applied, and nginx reached
  none of the files under it (Asfram's front end served no asset). Secrets are still chmodded where they are written
  (its work folder 700, `auth.json` 600).

## 2026-12-09: a rollback that keeps the deploy user's files

- **A rollback puts back each file's content, not its owner and mode** where the file is still there. The snapshot is
  taken before the server script runs, while root owns the host. After a failure late in the script, `cp -p` put back a
  `.env` readable by root alone in a host the script had handed to its deploy user, so the next run stopped at
  `file_get_contents(.env): Permission denied`.

## 2026-12-09: a token with a line ending

- **The GitHub token loses its whitespace** (from the environment, the question or an `auth.json`). A token written on
  Windows ends in a CR. GitHub's API check took it anyway, but `git ls-remote` encodes it into its Basic header, so
  GitHub refused the tag listing: "could not list github.com/rointa/ko-ora's tags".

## 2026-12-08: environments, and a server that asks

- **The estate's release is read, not fixed.** The installer no longer carries a constraint (it was `^0.1.10` for prod,
  `^0.1.5` for dev). It offers `^` the newest `vX.Y.Z` tag of the app's package (else `air`'s):
  - prod: read from GitHub with the token (`git ls-remote`);
  - dev: read from the package's folder in the estate, and now asked in dev too.

  Enter keeps the offer; an answer (a constraint or a tag) or `--constraint` overrides it. An upgrade keeps a pinned
  release it recorded (a tag, an exact version) and moves a recorded range up to the newest. A dry run that cannot read
  the tags goes on with `*`.
- The packages now require each other at `^0.1.17` (it was `^0.1.5`). A dependency conflict therefore fails the install
  with Composer's reason, instead of quietly installing an older estate package. That fallback is how a kx-ora install
  got x-access v0.1.6 and stopped on `Registry::shapeUsing()`.
- **`--environment`** (`APP_ENVIRONMENT`), asked after the mode:
  - prod: `production` (default) or `staging`;
  - dev: `local` (default) or `testing`.

  The choice is written as `APP_ENV`, kept in `.rointa-install` (an upgrade offers it again), and passed to the app's
  script as `ROINTA_ENVIRONMENT`.
- **The standard scripts:**
  - Production refuses `--demo` and `--testing`.
  - The other environments ask about testing mode (default: yes in local and testing, no in staging) and about the
    demo rows (default: yes). `--no-demo` is new.
  - The backend hands off `APP_ENVIRONMENT`, `SEED_DEMO` and `TESTING_MODE`; the frontend hands off
    `APP_ENVIRONMENT` and `TESTING_MODE`.
- **The hand-off:**
  - An empty value is no longer handed off, so the server script asks it (a missing `REVERB_APP_KEY`, for example).
  - `--yes` hands off `ASK=no`, so the server script asks nothing.

## 2026-12-06: standalone hosts, artisan commands, the token first, upgrades

- **Standalone side:** `--side=standalone` puts both sides on one host: the blank React kit, requiring
  `rointa/kx-<app>` and `rointa/ko-<app>`.
  - The frontend calls its own API: `FRONTEND_URL` is `APP_URL`, and `BACKEND_API_URL` is `APP_URL/api/v1`.
  - Both sides' scripts must say `steps=standard`. Their `install` runs in phases (`ROINTA_PHASES`): both requires,
    the one update, the backend's installer, then the frontend's.
  - The frontend's `o-bases:install` reads its realtime key from the host's own `.env`.
  - The frontend runs no `migrate`: the kit's `0001_01_01_*` migrations would build the tables `x-bases:migrate` has
    already built.
  - No hand-off: the server scripts provision one side each.
  - The serve line is `x-bases:serve --workers=8`: one Octane serves the pages and the API they call.
- **The side is asked:** its default comes from the host (a React kit requiring a `kx-*` is standalone) or from its
  folder's name. A laravel/laravel host is a backend without a question.
- **Artisan:** the repository is now also a Laravel package, `rointa/installer`.
  - `php artisan rointa:install <app>` and `php artisan rointa:upgrade` run `install.sh` with bash for the app they
    run in.
  - The script runs from a temporary copy, since `composer update` replaces `vendor/`.
  - The host's `.env` keys are taken out of the child's environment.
  - On Windows, bash is Git Bash.
  - `--set=KEY=VALUE` is a new alias of `--env=KEY=VALUE`, because artisan takes every `--env*` option as its own.
- **Prerequisites first, and optional:**
  - they are checked right after the side, before any question about the app;
  - what is missing is installed when chosen (asked: yes; `--skip-prerequisites`, `--install-prerequisites`);
  - on macOS and Windows, PHP and Composer now come from php.new (Herd Lite), whose folder is also searched;
  - declined, the run goes on while it can.
- **The GitHub token, first:** in prod it is asked right after the mode, before anything is read from GitHub.
  - Pressing enter takes the token already found: the host's `auth.json`, the old host's, or Composer's global auth.
  - GitHub then checks it (`/rate_limit`). A refused token stops the run with exit 2; GitHub out of reach only
    warns.
  - Before, the question came after the release, and Composer's global auth was read silently after the
    prerequisites.
- **Laravel held to the estate's:** the `laravel/framework` constraints of the app's base packages are read from the
  closure on disk (dev), or from the base packages' composer.json at the release's tag (prod).
  - An existing host whose Laravel misses them is refused before anything changes.
  - A backend made by the run uses `laravel/laravel:^<major>.0`.
  - The React kit, which has no releases, is checked once made.
- **Upgrades:** `--upgrade` (`rointa:upgrade`) installs a new release over an installed host.
  - Its side, mode, app, organization and estate come from the host's new `.rointa-install` record, which every
    successful run writes (nothing secret in it), or else from its composer.json.
  - The release is asked again. Testing mode defaults to the host's own.
- **GitHub organization:** `--github-org=NAME` (or `--app=<org>/<name>`) reads the repositories from another
  organization. The Composer vendor stays `rointa`.
- **Public README:** no private paths or domains; the blank-server steps download the script without a token.
- **MIT licence:** `LICENSE` (copyright Rointa) and `"license": "MIT"` in composer.json. The installer alone; the
  estate's packages stay proprietary.

## 2026-12-05: one command, `bash install.sh <app> <folder>`

- **One file for both sides:** `install.sh` replaces the twins `install-backend.sh` and `install-frontend.sh`, which
  stay as two-line wrappers (`--side=`). The side comes from the host (the blank React kit, or a `rointa/ko-*` require,
  is a frontend), or for a host still to make from its folder's name (`back*`, `api*` / `front*`, `web*`, `site*`,
  `www*`), else `--side`.
- **The host is made:** a missing or empty folder is made with the side's kit after "Go on" (`--create` /
  `--no-create`, asked: yes). Before, the run stopped and named the `create-project` command.
- **Standard steps:** an app whose script's `describe` says `steps=standard` and `env=<PREFIX>` is installed by the
  installer's own backend or frontend steps, generalised from kx-nexus' and ko-nexus' scripts. The eight
  orchestrators' scripts (nexus, ora, asfram, ngonbe) are now such manifests, so a new app needs no install logic.
- **The two sides find each other:** the other side's folder is the host's name with back and front swapped. The
  frontend reads the backend's `.env` (found beside the host, in Herd's parked folders or among its links) for the
  API's address, the realtime key, testing mode, the name and the locales. The backend gets `--demo`.
- **Herd (dev):** a host whose folder is not parked is linked (`herd link`). On Windows, a `.test` name missing from
  the hosts file is added after the install through an elevated PowerShell (`--hosts-entry` / `--no-hosts-entry`,
  asked: yes).
- **Positional arguments:** `<app>` then `<host folder>`, beside `--app` and `--host`. The dev estate defaults to the
  one holding the installer.
- **New in the contract's environment:** `ROINTA_HERD`, `ROINTA_INSTALLER`, `ROINTA_APP_TITLE`, `ROINTA_APP_ENV`.

## 2026-11-28: the React kit with its own login is refused

- **The check:** `install-frontend.sh` stops with exit 2 on a host made from `laravel/react-starter-kit` (its
  composer.json's name, or `laravel/fortify` in its require). The message names the command for the blank kit.
- **Why:** that kit signs people in on its own (Fortify, its settings pages and dashboard), while the estate's
  frontends sign in through the backend. The app's install also empties `routes/web.php`, so the kit's settings pages
  then import Wayfinder routes that no longer exist, and `npm run build` fails ("Could not load
  /resources/js/routes/profile"). Before, the host was only checked for `resources/js/app.tsx`, which both kits have.

## 2026-11-28: the host's post-update scripts are off during the install

- **The failure:** in a run on a fresh blank React kit, the resolution finished, then the kit's `post-update-cmd`
  (`php artisan boost:update`) failed because Boost was not set up yet, and the install rolled back.
- **The fix:** `ROINTA_UPDATE_ARGS` now always includes `--no-scripts`. The new `ROINTA_DUMP_ARGS` (prod:
  `--no-dev --optimize`) is for the `composer dump-autoload` the app's script runs right after the update, which runs
  `package:discover`.
- **An old copy stops in dev:** a copy of the script that differs from the estate's `installer/install-<side>.sh`, such
  as one copied into the host earlier, stops with exit 2 and names the current one to run. In prod there is no estate
  to hold it to, so the copy just runs.
- **Windows: npm started by a quoted name.**
  - **The problem:** on this machine's Windows (10.0.26300), cmd.exe gives a batch file started as `""npm" …"` the
    current folder as its own (`%~dp0`). That quoted form is how cross-spawn, and so the shadcn CLI, starts npm. Its
    `npm.cmd` then looks for npm in the host's `node_modules`, and `o-display:install`'s `shadcn add` failed with
    "Cannot find module …\node_modules\npm\bin\npm-cli.js". The same happens from PowerShell and with Program Files'
    Node.
  - **The workaround:** the installer tests cmd.exe once. Where it does this, an `npm.cmd` and `npx.cmd` naming
    Node and npm by their full paths go first on the PATH, in the run's work folder and for that run alone. Elsewhere
    nothing changes.

## 2026-11-28: one resolution with the hand-off

- **The hand-off's runtime:** with the hand-off, the server script's runtime packages (`SERVER_REQUIRES`, plus
  RoadRunner's when `OCTANE_SERVER=roadrunner`) are required in the app's one resolution.
- **`ROINTA_RESOLVED=yes`:** the hand-off passes it, so the server script resolves nothing again. Before, it ran its
  own `composer require --with-all-dependencies`, a second resolution.

## 2026-11-28: generic install scripts

- **`install-backend.sh`** and **`install-frontend.sh`**: the estate's two generic host installers, twins that differ
  in their `SIDE` line alone. One standalone file each, run inside a fresh Laravel host (`laravel/laravel`, or the
  blank React kit). They need no rointa package or `vendor/`.
  - They own everything that is not an app's: the prerequisites (apt on Linux; Herd's PHP, `composer.phar` and nvm's
    Node on Windows and macOS, which are reported, never installed), the mode, the app's choice (`--app=<name>` by the
    kx-/ko- rule, or `--script=<path|url>`), the estate's access (dev: one symlinked `<estate>/*` path repository;
    prod: one VCS repository per package the app lists, the token through `composer config --auth`), the Laravel
    upgrade (`--from=<old host>`: `.env`, `auth.json`, `public/brand`, data and packages carried, the old host never
    written to), the rollback (composer.json, composer.lock, `.env` and `auth.json` restored), the summary, and the
    prod hand-off to the side's Ubuntu server script with `APP_PACKAGE`.
  - The app's script (`<package>/scripts/install-host.sh`) is read from the estate in dev, and fetched from
    github.com/rointa at the release's tag in prod (the token in a header, never a URL nor git's config). It is run
    through a small contract: `describe`, `help`, `configure`, `install`, `ROINTA_*` variables, report lines, and exit
    codes 0/1/2/3.
  - `--prerequisites-only` prepares a blank server before the host exists.
  - README: getting the scripts (clone, or one file with the token in a header), usage, the contract, a new app.
- `.gitattributes`: `*.sh` checked out with LF.
