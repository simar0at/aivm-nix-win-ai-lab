{ config, lib, pkgs, ... }:

let
  user = config.userSeparation.user;
  uid = config.userSeparation.uid;
  gid = config.users.groups.users.gid;

  # Mount options for the folders listed in mountList: owned by agent, nobody else
  # (except root) has access. The "ro" set additionally keeps agent from writing,
  # so it cannot plant files that Windows later runs (e.g. a malicious extension).
  agentDrvfs = "uid=${toString uid},gid=${toString gid},umask=077";
  agentDrvfsRo = "ro,uid=${toString uid},gid=${toString gid}";

  # Windows folders shared with the agent. Which ones depends on the host (user
  # name, drives), so they are not part of this config: the build script writes
  # them to this file, one per line as "<mount point> <Windows path>", or
  # "ro <mount point> <Windows path>" for a read-only folder, e.g.
  #   /mnt/aivm C:\Users\jane doe\aivm
  #   ro /mnt/c/Users/jane doe/.vscode/extensions C:\Users\jane doe\.vscode\extensions
  # The Windows path comes last and may contain spaces (as may the mount point).
  # If a mount point is listed more than once, its last line wins, so a folder can
  # be re-pointed by appending a line. Read at boot, not at evaluation, so the
  # config is identical on every host and /etc/nixos stays a plain checkout.
  # Root-only: whatever it lists becomes visible to the agent (writable unless
  # the line starts with "ro").
  mountList = "/var/lib/aivm/mounts";
in
{
  wsl.defaultUser = user;
  
  # IMPORTANT!
  # Never enable this! Agents can then create Windows programs
  # anywhere they like within the VM and run them with the Windows
  # user's privileges. They can then e. g. open other programs or
  # act in any way the user can e. g. delete files.
  wsl.wslConf.interop.enabled = false;
  # IMPORTANT!
  
  wsl.wslConf.interop.appendWindowsPath = false;
  wsl.interop.register = false;
  wsl.interop.includePath = false;
  wsl.startMenuLaunchers = false;

  # No Windows drive is mounted automatically, not even for root: the only Windows
  # paths in the VM are the explicit drvfs mounts of mountList (root may mount more
  # manually). WSLg lands at /mnt/wslg now that there is no automount root.
  wsl.wslConf.automount.enabled = false;

  systemd.tmpfiles.rules = [
    "z /mnt/wslg 0700 root root -"
  ];

  # Mounts the folders in mountList, at the point in boot where fileSystems entries would
  # be mounted. A line that fails (e.g. a drive that is gone) is skipped and marks the
  # unit failed, like a fileSystems entry with nofail. Not restarted by nixos-rebuild
  # switch: an edited list takes effect on the next start (wsl --shutdown).
  systemd.services.aivm-mounts = {
    description = "Mount the Windows folders listed in ${mountList}";
    wantedBy = [ "local-fs.target" ];
    before = [ "local-fs.target" ];
    after = [ "local-fs-pre.target" ];
    unitConfig = {
      DefaultDependencies = false;
      ConditionPathExists = mountList;
    };
    restartIfChanged = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [ pkgs.util-linux pkgs.coreutils pkgs.gnused ];
    script = ''
      status=0
      declare -A seen
      # Grammar: "<mount point> <Windows path>", or "ro <mount point> <Windows
      # path>" to mount the folder read-only for agent. " <letter>:\" cannot occur
      # inside a Windows path component, so it splits the line uniquely and both
      # fields may contain spaces. A UTF-8 BOM and trailing whitespace (CRs, spaces)
      # are stripped, in case the file was saved by a Windows editor or written by
      # cmd, whose echo appends a space to every line inside a ( ) block. Read
      # bottom-up and skip mount points already seen, so the last line per mount
      # point wins and a folder can be re-pointed by appending a line.
      split='^(.*[^[:space:]])[[:space:]]+([A-Za-z]:\\.*)$'
      target_re='^/mnt/[A-Za-z0-9_-][A-Za-z0-9_. /-]*$'
      while IFS= read -r line; do
        case "$line" in ""|"#"*) continue ;; esac
        opts=${agentDrvfs}
        if [[ "$line" == "ro "* ]]; then
          opts=${agentDrvfsRo}
          line=''${line#ro }
        fi
        if [[ "$line" =~ $split ]]; then
          target=''${BASH_REMATCH[1]}
          source=''${BASH_REMATCH[2]}
        else
          target=""
        fi
        # Anywhere below /mnt, and not WSL's own /mnt/wsl, /mnt/wslg.
        if [ -z "$target" ] || [[ ! "$target" =~ $target_re ]] \
            || [ "$target" = /mnt/wsl ] || [ "$target" = /mnt/wslg ]; then
          echo "skipping invalid line: $line" >&2
          status=1
          continue
        fi
        if [ -n "''${seen[$target]+x}" ]; then
          echo "ignoring $source for $target: overridden by a later line"
          continue
        fi
        seen[$target]=1
        if mountpoint -q "$target"; then
          continue
        fi
        mkdir -p "$target"
        if mount -t drvfs -o "$opts" "$source" "$target"; then
          echo "mounted $source at $target"
        else
          echo "mounting $source at $target failed" >&2
          status=1
        fi
      done < <(sed '1s/^\xEF\xBB\xBF//; s/[[:space:]]*$//; $a\\' ${mountList} | tac)
      exit $status
    '';
  };

  systemd.units."tmp-.X11\\x2dunix-X0.mount".enable = lib.mkForce false;

  wsl.wslConf.network.generateResolvConf = false;
  networking.resolvconf.enable = false;
  environment.etc."resolv.conf" = lib.mkForce {
    mode = "0644";
    text = ''
      nameserver 10.255.255.254
    '';
  };

  networking.nftables.enable = true;

  networking.firewall.checkReversePath = false;

  networking.nftables.tables.block-shares = {
    family = "inet";
    content = ''
      chain output {
        type filter hook output priority 0; policy accept;
        tcp dport { 139, 445, 2049 } drop
        udp dport { 137, 138, 2049 } drop
      }
    '';
  };

  networking.nftables.tables.agent-isolation = {
    family = "inet";
    content = ''
      set private4 {
        type ipv4_addr; flags interval
        elements = { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16,
                     100.64.0.0/10, 224.0.0.0/4, 255.255.255.255 }
      }
      set private6 {
        type ipv6_addr; flags interval
        elements = { fc00::/7, fe80::/10, ff00::/8 }
      }
      chain output {
        type filter hook output priority 0; policy accept;
        meta skuid != ${toString uid} accept

        ip  daddr @private4 meta l4proto { tcp, udp } th dport 53 accept
        ip6 daddr @private6 meta l4proto { tcp, udp } th dport 53 accept

        ip  daddr @private4 drop
        ip6 daddr @private6 drop
      }
    '';
  };
}
