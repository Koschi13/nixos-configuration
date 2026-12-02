{inputs, ...}: {
  imports = [
    inputs.treefmt-nix.flakeModule
    inputs.git-hooks.flakeModule
  ];

  perSystem = {
    config,
    pkgs,
    ...
  }: let
    # Refuses to commit plaintext secrets: everything staged in secrets/ (but
    # the rules and their documentation) has to be encrypted by age and everything in keys/ by gpg.
    secrets-guard = pkgs.writers.writePython3Bin "secrets-guard" {} ''
      import fnmatch
      import os
      import subprocess
      import sys

      GIT = "${pkgs.lib.getExe pkgs.git}"

      # Binary OpenPGP message, starting with a public-key encrypted session
      # key packet (old or new packet format)
      GPG_PACKETS = b"\x84\x85\x86\x87\xc1"

      # The first matching pattern wins. A file passes if the check accepts
      # its staged content, `None` refuses it unseen.
      RULES = [
          ("secrets/agenix-rules.nix", lambda blob: True, None),
          ("secrets/README.md", lambda blob: True, None),
          ("secrets/*.age",
           lambda blob: blob.startswith(b"age-encryption.org/v1"),
           "not encrypted by age"),
          ("secrets/*", None, "no *.age file"),
          ("keys/*.gpg",
           lambda blob: len(blob) > 0 and blob[0] in GPG_PACKETS,
           "not encrypted by gpg"),
          ("keys/*", None, "no *.gpg file"),
      ]


      def git(*args):
          return subprocess.run([GIT, *args], check=True,
                                capture_output=True).stdout


      def staged():
          out = git("diff", "--cached", "--name-only", "-z",
                    "--diff-filter=ACMR")
          return [os.fsdecode(file) for file in out.split(b"\0") if file]


      status = 0
      for file in staged():
          for pattern, check, error in RULES:
              if fnmatch.fnmatchcase(file, pattern):
                  if check is None or not check(git("cat-file", "blob",
                                                    f":{file}")):
                      print(f"secrets-guard: {file} is {error}",
                            file=sys.stderr)
                      status = 1
                  break
      sys.exit(status)
    '';

    # Refuses to commit once an upstream issue a workaround waits for is
    # closed, as a reminder to remove the workaround. Passes if GitHub isn't
    # reachable, so that committing offline still works.
    upstream-issues = pkgs.writers.writePython3Bin "upstream-issues" {} ''
      import json
      import sys
      import urllib.request

      # (repository, issue, workaround to remove once it's closed)
      WATCHED = [
          ("Alexays/Waybar", 5477,
           "the waybar pin in modules/programs/waybar [n]/flake-file.nix"),
      ]

      status = 0
      for repository, issue, workaround in WATCHED:
          url = f"https://github.com/{repository}/issues/{issue}"
          request = urllib.request.Request(
              f"https://api.github.com/repos/{repository}/issues/{issue}",
              headers={"Accept": "application/vnd.github+json"})
          try:
              with urllib.request.urlopen(request, timeout=5) as response:
                  state = json.load(response)["state"]
          except Exception as error:
              print(f"upstream-issues: skipping {url}: {error}",
                    file=sys.stderr)
              continue
          if state == "closed":
              print(f"upstream-issues: {url} is closed, remove {workaround}",
                    file=sys.stderr)
              status = 1
      sys.exit(status)
    '';
  in {
    # `nix fmt`, also used by the `treefmt` git hook
    treefmt.programs.alejandra.enable = true;

    # The git hooks of the repository. `nix develop` (or direnv) installs them
    # and links the generated `.pre-commit-config.yaml` into the repository
    # root.
    pre-commit = {
      # gitleaks needs the git history, which the sandbox doesn't have
      check.enable = false;
      settings.hooks = {
        treefmt.enable = true;
        gitleaks.enable = true;
        secrets-guard = {
          enable = true;
          name = "secrets-guard";
          entry = pkgs.lib.getExe secrets-guard;
          pass_filenames = false;
          always_run = true;
        };
        upstream-issues = {
          enable = true;
          name = "upstream-issues";
          entry = pkgs.lib.getExe upstream-issues;
          pass_filenames = false;
          always_run = true;
        };
      };
    };

    devShells.default = pkgs.mkShell {
      inputsFrom = [config.pre-commit.devShell];
      # `uv run` for developing the Python packages in packages/. uv uses the
      # Python of nixpkgs, as the interpreters it downloads don't run on
      # NixOS, and psycopg loads libpq from the library path.
      packages = [pkgs.uv pkgs.python3];
      env = {
        UV_PYTHON = pkgs.lib.getExe pkgs.python3;
        UV_PYTHON_DOWNLOADS = "never";
        LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath [pkgs.libpq];
      };
    };
  };
}
