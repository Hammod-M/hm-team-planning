#!/usr/bin/env bash
# Register the checked-out skill with both local clients.
set -euo pipefail # Stop on invalid paths or failed installs.
hm_skills=(hm-team hm-plan hm-team-planning-explain hm-team-planning-send) # Share one inventory between registration and diagnostics.
install_hm_plan() { # Accept an explicit user directory for isolated verification.
    local user_dir="$1" source_dir="$2" parent target # Keep all paths scoped to this installation.
    local parents=("$user_dir/.agents/skills" "$user_dir/.claude/skills") # Use the personal discovery directories.
    local required # Verify the checkout includes the skill and its materials.
    for required in SKILL.md references/STANDARD.md references/implementation-plan.md; do # Catch incomplete checkouts before changing anything.
        [[ -f "$source_dir/$required" && -r "$source_dir/$required" ]] || { echo "Отсутствует $source_dir/$required" >&2; return 1; } # Name the missing resource.
    done # Complete the source check.
    local checkout # Use a canonical checkout path for durable registration links.
    checkout=$(cd "$source_dir/../../.." && pwd -P) || return 1 # Resolve the repository independently of the calling directory.
    if ! cmp -s "$source_dir/references/STANDARD.md" "$checkout/STANDARD.md" || ! cmp -s "$source_dir/references/implementation-plan.md" "$checkout/templates/implementation-plan.md"; then # Verify both bundled documents before registering a client.
        echo "Материалы навыка не совпадают с документами репозитория. Проверьте поддержку символических ссылок в Git и файловой системе клона." >&2 # Explain the common core.symlinks=false failure.
        return 1 # Avoid reporting success with unusable reference files.
    fi # The cloned skill can now supply both required documents.
    local name origin client # Track the source belonging to each client.
    for parent in "${parents[@]}"; do # Preflight all registrations before mutating either client.
        client=$(basename "$(dirname "$parent")") # Use the matching project discovery folder.
        for name in "${hm_skills[@]}"; do # Refuse to replace any other provider's command.
            origin="$checkout/$client/skills/$name" # Claude's send entry has its own invocation policy.
            target="$parent/$name" # Resolve each complete command name.
            [[ -r "$origin/SKILL.md" ]] || { echo "Отсутствует $origin/SKILL.md" >&2; return 1; } # Catch incomplete checkouts.
            if [[ "$name" == hm-team-planning-send ]]; then # Validate shared delivery resources in both client layouts.
                for required in delivery.md scripts/deliver.py; do # Plain-text symlink placeholders are unusable.
                    cmp -s "$origin/$required" "$checkout/.agents/skills/$name/$required" || { echo "Проверьте $origin/$required" >&2; return 1; } # Reject broken resources.
                done # Verify both the protocol and adapter.
                [[ "$client" != .agents || -r "$origin/agents/openai.yaml" ]] || { echo "Отсутствует политика Codex" >&2; return 1; } # Require explicit invocation metadata.
            fi # Plan and explain have no delivery adapter.
            if [[ -e "$target" || -L "$target" ]] && ! [[ "$target" -ef "$origin" ]]; then # Include dangling links in conflict detection.
                echo "Путь уже занят: $target" >&2 # Preserve the existing installation.
                return 1 # Report all-or-nothing preflight failure.
            fi # A compatible installation can be reused.
        done # Check all names for this client.
    done # Both destinations are ready.
    mkdir -p "${parents[@]}" || return 1 # Prepare both directories before linking.
    for parent in "${parents[@]}"; do # Publish the validated registrations.
        client=$(basename "$(dirname "$parent")") # Resolve the matching repository folder.
        for name in "${hm_skills[@]}"; do # Accept idempotent and concurrent installation.
            origin="$checkout/$client/skills/$name" # Keep registration attached to this checkout.
            [[ "$parent/$name" -ef "$origin" ]] || ln -s "$origin" "$parent/" || [[ "$parent/$name" -ef "$origin" ]] || return 1 # Avoid replacing another target.
        done # Finish this client's registrations.
    done # All commands are installed.
    echo 'Готово. Для справки откройте новый чат и введите $hm-team в Codex или /hm-team в Claude Code.' # List discoverable commands.
} # End personal registration.
check_registration() { # Inspect one personal registration without changing its target.
    local target="$1" origin="$2" detail='' # Keep diagnostics useful even for broken links.
    if [[ -L "$target" ]]; then # Show the literal destination, including relative paths.
        detail=" → $(readlink "$target")" # Preserve evidence for a broken or conflicting link.
    fi # A conflicting directory may have no link destination.
    if [[ ! -e "$target" && ! -L "$target" ]]; then # Distinguish missing commands from broken links.
        echo "Отсутствует  $target" # Show which client needs installation.
    elif [[ -L "$target" && ! -e "$target" ]]; then # Detect dangling personal links.
        echo "Битая ссылка  $target$detail" # Keep the failed destination visible.
    elif ! [[ "$target" -ef "$origin" ]]; then # Detect an unrelated installation of this name.
        echo "Занято другим путём  $target$detail" # Preserve operator control over conflicts.
    elif [[ ! -r "$target/SKILL.md" ]]; then # A correct directory alone cannot provide a working skill.
        echo "Отсутствует SKILL.md  $target$detail" # Identify an incomplete checkout.
    elif [[ "${target##*/}" == hm-plan ]] && { [[ ! -r "$target/references/STANDARD.md" ]] || [[ ! -r "$target/references/implementation-plan.md" ]]; }; then # Plans need both bundled documents.
        echo "Недоступен стандарт или шаблон  $target$detail" # Identify missing plan resources.
    elif [[ "${target##*/}" == hm-team-planning-send ]] && { [[ ! -r "$target/delivery.md" ]] || [[ ! -r "$target/scripts/deliver.py" ]]; }; then # Both send clients share the delivery contract and adapter.
        echo "Недоступны материалы передачи  $target$detail" # Avoid a false healthy status after partial deletion.
    elif [[ "$target" == */.agents/skills/hm-team-planning-send && ! -r "$target/agents/openai.yaml" ]]; then # Detect a missing Codex explicit-invocation policy.
        echo "Отсутствует agents/openai.yaml  $target$detail" # Surface the incomplete registration.
    else # The personal discovery directory reaches the expected entry point.
        echo "OK  $target$detail" # Report filesystem registration for the client.
        return 0 # Let the caller aggregate failures.
    fi # Failed checks still allow inspection of subsequent registrations.
    return 1 # Make registration failures scriptable.
} # Finish one registration check.

