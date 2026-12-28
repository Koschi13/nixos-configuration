{
  flake.modules.nixos.grub = {
    config,
    lib,
    ...
  }: let
    emergencyName = "Emergency shell";
    safeGraphicsName = "Safe graphics";
  in {
    boot.loader = {
      efi.canTouchEfiVariables = true;

      grub = {
        enable = true;
        efiSupport = true;
        # Required as we have a luks encrypted system
        device = "nodev";
        configurationLimit = 10;
        memtest86.enable = true;

        extraEntries = ''
          # Hidden if the firmware does not support it
          if fwsetup --is-supported; then
            menuentry "UEFI Firmware Settings" --class efi --id uefi-firmware {
              fwsetup
            }
          fi

          menuentry "Reboot" --class restart --id reboot {
            reboot
          }

          menuentry "Power off" --class shutdown --id poweroff {
            halt
          }
        '';

        # With `default = "saved"` GRUB remembers every booted NixOS entry.
        # Replaces the function doing so, to never remember a rescue entry.
        extraConfig = lib.mkIf (config.boot.loader.grub.default == "saved") ''
          insmod regexp
          function savedefault {
            if regexp '(${emergencyName}|${safeGraphicsName})$' "''${chosen}"; then
              true
            elif [ -z "''${boot_once}" ]; then
              saved_entry="''${chosen}"
              save_env saved_entry
            fi
          }
        '';
      };
    };

    # Each one adds a boot entry to every generation
    specialisation = {
      # Root shell without any services, for when the system does not start
      emergency.configuration = {
        boot = {
          loader.grub.configurationName = emergencyName;
          kernelParams = ["systemd.unit=emergency.target"];
        };
        # Without a root password the shell would refuse to open. The disk is
        # still protected by the LUKS password, and an existing root password
        # is still asked for.
        systemd.services.emergency.environment.SYSTEMD_SULOGIN_FORCE = "1";
      };

      # Does not load the GPU driver, for when it breaks the display
      safe-graphics.configuration.boot = {
        loader.grub.configurationName = safeGraphicsName;
        kernelParams = ["nomodeset"];
      };
    };
  };
}
