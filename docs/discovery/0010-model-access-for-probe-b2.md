---
title: "Model access for probe B2"
status: in-progress
date: 2026-12-01
---

# Model access for probe B2

## Problem

Probe B2 (note 0002 §7.2) runs a hand-wired prototype against real models: a small task set as a hand-wired graph, and as the same model in a native tool loop. That needs model access: a key, a way to reach each model, and a choice of models. This note records an experiment on 1 December 2026 that established access through the department's AI gateway, and what is still open before B2 can choose its models.

## What we've covered

### Access works, through two gateways

The project has a gateway subscription key and project name in its local settings file. Calls need two gateways, each held in its own variable:

| | `APIM_AZ_URL` (Azure) | `APIM_AWS_URL` (AWS) |
|---|---|---|
| Used for | the Azure AD token scope, and all non-Claude models | Claude models only |
| Request path | `{gateway}/{project}/{deployment}/chat/completions?api-version=2024-10-21` | `{gateway}/{project}/{deployment}/bedrock/v1/messages` |
| Request format | OpenAI chat completions | Anthropic Messages (Bedrock behind the gateway) |
| Client used | `communitiesuk/aaai_apim_connector`'s `call_llm_api` | the `anthropic` SDK |

Every request carries the same two credentials: an Azure AD bearer token from `az account get-access-token`, scoped `api://<host of APIM_AZ_URL>/.default`, and the subscription key in `Ocp-Apim-Subscription-Key`. The AWS gateway accepts the token scoped from the Azure host.

### Results

One call per deployment, `max_tokens=10`, asking for the single word "ok". The Haiku deployment was used for Claude, and the Luna deployment for GPT:

| Request | Result |
|---|---|
| Claude (Haiku), AWS gateway, Bedrock path | OK, repeatable |
| GPT (Luna), Azure gateway, OpenAI path | OK, repeatable |
| Claude, AWS gateway, made-up subscription key | 401: the gateway checks the key |
| Claude, Azure gateway, Bedrock path | 500 after authentication (activity IDs `9435c887-3b1d-4843-b39b-6e7ef5d48e0c`, `31708ac7-97fa-45b0-9872-911404124309`) |
| Claude, Azure gateway, OpenAI path | 404 |
| Token scoped from the AWS host | refused by the Azure CLI |

A Claude model sent to the Azure gateway fails with a 500 rather than a 404, which made the early diagnosis harder.

### The connector covers only half of it

`aaai_apim_connector` assumes a single gateway: `APIM_BASE_URL` is used both for requests and for the token scope, and `call_llm_api` builds only OpenAI chat-completions requests. It can fetch the token and call GPT models, but it can't call Claude. The working Claude call follows `communitiesuk/localai-local-transcribe`'s `common/llm/adapters/bedrock_apim.py`. This is raised as a seed on the connector: `communitiesuk/aaai_apim_connector#2`.

Two other things tripped the experiment and are worth knowing:
- a gateway URL without `https://` fails to connect, and also makes the connector derive the token scope from its default host, silently;
- the connector's token function, `_get_access_token`, is private, so code that reuses it (as the appendix does) may break when the connector changes.

### Models available

Through the project's subscription:

| Family | Models | Gateway |
|---|---|---|
| GPT-5.6 | Luna, Sol, Terra | Azure |
| GPT-6 | Luna, Sol, Luna-decisions | Azure |
| Claude | Opus 5, Sonnet 5, Haiku 4.5 | AWS |

Only Haiku 4.5 and one Luna were tested.

## Open questions

