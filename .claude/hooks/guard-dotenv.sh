#!/usr/bin/env bash
# PreToolUse hook: refuse any tool call that touches .env, and say why.
input=$(cat)
target=$(jq -r '[.tool_input.file_path, .tool_input.path, .tool_input.command, .tool_input.pattern] | map(select(. != null)) | join(" ")' <<<"$input")
# Drop the allowed template name, then look for .env as a whole word (not .venv, not foo.envrc).
if sed 's/\.env\.example//g' <<<"$target" | grep -Eq '(^|[^A-Za-z0-9_])\.env([^A-Za-z0-9_]|$)'; then
  jq -n '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny",
    permissionDecisionReason: "STOP: this touches .env. It holds an API key that must never enter a transcript. Do not try another way to read, print, grep, source or diff it, and do not echo the variables it sets. Code that needs the key loads it itself without printing it. If you think you need what is in it, ask the user."}}'
fi
exit 0
