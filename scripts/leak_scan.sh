#!/usr/bin/env bash
# Scan a docs folder for private-data patterns.
#
#   bash scripts/leak_scan.sh [DIR]        # DIR defaults to docs/research
#   LEAK_DENYLIST=/path/to/list bash scripts/leak_scan.sh
#
# Exit codes: 0 = clean, 1 = pattern hit, 2 = scan could not be completed
# (fail closed: a missing/empty/unreadable target, a non-text file, an invalid
# or unreadable denylist, or any grep error is never reported as clean).
#
# Output is PUBLIC-LOG SAFE: it prints only file:line and the detector name,
# never the matched text, and never a denylist entry or its regex.
#
# LEAK_DENYLIST: optional file, one FIXED STRING per line (case-insensitive, no
# regex, no globbing: '*' or '[ab]' are matched literally); blank lines and lines
# starting with # are ignored. Keep it OUT of the repo.
# Works with bash 3.2 and the BSD/GNU grep found on macOS and Linux.

set -u
set -f   # no pathname expansion anywhere: patterns contain * and [ ]
DIR="${1:-docs/research}"
status=0
errors=0

fail_error() { echo "ERROR: $1" >&2; errors=$((errors + 1)); }

if [ ! -d "$DIR" ]; then
  echo "ERROR: scan target is not a directory" >&2
  exit 2
fi
if [ -z "$(find "$DIR" -type f 2>/dev/null | head -n 1)" ]; then
  echo "ERROR: scan target contains no files" >&2
  exit 2
fi
# Plain markdown only: refuse other extensions, and refuse any .md that contains
# NUL bytes or invalid UTF-8 (grep would treat those as binary and skip them).
nontext=$(find "$DIR" -type f ! -name '*.md' 2>/dev/null | head -n 5)
if [ -n "$nontext" ]; then
  echo "ERROR: non-markdown file(s) in scan target cannot be scanned:" >&2
  echo "$nontext" | sed 's/^/    /' >&2
  exit 2
fi
if ! command -v iconv >/dev/null 2>&1; then
  echo "ERROR: iconv is required to validate scan input" >&2
  exit 2
fi
badfiles=""
while IFS= read -r f; do
  if ! tr -d '\000' < "$f" | cmp -s - "$f" || ! iconv -f UTF-8 -t UTF-8 < "$f" >/dev/null 2>&1; then
    badfiles="$badfiles
$f"
  fi
done <<EOT
$(find "$DIR" -type f -name '*.md' 2>/dev/null)
EOT
if [ -n "$badfiles" ]; then
  echo "ERROR: file(s) contain NUL bytes or invalid UTF-8 and cannot be scanned reliably:$badfiles" >&2
  exit 2
fi

# Run grep; set GREP_RC (0 hit, 1 none, >=2 error) and GREP_LOC (file:line only).
TMP=$(mktemp "${TMPDIR:-/tmp}/leak_scan.XXXXXX") || { echo "ERROR: mktemp failed" >&2; exit 2; }
trap 'rm -f "$TMP"' EXIT
run_grep() { # opts regex
  grep "$1" -e "$2" "$DIR" > "$TMP" 2>/dev/null
  GREP_RC=$?
  GREP_LOC=""
  if [ "$GREP_RC" -eq 0 ]; then GREP_LOC=$(awk -F: '{print $1 ":" $2}' "$TMP"); fi
  : > "$TMP"   # matched text never lingers
}

# name|flags|extended-regex   (flags: w = whole-word match)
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

echo "leak_scan: scanning target directory"
oldifs="$IFS"
IFS='
'
for line in $PATTERNS; do
  name="${line%%|*}"; rest="${line#*|}"
  flags="${rest%%|*}"; regex="${rest#*|}"
  opts="-rnaE"
  case "$flags" in *w*) opts="${opts}w" ;; esac
  run_grep "$opts" "$regex"
  case "$GREP_RC" in
    0) echo "FAIL [$name] $(echo "$GREP_LOC" | wc -l | tr -d ' ') hit(s):"
       echo "$GREP_LOC" | sed 's/^/    /'
       status=1 ;;
    1) echo "ok   [$name]" ;;
    *) echo "ERROR [$name]: grep failed (exit $GREP_RC)" >&2; errors=$((errors + 1)) ;;
  esac
done
IFS="$oldifs"

if [ -n "${LEAK_DENYLIST:-}" ]; then
  if [ ! -f "$LEAK_DENYLIST" ] || [ ! -r "$LEAK_DENYLIST" ]; then
    echo "ERROR: LEAK_DENYLIST is set but the file is missing or unreadable" >&2
    exit 2
  fi
  n=0; hits=0
  # Read the list line by line (IFS= read -r): no word splitting, no globbing.
  while IFS= read -r term || [ -n "$term" ]; do
    term=${term%$'\r'}
    case "$term" in ''|'#'*) continue ;; esac
    n=$((n + 1))
    run_grep "-rnaiF" "$term"   # -F: the entry is a literal string, never a regex
    case "$GREP_RC" in
      0) hits=$((hits + 1))
         echo "FAIL [denylist entry #$n] $(echo "$GREP_LOC" | wc -l | tr -d ' ') hit(s):"
         echo "$GREP_LOC" | sed 's/^/    /'
         status=1 ;;
      1) : ;;
      *) echo "ERROR [denylist entry #$n]: grep failure" >&2; errors=$((errors + 1)) ;;
    esac
  done < "$LEAK_DENYLIST" || { echo "ERROR: cannot read denylist" >&2; exit 2; }
  if [ "$n" -eq 0 ]; then
    echo "ERROR: LEAK_DENYLIST has no usable entries" >&2
    errors=$((errors + 1))
  fi
  echo "denylist: $n entries checked, $hits matched"
else
  echo "denylist: none supplied (set LEAK_DENYLIST to a private file)"
fi

if [ "$errors" -gt 0 ]; then echo "leak_scan: INCOMPLETE ($errors error(s)); treating as failure"; exit 2; fi
if [ "$status" -eq 0 ]; then echo "leak_scan: CLEAN"; else echo "leak_scan: LEAKS FOUND"; fi
exit "$status"
