# coop: Trail of Bits' isolated VM environments for coding agents (Claude
# Code, Codex, Grok Build), built from the upstream flake by flake.nix and
# passed in as `coop-packages`. The package provides both `coop` and
# `coop-proxy` binaries. Nix builds identify as development builds, so
# `coop update` is disabled: upgrade by updating this flake's `coop` input.
#
# Only the platforms built by the upstream flake resolve here:
# x86_64-linux, aarch64-linux and aarch64-darwin.
#
# Linux host prerequisites (see the getting-started doc) are not covered
# here: /dev/kvm access, sudo, systemd >= 252 with a trusted journal,
# setfacl/mount, curl/tar/e2fsprogs. Run `coop setup` once before first use
# to install the Firecracker/jailer pair under /var/lib/coop and build the
# template image.
coop-packages:
{ pkgs, ... }:

{
  home.packages = [
    coop-packages.${pkgs.system}.coop
  ];
}
