#!/usr/bin/env bats

setup() {
  export TMPDIR="$(mktemp -d)"
  export XDG_CONFIG_HOME="$TMPDIR/.config"
  export CONFIG_DIR="$XDG_CONFIG_HOME/gcider"
  export CONFIG_FILE="$CONFIG_DIR/config"
  mkdir -p "$CONFIG_DIR"
  touch "$CONFIG_FILE"
  # Source only the helper functions from the script
  source /opt/gcider/gcider --source-only
}

teardown() {
  rm -rf "$TMPDIR"
}

@test "config_set stores org=key entry" {
  config_set "myorg" "/home/user/.ssh/id_ed25519"
  run grep "^myorg=/home/user/.ssh/id_ed25519$" "$CONFIG_FILE"
  [ "$status" -eq 0 ]
}

@test "config_get retrieves key for org" {
  echo "myorg=/home/user/.ssh/id_ed25519" >> "$CONFIG_FILE"
  run config_get "myorg"
  [ "$status" -eq 0 ]
  [ "$output" = "/home/user/.ssh/id_ed25519" ]
}

@test "config_get returns empty for unknown org" {
  run config_get "unknownorg"
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
}

@test "config_set overwrites existing entry" {
  echo "myorg=/old/key" >> "$CONFIG_FILE"
  config_set "myorg" "/new/key"
  run config_get "myorg"
  [ "$output" = "/new/key" ]
  # Only one entry should exist
  run grep -c "^myorg=" "$CONFIG_FILE"
  [ "$output" = "1" ]
}

@test "config_remove deletes the entry" {
  echo "myorg=/home/user/.ssh/id_ed25519" >> "$CONFIG_FILE"
  config_remove "myorg"
  run config_get "myorg"
  [ "$output" = "" ]
}

@test "config_get supports hyphenated org names" {
  echo "my-org=/home/user/.ssh/id_ed25519" >> "$CONFIG_FILE"
  run config_get "my-org"
  [ "$output" = "/home/user/.ssh/id_ed25519" ]
}

@test "config_list prints configured orgs" {
  echo "orgA=/path/a" >> "$CONFIG_FILE"
  echo "orgB=/path/b" >> "$CONFIG_FILE"
  run config_list
  [ "$status" -eq 0 ]
  [[ "$output" == *"orgA"* ]]
  [[ "$output" == *"orgB"* ]]
}

@test "config_list reports empty config" {
  run config_list
  [ "$status" -eq 0 ]
  [ "$output" = "No orgs configured." ]
}

@test "extract_org_from_url parses standard SSH URL" {
  run extract_org_from_url "git@github.com:myorg/repo.git"
  [ "$status" -eq 0 ]
  [ "$output" = "myorg" ]
}

@test "extract_org_from_url parses hyphenated org name" {
  run extract_org_from_url "git@github.com:my-org/repo.git"
  [ "$status" -eq 0 ]
  [ "$output" = "my-org" ]
}

@test "extract_org_from_url returns empty for HTTPS URL" {
  run extract_org_from_url "https://github.com/myorg/repo.git"
  [ "$output" = "" ]
}

@test "extract_org_from_url returns empty for empty input" {
  run extract_org_from_url ""
  [ "$output" = "" ]
}

@test "extract_org_from_url works with gitlab" {
  run extract_org_from_url "git@gitlab.com:mygroup/repo.git"
  [ "$output" = "mygroup" ]
}

@test "cmd_add saves org and key to config" {
  local key="$TMPDIR/fake_key"
  touch "$key"
  run cmd_add "myorg" "$key"
  [ "$status" -eq 0 ]
  run config_get "myorg"
  [ "$output" = "$key" ]
}

@test "cmd_add expands tilde in key path" {
  local key="$HOME/.ssh/fake_key"
  mkdir -p "$HOME/.ssh"
  touch "$key"
  run cmd_add "myorg" "~/.ssh/fake_key"
  [ "$status" -eq 0 ]
  run config_get "myorg"
  [ "$output" = "$key" ]
}

