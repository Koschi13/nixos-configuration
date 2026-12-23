{
  flake.modules.nixos.beta = {
    fileSystems = {
      "/" = {
        device = "/dev/mapper/MAIN-NIXROOT";
        fsType = "ext4";
      };
      "/boot" = {
        device = "/dev/disk/by-uuid/DD78-0C0B";
        fsType = "vfat";
        options = ["fmask=0022" "dmask=0022"];
      };
    };

    swapDevices = [{device = "/dev/mapper/MAIN-NIXSWAP";}];
  };
}
