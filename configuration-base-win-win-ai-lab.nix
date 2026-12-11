{ ... }:

{
  imports = [
    <nixos-wsl/modules>
    ./core.nix
    ./autobuild.nix
    ./agents.nix
    ./agent-skills.nix
    ./wsl-isolation-win-win-ai-lab.nix
    ./user-separation.nix
    ./login-win-win-ai-lab.nix
    ./home-backup.nix
    ./gcm-browser-auth.nix
  ];

  homeBackup.enable = true;

  gcmBrowserAuth = {
    enable = true;
    credentialStore = "none";
    # Alternatively keep this very short if you work with private repositories
    # cacheOptions = "--timeout 10";
  };

  wsl.enable = true;

  system.stateVersion = "26.05";
}