@test "cmd_add fails if key file does not exist" {
  run cmd_add "myorg" "/nonexistent/key"
  [ "$status" -eq 1 ]
  [[ "$output" == *"not found"* ]]
}

@test "cmd_add fails with missing arguments" {
  run cmd_add
  [ "$status" -eq 1 ]
  [[ "$output" == *"Usage"* ]]
}

@test "cmd_remove deletes an existing org" {
  echo "myorg=/some/key" >> "$CONFIG_FILE"
  run cmd_remove "myorg"
  [ "$status" -eq 0 ]
  run config_get "myorg"
  [ "$output" = "" ]
}

@test "cmd_remove fails for unknown org" {
  run cmd_remove "unknownorg"
  [ "$status" -eq 1 ]
}

@test "cmd_list prints configured orgs" {
  echo "orgA=/path/a" >> "$CONFIG_FILE"
  echo "orgB=/path/b" >> "$CONFIG_FILE"
  run config_list
  [[ "$output" == *"orgA"* ]]
  [[ "$output" == *"orgB"* ]]
}

@test "cmd_list reports empty config" {
  run config_list
  [ "$output" = "No orgs configured." ]
}

@test "detect_remote_name defaults to origin" {
  local git_dir="$TMPDIR/repo"
  mkdir "$git_dir"
  git -C "$git_dir" init -q
  git -C "$git_dir" remote add origin git@github.com:org/repo.git
  run bash -c "cd '$git_dir' && source /opt/gcider/gcider --source-only && detect_remote_name"
  [ "$output" = "origin" ]
}

@test "detect_remote_name detects explicit remote in args" {
  local git_dir="$TMPDIR/repo"
  mkdir "$git_dir"
  git -C "$git_dir" init -q
  git -C "$git_dir" remote add origin git@github.com:org/repo.git
  git -C "$git_dir" remote add upstream git@github.com:other/repo.git
  run bash -c "cd '$git_dir' && source /opt/gcider/gcider --source-only && detect_remote_name upstream main"
  [ "$output" = "upstream" ]
}

@test "detect_remote_name falls back to origin when arg is not a remote" {
  local git_dir="$TMPDIR/repo"
  mkdir "$git_dir"
  git -C "$git_dir" init -q
  git -C "$git_dir" remote add origin git@github.com:org/repo.git
  run bash -c "cd '$git_dir' && source /opt/gcider/gcider --source-only && detect_remote_name main"
  [ "$output" = "origin" ]
}

@test "gcider clone injects GIT_SSH_COMMAND when org is known" {
  local key="$TMPDIR/id_ed25519"
  touch "$key"
  echo "myorg=$key" >> "$CONFIG_FILE"
  # Use a fake git that prints GIT_SSH_COMMAND instead of cloning
  local fake_git="$TMPDIR/git"
  printf '#!/bin/bash\necho "GIT_SSH_COMMAND=$GIT_SSH_COMMAND"\n' > "$fake_git"
  chmod +x "$fake_git"
  run env PATH="$TMPDIR:$PATH" /opt/gcider/gcider clone git@github.com:myorg/repo.git
  [[ "$output" == *"IdentitiesOnly=yes"* ]]
  [[ "$output" == *"$key"* ]]
}

@test "gcider passes through non-SSH URLs without injection" {
  local fake_git="$TMPDIR/git"
  printf '#!/bin/bash\necho "GIT_SSH_COMMAND=${GIT_SSH_COMMAND:-unset}"\n' > "$fake_git"
  chmod +x "$fake_git"
  run env PATH="$TMPDIR:$PATH" /opt/gcider/gcider clone https://github.com/myorg/repo.git
  [[ "$output" == *"unset"* ]]
}

@test "gcider passes through non-remote commands without injection" {
  local fake_git="$TMPDIR/git"
  printf '#!/bin/bash\necho "GIT_SSH_COMMAND=${GIT_SSH_COMMAND:-unset}"\n' > "$fake_git"
  chmod +x "$fake_git"
  run env PATH="$TMPDIR:$PATH" /opt/gcider/gcider status
  [[ "$output" == *"unset"* ]]
}
