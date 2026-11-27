#!/usr/bin/env bash
# Interactive and command-line entry point for server provisioning.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_ROOT"

ANSIBLE_ARGS=("$@")

if (($# == 0)); then
    if [[ ! -t 0 ]]; then
        echo "❌ Run this script in a terminal or pass Ansible arguments explicitly." >&2
        exit 2
    fi

    target=""
    while [[ -z "$target" ]]; do
        cat <<'MENU'

Server provisioning target
  1) Local machine
  2) Remote hosts from inventory.ini
  0) Exit
MENU
        read -r -p "Choose a target: " choice

        case "$choice" in
            1) target=local ;;
            2) target=remote ;;
            0) exit 0 ;;
            *) echo "Invalid option. Choose 0-2." ;;
        esac
    done

    scope_args=()
    while true; do
        cat <<'MENU'

Provisioning scope
  1) Full setup
  2) Packages only
  3) Dotfiles only
  0) Back to target selection
MENU
        read -r -p "Choose a scope: " choice

        case "$choice" in
            1) scope_args=(); break ;;
            2) scope_args=(--tags packages); break ;;
            3) scope_args=(--tags dotfiles); break ;;
            0)
                target=""
                while [[ -z "$target" ]]; do
                    cat <<'MENU'

Server provisioning target
  1) Local machine
  2) Remote hosts from inventory.ini
  0) Exit
MENU
                    read -r -p "Choose a target: " choice
                    case "$choice" in
                        1) target=local ;;
                        2) target=remote ;;
                        0) exit 0 ;;
                        *) echo "Invalid option. Choose 0-2." ;;
                    esac
                done
                ;;
            *) echo "Invalid option. Choose 0-3." ;;
        esac
    done

    if [[ "$target" == local ]]; then
        ANSIBLE_ARGS=(--local "${scope_args[@]}")
    else
        ANSIBLE_ARGS=("${scope_args[@]}")
    fi
fi

needs_become_for_args() {
    local arg tag_spec="" has_tags=false i
    local -a args=("$@") tags=()

    for ((i = 0; i < ${#args[@]}; i++)); do
        arg="${args[i]}"
        case "$arg" in
            --tags|-t)
                has_tags=true
                i=$((i + 1))
                if ((i < ${#args[@]})); then
                    tag_spec+="${tag_spec:+,}${args[i]}"
                fi
                ;;
            --tags=*)
                has_tags=true
                tag_spec+="${tag_spec:+,}${arg#*=}"
                ;;
        esac
    done

    if [[ "$has_tags" == false ]]; then
        return 0
    fi

    IFS=, read -r -a tags <<< "$tag_spec"
    for arg in "${tags[@]}"; do
        case "$arg" in
            packages|all) return 0 ;;
        esac
    done
    return 1
}

SUDO_PASS=""
trap 'unset SUDO_PASS ANSIBLE_BECOME_PASS' EXIT

capture_sudo() {
    if [[ -n "$SUDO_PASS" ]]; then
        return 0
    fi

    read -r -s -p "[sudo] password for $USER: " SUDO_PASS </dev/tty
    echo

    if ! printf '%s\n' "$SUDO_PASS" | sudo -S -v 2>/dev/null; then
        echo "❌ Sudo authentication failed. Check your password." >&2
        return 1
    fi

    export ANSIBLE_BECOME_PASS="$SUDO_PASS"
}

if [[ "${ANSIBLE_ARGS[0]:-}" == "--local" ]]; then
    LOCAL_ARGS=("${ANSIBLE_ARGS[@]:1}")
    echo "🚀 Starting local server provisioning..."

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        echo "⚙️  Ansible not found. Installing..."
        if ! capture_sudo; then
            exit 1
        fi

        if command -v apt >/dev/null 2>&1; then
            printf '%s\n' "$SUDO_PASS" | sudo -S apt update -y
            printf '%s\n' "$SUDO_PASS" | sudo -S apt install ansible -y
        elif command -v dnf >/dev/null 2>&1; then
            printf '%s\n' "$SUDO_PASS" | sudo -S dnf install ansible-core -y
        else
            echo "❌ Unsupported package manager. Install Ansible manually." >&2
            exit 1
        fi
    fi

    if needs_become_for_args "${LOCAL_ARGS[@]}"; then
        if ! capture_sudo; then
            exit 1
        fi
    fi

    if [[ -f requirements.yml ]]; then
        echo "📦 Installing Ansible Galaxy dependencies..."
        ansible-galaxy install -r requirements.yml
    fi

    ansible-playbook server.yml -i "localhost," -c local -e "target_hosts=localhost" "${LOCAL_ARGS[@]}"
else
    echo "🚀 Starting remote server provisioning..."

    if [[ -f requirements.yml ]]; then
        echo "📦 Installing Ansible Galaxy dependencies..."
        ansible-galaxy install -r requirements.yml
    fi

    if needs_become_for_args "${ANSIBLE_ARGS[@]}"; then
        ansible-playbook server.yml -i inventory.ini --ask-become-pass "${ANSIBLE_ARGS[@]}"
    else
        ansible-playbook server.yml -i inventory.ini "${ANSIBLE_ARGS[@]}"
    fi
fi
