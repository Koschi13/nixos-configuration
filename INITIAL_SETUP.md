# Initial setup of a new machine

Installs a host of this flake on a new machine from the NixOS ISO. It takes
three rounds: prepare the disk on the new machine, add the host on an existing
host (the YubiKey is needed to re-encrypt the secrets), then install on the new
machine. Done in this order, the secrets work from the first boot.

`<host>` is the name of the new host, `<ip>` the address of the new machine
(`ip a` on the ISO) and `<disk-id>` its disk in `/dev/disk/by-id/`.

## 1. Prepare the disk (new machine)

Boot the NixOS ISO, then:

```sh
sudo -i
nix-shell -p git tmux   # skip what the ISO already has
tmux                    # the install survives a lost SSH session
git clone https://github.com/Koschi13/nixos-configuration.git
cd nixos-configuration
ls -l /dev/disk/by-id/  # find <disk-id>
```

Partition, format and mount the disk. **This wipes `<disk-id>`!** Pick one:

```sh
./scripts/init-new-encrypted-system.sh <disk-id>   # LUKS, for desktops and notebooks
./scripts/init-new-system.sh <disk-id>             # unencrypted, for servers
```

Both create an ESP labelled `NIXBOOT`, an LVM volume group `MAIN` with the
`NIXSWAP` (16 GB) and `NIXROOT` volumes, mount everything under `/mnt` and
write `/mnt/etc/nixos/hardware-configuration.nix`.

Create the SSH host key that agenix decrypts the secrets with. openssh starts
after the secrets are decrypted, so nothing creates it in time:

```sh
mkdir -p /mnt/etc/ssh
ssh-keygen -q -t ed25519 -N "" -C root@<hostname> -f /mnt/etc/ssh/ssh_host_ed25519_key
```

Let the existing host log in as root with the YubiKey (or set a root password
with `passwd` instead):

```sh
mkdir -p /root/.ssh
cp "modules/programs/ssh [Nnd]/yubikey.pub" /root/.ssh/authorized_keys
```

## 2. Add the host (existing host, with the YubiKey)

```sh
scp root@<ip>:/mnt/etc/nixos/hardware-configuration.nix root@<ip>:/mnt/etc/ssh/ssh_host_ed25519_key.pub .
ssh root@<ip> cryptsetup luksUUID /dev/disk/by-id/<disk-id>-part2   # encrypted only
```

1. Create `modules/hosts/<host> [N]/`, e.g. by copying `alpha [N]` for a
   desktop or `fabricator [N]` for a server, and adapt it, see
   `modules/hosts/README.md`. Take `hardware-configuration.nix` into
   `hardware.nix` (`dotfiles.cpuVendor`, nixos-hardware profile), `boot.nix`
   (initrd modules) and `filesystem.nix`. For an encrypted disk, pass the
   output of `cryptsetup luksUUID` to `self.factory.luks` in
   `configuration.nix`. A host that already exists in the flake (e.g. `beta`)
   only needs its placeholders filled in.
2. Add the public key from `ssh_host_ed25519_key.pub` (without the comment) to
   `secrets/agenix-rules.nix`, and the host to the rules of every secret its
   configuration uses (`all` for desktops).
3. Re-encrypt, check that the host evaluates and publish it. Flakes only see
   files tracked by git, so `git add` before evaluating:

   ```sh
   scripts/secret-edit.sh -r
   git add -A
   nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath
   git commit -m "<host>: Add host" && git push
   ```

The host key is the host's access to the secrets. Never commit it, and don't
back it up: a lost host gets a new key and step 2 again. See the Secrets
section of `WIKI.md`.

## 3. Install (new machine)

```sh
git pull
nixos-install --flake .#<host> --no-root-passwd
nixos-enter --root /mnt -c 'passwd max'
reboot
```

If the ISO doesn't enable flakes, add
`--extra-experimental-features 'nix-command flakes'` to `nixos-install`.

After the first boot, `sudo ls /run/agenix` lists the decrypted secrets. Clone
the repository as `max` and apply further changes with `./scripts/apply.sh`, or
deploy from another host with `./scripts/deploy.sh <host>`, see
`README.md`.

## Alternative: install without internet on the ISO

For an old ISO that fails with SSL errors (outdated CA certificates, or a Nix
too old for the flake) or a slow machine: the existing host builds the system
and copies it over SSH, so the ISO only needs to reach it on the LAN. Check
`date` on the ISO first, a wrong clock causes the same SSL errors and is fixed
with `timedatectl set-ntp true` or `date -s "<YYYY-MM-DD HH:MM>"`.

**1. Prepare the disk.** On the new machine, set a root password, so the
existing host can log in:

```sh
sudo -i
passwd
ip a                    # find <ip>
ls -l /dev/disk/by-id/  # find <disk-id>
```

On the existing host, copy the install scripts over:

```sh
scp scripts/init-new-*.sh root@<ip>:
```

On the new machine, run the script and create the host key as in
[step 1](#1-prepare-the-disk-new-machine), from `/root` instead of the clone:

```sh
./init-new-encrypted-system.sh <disk-id>   # or ./init-new-system.sh <disk-id>
mkdir -p /mnt/etc/ssh
ssh-keygen -q -t ed25519 -N "" -C root@<hostname> -f /mnt/etc/ssh/ssh_host_ed25519_key
```

**2. Add the host** on the existing host, as in
[step 2](#2-add-the-host-existing-host-with-the-yubikey).

**3. Install** from the existing host instead of on the new machine:

```sh
nix build .#nixosConfigurations.<host>.config.system.build.toplevel
nix copy --to "ssh://root@<ip>?remote-store=local%3Froot%3D%2Fmnt" ./result
ssh root@<ip> nixos-install --root /mnt --system "$(readlink -f result)" --no-root-passwd --no-channel-copy
ssh -t root@<ip> nixos-enter --root /mnt -c "'passwd max'"
ssh root@<ip> reboot
```
