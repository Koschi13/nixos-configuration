{inputs, ...}: {
  flake.modules.nixos.beta = {
    # No profile of nixos-hardware is used for this notebook, so it combines
    # the generic ones. They enable microcode updates, the Intel GPU drivers,
    # TLP and fstrim.
    imports = with inputs.nixos-hardware.nixosModules; [
      common-pc-laptop
      common-pc-laptop-ssd
      common-cpu-intel
    ];

    dotfiles.cpuVendor = "intel";
  };
}
