{self, ...}: {
  # Mealie, the recipe manager and meal planner, on http://mealie.lan, behind
  # `reverse-proxy`. Its data lives in the shared `postgresql` server, the
  # recipe images and other files in /var/lib/private/mealie. With `backup`,
  # both are backed up.
  #
  # Accounts are Mealie's own. The first start creates the admin
  # `changeme@example.com` with the password `MyPassword`; the setup wizard of
  # the first login replaces both. Sign-up is off, further accounts are
  # created by the admin under Settings → Users.
  flake.modules.nixos.mealie = {
    config,
    lib,
    ...
  }: let
    domain = "mealie.lan";
    mealieConfig = config.services.mealie;
  in {
    imports = with self.modules.nixos; [
      dotfiles-backup
      postgresql
      reverse-proxy
    ];

    services.mealie = {
      enable = true;
      # The package stays the one of the module, not `pkgs.stable.mealie`: the
      # module comes from unstable either way and starts the package by its
      # interface, which changes between releases. With the stable package,
      # Mealie ignored the port the unstable module set and listened on
      # gunicorn's default instead. Updates migrate the database on start, the
      # backup holds the dump from before.
      #
      # The module defaults to all interfaces
      listenAddress = "127.0.0.1";
      port = 9000;
      # Adds the database and role `mealie` to the shared server. The service
      # runs as the dynamic user `mealie`, which authenticates as the role of
      # the same name over the unix socket, so it needs no password.
      database.createLocally = true;
      settings = {
        BASE_URL = "http://${domain}";
        ALLOW_SIGNUP = "false";
        TZ = "Europe/Berlin";
      };
    };

    services.nginx.virtualHosts.${domain} = {
      # Recipe images and imports
      extraConfig = "client_max_body_size 20m;";
      locations."/" = {
        proxyPass = "http://${mealieConfig.listenAddress}:${toString mealieConfig.port}";
        proxyWebsockets = true;
      };
    };

    # The files, everything else is in the database, which `postgresql` backs
    # up. With `DynamicUser`, /var/lib/mealie is only a symlink to this
    # directory, which restic would store as a link instead of following it.
    dotfiles.backup.paths = lib.mkIf config.dotfiles.backup.enable [
      "/var/lib/private/mealie"
    ];
  };
}
