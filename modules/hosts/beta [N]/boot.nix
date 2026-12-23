{
  flake.modules.nixos.beta = {
    boot = {
      loader = {
        efi.canTouchEfiVariables = true;

        grub = {
          enable = true;
          efiSupport = true;
          # Required as we have a luks encrypted system
          device = "nodev";
          configurationLimit = 10;
        };
      };

      initrd = {
        availableKernelModules = [
          "xhci_pci"
          "thunderbolt"
          "nvme"
          "usb_storage"
          "sd_mod"
          "rtsx_pci_sdmmc"
        ];
        kernelModules = ["dm-snapshot"];
      };
    };
  };
}
