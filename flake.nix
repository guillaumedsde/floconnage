{
  description = "Common Home Manager modules shared across machines";

  inputs = {
    # Specify the source of Home Manager and Nixpkgs.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    # Track the nixos-unstable *channel* branch rather than the
    # nixpkgs-unstable development branch: only the former is built
    # continuously by Hydra, so packages from it are actually on the binary
    # cache (mistral-vibe 3.x otherwise builds its whole Rust harness —
    # vibe-rs, librusty_v8 — from source).
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Trail of Bits' coop: isolated VM environments (Firecracker on Linux,
    # Lima on macOS) for coding agents. Reuse our nixpkgs for the same
    # binary-cache reason as above: coop pins the nixpkgs-unstable
    # development branch, whose dependencies Hydra does not build. Its other
    # input (rust-overlay) follows this override transitively and stays
    # pinned by coop's own flake.lock.
    coop = {
      url = "github:trailofbits/coop";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      coop,
      ...
    }:
    {
      # Reusable modules exposed for consumption by other flakes.
      # The nixpkgs / nixpkgs-unstable / home-manager inputs stay declared so
      # consuming flakes can override them with `follows`.
      # Import individually: inputs.<name>.homeManagerModules.<name>
      homeManagerModules = {
        common = import ./modules/common.nix;
        zed-editor = import ./modules/zed-editor;
        sandbox-runtime = import ./modules/sandbox-runtime.nix;
        zsh = import ./modules/zsh;
        fzf = import ./modules/fzf.nix;
        fonts = import ./modules/fonts.nix;
        gnome-terminal = import ./modules/gnome-terminal.nix;
        firefox = import ./modules/firefox.nix;
        keepassxc = import ./modules/keepassxc.nix;
        bat = import ./modules/bat.nix;
        git = import ./modules/git.nix;
        # coop's package set is passed in so consuming flakes only need this
        # module (no coop input or _module.args of their own).
        coop = import ./modules/coop.nix coop.packages;
      };
    };
}
