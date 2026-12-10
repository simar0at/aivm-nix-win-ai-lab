{ pkgs, lib, ... }:

let
  # nix-alien is not in nixpkgs, so we vendor it from its flake-only repo,
  # following its README's non-Flakes NixOS installation recipe. The package
  # bundles a prebuilt nix-index database.
  nix-alien-pkgs = import (
    builtins.fetchTarball "https://github.com/thiagokokada/nix-alien/tarball/master"
  ) { };
in
{
  programs.git = {
    enable = true;
    config = {
      user.name = "agent";
      user.email = lib.mkDefault "agent";
    };
  };

  environment.systemPackages = with pkgs; [
    nix-ld
    jq
    python3
    htop
    uv
    nodejs
    distrobox
    nix-alien-pkgs.nix-alien
  ];

  virtualisation.podman.enable = true;

  services.envfs.enable = true;
  
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    libgcc.lib
  ];
}

