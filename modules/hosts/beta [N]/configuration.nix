{
  self,
  lib,
  ...
}: let
  hostname = "beta";
in {
  flake.modules = lib.mkMerge [
    # Setup luks
    (self.factory.luks {
      inherit hostname;
      uuid = "4f8c0d9f-68f5-4ab2-aa6d-4dcdbd940b49";
      ssd = true;
    })
    {
      # The notebook for programming and everyday work, like alpha without
      # gaming
      nixos.beta = {
        imports = with self.modules.nixos; [
          system-desktop

          grub
          bluetooth
          cachix
          android
          virtualisation
        ];

        networking = {
          hostName = hostname;
        };

        # Notifications about the battery and the power supply
        home-manager.sharedModules = [{services.poweralertd.enable = true;}];
      };
    }
  ];
}
