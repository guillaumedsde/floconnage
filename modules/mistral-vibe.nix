# Mistral Vibe (https://github.com/mistralai/mistral-vibe), Mistral's CLI
# coding agent, integrated as a Zed external agent:
#
#   - the `vibe` TUI and the `vibe-acp` Agent Client Protocol entry point are
#     installed from nixpkgs-unstable (pkgs-unstable.mistral-vibe) — the
#     stable branch still carries the older 2.x series,
#   - Zed launches the ACP agent through Anthropic's Sandbox Runtime
#     (pkgs.sandbox-runtime, the `srt` command) so every command the agent
#     runs is confined with OS-level filesystem and network restrictions,
#   - the sandbox policy is written to ~/.srt-settings.json.
#
# The sandbox policy below is a secure-by-default baseline: reads are allowed
# everywhere, but writes and network access use an allow-only pattern, so the
# empty network allowlist means no network access at all. Machines tailor the
# policy through programs.mistral-vibe.sandbox.settings, which is deep-merged
# over this default (list-valued entries replace the default list wholesale).
#
# The nixpkgs-unstable branch is not built continuously by Hydra, so
# mistral-vibe's Python closure may get compiled locally, test suites
# included (jsonpath-python alone drags in pytest-benchmark and its
# histogram extras). The pythonPackagesExtensions overlay below disables
# the test suites of the affected packages: they are pure overhead here,
# upstream CI already runs them.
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
    # The nixpkgs-unstable branch is not built continuously by Hydra, so
    nixpkgs.overlays = [
      (final: prev: {
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (pfinal: pprev: {
            jsonpath-python = pprev.jsonpath-python.overridePythonAttrs (_: {
              doCheck = false;
            });
            opentelemetry-api = pprev.opentelemetry-api.overridePythonAttrs (_: {
              doCheck = false;
            });
            opentelemetry-sdk = pprev.opentelemetry-sdk.overridePythonAttrs (_: {
              doCheck = false;
            });
            opentelemetry-semantic-conventions =
              pprev.opentelemetry-semantic-conventions.overridePythonAttrs (_: {
                doCheck = false;
              });
            opentelemetry-proto = pprev.opentelemetry-proto.overridePythonAttrs (_: {
              doCheck = false;
            });
            opentelemetry-exporter-otlp-proto-common =
              pprev.opentelemetry-exporter-otlp-proto-common.overridePythonAttrs (_: {
                doCheck = false;
              });
            opentelemetry-exporter-otlp-proto-http =
              pprev.opentelemetry-exporter-otlp-proto-http.overridePythonAttrs (_: {
                doCheck = false;
              });
          })
        ];
      })
    ];

    home.packages = [
      # Build without running the test suite: the check-only dependencies
      # (pytest-asyncio, pytest-xdist, respx, uv, ...) are not reliably on
      # the binary cache for the nixpkgs-unstable branch, and compiling them
      # locally is pure overhead for a package upstream CI already tests.
      (pkgs-unstable.mistral-vibe.overridePythonAttrs (old: {
        doCheck = false;
      }))
      pkgs.sandbox-runtime
    ];

    programs.zed-editor.userSettings.agent_servers = {
      # `srt <command>` wraps the agent process with the sandbox policy from
      # ~/.srt-settings.json (below) while passing ACP stdio through.
      "Mistral Vibe" = {
        type = "custom";
        command = lib.getExe pkgs.sandbox-runtime;
        args = [ (lib.getExe' pkgs-unstable.mistral-vibe "vibe-acp") ];
        env = { };
      };
    };

    home.file.".srt-settings.json".text = builtins.toJSON (
      lib.recursiveUpdate defaultSettings cfg.sandbox.settings
    );
  };
}
