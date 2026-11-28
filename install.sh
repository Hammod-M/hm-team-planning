#!/usr/bin/env bash
# Register the checked-out skill with both local clients.
set -euo pipefail # Stop on invalid paths or failed installs.
install_hm_plan() { # Accept an explicit user directory for isolated verification.
    local user_dir="$1" source_dir="$2" parent target # Keep all paths scoped to this installation.
    local parents=("$user_dir/.agents/skills" "$user_dir/.claude/skills") # Use the personal discovery directories.
    local required # Verify the checkout includes the skill and its materials.
    for required in SKILL.md references/STANDARD.md references/implementation-plan.md; do # Catch incomplete checkouts before changing anything.
        [[ -f "$source_dir/$required" && -r "$source_dir/$required" ]] || { echo "Отсутствует $source_dir/$required" >&2; return 1; } # Name the missing resource.
    done # Complete the source check.
    local checkout="$source_dir/../../.." # Git may materialize symlinks as plain one-line path files.
    if ! cmp -s "$source_dir/references/STANDARD.md" "$checkout/STANDARD.md" || ! cmp -s "$source_dir/references/implementation-plan.md" "$checkout/templates/implementation-plan.md"; then # Verify both bundled documents before registering a client.
        echo "Материалы навыка не совпадают с документами репозитория. Проверьте поддержку символических ссылок в Git и файловой системе клона." >&2 # Explain the common core.symlinks=false failure.
        return 1 # Avoid reporting success with unusable reference files.
    fi # The cloned skill can now supply both required documents.
    for parent in "${parents[@]}"; do # Check both clients before registering either.
        target="$parent/hm-plan" # Preserve any previously installed skill with the same name.
        if [[ -e "$target" || -L "$target" ]] && ! [[ "$target" -ef "$source_dir" ]]; then # Include dangling links in conflict detection.
            echo "Путь уже занят: $target. Проверьте существующую установку." >&2 # Leave the other installation in the user's control.
            return 1 # Avoid a partial registration on a naming conflict.
        fi # End collision check.
    done # Both client paths are safe to use.
    mkdir -p "${parents[@]}" || return 1 # Prepare both parent directories before creating the first link.
    for parent in "${parents[@]}"; do # Register the shared directory for each client.
        if ! [[ "$parent/hm-plan" -ef "$source_dir" ]]; then # Accept repeated runs.
            ln -s "$source_dir" "$parent/" || [[ "$parent/hm-plan" -ef "$source_dir" ]] || return 1 # Accept a concurrent registration of the same checkout.
        fi # Existing correct registrations are already usable.
    done # Both clients point to the same version.
    echo 'Готово. Откройте новый чат: Codex — $hm-plan, Claude Code — /hm-plan.' # Show a concrete next action.
} # End personal registration.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then # Allow tests to call the same installer with a temporary directory.
    checkout_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)" # Resolve the checkout independently of the caller's directory.
    install_hm_plan "$HOME" "$checkout_dir/.agents/skills/hm-plan" # Install for the current user only.
fi # End command-line entry point.
