{inputs, ...}: {
  /**
  Sets up the homeserver mounts, either owned by the given user or read-only
  for all users.

  CIFS maps every file of a share to a single uid/gid, so unlike aspects
  using `dotfiles.users` the mounts can only belong to one user. Services with
  `DynamicUser` have no fixed uid to map to, so without a user the files
  belong to root and every user may read them, but nobody may write them.

  A host can use this factory with only one set of arguments, as the instances
  would set the same autofs master map. Several aspects may import it with the
  same arguments: the module system then keeps one instance.

  # Type

  ```
  mount-homeserver :: { username :: String | Null; map :: String; } -> Module
  ```

  # Arguments

  An attribute set with:

  username
  : Name of the user owning the mounted files. Defaults to `null`: read-only
    for every user.

  map
  : Name of the secret holding the autofs map of the shares, see
    `secrets/README.md`. Defaults to `"homeserver-map"`.

  # Example

  ```nix
  {self, ...}: {
    flake.modules.nixos.<name> = {
      imports = [(self.factory.mount-homeserver {username = "max";})];
    }
  }
  ```
  */
  config.flake.factory.mount-homeserver = {
    username ? null,
    map ? "homeserver-map",
  }: {
    config,
    lib,
    pkgs,
    ...
  }: let
    ownerOptions =
      if username == null
      then [
        "ro"
        "uid=0"
        "gid=0"
        # Without unix extensions, the permissions CIFS shows for every file
        "file_mode=0444"
        "dir_mode=0555"
      ]
      else let
        user = config.users.users.${username};
      in [
        "rw"
        "uid=${toString user.uid}"
        "gid=${toString config.users.groups.${user.group}.gid}"
      ];

    # Without the credentials, as the parser of the master map rejects the `/`
    # of their path. The map entries add them, see `homeserver-map` below.
    mountOptions = lib.concatStringsSep "," (
      [
        "-fstype=cifs"
        "soft" # prevent hanging on network split
        "iocharset=utf8"
      ]
      ++ ownerOptions
    );
  in {
    # Instances with the same arguments are one module, so the aspects of a
    # host can each import the shares they need. Different arguments still
    # conflict, on the master map below.
    key = "mount-homeserver-${map}-${toString username}";

    environment.systemPackages = with pkgs; [cifs-utils];

    # The shares are mounted on access and unmounted when idle. autofs instead
    # of `fileSystems`, as that needs the shares at evaluation and they would
    # end up in this public repository and the Nix store.
    services.autofs = {
      enable = true;
      timeout = 60;
      autoMaster = "/- file:${config.age.secrets.homeserver-map.path} ${mountOptions}";
    };

    # The path of the map stays the same when its content changes
    systemd.services.autofs.restartTriggers = [config.age.secrets.homeserver-map.file];

    # Their content is documented in `secrets/README.md`
    age.secrets = {
      homeserver-map = {
        file = "${inputs.self}/secrets/${map}.age";
        mode = "0400";
      };
      # The path is fixed, as the map refers to it
      smb-credentials = {
        file = "${inputs.self}/secrets/smb-credentials.age";
        path = "/run/agenix/smb-credentials";
        mode = "0400";
      };
    };
  };
}
