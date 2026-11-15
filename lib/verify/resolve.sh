#!/usr/bin/env bash
# shellcheck shell=bash
# Module resolution shared by kit-info health and the verify driver (core-verify R19). Sourced; defines a function
# only and has no side effects.
#   av_module_path <entry>  prints where a VERIFY_STACKS or FORMATTERS entry points: a bare name is
#                           $CORE_HOME/lib/stacks/<name>.sh; anything with a / is a path (the adapter has already
#                           expanded @KIT@ and @CORE@), printed as given. Needs CORE_HOME for bare names.
av_module_path() {
  local e=${1:-}
  if [[ "$e" == */* ]]; then printf '%s\n' "$e"
  else printf '%s\n' "${CORE_HOME:?CORE_HOME is not set}/lib/stacks/$e.sh"; fi
}
