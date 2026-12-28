{
  flake.modules.nixos.alpha = {
    boot = {
      loader.grub = {
        useOSProber = true;
        default = "saved";
      };

      initrd = {
        # TODO: revisit, to see what is actually needed and not already automatically loaded
        availableKernelModules = [
          "nvme"
          "xhci_pci"
          "ahci"
          "usbhid"
          "usb_storage"
          "sd_mod"
        ];
        kernelModules = ["dm-snapshot"];
      };
    };
  };
}
