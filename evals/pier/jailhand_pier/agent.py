"""Pier agents for the jailhand evals.

ClaudeCodeBaseline: stock claude-code plus a git identity, so the agent can commit
(DeepSWE grades the commits; without an identity a run can end with an empty patch).

ClaudeCodeJailhand: the baseline plus the tools the skill needs (bwrap, socat, srt,
freehand), the skill itself, the setup files the skill expects, and the model
endpoint's host on the network allowlist.
"""
import base64
import io
import json
import os
import tarfile
from pathlib import Path
from urllib.parse import urlparse

from pier.agents.installed.claude_code import ClaudeCode
from pier.models.agent.install import InstallStep
from pier.models.agent.network import NetworkAllowlist

REPO = Path(__file__).resolve().parents[3]
SKILL_DIR = Path(os.environ.get("JAILHAND_SKILL_DIR", REPO / "skills" / "jailhand"))
SRT_VERSION = "0.0.83"

GIT_IDENTITY = (
    'git config --global user.name "eval agent" && '
    'git config --global user.email "agent@example.invalid"'
)

TOOLS = (
    "set -eu; export DEBIAN_FRONTEND=noninteractive; "
    "apt-get update -qq && apt-get install -y -qq --no-install-recommends "
    "bubblewrap socat ripgrep python3-pip ca-certificates >/dev/null; "
    "(command -v npm >/dev/null || apt-get install -y -qq nodejs npm >/dev/null); "
    f"npm install -g @anthropic-ai/sandbox-runtime@{SRT_VERSION} >/dev/null; "
    "pip install -q --break-system-packages freehand-ai 2>/dev/null || pip install -q freehand-ai; "
    "srt --version; freehand --version"
)


def _skill_install() -> str:
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        t.add(SKILL_DIR, arcname="jailhand")
    b64 = base64.b64encode(buf.getvalue()).decode()
    return f'mkdir -p "$HOME/.claude/skills" && echo {b64} | base64 -d | tar xz -C "$HOME/.claude/skills"'


def _setup_install() -> str:
    """What the jailhand-setup skill leaves on a machine, done here for the container.

    The env file holds no values: it passes on the variables given to the agent at run
    time (--ae), so no key is baked into the image.
    """
    host = urlparse(os.environ["JAILHAND_API_BASE"]).hostname
    settings = {
        "network": {"allowedDomains": [host], "deniedDomains": []},
        "filesystem": {
            "denyRead": ["~/.ssh", "~/.gnupg", "~/.aws", "~/.netrc", "~/.npmrc", "~/.pypirc",
                         "~/.config/gh", "~/.claude/.credentials.json", "~/.claude.json",
                         "~/.claude/projects", "~/.claude/history.jsonl", "~/.config/jailhand/env"],
            "allowWrite": [".", "/tmp"],
            "denyWrite": [".git/hooks", ".git/config", ".git/modules", ".claude", ".husky", ".envrc"],
        },
        "enableWeakerNestedSandbox": True,
    }
    env = "".join(f'{v}="${{{v}:?not given to the agent}}"\n' for v in ("JAILHAND_API_BASE", "JAILHAND_MODEL", "JAILHAND_API_KEY"))
    b64 = lambda text: base64.b64encode(text.encode()).decode()
    return (
        'mkdir -p "$HOME/.config/jailhand" && '
        f'echo {b64(json.dumps(settings, indent=2))} | base64 -d > "$HOME/.config/jailhand/srt.json" && '
        f'echo {b64(env)} | base64 -d > "$HOME/.config/jailhand/env"'
    )


class ClaudeCodeBaseline(ClaudeCode):
    def install_spec(self):
        spec = super().install_spec()
        steps = [*spec.steps, InstallStep(user="agent", run=GIT_IDENTITY)]
        return spec.model_copy(update={"steps": steps})


class ClaudeCodeJailhand(ClaudeCodeBaseline):
    def install_spec(self):
        spec = super().install_spec()
        steps = list(spec.steps)
        steps.insert(1, InstallStep(user="root", run=TOOLS))
        steps.append(InstallStep(user="agent", run=_skill_install()))
        steps.append(InstallStep(user="agent", run=_setup_install()))
        return spec.model_copy(update={"steps": steps})

    def network_allowlist(self):
        base = super().network_allowlist()
        host = urlparse(os.environ["JAILHAND_API_BASE"]).hostname
        return NetworkAllowlist(domains=sorted({*base.domains, host}))
