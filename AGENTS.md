

# Agent Rules <!-- tessl-managed -->

@.tessl/RULES.md follow the [instructions](.tessl/RULES.md)

## Secrets

- **Never read `.env`**, or any `.env.*` file other than `.env.example`, by any route: a file-reading tool, `cat`/`head`/`tail`/`less`, `grep`, `sed`, `awk`, `diff`, `source`, a script, or anything else. Never print, echo or log the variables it sets (`env`, `printenv`, `echo $ANTHROPIC_API_KEY`). The keys in it must never enter a transcript.
- Worktrees under `.worktrees/` get their own copy of `.env`. The same rule applies there.
- Code that needs a key loads it itself (for example with python-dotenv) and never prints it. To check a key is set, test only whether it is there: `[ -n "$ANTHROPIC_API_KEY" ] && echo set`.
- If a tool call that touches `.env` is refused, that is deliberate. Do not look for another way in; ask the user.
