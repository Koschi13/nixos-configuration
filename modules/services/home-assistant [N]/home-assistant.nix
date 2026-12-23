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
    pkgs,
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

    # FreeAir Connect, https://github.com/mampfes/ha_freeair_connect, in its
    # local server mode: the units send their data to a small HTTP server of
    # the integration and fetch comfort level and operation mode from its
    # answers, so freeair-connect.de isn't involved. Each unit is added in the
    # UI with its serial number and password, "Enable local server" checked
    # and this port as the port of the local server. The FreeAir USB app sets
    # the server address of each unit to the IP of this host.
    #
    # The units always send to port 80, where nginx is, which passes their
    # paths on to the integration, see `services.nginx` below. The integration
    # listens on all interfaces, the firewall keeps the port closed.
    freeAirLocalServerPort = 8124;
    freeAirConnect = pkgs.buildHomeAssistantComponent rec {
      owner = "mampfes";
      domain = "freeair_connect";
      version = "2.3.0";
      src = pkgs.fetchFromGitHub {
        inherit owner;
        repo = "ha_freeair_connect";
        tag = version;
        hash = "sha256-tQNeL7lokAofqYOk+sqORaV/1vi9RGFJIuU9iaupuOs=";
      };
      # Decrypts the data of the units
      dependencies = [pkgs.home-assistant.python3Packages.py3rijndael];
    };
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
        # Exposes the entities shared with Assist to MCP clients at
        # http://ha.lan/api/mcp, with a long-lived access token
        "mcp_server"
        # Music Assistant on the same host, `music-assistant`. Added in the UI
        # with the URL http://127.0.0.1:8095.
        "music_assistant"
        # Zigbee: for SONOFF dongle
        "zha"
        # Discovered on the network, they fail with missing requirements
        # without their components: printers (IPP, pyipp) and Thread border
        # routers like HomePods or Nest hubs (python-otbr-api)
        "ipp"
        "thread"
      ];

      customComponents = with pkgs.home-assistant-custom-components; [
        # Hue-like scene presets for any light, see
        # https://github.com/Hypfer/hass-scene_presets
        scene_presets
        freeAirConnect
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
        # Switches the ventilation of the bedroom in the Loxone Miniserver,
        # called with `data: {einschalten: true}` or `false`. The login is in
        # secrets.yaml, see `age.secrets` below.
        rest_command.lueftung_schlafzimmer = {
          url = "http://loxone.lan/dev/sps/io/Lueftung_SZ_{{ 'Ein' if state else 'Aus' }}/Pulse";
          username = "!secret loxone_user";
          password = "!secret loxone_password";
        };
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
      # The path of secrets.yaml stays the same when its content changes
      restartTriggers = [config.age.secrets.home-assistant-secrets.file];
    };

    # The values of the `!secret`s in `config`, documented in
    # `secrets/README.md`. Linked to secrets.yaml in the config directory,
    # where Home Assistant looks for it. The backup only contains the link.
    age.secrets.home-assistant-secrets = {
      file = "${self}/secrets/home-assistant-secrets.yaml.age";
      path = "${homeAssistantConfig.configDir}/secrets.yaml";
      owner = name;
      group = name;
      mode = "0400";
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

    # The FreeAir units request http://<IP of this host>/apps/data/blucontrol/
    # and /apps/data/blucontrol/control/, which land in the default virtual
    # host of `reverse-proxy`
    services.nginx.virtualHosts."_".locations."/apps/data/blucontrol/".proxyPass = "http://127.0.0.1:${toString freeAirLocalServerPort}";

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
