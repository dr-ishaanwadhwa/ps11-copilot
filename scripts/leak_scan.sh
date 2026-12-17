#!/usr/bin/env bash
# Scan a docs folder for private-data patterns. Exits 1 if anything matches.
#
#   bash scripts/leak_scan.sh [DIR]        # DIR defaults to docs/research
#   LEAK_DENYLIST=/path/to/list bash scripts/leak_scan.sh
#
# LEAK_DENYLIST: optional file, one extended regex per line (case-insensitive);
# blank lines and lines starting with # are ignored. Keep it OUT of the repo.
# Works with bash 3.2 and the BSD/GNU grep found on macOS and Linux.

set -u
DIR="${1:-docs/research}"
status=0

if [ ! -d "$DIR" ]; then
  echo "leak_scan: directory not found: $DIR" >&2
  exit 2
fi

# name|flags|extended-regex   (flags: w = whole-word match, i = ignore case)
PATTERNS='email||[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+
upi_handle||[A-Za-z0-9._-]{2,}@[A-Za-z][A-Za-z0-9]{1,}
phone_in||(\+?91[ -]?)?[6-9][0-9]{4}[ -]?[0-9]{5}
phone_intl||\+[0-9]{1,3}[ -]?[0-9(][0-9 ()-]{7,}
phone_grouped||\(?[0-9]{3}\)?[ -][0-9]{3}[ -][0-9]{4}
gstin||[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]
pan|w|[A-Z]{5}[0-9]{4}[A-Z]
ifsc|w|[A-Z]{4}0[A-Z0-9]{6}
account_like_digits||[0-9]{9,18}
secret_prefix||(AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|xox[abp]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{30,})
private_key||-----BEGIN [A-Z ]*PRIVATE KEY-----
url_or_host||(https?|ftp|ssh)://|[A-Za-z0-9-]+\.(internal|local|corp|lan)([^A-Za-z0-9]|$)
raw_html_or_image||<(html|body|script|iframe|img)[ >]|!\[[^]]*\]\([^)]*\.(png|jpe?g|gif|webp)\)'

echo "leak_scan: scanning $DIR"
oldifs="$IFS"
IFS='
'
for line in $PATTERNS; do
  name="${line%%|*}"; rest="${line#*|}"
  flags="${rest%%|*}"; regex="${rest#*|}"
  opts="-rnIE"
  case "$flags" in *w*) opts="${opts}w" ;; esac
  case "$flags" in *i*) opts="${opts}i" ;; esac
  out=$(grep $opts -e "$regex" "$DIR" 2>/dev/null)
  if [ -n "$out" ]; then
    echo "FAIL [$name]"
    echo "$out" | sed 's/^/    /'
    status=1
  else
    echo "ok   [$name]"
  fi
done
IFS="$oldifs"

if [ -n "${LEAK_DENYLIST:-}" ]; then
  if [ ! -f "$LEAK_DENYLIST" ]; then
    echo "leak_scan: LEAK_DENYLIST file not found: $LEAK_DENYLIST" >&2
    exit 2
  fi
  n=0
  hits=0
  while IFS= read -r term || [ -n "$term" ]; do
    case "$term" in ''|'#'*) continue ;; esac
    n=$((n + 1))
    out=$(grep -rnIiE -e "$term" "$DIR" 2>/dev/null)
    if [ -n "$out" ]; then
      hits=$((hits + 1))
      echo "FAIL [denylist entry #$n]"   # the term itself is not echoed
      echo "$out" | sed 's/^/    /'
      status=1
    fi
  done < "$LEAK_DENYLIST"
  echo "denylist: $n entries checked, $hits matched"
else
  echo "denylist: none supplied (set LEAK_DENYLIST to a private file)"
fi

if [ "$status" -eq 0 ]; then echo "leak_scan: CLEAN"; else echo "leak_scan: LEAKS FOUND"; fi
exit "$status"
