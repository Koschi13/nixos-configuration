{self, ...}: {
  # Music Assistant on http://ma.lan, behind `reverse-proxy`: the music and
  # audiobooks of the homeserver, streamed to the Sonos speakers. Home
  # Assistant controls it through its `music_assistant` integration. Its
  # settings (settings.json), library and play history with the progress of
  # audiobooks (library.db), users (auth.db) and playlists live in
  # /var/lib/private/music-assistant. With `backup`, that is backed up. The
  # cache lives in /var/cache/private/music-assistant and is not.
  #
  # The shares come from the secret `homeserver-media-map`, read-only, see
  # `secrets/README.md`. Everything else is configured in the UI: a
  # "Filesystem (local disk)" provider for the music share, the
  # Audiobookshelf provider for the audiobooks, see `audiobookshelf`, and the
  # Sonos provider, which finds the speakers over mDNS. Upstream adds the
  # Sonos provider itself once it sees a speaker, the nixpkgs package patches
  # that out, so it is added by hand. Each of its players becomes a media
  # player in Home Assistant.
  #
  # The base URL (Settings → Core → Webserver) is set to http://ma.lan in the
  # UI. Its default is http://<IP>:8095, which the firewall keeps closed, and
  # the login with Home Assistant redirects back to it.
  #
  # Users log in with their Home Assistant account. The first visit creates
  # the admin of Music Assistant's own accounts; it then adds the Home
  # Assistant provider with the URL http://ha.lan (the browser is redirected
  # there to log in, so not 127.0.0.1) and a long-lived access token of a Home
  # Assistant admin. From then on the login page offers Home Assistant, and
  # the first login of a Home Assistant user creates their account, as admin
  # if they are one in Home Assistant. Play history is per account. The
  # progress of audiobooks is that of the Audiobookshelf account the provider
  # logs in with: for progress per person, each gets an Audiobookshelf
  # provider with their own account, and Music Assistant limits the
  # providers each user sees (Settings → Users). Admins see all of them.
  #
  # Nix only installs the Python dependencies of the providers listed in
  # `providers`. A provider added in the UI that is missing there fails to
  # load: add it to the list and deploy.
  flake.modules.nixos.music-assistant = {
    config,
    lib,
    ...
  }: let
    domain = "ma.lan";
    # Music Assistant's default, not configurable in Nix
    webPort = 8095;
  in {
    imports = with self.modules.nixos; [
      dotfiles-backup
      reverse-proxy

      # No user: the service runs as a dynamic user without a fixed uid. The
      # same instance as in `audiobookshelf`.
      (self.factory.mount-homeserver {map = "homeserver-media-map";})
    ];

    services.music-assistant = {
      enable = true;
      providers = [
        # ARD's on-demand audio: podcasts, radio plays, documentaries
        "ard_audiothek"
        # The audiobooks, with their progress synced both ways, see
        # `audiobookshelf`
        "audiobookshelf"
        "filesystem_local"
        # Connects to Home Assistant, which enables "Log in with Home
        # Assistant", see above
        "hass"
        # Music from a server with the Subsonic API, e.g. Navidrome. Added in
        # the UI with the URL and an account of that server.
        "opensubsonic"
        # Live radio from the community directory radio-browser.info, which
        # lists the streams of the stations themselves. Unlike TuneIn, no ad
        # before a station starts.
        "radiobrowser"
        "sonos"
        "spotify"
      ];
      # Opens the stream port 8097, which the speakers fetch the audio from,
      # and 8927 of the built-in Sendspin player. The web UI on 8095 listens
      # on all interfaces, the firewall keeps it closed and nginx in front of
      # it. No AirPlay provider: the Sonos speakers receive AirPlay
      # themselves.
      openFirewall = true;
      # The cache (artwork thumbnails, collages, responses of the metadata
      # providers) in a directory of its own, out of the backup. Its default is
      # inside the state directory, as it ignores `--config`.
      extraOptions = [
        "--config"
        "/var/lib/music-assistant"
        "--cache-dir"
        "/var/cache/music-assistant"
      ];
    };

    systemd.services.music-assistant.serviceConfig.CacheDirectory = "music-assistant";

    services.nginx.virtualHosts.${domain}.locations."/" = {
      proxyPass = "http://127.0.0.1:${toString webPort}";
      # The frontend talks to the server over a websocket
      proxyWebsockets = true;
    };

    # mDNS, which discovers the Sonos speakers. Also opened by
    # `home-assistant`, but Music Assistant finds them on its own.
    networking.firewall.allowedUDPPorts = [5353];

    # With `DynamicUser`, /var/lib/music-assistant is only a symlink to this
    # directory, which restic would store as a link instead of following it.
    dotfiles.backup.paths = lib.mkIf config.dotfiles.backup.enable [
      "/var/lib/private/music-assistant"
    ];
  };
}
