{self, ...}: {
  # Audiobookshelf on http://abs.lan, behind `reverse-proxy`: the audiobooks of
  # the homeserver, with chapters, series and the listening progress of each
  # account. Its database (config/absdatabase.sqlite) and covers, author
  # images, its own daily backups and the cache (metadata/) live in
  # /var/lib/audiobookshelf. With `backup`, that is backed up.
  #
  # The audiobooks share comes from the secret `homeserver-media-map`,
  # read-only, see `secrets/README.md`, and is added in the UI as the folder
  # of a library of the type "Books". CIFS reports no changes, so the folder
  # watcher misses new books: the library gets a scheduled scan instead
  # (library settings → Schedule).
  #
  # Accounts are Audiobookshelf's own, it can't log in with Home Assistant.
  # The first visit creates the root account, which adds the others under
  # Settings → Users.
  #
  # `music-assistant` plays the books on the Sonos speakers through its
  # Audiobookshelf provider, with the URL http://127.0.0.1:8000 and an
  # account of this server. It reads and writes the progress of that
  # account, so the progress is the same in the apps of Audiobookshelf and in
  # Music Assistant.
  flake.modules.nixos.audiobookshelf = {
    config,
    lib,
    ...
  }: let
    domain = "abs.lan";
    audiobookshelfConfig = config.services.audiobookshelf;
  in {
    imports = with self.modules.nixos; [
      dotfiles-backup
      reverse-proxy

      # The same instance as in `music-assistant`, so both read the same
      # mounts
      (self.factory.mount-homeserver {map = "homeserver-media-map";})
    ];

    services.audiobookshelf = {
      enable = true;
      # The defaults, set here as nginx and Music Assistant use them
      host = "127.0.0.1";
      port = 8000;
    };

    services.nginx.virtualHosts.${domain}.locations."/" = {
      proxyPass = "http://${audiobookshelfConfig.host}:${toString audiobookshelfConfig.port}";
      # The web UI and the apps get progress and library changes over a
      # websocket
      proxyWebsockets = true;
    };

    dotfiles.backup.paths = lib.mkIf config.dotfiles.backup.enable [
      "/var/lib/${audiobookshelfConfig.dataDir}"
    ];
  };
}
