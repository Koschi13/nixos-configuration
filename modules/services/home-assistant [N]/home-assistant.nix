{self, ...}: {
  # Home Assistant on http://ha.lan, behind `reverse-proxy`. Its history (the
  # recorder) lives in the shared `postgresql` server, everything else in
  # /var/lib/hass. With `backup`, both are backed up.
  #
  # Nix owns configuration.yaml and the list of components, everything else is
  # configured in the UI and stored in /var/lib/hass: name, location and units
  # (onboarding), integrations, devices, areas, users, dashboards, automations,
  # scripts and scenes. The first visit runs the onboarding, which creates the
  # owner account.
  #
  # Nix only installs the Python dependencies of the components listed in
  # `extraComponents`. An integration added in the UI whose component is
  # missing there fails with missing requirements: add it to the list and
  # deploy. Custom integrations go in `customComponents`, custom cards in
  # `customLovelaceModules`.
  flake.modules.nixos.home-assistant = {
    config,
    lib,
    ...
  }: let
    domain = "ha.lan";
    name = "hass";
    homeAssistantConfig = config.services.home-assistant;
    # Home Assistant's default, set in the UI, see `http` below
    port = 8123;
    # The files the `!include`s below read. The UI writes to them, so they
    # can't be in the store, and Home Assistant doesn't start without them.
    uiFiles = ["automations.yaml" "scripts.yaml" "scenes.yaml"];
  in {
    imports = with self.modules.nixos; [
      dotfiles-backup
      postgresql
      reverse-proxy
    ];

    services.home-assistant = {
      enable = true;
      # The package stays the one of the module, see `mealie`. Updates come
      # with nixpkgs in flake.lock.
      extraComponents = [
        # The module's defaults, which setting the option replaces
        "analytics"
        "google_translate"
        "met"
        "isal"

        "default_config"
        "hue"
        # Exposes the entities shared with Assist to MCP clients at
        # http://ha.lan/api/mcp, with a long-lived access token
        "mcp_server"
        "sonos"
      ];
      # The recorder's database driver
      extraPackages = python3Packages: [python3Packages.psycopg2];
      config = {
        # Loads the standard set of integrations: the frontend, discovery,
        # mobile app, history, …
        default_config = {};
        # No settings in the `homeassistant:` section, so name, location,
        # units, time zone and the URLs stay editable in the UI: with any of
        # them in the YAML, Home Assistant locks all of them. The module sets
        # the time zone of the system by default, null leaves it out.
        homeassistant.time_zone = null;
        #
        # No `http:` section either: the HTTP settings live in the UI
        # (Settings → System → Network), YAML stops working in 2027.2.
        # They were set there once by importing the former YAML: listen only
        # on 127.0.0.1 and ::1, port 8123, trust X-Forwarded-For from those
        # addresses, so nginx passes on the client's address. They are kept
        # in /var/lib/hass/.storage, which the backup includes. The firewall
        # keeps 8123 closed even if they get lost.
        # Peer authentication over the unix socket as the user `hass`, so it
        # needs no password
        recorder.db_url = "postgresql://@/${name}";
        "automation ui" = "!include automations.yaml";
        "script ui" = "!include scripts.yaml";
        "scene ui" = "!include scenes.yaml";
      };
    };

    systemd.tmpfiles.rules =
      map (file: "f ${homeAssistantConfig.configDir}/${file} 0644 ${name} ${name}") uiFiles
      ++ [
        # "My media" in the media browser, e.g. the MP3s played on the Sonos
        # speakers. Without /media, which only Home Assistant OS has, this is
        # Home Assistant's default. It doesn't create the directory itself,
        # the media browser fails and uploads with it.
        "d ${homeAssistantConfig.configDir}/media 0755 ${name} ${name}"
      ];

    services.postgresql = {
      ensureDatabases = [name];
      ensureUsers = [
        {
          inherit name;
          ensureDBOwnership = true;
        }
      ];
    };

    systemd.services.home-assistant = {
      requires = ["postgresql.target"];
      after = ["postgresql.target"];
    };

    services.nginx.virtualHosts.${domain} = {
      # Backup uploads in the UI
      extraConfig = "client_max_body_size 1g;";
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        # The frontend talks to the server over a websocket
        proxyWebsockets = true;
      };
    };

    networking.firewall = {
      # Sonos speakers push their state changes to this port
      allowedTCPPorts = [1400];
      # mDNS, which discovers devices like the Sonos speakers and the Hue bridge
      allowedUDPPorts = [5353];
    };

    # Includes Home Assistant's own backups in backups/. The recorder's
    # history is in the database, which `postgresql` backs up.
    dotfiles.backup.paths = lib.mkIf config.dotfiles.backup.enable [
      homeAssistantConfig.configDir
    ];
  };
}
