{self, ...}: {
  flake.modules.nixos.beta = {
    imports = [
      self.modules.nixos.max-personal # -> imports users/max which sets up HomeManager
    ];
  };
}