- **Which models does B2 use?** Earlier thinking recommended two sizes of one family, so that model size can be separated from the effects B2 isolates. All three families offer more than one size. Is one family enough, or does B2 need two, to tell "models collapse under CCA conditions" apart from "this family does"? If two, is it two GPT generations, or GPT and Claude?
- **Which Luna was tested?** GPT-5.6 and GPT-6 both have a Luna. The deployment variable names one, but this note doesn't record which. What separates Luna-decisions from Luna?
- **Do the features B2 compares pass through the gateways?** B2 sets tool suggestion through an output schema against native tool calling. Neither structured output (`response_format` on the OpenAI path, a schema'd tool on the Anthropic path) nor native tool calling has been tried through either gateway. The single-word test shows nothing about them.
- **Is the rate cap compatible with B2's volume?** The connector documents a per-subscription cap: only a few rapid sequential calls, then 403. B2 runs a task set under several conditions, in two arrangements. How many calls is that, and what spacing does the cap force?
- **Is the test gateway acceptable for B2?** Both gateways are test endpoints. Are they stable enough, and is their use for an experiment like B2 permitted?
- **Through the connector, or around it?** If the connector takes up the seed, B2 could use it for both families. Otherwise B2 calls both SDKs directly, as the appendix does for Claude.
- **How are deployment IDs named?** The settings file holds two deployment variables. B2 needs one per model it uses. The names, and the Claude/GPT routing, should follow whatever the connector settles on.

## Next steps

- Decide B2's models: one family in two sizes, or two families. Then add their deployment IDs to the settings file.
- Run a structured-output call and a native tool call through each gateway for the chosen models.
- Ask the gateway team about the rate cap and test-gateway use, and why a Claude model on the Azure gateway gives a 500 rather than a 404.
- Follow `aaai_apim_connector#2`.

## Appendix: the check script

The script used for the final runs. It loads the settings file itself, prints no value from it (deployments and gateways are named by variable only, and every loaded value is scrubbed from output), and sends one request per deployment. Run it with `uv run check_key.py --claude APIM_HAIKU_DEPLOYMENT_ID --gpt APIM_LUNA_DEPLOYMENT_ID`; `--bogus-key` sends a made-up key as a control.

```python
# /// script
# requires-python = ">=3.11"
# dependencies = [
#     "anthropic>=0.40.0",
#     "python-dotenv>=1.0.0",
#     "apim-connector @ git+https://github.com/communitiesuk/aaai_apim_connector",
# ]
# ///
"""Check that eshr's gateway settings work, with one call per deployment.

Loads the dotenv file nearest the working directory (in a worktree, its own
copy) itself and never prints any value it sets: deployments are named by
variable only, and every loaded value is scrubbed from all output.

Routing:
- Auth: the Azure AD token is fetched by communitiesuk/aaai_apim_connector,
  scoped from APIM_AZ_URL's host, and sent with every request.
- GPT deployments: APIM_AZ_URL, via the connector's call_llm_api, at
  {APIM_AZ_URL}/{project}/{deployment}/chat/completions.
- Claude deployments: APIM_AWS_URL, via the Anthropic SDK, at
  {APIM_AWS_URL}/{project}/{deployment}/bedrock/v1/messages, as
  communitiesuk/localai-local-transcribe's bedrock_apim adapter calls it;
  the connector cannot make this call.

No retries on Claude calls. The connector's OpenAI client keeps the OpenAI
SDK's default of two retries on connection and server errors. Requests are
spaced out, as the gateway caps rapid calls.

Usage: uv run check_key.py [--bogus-key] [--claude VARIABLE]... [--gpt VARIABLE]...
"""

import argparse
import os
import sys
import time
from urllib.parse import urlparse

from dotenv import dotenv_values, find_dotenv

DEFAULT_PROJECT = "eshr"
SPACING_SECONDS = 2
PROMPT = "Reply with the single word: ok"


def with_scheme(url: str) -> str:
    url = url.rstrip("/")
    return url if "://" in url else f"https://{url}"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--claude", action="append", default=[], metavar="VARIABLE")
    parser.add_argument("--gpt", action="append", default=[], metavar="VARIABLE")
    # A made-up subscription key, as a control: a 401 for it shows that the
    # gateway checks the key before any other error the real key gets.
    parser.add_argument("--bogus-key", action="store_true")
    args = parser.parse_args()

    path = find_dotenv(usecwd=True)
    print(f"settings file: {path or 'none found'}")
    values = {k: v for k, v in dotenv_values(path).items() if v} if path else {}
    secrets = [v for v in values.values() if len(v) >= 4]

    def scrub(text: str) -> str:
        for secret in sorted(secrets, key=len, reverse=True):
            text = text.replace(secret, "***")
        return text

    def describe(exc: BaseException) -> str:
        parts = [f"{type(exc).__name__}: {scrub(str(exc)).splitlines()[0][:300]}"]
        cause = exc.__cause__ or exc.__context__
        while cause is not None:
            parts.append(f"caused by {type(cause).__name__}: {scrub(str(cause)).splitlines()[0][:200]}")
            cause = cause.__cause__ or cause.__context__
        return "; ".join(parts)

    missing = [v for v in ["APIM_SUBSCRIPTION_KEY", "APIM_AZ_URL"] + (["APIM_AWS_URL"] if args.claude else [])
               if v not in values]
    if missing:
        print(f"NOT SET: {', '.join(missing)}")
        return 2
    key = "0" * 32 if args.bogus_key else values["APIM_SUBSCRIPTION_KEY"]
    print("subscription key: " + ("REPLACED with a made-up key (control run)" if args.bogus_key else "set"))
    project = values.get("APIM_PROJECT_NAME") or DEFAULT_PROJECT
    az_url = with_scheme(values["APIM_AZ_URL"])
    aws_url = with_scheme(values["APIM_AWS_URL"]) if "APIM_AWS_URL" in values else None
    scope = f"api://{urlparse(az_url).netloc}/.default"
    secrets += [az_url, scope] + ([aws_url] if aws_url else [])

    os.environ.update({"APIM_BASE_URL": az_url, "APIM_PROJECT_NAME": project,
                       "APIM_SUBSCRIPTION_KEY": key, "APIM_TOKEN_SCOPE": scope})
    from anthropic import Anthropic
    from apim_connector import call_llm_api
    from apim_connector.client import _get_access_token

    try:
        token = _get_access_token()
    except Exception as exc:  # no traceback: it would print the scope
        print(f"azure token (scoped from APIM_AZ_URL): FAILED: {describe(exc)}")
        return 1
    secrets.append(token)
    print("azure token (scoped from APIM_AZ_URL): obtained")

    calls = [("claude", v) for v in args.claude] + [("gpt", v) for v in args.gpt]
    failures = 0
    for i, (kind, variable) in enumerate(calls):
        deployment = values.get(variable)
        if not deployment:
            print(f"{variable}: NOT SET")
            failures += 1
            continue
        if i:
            time.sleep(SPACING_SECONDS)
        try:
            if kind == "claude":
                where = "APIM_AWS_URL, Bedrock path"
                client = Anthropic(
                    base_url=f"{aws_url}/{project}/{deployment}/bedrock",
                    auth_token=token,
                    default_headers={"Ocp-Apim-Subscription-Key": key},
                    max_retries=0,
                )
                message = client.messages.create(
                    model=deployment, max_tokens=10, messages=[{"role": "user", "content": PROMPT}],
                )
                reply = "".join(b.text for b in message.content if b.type == "text")
            else:
                where = "APIM_AZ_URL, OpenAI path"
                reply = call_llm_api(PROMPT, deployment_id=deployment, max_tokens=10)
            print(f"{variable} ({where}): OK, replied {scrub(reply.strip())!r}")
        except Exception as exc:
            print(f"{variable} ({where}): FAILED: {describe(exc)}")
            failures += 1
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
```
