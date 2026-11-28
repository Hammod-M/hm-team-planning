#!/usr/bin/env bash
# Exercise the personally installed skill in a new repository without project instructions.
set -euo pipefail # Propagate CLI and fixture failures.
kit=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P) # Resolve the checkout from any working directory.
fixture=$(mktemp -d) # Keep the example independent of the operator's real project.
trap 'rm -rf -- "$fixture"' EXIT # Remove only this run's scratch repository.
cd "$fixture" # Give the client the same context as a new team member.
git init -q -b main # Provide a real base revision to the planner.
cp "$kit/checks/stock/stock.py" "$kit/checks/stock/stock.json" . # Use the same inputs as the Codex comparison.
git add stock.py stock.json # Track all fixture inputs for the no-change check.
git -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm 'Record text inventory fixture' # Avoid requiring personal Git identity or signing.
baseline=$(git rev-parse HEAD) # Check that planning leaves the committed snapshot in place.
prompt=$(cat "$kit/checks/stock/prompt.txt") # Keep both clients' task wording reproducible.
result=$(claude -p --no-session-persistence --strict-mcp-config --tools 'Read,Glob,Grep,Skill,Bash' --allowedTools 'Read,Glob,Grep,Skill' 'Bash(git status:*)' 'Bash(git rev-parse:*)' 'Bash(git branch --show-current)' -- "/hm-plan $prompt") || { printf '%s\n' "$result" >&2; exit 1; } # Preserve provider and authorization errors.
printf '%s\n' "$result" # Leave the complete draft and sender questions visible in the caller's terminal.
if [[ -z "$result" || "$result" == *'Unknown command: /hm-plan'* ]]; then # Some CLI versions return success even for a missing command.
    echo 'Claude Code не вернул план. Проверьте личную установку hm-plan.' >&2 # Distinguish missing registration from a successful draft.
    exit 1 # Avoid a misleading successful smoke test.
fi # The sender assesses the actual draft, including its questions.
[[ "$(git rev-parse HEAD)" == "$baseline" && -z "$(git status --porcelain --untracked-files=all)" ]] || { echo 'Тестовый репозиторий изменился.' >&2; exit 1; } # Confirm that planning preserved all inputs.
