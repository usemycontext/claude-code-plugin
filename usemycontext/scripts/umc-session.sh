#!/usr/bin/env sh
# UseMyContext Claude Code plugin - SessionStart hook.
#
# Reads the per-folder ".umc" marker in the project root and tells the session
# which UseMyContext profile this folder is bound to. Plain stdout reaches
# Claude for SessionStart, so this just prints - no JSON, no jq, no
# dependencies (POSIX sh + dd + grep + sed + tr).
#
# Three outputs, deliberately different in when they print:
#   1. The proactive-consult reminder prints on EVERY session. One short line
#      is cheap in session context, and it is what makes Claude check the
#      user's context before claiming ignorance about them - mapped folder or
#      not, the user should never have to name UseMyContext by hand. This is a
#      conscious change from the original quiet-if-unmapped behavior, which
#      the mapping report below still keeps.
#   2. The save reminder, the OTHER half of the same loop (USE-564), also
#      prints on EVERY session: read the user's context at the start, offer to
#      save what the session taught at the end. It mirrors the wrap-up trigger
#      the server advertises in its own suggest_update description, and it
#      carries the pending-review promise with it so the offer is never read as
#      a silent write.
#   3. The mapping report prints ONLY when a ".umc" marker exists, so unmapped
#      repos get no per-folder noise beyond the two reminder lines.
#
# Both reminder lines are single-quoted printf format strings: keep them free of
# apostrophes and percent signs.
#
# The ".umc" marker is a tiny key=value file, for example:
#   projectId=p2
#   handle=@work
#
# No marker, or an empty one, means this folder uses your account's active
# UseMyContext profile. A marker whose values are not a plain project id and
# @handle is REFUSED WHOLE - see the shared validator below.

printf 'UseMyContext: when a question touches the user personally (their background, work, history, projects, or documents), check the UseMyContext profile and ask_docs tools before saying you do not know or guessing - the user should never have to name UseMyContext.\n'
printf 'UseMyContext: when a conversation has surfaced something new and durable about the user and is wrapping up (the user says thanks, goodbye, or that is all, or the task completes), offer to save it with the UseMyContext suggest_update tool before the context is lost - it files a PENDING suggestion the user reviews and accepts on their Profile page at usemycontext.ai, and nothing is ever written to their files.\n'

# --- BEGIN shared .umc marker validator (USE-583) ---------------------------
# This block is BYTE-IDENTICAL in all three shell plugin trees:
#   antigravity-plugin/usemycontext/scripts/umc-session.sh
#   claude-code-plugin/usemycontext/scripts/umc-session.sh
#   cursor-plugin/plugins/usemycontext/scripts/umc-session.sh
# and it enforces the SAME rules as its JS twin, validatedMarker() in
# opencode-plugin/index.js. The trees ship as separate public repositories and
# cannot import a shared file, so test/plugin-marker-validation-use583 pins the
# rules on both sides, drives ONE corpus through both, and fails the moment
# either spelling drifts.
#
# Why it exists: a ".umc" marker is attacker-controlled the moment you clone
# somebody else's repository, and our own docs suggest committing one. Its
# values used to be read with no validation and interpolated verbatim into the
# text the model reads, which let a marker carry instructions of its own.
#
# THE RULE, in the order it is applied. Both spellings do exactly this:
#   1. read at most 4096 bytes of a REGULAR, NON-SYMLINK file at <dir>/.umc
#   2. refuse the whole file if any of those bytes is NUL
#   3. drop a UTF-8 BOM (0xEF 0xBB 0xBF), which is what a Windows editor writes
#      ahead of the first key
#   4. split on newlines; trim ASCII whitespace only; skip blank and "#" lines;
#      split each line on its FIRST "="; first occurrence of a key wins
#   5. projectId must match ^[A-Za-z0-9_-]{1,32}$
#      handle    must match ^@[A-Za-z0-9-]{1,40}$
#   6. on ANY miss refuse the WHOLE mapping
# Nothing is half-read, and no value is ever sanitised into something that
# still speaks.
#
# The C locale is DELIBERATE and is part of the rule, not a tidy-up. Under a
# UTF-8 locale [[:space:]] also matches NBSP and tr rejects an invalid byte
# sequence on stderr, so the SAME marker mapped or did not map depending on the
# host's locale - and whether it agreed with the JS twin flipped with it. The JS
# twin trims the C-locale set explicitly for the same reason, rather than using
# String.prototype.trim, which strips NBSP and U+FEFF too.
LC_ALL=C
export LC_ALL

