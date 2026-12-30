#!/usr/bin/env bash
# Runs lint + simulation + parameter regression for every project folder.
set -u
fail=0
for d in */ ; do
  if [ -f "${d}Makefile" ]; then
    echo "=================== ${d} ==================="
    make -C "$d" lint     || { echo "LINT FAILED: $d"; fail=1; }
    make -C "$d" sim      || { echo "SIM FAILED: $d";  fail=1; }
    make -C "$d" regress  || { echo "REGRESS FAILED: $d"; fail=1; }
  fi
done
[ $fail -eq 0 ] && echo "ALL PROJECTS PASSED" || echo "SOME PROJECTS FAILED"
exit $fail
