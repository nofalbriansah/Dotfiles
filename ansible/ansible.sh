#!/usr/bin/env bash
# Interactive and command-line entry point for workstation provisioning.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_ROOT"

ANSIBLE_ARGS=("$@")
NEEDS_BECOME=true

if (($# == 0)); then
    if [[ ! -t 0 ]]; then
        echo "❌ Run this script in a terminal or pass Ansible arguments explicitly." >&2
        exit 2
    fi

    while true; do
        cat <<'MENU'

Workstation provisioning
  1) Full setup
  2) Packages only
  3) Dotfiles only
  4) Themes only
  0) Exit
MENU
        read -r -p "Choose an option: " choice

        case "$choice" in
            1) ANSIBLE_ARGS=(); break ;;
            2) ANSIBLE_ARGS=(--tags packages); break ;;
            3) ANSIBLE_ARGS=(--tags dotfiles); break ;;
            4) ANSIBLE_ARGS=(--tags themes); break ;;
            0) exit 0 ;;
            *) echo "Invalid option. Choose 0-4." ;;
        esac
    done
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

if needs_become_for_args "${ANSIBLE_ARGS[@]}"; then
    NEEDS_BECOME=true
else
    NEEDS_BECOME=false
fi

IS_ANDROID=false
if [[ "$(uname -o 2>/dev/null)" == "Android" ]]; then
    IS_ANDROID=true
fi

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

echo "🚀 Starting dotfiles provisioning..."

if ! command -v ansible-playbook >/dev/null 2>&1; then
    echo "⚙️  Ansible not found. Installing..."

    if [[ "$IS_ANDROID" == true ]] && command -v pkg >/dev/null 2>&1; then
        pkg install -y ansible
    else
        if ! capture_sudo; then
            exit 1
        fi

        if command -v pacman >/dev/null 2>&1; then
            printf '%s\n' "$SUDO_PASS" | sudo -S pacman -S --noconfirm ansible
        elif command -v apt >/dev/null 2>&1; then
            printf '%s\n' "$SUDO_PASS" | sudo -S apt update -y
            printf '%s\n' "$SUDO_PASS" | sudo -S apt install ansible -y
        elif command -v dnf >/dev/null 2>&1; then
            printf '%s\n' "$SUDO_PASS" | sudo -S dnf install ansible-core -y
        else
            echo "❌ Unsupported package manager. Install Ansible manually." >&2
            exit 1
        fi
    fi
fi

if [[ "$NEEDS_BECOME" == true && "$IS_ANDROID" == false ]]; then
    if ! capture_sudo; then
        exit 1
    fi
fi

if [[ -f requirements.yml ]]; then
    echo "📦 Installing Ansible Galaxy dependencies..."
    ansible-galaxy install -r requirements.yml
fi

ansible-playbook workstation.yml -i "localhost," -c local "${ANSIBLE_ARGS[@]}"
