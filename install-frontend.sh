#!/usr/bin/env bash
# rointa/installer: the frontend's former name, kept for the commands and documents that still use it. install.sh does
# the work: `bash install-frontend.sh --app=<app>` is `bash install.sh <app> --side=frontend` (same options).
exec bash "$(cd "$(dirname "$0")" && pwd)/install.sh" --side=frontend "$@"
