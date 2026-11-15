# Mistral Vibe (https://github.com/mistralai/mistral-vibe), Mistral's CLI
# coding agent, integrated as a Zed external agent:
#
#   - the `vibe` TUI and the `vibe-acp` Agent Client Protocol entry point are
#     installed from a pinned nixpkgs revision (pkgs-mistral, defaulting to
#     pkgs-unstable) — the stable branch still carries the older 2.x series,
#   - Zed launches the ACP agent through Anthropic's Sandbox Runtime
#     (the `srt` command, configured by the sandbox-runtime module) so every
#     command the agent runs is confined with OS-level filesystem and network
#     restrictions,
#   - the Mistral provider endpoint is set per machine
#     (programs.mistral-vibe.apiBaseUrl, e.g. the EU regional endpoint) and
#     applied through Vibe's VIBE_* environment config layer, which sits above
#     the user config file. The env var is used instead of managing
#     ~/.vibe/config.toml because Vibe writes tool approvals and settings to
#     that file itself.
#
# The sandbox policy entries below (project directory, Vibe's state directory
# and the network allowlist) are contributed to the sandbox-runtime module,
# which deep-merges them over its secure-by-default baseline.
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
# Requires the zed-editor module (it sets programs.zed-editor.userSettings);
# it pulls in the sandbox-runtime module itself.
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

  mistral-vibe = pkgs-mistral.mistral-vibe;

  # Vibe's `providers` entries merge with the built-in defaults by name, but a
  # layer's entry replaces the built-in one wholesale, so the override
  # restates everything the default sets (api_key_env_var, backend). The
  # environment layer parses the value as JSON.
  mistralProvider = builtins.toJSON [
    {
      name = "mistral";
      api_base = cfg.apiBaseUrl;
      api_key_env_var = "MISTRAL_API_KEY";
      backend = "mistral";
    }
  ];
in
{
  # Pull in the sandbox-runtime module: this module both sets its options and
  # relies on the ~/.srt-settings.json it manages.
  imports = [ ./sandbox-runtime.nix ];

  options.programs.mistral-vibe = {
    apiBaseUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Base URL of the Mistral API, pinned through Vibe's VIBE_* environment
        config layer for both the `vibe` TUI and the ACP agent (e.g. the EU
        regional endpoint, https://api.eu.mistral.ai/v1). Null leaves Vibe's
        built-in default (the global endpoint) untouched.
      '';
    };
  };

  config = {
    programs.sandbox-runtime.enable = true;

    # Filesystem access the agent needs beyond the sandbox-runtime baseline
    # (/tmp): the project Zed opens (`.` — Zed starts the agent with the
    # project root as its working directory) and Vibe's own config/state
    # directory.
    programs.sandbox-runtime.filesystem.allowWrite = [
      "."
      "~/.vibe"
    ];

    # Network access for the MCP servers defined in the zed-editor module's
    # context_servers (OpenTofu, Talos and JSON Schema Store documentation).
    # Everything else the agent needs (Mistral API, GitHub, ...) is
    # machine-specific and added in the machine's home.nix.
    programs.sandbox-runtime.network.allowedDomains = [
      "mcp.opentofu.org"
      "docs.siderolabs.com"
      "mcp.schemastore.org"
    ];

    home.packages = [ mistral-vibe ];

    # VIBE_* environment config layer (above the user config file in Vibe's
    # stack), so both the `vibe` TUI and the ACP agent use the same endpoint.
    home.sessionVariables = lib.mkIf (cfg.apiBaseUrl != null) {
      VIBE_PROVIDERS = mistralProvider;
    };

    programs.zed-editor.userSettings.agent_servers = {
      # `srt <command>` wraps the agent process with the sandbox policy from
      # ~/.srt-settings.json (managed by the sandbox-runtime module) while
      # passing ACP stdio through.
      "Mistral Vibe" = {
        type = "custom";
        command = lib.getExe pkgs.sandbox-runtime;
        args = [ (lib.getExe' mistral-vibe "vibe-acp") ];
        env = lib.mkIf (cfg.apiBaseUrl != null) {
          # The agent process is launched by Zed, not from a login shell, so
          # it does not see home.sessionVariables.
          VIBE_PROVIDERS = mistralProvider;
        };
      };
    };
  };
}
