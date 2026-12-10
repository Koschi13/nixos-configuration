{self, ...}: let
  hostname = "fabricator";
in {
  flake.modules.nixos.fabricator = {
    imports = with self.modules.nixos; [
      system-cli

      glance

      backup
      firefly-iii
      firefly-iii-data-importer
      firefly-importer-ing
      home-assistant
      mealie
      pgadmin
    ];

    networking.hostName = hostname;
  };
}
