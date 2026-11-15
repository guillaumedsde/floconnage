# Anthropic Sandbox Runtime (srt) configuration, managed by home-manager.
#
# srt (https://github.com/anthropics/sandbox-runtime) sandboxes arbitrary
# processes with OS-level filesystem and network restrictions, reading its
# policy from ~/.srt-settings.json. This module owns that file and exposes the
# policy as list options so several modules (and a machine's home.nix) can
# contribute entries without overwriting each other: list options concatenate
# across module definitions, and an entry can still replace a list wholesale
# with lib.mkForce.
#
# See https://github.com/anthropics/sandbox-runtime#configuration for the
# available network.* / filesystem.* options.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.sandbox-runtime;
in
{
  options.programs.sandbox-runtime = {
    enable = lib.mkEnableOption "the Anthropic Sandbox Runtime (srt) with a managed ~/.srt-settings.json policy";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.sandbox-runtime;
      description = "The package providing the `srt` command.";
    };

    filesystem = {
      denyRead = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Paths the sandboxed process may not read (gitignore-style globs).";
      };
      allowRead = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Paths re-opened for reading inside denyRead regions (takes precedence over denyRead).";
      };
      allowWrite = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Paths the sandboxed process may write (allow-only: everything else is read-only).";
      };
      denyWrite = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Paths denied for writing inside allowWrite regions (takes precedence over allowWrite).";
      };
    };

    network = {
      allowedDomains = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          Domains the sandboxed process may contact (allow-only: an empty list
          means no network access). Supports wildcards like *.example.com and
          an optional :port suffix.
        '';
      };
      deniedDomains = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Domains refused even when they match allowedDomains.";
      };
    };

    # Escape hatch for settings the structured options above don't cover
    # (e.g. network.allowUnixSockets). Deep-merged over the generated config.
    extraSettings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Extra ~/.srt-settings.json settings, deep-merged last.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    # Secure-by-default baseline: reads are allowed everywhere except
    # credential stores; writes are allow-only, so /tmp only by default.
    programs.sandbox-runtime.filesystem = {
      denyRead = lib.mkDefault [
        "~/.ssh"
        "~/.gnupg"
      ];
      allowWrite = lib.mkDefault [ "/tmp" ];
    };

    home.file.".srt-settings.json".text = builtins.toJSON (
      lib.recursiveUpdate {
        network = {
          inherit (cfg.network) allowedDomains deniedDomains;
        };
        filesystem = {
          inherit (cfg.filesystem) denyRead allowRead allowWrite denyWrite;
        };
      } cfg.extraSettings
    );
  };
}
