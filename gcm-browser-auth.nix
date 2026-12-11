{ config, lib, pkgs, ... }:

let
  cfg = config.gcmBrowserAuth;

  # Git Credential Manager's browser flow starts a loopback listener and waits
  # for the OAuth redirect, so all it needs from a "browser" is something that
  # can show the sign-in URL. This VM has no Windows interop (no cmd.exe, no
  # wslview) and no GUI browser, so GCM finds no opener and silently falls back
  # to device codes. We stand in for the openers it looks for with a script that
  # prints the URL: it is opened in a browser on the Windows host, and WSL2's
  # localhost forwarding delivers the redirect to 127.0.0.1:<port> back into
  # the VM, where GCM is listening.
  openUrl = pkgs.writeShellScript "gcm-open-url" ''
    url="$1"
    [ -n "$url" ] || exit 1

    msg=$(printf '\n>>> Open this URL in your browser to sign in:\n\n    %s\n\n>>> Keep this window open - waiting for the redirect to come back...\n\n' "$url")

    # GCM may start us with our output redirected, so write to the controlling
    # terminal first and keep stderr as a fallback.
    if [ -w /dev/tty ]; then
      printf '%s\n' "$msg" > /dev/tty
    fi
    printf '%s\n' "$msg" >&2

    # Always keep a copy on disk, for git runs without a terminal at all
    # (VS Code tasks, GUI clients).
    logdir="''${XDG_STATE_HOME:-$HOME/.local/state}/gcm"
    mkdir -p "$logdir" 2>/dev/null
    printf '%s\n' "$msg" >> "$logdir/signin-url.log" 2>/dev/null

    exit 0
  '';

  # GCM decides a browser is available only if one of these openers is on PATH.
  opener = pkgs.runCommand "gcm-browser-opener" { } ''
    mkdir -p $out/bin
    ln -s ${openUrl} $out/bin/xdg-open
    ln -s ${openUrl} $out/bin/gnome-open
    ln -s ${openUrl} $out/bin/wslview
  '';

  # Runs the real GCM with the opener on PATH and BROWSER pointing at it.
  # Referenced by absolute store path from the git config, so it does not
  # shadow the git-credential-manager binary in systemPackages.
  wrapper = pkgs.writeShellScript "git-credential-manager-browser" ''
    export PATH="${opener}/bin:$PATH"
    export BROWSER="${opener}/bin/xdg-open"
    exec ${pkgs.git-credential-manager}/bin/git-credential-manager "$@"
  '';
in
{
  options.gcmBrowserAuth = {
    enable = lib.mkEnableOption ''
      browser-based authentication for Git Credential Manager, without a GUI
      browser inside the VM
    '';

    credentialStore = lib.mkOption {
      type = lib.types.str;
      default = "cache";
      description = ''
        Where GCM keeps credentials (credential.credentialStore). The default
        keeps them in memory only, so nothing is written to disk and every VM
        restart needs a new sign-in. Other values: plaintext, gpg,
        secretservice, none.
      '';
    };

    authModes = lib.mkOption {
      type = lib.types.str;
      default = "browser";
      description = ''
        Authentication modes offered for GitHub, GitLab and Bitbucket
        (credential.gitHubAuthModes and friends), comma-separated. "browser"
        never offers a device code; use "browser,device" to keep the device
        code as a fallback when the redirect cannot be delivered.
      '';
    };
    
    cacheOptions = lib.mkOption {
      type = lib.types.str;
      default = "--timeout 10";
      description = ''
        Options passed to git's in-memory credential cache
        (credential.cacheOptions), e.g. "--timeout 10" for 10 seconds.
        Git's own default is 900.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ pkgs.git-credential-manager ];

    # System-wide git config, so it also applies to the unprivileged agent user.
    # A credential.helper in a user's own ~/.gitconfig runs in addition to this
    # one, so remove any hand-written helper there after rebuilding.
    programs.git.config.credential = {
      helper = "${wrapper}";
      cacheOptions = cfg.cacheOptions;
      credentialStore = cfg.credentialStore;
      gitHubAuthModes = cfg.authModes;
      gitLabAuthModes = cfg.authModes;
      bitbucketAuthModes = cfg.authModes;
    };
  };
}
