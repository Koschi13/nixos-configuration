{
  flake.modules.nixos.beta = {
    home-manager.sharedModules = [
      {
        services.kanshi.settings = [
          {
            profile = {
              name = "beta";
              outputs = [
                {
                  criteria = "Sharp Corporation 0x14F9 Unknown";
                  position = "0,0";
                  mode = "1920x1200@59.950Hz";
                }
              ];
            };
          }
        ];
      }
    ];
  };
}
