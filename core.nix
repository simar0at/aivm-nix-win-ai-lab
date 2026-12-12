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
    pnpm_12
    fnm
    distrobox
    nix-alien-pkgs.nix-alien
  ];

  # No particular nodejs is pinned: fnm lets each user install the node version
  # they need (e.g. `fnm install --lts`, or `fnm install` picking up a
  # .node-version/.nvmrc file). The node binaries fnm downloads are unpatched
  # and expect /lib64/ld-linux-x86-64.so.2, which programs.nix-ld below
  # provides. `fnm env` is a no-op until a version is installed, so sourcing it
  # unconditionally is safe.
  environment.extraInit = ''
    eval "$(${pkgs.fnm}/bin/fnm env --shell bash)"
  '';

  environment.interactiveShellInit = ''
    eval "$(${pkgs.fnm}/bin/fnm env --use-on-cd --shell bash)"
  '';

  virtualisation.podman.enable = true;

  services.envfs.enable = true;
  
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    alsa-lib.out
    at-spi2-atk.out
    cairo.out
    cups.lib
    dbus.lib
    enchant.out
    flite.lib
    fontconfig.lib
    freetype.out
    gdk-pixbuf.out
    glib.out
    graphene.out
    gst_all_1.gst-plugins-bad.out
    gst_all_1.gst-plugins-base.out
    gst_all_1.gstreamer.out
    gtk3.out
    gtk4.out
    harfbuzz.out
    harfbuzzFull.out
    hyphen.out
    icu74.out
    kdePackages.wayland.out
    lcms.out
    libavif.out
    libbacktrace.out
    libepoxy.out
    libevent.out
    libgcc.lib
    libgbm.out
    libgcrypt.lib
    libgpg-error.out
    libjpeg8.out
    libpsl.out
    libopus.out
    libmanette.out
    libnghttp2.lib
    libpng.out
    libsecret.out
    libsoup_3.out
    libtasn1.out
    libwebp.out
    libx11.out
    libxcb.out
    libxcomposite.out
    libxcursor.out
    libxdamage.out
    libxfixes.out
    libxi.out
    libxkbcommon.out
    libxml2_13.out
    libxrandr.out
    libxrender.out
    libxslt.out
    nspr.out
    nss.out
    pango.out
    sqlite.out
    systemd.out
    vulkan-loader.out
    xorg_sys_opengl.out
    zlib.out
  ];
}

