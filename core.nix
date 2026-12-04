{ pkgs, lib, ... }:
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
  ];

  virtualisation.podman.enable = true;

  services.envfs.enable = true;
  
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    libgcc.lib
  ];
}

