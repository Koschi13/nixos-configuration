{
  flake-file.inputs = {
    # Pins waybar to 0.15.0 until https://github.com/Alexays/Waybar/issues/5477
    # is resolved, as 0.16.0 doesn't open the tray menu of Proton VPN. The
    # `upstream-issues` git hook reports once it's closed.
    nixpkgs-waybar.url = "github:nixos/nixpkgs/1d060086d60cb76a40cf37109f979d88a5bd6396";
  };
}
