# IRAF-flake

This repository provides (msotly) reproducible build definitions for the **Image Reduction and Analysis Facility (IRAF Community Edition)** and the **PyRAF** command language. It leverages the Nix package manager to encapsulate the entire software supply chain, including compilers, system libraries, and configuration files into atomic, cross-platform packages.

The primary objective is to eliminate the historic configuration challenges associated with legacy IRAF installations, ensuring consistent execution environments across Linux (x86_64/AArch64) and macOS (Intel/Apple Silicon) platforms.

## 1. Prerequisites

This software requires the **Nix Package Manager**. Nix ensures that the installed software is independent of the host operating system's libraries, preventing version conflicts and ensuring long-term reproducibility.

### Installing Nix

We recommend the **Determinate Nix Installer** for its reliability and clean uninstallation capabilities.

Run the following command in a terminal to install Nix with Flakes support enabled:

```bash
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install

```

*Note: This installer requires `sudo` access to set up the `/nix` store and build users.*

## 2. Usage Guide

Nix allows for two primary modes of operation: **Ephemeral** (running the software without modifying the system path) and **Persistent** (installing the software into the user profile).

### 2.1 Ephemeral Execution (Recommended for Testing)

To execute the software immediately without permanent installation. This downloads the necessary artifacts to the Nix store and launches the application.

**Launch PyRAF:**

```bash
nix run github:pseudofractal/iraf-flake

```

**Launch Classic IRAF (CL):**

```bash
nix run github:pseudofractal/iraf-flake#iraf

```

### 2.2 Persistent Installation

To add the binaries to the user's `$PATH` for regular use.

**Install PyRAF (Includes IRAF backend):**

```bash
nix profile install github:pseudofractal/iraf-flake

```

**Install Classic IRAF Only:**

```bash
nix profile install github:pseudofractal/iraf-flake#iraf

```

### 2.3 Automatic Configuration

This package includes a wrapper that manages the IRAF environment automatically. Upon the first execution of `pyraf` or `cl`:

1. The user's `~/.iraf/` directory structure is created if it does not exist.
2. A standard `login.cl` is provisioned.
3. Environment variables (`$iraf`, `$IRAFARCH`) are dynamically injected.

## 3. Graphics Configuration

PyRAF relies on external graphics libraries for plotting. Due to differences in display servers (X11 vs. Wayland), specific backend configurations may be required.

| Environment | Graphics Backend | Command Syntax |
| --- | --- | --- |
| **X11 / XWayland** | Tkinter (Default) | `pyraf` |
| **Native Wayland** | Matplotlib (QtAgg) | `PYRAFGRAPHICS=matplotlib MPLBACKEND=QtAgg pyraf` |
| **Headless / Server** | Matplotlib (Agg) | `PYRAFGRAPHICS=matplotlib MPLBACKEND=Agg pyraf` |

## 4. Integration for System Administrators

For facilities managing workstations via declarative Nix configurations (e.g., `flake.nix` or Home Manager), this repository may be added as a direct input.

**Example `flake.nix` configuration:**

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nix-iraf.url = "github:pseudofractal/iraf-flake";
  };

  outputs = { self, nixpkgs, nix-iraf, ... }: {
    # Example for Home Manager or NixOS configuration
    nixosConfigurations.workstation = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ({ pkgs, ... }: {
          environment.systemPackages = [
            nix-iraf.packages.x86_64-linux.default
          ];
        })
      ];
    };
  };
}

```

## 5. Technical Specifications

- **Architecture Support:**

- `x86_64-linux` (Intel/AMD Linux)

- `aarch64-linux` (ARM64 Linux) {Need Testing}

- `x86_64-darwin` (Intel macOS) {Need Testing}

- `aarch64-darwin` (Apple Silicon macOS) {Need Testing}

- **IRAF Version:** Community Edition (Git revision `9832cb0`)

- **PyRAF Version:** Unstable (Git revision `bbc2061`)

- **nixpkgs Version:** This project is pinned to nixpkgs commit `bfc1b8a4574108ceef22f02bafcf6611380c100d` for long-term reproducibility.

## 6. Uninstallation

To remove the Nix package manager and all associated data, execute the uninstallation command provided by the installer:

```bash
/nix/nix-installer uninstall

```
