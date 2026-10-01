{ config, lib, pkgs, modulesPath, ... }:
# Dynabook Portege X30W-J: i7-1185G7 (Tiger Lake), 16 GiB, 512 GB SATA SSD,
# Iris Xe, AX201, 13.3" 1920x1080 convertible with Wacom pen + touch.
# Took over the name from the retired acer.
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.initrd.luks.devices.luksroot.device = "/dev/disk/by-partlabel/cryptroot";

  networking.hostName = "wind-tempos";
  networking.wireless.enable = true;
  # APs live in /etc/wpa_supplicant/imperative.conf, unmanaged so no PSK lands
  # in the repo. userControlled + the group below lets wpa_cli drive it without
  # sudo; allowAuxiliaryImperativeNetworks keeps imperative.conf primary, since
  # userControlled alone points wpa_supplicant at an empty nixos.conf.
  networking.wireless.userControlled = true;
  networking.wireless.allowAuxiliaryImperativeNetworks = true;
  # AX201 iwlwifi ucode, SOF audio firmware
  hardware.enableRedistributableFirmware = true;
  hardware.bluetooth.enable = true;

  # NAS (10.0.30.0/24) and the cluster are only reachable through xen. Key is
  # generated on first start; the peer entry on xen is keyed to its pubkey.
  networking.wireguard.interfaces.wg0 = {
    ips = [ "10.0.20.108/24" ];
    generatePrivateKeyFile = true;
    privateKeyFile = "/etc/wireguard-keys/wind-tempos-xen";
    peers = [{
      publicKey = "5xodOxP3JGfj9bqysb+/lg0UUSK7ig27flLlT5+1dRI=";
      allowedIPs = [ "10.0.20.1/32" "10.0.30.0/24" "10.0.40.0/24" ];
      endpoint = "xen.wesl.ee:51871";
      # roams between NATs
      persistentKeepalive = 25;
    }];
  };

  fileSystems."/mnt/my-cloud" = {
    device = "10.0.30.1:/personal";
    fsType = "nfs";
    options = [ "noauto" "x-systemd.idle-timeout=60" "x-systemd.mount-timeout=5s" ];
  };

  fileSystems."/mnt/public" = {
    device = "10.0.30.1:/public";
    fsType = "nfs";
    options = [ "noauto" "x-systemd.idle-timeout=60" "x-systemd.mount-timeout=5s" ];
  };

  # YubiKey holds the gpg/pass keys; scdaemon talks CCID to it directly
  hardware.gpgSmartcards.enable = true;

  services.openssh.enable = true;

  environment.systemPackages = [ pkgs.iw pkgs.wireguard-tools ];

  # base.nix npm-installs claude-code, a prebuilt ELF wanting /lib64/ld-linux.
  programs.nix-ld.enable = true;

  # xf86-video-intel predates Xe; modesetting is the supported path.
  services.xserver = {
    videoDrivers = [ "modesetting" ];
    dpi = 166; # 1920x1080 over 13.3"
    wacom.enable = true;
    # Stock X blanks at 10min with DPMS right behind it. Minutes: panel off at 30.
    serverFlagsSection = ''
      Option "BlankTime"   "0"
      Option "StandbyTime" "0"
      Option "SuspendTime" "0"
      Option "OffTime"     "30"
    '';
  };

  hardware.graphics = {
    enable = true;
    extraPackages = [ pkgs.intel-media-driver ];
  };

  # The firmware never raises SW_TABLET_MODE (not even with intel_hid's
  # enable_sw_tablet_mode), but the Intel hinge sensor reports the fold angle:
  # ~100 open, 330-360 folded flat, wrapping to a few degrees past 360.
  # /run/hinge-mode: laptop (<= 180), tent (past 180), tablet (folded flat).
  # Tablet is only entered from >= 330, so closing the lid (also near 0)
  # never counts; each edge has a margin so jitter there can't flap.
  # Raw sysfs reads return 0; only the buffer streams, samples are three s16
  # angles in 32-bit slots + a 64-bit timestamp.
  systemd.services.hinge-mode = {
    description = "Hinge angle -> /run/hinge-mode";
    wantedBy = [ "multi-user.target" ];
    path = [ pkgs.coreutils pkgs.gnugrep pkgs.gawk ];
    serviceConfig.Restart = "always";
    script = ''
      d=$(dirname $(grep -lx hinge /sys/bus/iio/devices/iio:device*/name))
      for f in $d/scan_elements/*_en; do echo 1 > $f; done
      echo laptop > /run/hinge-mode
      echo 1 > $d/buffer/enable
      trap 'echo 0 > $d/buffer/enable' EXIT
      stdbuf -oL od -An -td2 -w24 -v /dev/$(basename $d) | awk 'BEGIN { m = "laptop" } {
        h = $1
        n = m
        if (m == "tablet") { if (h > 30 && h < 300) n = h >= 190 ? "tent" : "laptop" }
        else if (h >= 330) n = "tablet"
        else if (m == "laptop" && h >= 190) n = "tent"
        else if (m == "tent" && h <= 170) n = "laptop"
        if (n != m) { m = n; print m > "/run/hinge-mode"; close("/run/hinge-mode") }
      }'
    '';
  };

  # K+DCAN / BMW scanner cables are FTDI; EDIABAS K-line timing wants the
  # latency timer at 1ms instead of 16.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb-serial", DRIVER=="ftdi_sio", ATTR{latency_timer}="1"
  '';

  powerManagement = {
    enable = true;
    powertop.enable = true;
  };

  services.tlp = {
    enable = true;
    extraConfig = ''
      CPU_SCALING_GOVERNOR_ON_BAT=powersave
      ENERGY_PERF_POLICY_ON_BAT=powersave
    '';
  };

  services.acpid.enable = true;
  services.thermald.enable = true;
  services.fwupd.enable = true;

  i18n.defaultLocale = "en_US.UTF-8";

  boot.initrd.availableKernelModules = [ "xhci_pci" "thunderbolt" "ahci" "usb_storage" "sd_mod" "rtsx_pci_sdmmc" ];
  boot.initrd.kernelModules = [ "dm-snapshot" ];
  boot.kernelModules = [ "kvm-intel" ];
  boot.extraModulePackages = [ ];

  # LVM inside LUKS, so swap is encrypted and hibernate works.
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
    # The 90s device timeout runs while the LUKS prompt waits, so a slow
    # passphrase dropped boot into the emergency shell.
    options = [ "noatime" "x-systemd.device-timeout=0" ];
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/BOOT";
    fsType = "vfat";
    options = [ "umask=0077" ];
  };

  swapDevices = [ { device = "/dev/disk/by-label/swap"; } ];
  boot.resumeDevice = "/dev/disk/by-label/swap";

  # zram first, the swap LV is hibernate + overflow
  zramSwap = {
    enable = true;
    memoryPercent = 25;
    priority = 100;
  };

  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.admin_reserve_kbytes" = 262144;
  };

  systemd.oomd.enableUserSlices = true;

  networking.useDHCP = lib.mkDefault true;

  powerManagement.cpuFreqGovernor = lib.mkDefault "powersave";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  users.users.wesl-ee.extraGroups = [ "wpa_supplicant" ];
  users.users.wesl-ee.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJUeDgV2tPJfvb50hlFDwHjhD/7LSu9DOGIG8dvQC23N wesl-ee@divinity"
  ];

  # common.nix pins 22.05 for the old installs; this one is new.
  system.stateVersion = lib.mkForce "26.11";
}
