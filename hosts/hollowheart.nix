# HP t740 home router
{ config, lib, pkgs, modulesPath, ... }:
let
  macs = {
    wan0 = "84:3a:5b:14:4c:bc"; # onboard rtl8111, 1G
    lan0 = "b4:96:91:24:b1:10"; # x550 port 1
    lan1 = "b4:96:91:24:b1:12"; # x550 port 2
  };

  lan = "br-lan";
  wan = "wan0";
  subnet = "10.0.0.0/24";

  # CAKE rates, ~92% of measured
  up = "36Mbit";
  down = "880Mbit";

  forwards = {
    "3724" = "10.0.0.22 . 3724";
    "8085" = "10.0.0.22 . 8085";
    "8630" = "10.0.0.30 . 30630";
    "8530" = "10.0.0.30 . 30530";
    "32400" = "10.0.0.30 . 32400";
    "4001" = "10.0.0.22 . 4001";
    "8448" = "10.0.0.28 . 8448";
    "22" = "10.0.0.21 . 22";
    "51871" = "10.0.0.21 . 51871";
    "443" = "10.0.0.21 . 443";
    "80" = "10.0.0.21 . 80";
  };
in
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;

  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usb_storage" "usbhid" "sd_mod" "sdhci_pci" ];
  hardware.cpu.amd.updateMicrocode = true;
  hardware.enableRedistributableFirmware = true;

  fileSystems."/" = {
    device = "/dev/disk/by-label/hollowheart";
    fsType = "ext4";
    options = [ "noatime" ];
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/HHBOOT";
    fsType = "vfat";
    options = [ "umask=0077" ];
  };

  zramSwap.enable = true;

  # sp5100_tco
  systemd.settings.Manager.RuntimeWatchdogSec = "30s";

  networking.hostName = "hollowheart";
  networking.useNetworkd = true;
  networking.useDHCP = false;
  networking.nameservers = [ "127.0.0.1" "::1" ];
  services.resolved.enable = false;

  systemd.network = {
    enable = true;

    config.networkConfig = {
      IPv4Forwarding = true;
      IPv6Forwarding = true;
    };

    links = lib.mapAttrs' (name: mac: lib.nameValuePair "10-${name}" {
      matchConfig.PermanentMACAddress = mac;
      linkConfig.Name = name;
    }) macs;

    netdevs."20-${lan}".netdevConfig = {
      Kind = "bridge";
      Name = lan;
    };

    networks = {
      "30-lan-ports" = {
        matchConfig.Name = "lan*";
        networkConfig.Bridge = lan;
        linkConfig.RequiredForOnline = "no";
      };

      "40-${lan}" = {
        matchConfig.Name = lan;
        address = [ "10.0.0.1/24" ];
        # online == wan0 routable, lan carrier is irrelevant
        linkConfig.RequiredForOnline = "no";
        networkConfig = {
          DHCPServer = true;
          IPv6SendRA = true;
          DHCPPrefixDelegation = true;
          IPv6AcceptRA = false;
          ConfigureWithoutCarrier = true;
        };
        dhcpServerConfig = {
          PoolOffset = 150;
          PoolSize = 100;
          DNS = "_server_address";
          DefaultLeaseTimeSec = "12h";
          MaxLeaseTimeSec = "24h";
        };
        dhcpServerStaticLeases = [
          { MACAddress = "42:06:bb:78:fd:fe"; Address = "10.0.0.214"; } # shepherdess
        ];
        dhcpPrefixDelegationConfig = {
          UplinkInterface = wan;
          SubnetId = 0;
          Announce = true;
        };
        ipv6SendRAConfig = {
          DNS = "_link_local";
          # outrank stray RAs due to incidental misconfigured devices
          RouterPreference = "high";
        };
      };

      "20-${wan}" = {
        matchConfig.Name = wan;
        networkConfig = {
          DHCP = "yes";
          IPv6AcceptRA = true;
        };
        dhcpV4Config.UseDNS = false;
        dhcpV6Config = {
          PrefixDelegationHint = "::/60";
          UseDNS = false;
        };
        ipv6AcceptRAConfig.UseDNS = false;
        linkConfig.RequiredForOnline = "routable";
      };
    };
  };

  networking.firewall.enable = false;
  networking.nftables = {
    enable = true;
    ruleset = ''
      table inet router {
        map portfwd {
          type inet_service : ipv4_addr . inet_service
          elements = { ${lib.concatStringsSep ", " (lib.mapAttrsToList (p: t: "${p} : ${t}") forwards)} }
        }

        chain input {
          type filter hook input priority filter; policy drop;
          ct state vmap { established : accept, related : accept, invalid : drop }
          iif lo accept
          meta l4proto { icmp, ipv6-icmp } accept
          iifname "${lan}" tcp dport { 22, 53 } accept
          iifname "${lan}" udp dport { 53, 67, 5353 } accept
          iifname "${wan}" udp dport { 68, 546 } accept
        }

        chain forward {
          type filter hook forward priority filter; policy drop;
          ct state vmap { established : accept, related : accept, invalid : drop }
          iifname "${lan}" accept
          ct status dnat accept
          meta l4proto ipv6-icmp accept
        }

        chain prerouting {
          type nat hook prerouting priority dstnat;
          iifname "${wan}" meta nfproto ipv4 meta l4proto { tcp, udp } dnat ip to th dport map @portfwd
          # hairpin: lan -> own public ip, but not the router's lan addr (ssh on 22)
          iifname "${lan}" fib daddr type local ip daddr != ${subnet} meta l4proto { tcp, udp } dnat ip to th dport map @portfwd
        }

        chain postrouting {
          type nat hook postrouting priority srcnat;
          oifname "${wan}" meta nfproto ipv4 masquerade
          iifname "${lan}" oifname "${lan}" ct status dnat masquerade
        }

        # LoL
        chain qos {
          type filter hook postrouting priority mangle;
          oifname != "${wan}" return
          udp dport 5000-5500 ip dscp set ef
          udp dport 5000-5500 ip6 dscp set ef
          ct mark set ip dscp or 128
          ct mark set ip6 dscp or 128
        }
      }
    '';
  };

  # egress shaped on wan0
  systemd.services.cake = {
    description = "CAKE shaping on ${wan}";
    wantedBy = [ "multi-user.target" ];
    bindsTo = [ "sys-subsystem-net-devices-${wan}.device" ];
    after = [ "sys-subsystem-net-devices-${wan}.device" ];
    path = [ pkgs.iproute2 ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ip link add ifb-${wan} type ifb 2>/dev/null || true
      ip link set ifb-${wan} up
      tc qdisc replace dev ${wan} root cake bandwidth ${up} docsis nat dual-srchost diffserv4 ack-filter
      tc qdisc replace dev ifb-${wan} root cake bandwidth ${down} docsis nat dual-dsthost diffserv4 ingress
      tc qdisc del dev ${wan} ingress 2>/dev/null || true
      tc qdisc add dev ${wan} handle ffff: ingress
      tc filter add dev ${wan} parent ffff: matchall action ctinfo dscp 63 128 action mirred egress redirect dev ifb-${wan}
    '';
  };

  systemd.services.blocky = {
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
  };

  services.blocky = {
    enable = true;
    settings = {
      ports = {
        dns = 53;
        http = "127.0.0.1:4000";
      };
      upstreams = {
        init.strategy = "fast";
        groups.default = [
          "tcp-tls:1.1.1.1:853#cloudflare-dns.com"
          "tcp-tls:9.9.9.9:853#dns.quad9.net"
        ];
      };
      # list downloads before blocky itself answers
      bootstrapDns = [ "tcp+udp:1.1.1.1" ];
      customDNS.mapping."plex.xen.wesl.ee" = "10.0.0.30";
      blocking = {
        denylists.ads = [
          "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
          "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro.txt"
        ];
        clientGroupsBlock.default = [ "ads" ];
        loading.strategy = "fast";
      };
      caching.prefetching = true;
      queryLog.type = "none";
    };
  };

  # .local resolution on the box
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    allowInterfaces = [ lan ];
    publish = {
      enable = true;
      addresses = true;
    };
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  users.users.wesl-ee.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJUeDgV2tPJfvb50hlFDwHjhD/7LSu9DOGIG8dvQC23N wesl-ee@divinity"
  ];
  # key-only box with no password set
  security.sudo.wheelNeedsPassword = false;
  nix.settings.trusted-users = [ "wesl-ee" ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  environment.systemPackages = with pkgs; [
    neovim
    git
    tcpdump
    ethtool
    conntrack-tools
    dig
    iperf3
    htop
  ];

  system.stateVersion = "26.11";
}
