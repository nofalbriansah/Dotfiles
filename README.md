# Declarative Workspace Dotfiles

A dual-engine declarative configuration framework for Linux and Android environments.

This repository provides a unified approach to system state management, enabling predictable and reproducible workstation setups using declarative logic across two specialized engines: **Ansible** and **Nix**.

## Repository structure

```text
.
├── ansible/   # Declarative provisioning for Linux (Arch, Debian, Fedora) & Android (Termux)
└── nix/       # Functional configurations for NixOS & Home Manager
```

## Getting started

Refer to the documentation in each engine directory to set up and apply configurations:

* For Linux (Arch Linux, CachyOS, Debian, Fedora) and Android (Termux) environments, see the [Ansible documentation](ansible/README.md).
* For NixOS and Home Manager setups, see the [Nix documentation](nix/README.md).

From the repository root, start the interactive Ansible menus with:

```bash
./ansible/ansible.sh  # Workstation setup: full, packages, dotfiles, or themes
./ansible/server.sh   # Choose local/remote server and provisioning scope
```

The scripts also accept direct Ansible arguments, such as `./ansible/ansible.sh --tags dotfiles`.

## Core principles

This framework treats configuration as the single source of truth:

* **Declarative clarity:** Package lists and system states are explicitly defined in YAML or Nix files.
* **Idempotency:** System changes apply only when the current state deviates from the target configuration.
* **Batch efficiency:** Available system packages are installed in consolidated transactions; Debian/Fedora skip packages that have no candidate in enabled repositories.
* **Safe configuration migration:** Existing user dotfiles and configuration directories are preserved rather than deleted or overwritten automatically.
* **Portability:** Distro-specific package names and centralized configurations support repeatable setup across Linux and Android environments.
