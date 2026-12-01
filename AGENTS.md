

# Agent Rules <!-- tessl-managed -->

@.tessl/RULES.md follow the [instructions](.tessl/RULES.md)

## Secrets

- **Never read `.env`**, or any `.env.*` file other than `.env.example`, by any route: a file-reading tool, `cat`/`head`/`tail`/`less`, `grep`, `sed`, `awk`, `diff`, `source`, a script, or anything else. Never print, echo or log the variables it sets (`env`, `printenv`, `echo $ANTHROPIC_API_KEY`). The keys in it must never enter a transcript.
- Worktrees under `.worktrees/` get their own copy of `.env`. The same rule applies there.
- Code that needs a key loads it itself (for example with python-dotenv) and never prints it. To check a key is set, test only whether it is there: `[ -n "$ANTHROPIC_API_KEY" ] && echo set`.
- If a tool call that touches `.env` is refused, that is deliberate. Do not look for another way in; ask the user.

## Writing files and commit messages

- **Write file content with the file-writing tools (Write, Edit), not shell heredocs or `echo` redirects.** A guard hook refuses any shell command whose text mentions `.env`, so prose that names the file gets blocked when it travels inside a command, though nothing is being read. Content written with the file tools isn't checked that way. They also show the change as a file, keep the approval prompt short, keep the read-before-overwrite check, and avoid heredoc quoting traps (an unquoted `EOF` expands `$` and backticks).
- **Commit with `git commit -F <message file>`**, the message written first with the file tool. Keep the artefact trailers and `Co-Authored-By` together in the final paragraph, so git reads them as trailers.
- The same applies to other long text passed on the command line, such as `gh issue create` or `gh pr comment` bodies: write the text to a file, then pass it with `--body-file`.
