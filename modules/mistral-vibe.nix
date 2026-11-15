# Mistral Vibe (https://github.com/mistralai/mistral-vibe), Mistral's CLI
# coding agent, integrated as a Zed external agent:
#
#   - the `vibe` TUI and the `vibe-acp` Agent Client Protocol entry point are
#     installed from a pinned nixpkgs revision (pkgs-mistral, defaulting to
#     pkgs-unstable) — the stable branch still carries the older 2.x series,
#   - Zed launches the ACP agent through Anthropic's Sandbox Runtime
#     (pkgs.sandbox-runtime, the `srt` command) so every command the agent
#     runs is confined with OS-level filesystem and network restrictions,
#   - the sandbox policy is written to ~/.srt-settings.json.
#
# The sandbox policy below is a secure-by-default baseline: reads are allowed
# everywhere, but writes and network access use an allow-only pattern, so the
# empty network allowlist means no network access at all. Machines tailor the
# policy through programs.mistral-vibe.sandbox.settings, which is deep-merged
#     over this default (list-valued entries replace the default list wholesale).
#
# Hydra's builds of mistral-vibe 3.1.0 broke on 2026-11-07 (vibe-rs fails:
# the cargo-setup-hook forces aws-lc-sys onto the system AWS-LC, but
# vibe-rs's expression omits the aws-lc build input), so later revisions
# are absent from the binary cache and every install compiles the whole
# Rust harness locally. Machines therefore pass pkgs-mistral — a nixpkgs
# pinned to the last revision Hydra built successfully (nixos-unstable
# channel eval of 2026-11-05, build 352058480) — so the package
# substitutes from cache. Drop the pin once nixpkgs fixes vibe-rs.nix.
#
# Requires the zed-editor module (it sets programs.zed-editor.userSettings).
#
# Authentication: run `vibe` once in a terminal and sign in with a Mistral
# account or an API key; the ACP agent reuses the same credentials (~/.vibe).
# Note that srt blocks Unix socket creation inside the sandbox, so the
# D-Bus Secret Service keyring is unreachable from sandboxed sessions; if the
# agent cannot authenticate there, store an API key in ~/.vibe/.env instead.
{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  pkgs-mistral ? pkgs-unstable,
  ...
}:

let
  cfg = config.programs.mistral-vibe;

  # Default ~/.srt-settings.json policy. See the configuration reference at
  # https://github.com/anthropics/sandbox-runtime#configuration for the
  # available network.* / filesystem.* options.
  defaultSettings = {
    network = {
      allowedDomains = [ ];
      deniedDomains = [ ];
    };
    filesystem = {
      denyRead = [
        "~/.ssh"
        "~/.gnupg"
      ];
      # The project Zed opens (`.`), /tmp, and Vibe's own config/state
      # directory (~/.vibe).
      allowWrite = [
        "."
        "/tmp"
        "~/.vibe"
      ];
      denyWrite = [ ];
    };
  };

  mistral-vibe = pkgs-mistral.mistral-vibe;
in
{
  options.programs.mistral-vibe.sandbox.settings = lib.mkOption {
    type = lib.types.attrsOf lib.types.anything;
    default = { };
    description = ''
      Sandbox policy for the agent, in the format of srt's
      ~/.srt-settings.json (`network` / `filesystem` blocks). Deep-merged
      over the module's secure-by-default defaults; a list-valued entry
      replaces the default list wholesale rather than appending to it.
    '';
  };

  config = {
    home.packages = [
      mistral-vibe
      pkgs.sandbox-runtime
    ];

    programs.zed-editor.userSettings.agent_servers = {
      # `srt <command>` wraps the agent process with the sandbox policy from
      # ~/.srt-settings.json (below) while passing ACP stdio through.
      "Mistral Vibe" = {
        type = "custom";
        command = lib.getExe pkgs.sandbox-runtime;
        args = [ (lib.getExe' mistral-vibe "vibe-acp") ];
        env = { };
      };
    };

    home.file.".srt-settings.json".text = builtins.toJSON (
      lib.recursiveUpdate defaultSettings cfg.sandbox.settings
    );
  };
}
