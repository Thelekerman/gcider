# gcider

A transparent git wrapper that automatically uses the correct SSH identity key per git organization. No more `eval $(ssh-agent)` or manual `ssh-add` before every push.

## Overview

When you work across multiple organizations with different SSH keys, git's default behavior is to try whatever keys are loaded in your agent — which may be the wrong one for a private repo. gcider solves this by maintaining a mapping of `org → SSH key path` and injecting `GIT_SSH_COMMAND` at runtime so the right key is always used, transparently.

```
git@github.com:work-org/repo.git  →  ~/.ssh/id_ed25519_work
git@github.com:personal/repo.git  →  ~/.ssh/id_ed25519_personal
git@gitlab.com:client-org/repo.git →  ~/.ssh/id_ed25519_client
```

## Installation

Copy or symlink the script to somewhere on your PATH:

```bash
sudo ln -s /opt/gcider/gcider /usr/local/bin/gcider
```

Optionally alias it as git in your shell (`~/.bashrc` or `~/.zshrc`):

```bash
alias git='gcider'
```

## Usage

gcider is a drop-in replacement for `git`. Every git command works as normal — gcider only intervenes when it recognizes an SSH remote URL for a configured org.

### Register an org

```bash
gcider org add <org> <path-to-ssh-key>

# Examples:
gcider org add work-org ~/.ssh/id_ed25519_work
gcider org add personal ~/.ssh/id_ed25519_personal
gcider org add client-org ~/.ssh/id_ed25519_client
```

Org names support letters, numbers, hyphens, and underscores.

### List configured orgs

```bash
gcider org list
# work-org → /home/user/.ssh/id_ed25519_work
# personal → /home/user/.ssh/id_ed25519_personal
```

### Remove an org

```bash
gcider org remove work-org
```

### Clone a repo

```bash
gcider clone git@github.com:work-org/repo.git
```

The correct key is injected automatically. If the org isn't registered yet, gcider prompts you to provide a key path and saves it for future use.

### Push, pull, fetch (existing repo)

```bash
gcider push
gcider pull
gcider fetch upstream
```

gcider reads the remote URL from your repo's git config, identifies the org, and injects the right key. Defaults to `origin`; pass an explicit remote name to use another.

### Everything else

All other git commands pass through to git unchanged:

```bash
gcider status
gcider log --oneline
gcider -C /path/to/repo diff
```

## How It Works

1. gcider identifies the git subcommand (skipping global flags like `-C`)
2. For `clone`: extracts the URL from the command arguments
3. For other commands: reads the remote URL from `git remote get-url`
4. Extracts the org name from SSH URLs (`git@host:org/repo.git → org`)
5. Looks up the registered key for that org
6. Sets `GIT_SSH_COMMAND="ssh -i '/path/to/key' -o IdentitiesOnly=yes"` and runs git

`IdentitiesOnly=yes` ensures SSH uses only the specified key, even if other keys are loaded in your agent.

HTTPS URLs and non-SSH remotes are always passed through unchanged.

## Configuration

Config is stored at `$XDG_CONFIG_HOME/gcider/config` (defaults to `~/.config/gcider/config`):

```
work-org=/home/user/.ssh/id_ed25519_work
personal=/home/user/.ssh/id_ed25519_personal
```

You can edit this file directly. Each line is `org=key-path`.

## Known Limitations

- **`clone` with flags before the URL**: `gcider clone -b main git@github.com:org/repo.git` will misidentify `main` as the URL. Workaround: put the URL before any flags — `gcider clone git@github.com:org/repo.git -b main`.
- **Org names with dots**: org names containing `.` (e.g., `my.corp`) cannot be registered via `gcider add` and will not trigger interactive setup. If your org name contains a dot, add the entry manually to the config file.
- **Multiple `-C` flags**: only the first `-C` path is used for remote detection.

## Running Tests

```bash
bats tests/gcider.bats
```

Requires [bats](https://github.com/bats-core/bats-core) (`sudo pacman -S bats` on Arch).
