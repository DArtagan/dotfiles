{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
# Pi Roam: Earendil's app on Pi Durable, one server per host, beside pier's daemon until
# that retires. `pier roam` works in it from a pane, and a browser at
# http://127.0.0.1:8799. Imported per host; see README.md, "Pi Roam".
let
  pi-roam = pkgs.callPackage ../../pkgs/pi-roam/package.nix { };
  pier = pkgs.callPackage ../../pkgs/pier/package.nix { };
  tools = import ./tools.nix { inherit pkgs; };
  json = pkgs.formats.json { };

  # The agents' GitHub token, pier's own (pier-secrets.nix): by path only.
  hasCredentials = osConfig.my.pier.credentials.enable or false;
  tokenFile = osConfig.sops.secrets."pier/github_token".path;

  # git asks this for github.com's password, so the token is in no variable and no config.
  gitCredentials = pkgs.writeShellScript "roam-git-credentials" ''
    [ "$1" = get ] || exit 0
    echo username=x-access-token
    echo "password=$(<${tokenFile})"
  '';
  # gh takes it from a variable alone, so it's set for gh and nothing else.
  gh = pkgs.writeShellScriptBin "gh" ''
    GH_TOKEN=$(<${tokenFile})
    export GH_TOKEN
    exec ${lib.getExe pkgs.gh} "$@"
  '';

  # What the server starts with, and so everything it runs: Roam gives its agents' commands
  # all of its own variables. Only these, then, as a login shell sets them; not the user
  # manager's, which has the SSH agent, the display and the session bus. The list is pier's
  # (its README, "The environment tools run with"). XDG_RUNTIME_DIR is left out, as there:
  # D-Bus clients find the session bus by it, and the keyring behind it.
  start = pkgs.writeShellScript "pi-roam-start" ''
    . /etc/set-environment
    unset __HM_SESS_VARS_SOURCED
    . ${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh
    SHELL=$(${lib.getExe' pkgs.getent "getent"} passwd "$USER" | ${lib.getExe' pkgs.coreutils "cut"} -d: -f7)
    LOGNAME=$USER
    keep=()
    for name in HOME USER LOGNAME SHELL PATH LANG TZ TZDIR LOCALE_ARCHIVE NIX_PATH \
      NIX_PROFILES NIX_USER_PROFILE_DIR TERMINFO_DIRS XDG_DATA_DIRS XDG_CONFIG_DIRS ''${!LC_@}; do
      [ -z "''${!name+set}" ] || keep+=("$name=''${!name}")
    done
    exec ${lib.getExe' pkgs.coreutils "env"} -i "''${keep[@]}" \
      ${lib.optionalString hasCredentials ''PATH="${gh}/bin:$PATH"''} \
      GIT_CONFIG_GLOBAL=${config.xdg.configHome}/${gitConfig} GIT_TERMINAL_PROMPT=0 \
      PAGER=cat GIT_PAGER=cat \
      PI_CLAUDE_CODE_COMMAND=${lib.getExe pkgs.claude-code} \
      ${lib.getExe pi-roam} server
  '';
  gitConfig = "git/config-roam";
in
{
  home.packages = [ pi-roam ];

  xdg.configFile = {
    # Roam's settings for this Pi, which it reads and never writes.
    "pi/server/default/pi.json".source = json.generate "pi.json" {
      # Claude through Claude Code, on its login: pier's plugin, from its package.
      plugins.sources = [ "${pier}/lib/node_modules/pier/roam/claude-code" ];
      kinds."pi.sessions.defaults".value.model = {
        provider.thing = "pier.claude-code.models";
        model = "claude-opus-5-6";
        thinking = "high";
      };
    };

    # What every session's agents are told. Roam reads no project's direnv, so they do it.
    "pi/AGENTS.md".text = ''
      # This machine

      - In a project with an `.envrc` (in its folder or one above), run its commands through
        direnv, for the tools and variables it sets up: `direnv exec . <command>`.
      - If direnv says the `.envrc` is blocked, don't allow it: ask the user to.
    '';

    # The agents' git config (default.nix), and GitHub over HTTPS with their token.
    ${gitConfig}.text = ''
      [include]
        path = ${config.xdg.configHome}/git/config-agent
    ''
    + lib.optionalString hasCredentials ''
      [credential "https://github.com"]
        helper =
        helper = ${gitCredentials}
      [url "https://github.com/"]
        insteadOf = git@github.com:
        insteadOf = ssh://git@github.com/
    '';
  }
  # The tools' skills, the ones pier offers (pier.nix). Roam takes a machine's from here.
  // lib.mapAttrs' (name: source: lib.nameValuePair "pi/skills/${name}" { inherit source; }) {
    ketch = "${tools.ketch}/share/skills/ketch/ketch";
    gog = "${tools.gog}/share/skills/gog/gog";
    gog-calendar = "${tools.gog}/share/skills/gog/gog-calendar";
    todoist-cli = "${tools.todoist-cli}/share/skills/todoist-cli/todoist-cli";
  };

  systemd.user.services.pi-roam = {
    Unit = {
      Description = "Pi Roam: this host's Pi, for pier roam and a browser";
      # A restart interrupts every session's run, so a switch leaves it on its old version, as
      # it does pier: `systemctl --user restart pi-roam`, when idle.
      X-SwitchMethod = "keep-old";
    };
    Service = {
      ExecStart = start;
      # An agent's command outlives a session worker that's killed, so only the cgroup kill
      # reaps them all. systemd's default; spelled out so nothing weakens it.
      KillMode = "control-group";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
