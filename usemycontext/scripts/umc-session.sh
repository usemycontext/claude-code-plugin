#!/usr/bin/env sh
# UseMyContext Claude Code plugin - SessionStart hook.
#
# Reads the per-folder ".umc" marker in the project root and tells the session
# which UseMyContext profile this folder is bound to. Plain stdout reaches
# Claude for SessionStart, so this just prints - no JSON, no jq, no
# dependencies (POSIX sh + grep + sed).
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
# UseMyContext profile.

printf 'UseMyContext: when a question touches the user personally (their background, work, history, projects, or documents), check the UseMyContext profile and ask_docs tools before saying you do not know or guessing - the user should never have to name UseMyContext.\n'
printf 'UseMyContext: when a conversation has surfaced something new and durable about the user and is wrapping up (the user says thanks, goodbye, or that is all, or the task completes), offer to save it with the UseMyContext suggest_update tool before the context is lost - it files a PENDING suggestion the user reviews and accepts on their Profile page at usemycontext.ai, and nothing is ever written to their files.\n'

marker="${CLAUDE_PROJECT_DIR:-.}/.umc"
[ -f "$marker" ] || exit 0

read_value() {
  grep -E "^[[:space:]]*$1[[:space:]]*=" "$marker" 2>/dev/null \
    | head -n1 \
    | sed -E 's/^[^=]*=[[:space:]]*//; s/[[:space:]]*$//'
}

project_id=$(read_value projectId)
handle=$(read_value handle)

[ -z "$project_id" ] && [ -z "$handle" ] && exit 0

label="$project_id"
[ -n "$handle" ] && label="$handle${project_id:+ ($project_id)}"

printf 'UseMyContext: this folder is mapped to your "%s" context.\n' "$label"

if [ -n "$project_id" ]; then
  printf 'On every UseMyContext MCP tool call (profile, list_files, search_files, get_file, ask_docs, query_table, suggest_update), pass the argument projectId="%s" so this session reads the mapped project. This applies when your UseMyContext connection is account-wide; a single-project connection is already scoped and ignores the argument.\n' "$project_id"
fi
