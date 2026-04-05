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