check_installation() { # Report both client inventories and delivery prerequisites.
    local user_dir="$1" checkout="$2" client name account result=0 # Collect all failures in one pass.
    for client in .agents .claude; do # Check personal registrations for Codex and Claude Code.
        if [[ "$client" == .agents ]]; then echo 'Codex'; else echo 'Claude Code'; fi # Label the client for new colleagues.
        for name in "${hm_skills[@]}"; do # Use precisely the names registered by the installer.
            check_registration "$user_dir/$client/skills/$name" "$checkout/$client/skills/$name" || result=1 # Continue after each missing link.
        done # Report every command before checking delivery tools.
    done # No client startup or inference is required.
    if ! python3 -c 'import fcntl, pathlib' 2>/dev/null; then # The delivery adapter needs Unix Python 3.
        echo 'Для передачи требуется Python 3 с fcntl.' # Planning and explanations remain available.
        result=1 # Include the missing dependency in the final status.
    fi # GitHub CLI is checked independently.
    if ! command -v gh >/dev/null; then # Distinguish missing CLI from an inaccessible account.
        echo 'Для передачи установите GitHub CLI (gh).' # Name the dependency.
        result=1 # Mark delivery unavailable.
    elif account=$(GH_PROMPT_DISABLED=1 gh api --hostname github.com user --jq .login 2>/dev/null) && [[ -n "$account" ]]; then # Read only the effective login for this host.
        echo "GitHub CLI подключён к github.com как @$account. Доступ к конкретной Issue проверяется отдельно." # A login alone cannot establish write permissions.
    else # Account and network failures are indistinguishable without exposing diagnostic details.
        echo 'Не удалось проверить аккаунт github.com. Проверьте сеть и gh auth status.' # Keep credentials out of diagnostics.
        result=1 # Let automation see an incomplete check.
    fi # No issue or external material is written.
    return "$result" # Zero means registrations and local delivery prerequisites passed.
} # End read-only diagnostics.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then # Allow tests to call the same installer with a temporary directory.
    checkout_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)" # Resolve the checkout independently of the caller's directory.
    if [[ "$#" -eq 0 ]]; then # Preserve the existing installation entry point.
        install_hm_plan "$HOME" "$checkout_dir/.agents/skills/hm-plan" # Register for the current user.
    elif [[ "$#" -eq 1 && "$1" == --check ]]; then # Diagnostics must never fall through to installation.
        check_installation "$HOME" "$checkout_dir" # Inspect existing registrations in place.
    else # Guard against typos triggering unwanted writes.
        echo 'Использование: bash install.sh [--check]' >&2 # Document supported invocations.
        exit 2 # Distinguish invalid arguments from a failed diagnostic.
    fi # End command dispatch.
fi # End command-line entry point.