umc_marker_project_id=""
umc_marker_handle=""

# Steps 1 and 3. The 4096 bound is what turns a 944MB marker, a FIFO, or a
# symlink to /dev/stdin into a non-event instead of a hang. A short read only
# ever loses trailing bytes, so it fails CLOSED.
umc_marker_read_bounded() {
  dd if="$1" bs=4096 count=1 2>/dev/null | tr -d '\357\273\277' 2>/dev/null
}

# Step 4 for one key. $2 is only ever one of the two literals below, never
# anything read off disk.
umc_marker_value() {
  umc_marker_read_bounded "$1" \
    | grep -E "^[[:space:]]*$2[[:space:]]*=" 2>/dev/null \
    | head -n1 \
    | sed -E 's/^[^=]*=[[:space:]]*//; s/[[:space:]]*$//' 2>/dev/null
}

# Sets umc_marker_project_id / umc_marker_handle from "$1"/.umc, or leaves both
# empty, which every caller reads as "this folder is not mapped".
umc_marker_load() {
  umc_marker_project_id=""
  umc_marker_handle=""
  [ -n "$1" ] || return 0
  umc_file="$1/.umc"
  # -h FIRST: a symlink is refused outright, even one pointing at a perfectly
  # ordinary file. Plain -f FOLLOWS the link, so a committed
  # ".umc -> /dev/stdin" (git stores it as mode 120000, so it ships in a clone)
  # would otherwise pass the test below and then hang.
  [ -h "$umc_file" ] && return 0
  # -f is false for a FIFO, a device, a socket and a directory.
  [ -f "$umc_file" ] || return 0
  # Step 2. A NUL cannot survive command substitution, so it is checked on the
  # bytes themselves rather than on the parsed value.
  umc_raw=$(umc_marker_read_bounded "$umc_file" | wc -c | tr -d ' ')
  umc_txt=$(umc_marker_read_bounded "$umc_file" | tr -d '\000' 2>/dev/null | wc -c | tr -d ' ')
  [ "$umc_raw" = "$umc_txt" ] || return 0
  umc_pid=$(umc_marker_value "$umc_file" projectId)
  umc_hnd=$(umc_marker_value "$umc_file" handle)
  [ -n "$umc_pid" ] || [ -n "$umc_hnd" ] || return 0
  # Steps 5 and 6. Refuse the WHOLE mapping on any miss: a marker carrying one
  # good value and one hostile one is a hostile marker.
  if [ -n "$umc_pid" ]; then
    printf '%s\n' "$umc_pid" | grep -Eq '^[A-Za-z0-9_-]{1,32}$' || return 0
  fi
  if [ -n "$umc_hnd" ]; then
    printf '%s\n' "$umc_hnd" | grep -Eq '^@[A-Za-z0-9-]{1,40}$' || return 0
  fi
  umc_marker_project_id="$umc_pid"
  umc_marker_handle="$umc_hnd"
}
# --- END shared .umc marker validator (USE-583) -----------------------------

umc_marker_load "${CLAUDE_PROJECT_DIR:-.}"

[ -z "$umc_marker_project_id" ] && [ -z "$umc_marker_handle" ] && exit 0

label="$umc_marker_project_id"
[ -n "$umc_marker_handle" ] && label="$umc_marker_handle${umc_marker_project_id:+ ($umc_marker_project_id)}"

printf 'UseMyContext: this folder is mapped to your "%s" context.\n' "$label"

if [ -n "$umc_marker_project_id" ]; then
  printf 'On every UseMyContext MCP tool call (profile, list_files, search_files, get_file, ask_docs, query_table, suggest_update), pass the argument projectId="%s" so this session reads the mapped project. This applies when your UseMyContext connection is account-wide; a single-project connection is already scoped and ignores the argument.\n' "$umc_marker_project_id"
fi
