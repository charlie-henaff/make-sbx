# Make SBX

A simple starting point to set up `sbx` environments with `make` for your future projects without reconfiguring everything each time.

```ansi
[33mEnvironment & Policy[0m
  agents             List configured sandboxes from .env
  status             Show sandbox and policy status
  rm                 Remove configured sandboxes (or one target: make rm <name>)

[36mAgent Execution[0m
  stop               Stop all configured sandboxes
  sbx                Open the sbx interactive interface

  [1;34m[claude][0m
    run claude         Launch claude sandbox
    bash claude        Open bash in claude sandbox

  [1;34m[codex][0m
    run codex          Launch codex sandbox
    bash codex         Open bash in codex sandbox

[32mHelp[0m
  help               Display this help message
```

## Requirements

- **Docker Sandboxes (`sbx`)**: install the `sbx` CLI using the [Docker Sandboxes installation guide](https://docs.docker.com/ai/sandboxes/install/).
- **GNU Make (`make`)**: available by default on most Unix-like systems; see the [GNU Make project page and manual](https://www.gnu.org/software/make/) for download and setup details.

## Setting Up Your Configuration

Copy `.env.example` to `.env`. Each sandbox is defined using a `SBX_<NAME>_*` prefix, allowing you to configure the target agent, local workspace path, allowed network hosts, mounted directories, ports, and environment variables.

All supported variables and examples are documented directly inside `.env.example`.

## Network Policy & Proxy Inspection

The default policy preset is `deny-all`. Because local `sbx` environments do not yet support scoping a baseline policy to a single sandbox (unlike `sbx` cloud), this `deny-all` rule is initialized globally across your entire local `sbx` environment, blocking all outbound traffic.

Depending on the agent, Docker Sandboxes may still pre-configure default allowed hosts (e.g., `api.anthropic.com` for Claude), which you can block afterward if needed.

To manage allowed endpoints, including blocking those default hosts or approving new local and external ones, open the interactive interface (`make sbx`), switch to the **Network** tab (`n`), and keep only the connections you trust.

## Running Your Agents

Run `make` to list the runnable agents under the ***agent execution*** section, then run the one you need.
