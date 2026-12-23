{self, ...}: {
  flake.modules.nixos.alpha = let
    username = "max";
  in {
    imports = [
      self.modules.nixos.max-personal # -> imports users/max which sets up HomeManager
    ];

    home-manager.users.${username} = {pkgs, ...}: {
      home.packages = with pkgs; [
        nvtop
      ];
    };
  };
}
