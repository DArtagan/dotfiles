{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    modules/pi
    modules/qutebrowser
    modules/starship
    modules/vim
    modules/zed
  ];

  # Idea: put all the personal files and sensitive values in a mountable volume.  So the computer can be used casually be default, and if keyboard, unlocked for work.

  # File contents techniques:
  # link the configuration file in current directory to the specified location in home directory
  # home.file.".config/i3/wallpaper.jpg".source = ./wallpaper.jpg;
  #
  # link all files in `./scripts` to `~/.config/i3/scripts`
  # home.file.".config/i3/scripts" = {
  #   source = ./scripts;
  #   recursive = true;   # link recursively
  #   executable = true;  # make all files executable
  # };
  #
  # encode the file content in nix configuration file directly
  # home.file.".xxx".text = ''
  #     xxx
  # '';
  fonts.fontconfig.enable = true;

  home = {
    packages = with pkgs; [
      broot
      calibre
      claude-code
      claude-monitor
      curl
      cyanrip
      deluge # bittorrent
      devenv
      dnsutils # `dig` + `nslookup`
      gh
      gparted
      graphviz
      inetutils # ping
      inxi # show computer specs (sadly unmaintained since 2014)
      ldns # replacement of `dig`, it provides the command `drill`
      lsof # list open files
      nerd-fonts.hack
      magic-wormhole
      mumble
      nix-output-monitor
      nix-tree # explore the package dependency tree, what derivation is using what
      nixos-rebuild
      nixpkgs-track # Give it a PR number, it will tell you how far through the release system it has made it
      nodejs # For vim CoC
      pciutils # lspci
      pstree
      python313Packages.psutil # For vim Recover.vim
      (pkgs.callPackage ./pkgs/qbz/package.nix { }) # removed from nixpkgs 2026-09-18 (upstream withdrawn); source comes from binary caches, see pkgs/qbz
      rclone
      rustdesk
      #shotcut  # Video editing software.  Had some real trouble doing time manipulation.  Theresa's Kyle highly recommends DaVinci Resolve - so try that next time.
      # tree  # Use `broot` instead, eventually remove this line if you prefer it
      ueberzugpp # Image preview for yazi
      unzip
      usbutils # lsusb
      uv
      worktrunk
      xz
      zip
      zstd
    ];
    shell.enableShellIntegration = true;
  };

  xdg.configFile."worktrunk/config.toml".text = ''
    # Worktrunk user config — global defaults for all repos
    worktree-path = "{{ repo_path }}/.worktrees/{{ branch | sanitize }}"

    [aliases]
    move-changes = ''''
    if git diff --quiet HEAD && test -z "$(git ls-files --others --exclude-standard)"; then
      wt switch --create {{ to }} --execute="{{ args }}"
    else
      git stash push --include-untracked --quiet
      wt switch --create {{ to }} --execute="git stash pop --index; {{ args }}"
    fi
    ''''
  '';

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = [ "firefox.desktop" ];
      "x-scheme-handler/http" = [ "firefox.desktop" ];
      "x-scheme-handler/https" = [ "firefox.desktop" ];
      "x-scheme-handler/about" = [ "firefox.desktop" ];
      "x-scheme-handler/unknown" = [ "firefox.desktop" ];
      "application/xhtml+xml" = [ "firefox.desktop" ];
      "application/pdf" = [ "firefox.desktop" ];
      "x-scheme-handler/claude-cli" = [ "claude-code-url-handler.desktop" ];
    };
  };

  home.file.".claude/statusline-command.sh" = {
    executable = true;
    text = ''
      #!/usr/bin/env bash
      # Claude Code statusLine command — styled after tide prompt configuration
      # Left prompt items: pwd, git | Right prompt items: status, cmd_duration, context,
      #   jobs, direnv, terraform, nix_shell, kubectl
      # Plus Claude-specific: model, context window usage, session limit countdown

      input=$(cat)

      # --- Claude Code data ---
      cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
      model=$(echo "$input" | jq -r '.model.display_name // empty')
      used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
      five_hour_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
      five_hour_resets=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
      seven_day_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
      seven_day_resets=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')

      # --- pwd (shorten $HOME to ~) ---
      short_pwd="''${cwd/#$HOME/~}"

      # --- git branch + dirty indicator ---
      git_info=""
      if git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
          branch=$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null \
                   || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
          if [ -n "$branch" ]; then
              dirty=""
              if ! git -C "$cwd" diff --quiet 2>/dev/null \
                 || ! git -C "$cwd" diff --cached --quiet 2>/dev/null; then
                  dirty="*"
              fi
              untracked=""
              if [ -n "$(git -C "$cwd" ls-files --others --exclude-standard 2>/dev/null | head -1)" ]; then
                  untracked="?"
              fi
              git_info=$' on \033[35m'"''${branch}''${dirty}''${untracked}"$'\033[0m'
          fi
      fi


      # --- nix shell indicator ---
      nix_info=""
      if [ -n "$IN_NIX_SHELL" ] || [ -n "$DEVENV_ROOT" ]; then
          nix_info=$' \033[34mnix\033[0m'
      fi

      # --- model ---
      model_info=""
      if [ -n "$model" ]; then
          model_info=$' \033[33m'"''${model}"$'\033[0m'
      fi

      # --- context window usage ---
      ctx_info=""
      if [ -n "$used_pct" ]; then
          # Colour: green < 50%, yellow < 80%, red >= 80%
          used_int=$(printf '%.0f' "$used_pct")
          if [ "$used_int" -ge 80 ]; then
              color=$'\033[31m'
          elif [ "$used_int" -ge 50 ]; then
              color=$'\033[33m'
          else
              color=$'\033[32m'
          fi
          ctx_info=$' '"''${color}ctx:''${used_int}%"$'\033[0m'
      fi

      # --- rate limits ---
      rate_info=""
      if [ -n "$five_hour_pct" ] || [ -n "$seven_day_pct" ]; then
          rate_parts=""
          if [ -n "$five_hour_pct" ]; then
              five_int=$(printf '%.0f' "$five_hour_pct")
              if [ "$five_int" -ge 80 ]; then
                  five_color=$'\033[31m'
              elif [ "$five_int" -ge 50 ]; then
                  five_color=$'\033[33m'
              else
                  five_color=$'\033[32m'
              fi
              # Compute time until reset
              reset_str=""
              if [ -n "$five_hour_resets" ]; then
                  now=$(date +%s)
                  secs_left=$(( five_hour_resets - now ))
                  if [ "$secs_left" -gt 0 ]; then
                      mins_left=$(( secs_left / 60 ))
                      hrs_left=$(( mins_left / 60 ))
                      mins_rem=$(( mins_left % 60 ))
                      if [ "$hrs_left" -gt 0 ]; then
                          reset_str=" (''${hrs_left}h''${mins_rem}m)"
                      else
                          reset_str=" (''${mins_left}m)"
                      fi
                  fi
              fi
              rate_parts="''${five_color}5h:''${five_int}%''${reset_str}"$'\033[0m'
          fi
          if [ -n "$seven_day_pct" ]; then
              seven_int=$(printf '%.0f' "$seven_day_pct")
              if [ "$seven_int" -ge 80 ]; then
                  seven_color=$'\033[31m'
              elif [ "$seven_int" -ge 50 ]; then
                  seven_color=$'\033[33m'
              else
                  seven_color=$'\033[32m'
              fi
              # Compute time until reset
              seven_reset_str=""
              if [ -n "$seven_day_resets" ]; then
                  now=$(date +%s)
                  secs_left=$(( seven_day_resets - now ))
                  if [ "$secs_left" -gt 0 ]; then
                      mins_left=$(( secs_left / 60 ))
                      hrs_left=$(( mins_left / 60 ))
                      days_left=$(( hrs_left / 24 ))
                      hrs_rem=$(( hrs_left % 24 ))
                      if [ "$days_left" -gt 0 ]; then
                          seven_reset_str=" (''${days_left}d''${hrs_rem}h)"
                      elif [ "$hrs_left" -gt 0 ]; then
                          mins_rem=$(( mins_left % 60 ))
                          seven_reset_str=" (''${hrs_left}h''${mins_rem}m)"
                      else
                          seven_reset_str=" (''${mins_left}m)"
                      fi
                  fi
              fi
              if [ -n "$rate_parts" ]; then
                  rate_parts="''${rate_parts} ''${seven_color}7d:''${seven_int}%''${seven_reset_str}"$'\033[0m'
              else
                  rate_parts="''${seven_color}7d:''${seven_int}%''${seven_reset_str}"$'\033[0m'
              fi
          fi
          rate_info=" ''${rate_parts}"
      fi

      # --- worktrunk statusline ---
      wt_info=""
      if command -v wt > /dev/null 2>&1 && git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
          wt_line=$(cd "$cwd" && wt list statusline --format=claude-code 2>/dev/null)
          if [ -n "$wt_line" ]; then
              wt_info="$wt_line"
          fi
      fi

      # --- assemble ---
      printf "\033[34m%s\033[0m%s" "$short_pwd" "$git_info"
      printf "%s%s%s%s" "$nix_info" "$model_info" "$ctx_info" "$rate_info"
      if [ -n "$wt_info" ]; then
          printf "\n%s" "$wt_info"
      fi
      printf "\n"
    '';
  };

  # Claude Code writes to settings.json at runtime (e.g. /model, /config), so we can't
  # symlink it read-only like statusline-command.sh.
  home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] (
    import ./lib/merge-json-into.nix { inherit pkgs; } "claude-settings-managed" ".claude/settings.json"
      {
        theme = "light";
        statusLine = {
          type = "command";
          command = "~/.claude/statusline-command.sh";
        };
        extraKnownMarketplaces = {
          doist = {
            source = {
              source = "github";
              repo = "doist/todoist-mcp";
            };
          };
        };
      }
  );

  programs = {
    alacritty = {
      enable = true;
      theme = "solarized_light";
      settings = {
        # Send modified Enter as CSI-u sequences, which Alacritty doesn't do on its own
        # unless an app requests the kitty keyboard protocol, and tmux doesn't. tmux
        # passes them through to apps that ask for extended keys (pi, Claude Code), and
        # sends plain Enter to the rest. Needs tmux's extended-keys, set below.
        keyboard.bindings = [
          {
            key = "Return";
            mods = "Shift";
            chars = builtins.fromJSON ''"\u001b[13;2u"''; # newline in pi and Claude Code
          }
          {
            key = "Return";
            mods = "Control|Shift";
            chars = builtins.fromJSON ''"\u001b[13;6u"''; # pi: queue a follow-up message
          }
        ];
        scrolling.multiplier = 5;
        selection.save_to_clipboard = true;
        terminal.shell = {
          args = [
            "-l"
            "-c"
            "${pkgs.tmux}/bin/tmux"
          ];
          program = "${pkgs.fish}/bin/fish";
        };
      };
    };
    bat.enable = true;
    bottom.enable = true;
    delta = {
      # Diff with syntax highlighting, styling, and layout
      enable = true;
      #enableGitIntegration = true;
      options = {
        light = true;
        line-numbers = true;
        navigate = true;
        #side-by-side = true;
      };
    };
    difftastic = {
      # Diff, super syntax aware (e.g. ignore formatting changes, focuses on material differences (currently preferred, delta as backup)
      enable = true;
      git.enable = true;
      options = {
        color = "always"; # Wasn't successfully detecting color support in my terminal
        background = "light";
        syntax-highlight = "off"; # Likes to put comment lines in solid blue, disabling until they implement finer control
      };
    };
    direnv = {
      enable = true;
      nix-direnv.enable = true;
    };
    # Move this to a NixOS declaration/module, for enabling droidcam (NixOS so that the enableVirtualCamera option works - inherently installs v4l2loopback-dkms)
    firefox = {
      enable = true;
      configPath = "${config.xdg.configHome}/mozilla/firefox"; # Because home.stateVersion < 26.05
      # Keep DoH on for privacy generally, but exclude immortalkeep.com so its
      # split-horizon names resolve via CoreDNS instead of a cloud DoH resolver.
      policies.DNSOverHTTPS = {
        Enabled = true;
        Fallback = true;
        ExcludedDomains = [ "immortalkeep.com" ];
      };
    };

    fish = {
      enable = true;
      functions = {
        ua-drop-caches = ''
          function ua-drop-caches --wraps='sudo paccache -rk3; sudo aura -Sc --noconfirm' --description 'alias ua-drop-caches sudo paccache -rk3; sudo aura -Sc --noconfirm'
            sudo paccache -rk3; sudo aura -Sc --noconfirm $argv
          end
        '';
        ua-update-all = ''
          function ua-update-all --wraps=export\ TMPFILE=\"\$\(mktemp\)\"\;\ \\\n\ \ sudo\ true\;\ \\\n\ \ rate-mirrors\ --save=\$TMPFILE\ manjaro\ --max-delay=21600\ \\\n\ \ \ \ \&\&\ sudo\ mv\ /etc/pacman.d/mirrorlist\ /etc/pacman.d/mirrorlist-backup\ \\\n\ \ \ \ \&\&\ sudo\ mv\ \$TMPFILE\ /etc/pacman.d/mirrorlist\ \\\n\ \ \ \ \&\&\ ua-drop-caches\ \\\n\ \ \ \ \&\&\ sudo\ aura\ -Sy\ --noconfirm\ archlinux-keyring\ \\\n\ \ \ \ \&\&\ sudo\ aura\ -Syyu\ --noconfirm --description alias\ ua-update-all\ export\ TMPFILE=\"\$\(mktemp\)\"\;\ \\\n\ \ sudo\ true\;\ \\\n\ \ rate-mirrors\ --save=\$TMPFILE\ manjaro\ --max-delay=21600\ \\\n\ \ \ \ \&\&\ sudo\ mv\ /etc/pacman.d/mirrorlist\ /etc/pacman.d/mirrorlist-backup\ \\\n\ \ \ \ \&\&\ sudo\ mv\ \$TMPFILE\ /etc/pacman.d/mirrorlist\ \\\n\ \ \ \ \&\&\ ua-drop-caches\ \\\n\ \ \ \ \&\&\ sudo\ aura\ -Sy\ --noconfirm\ archlinux-keyring\ \\\n\ \ \ \ \&\&\ sudo\ aura\ -Syyu\ --noconfirm
            export TMPFILE="$(mktemp)"; \
            sudo true; \
            rate-mirrors --save=$TMPFILE manjaro --max-delay=21600 \
              && sudo mv /etc/pacman.d/mirrorlist /etc/pacman.d/mirrorlist-backup \
              && sudo mv $TMPFILE /etc/pacman.d/mirrorlist \
              && ua-drop-caches \
              && sudo aura -Sy --noconfirm archlinux-keyring \
              && sudo aura -Syyu --noconfirm $argv
          end
        '';
      };
      interactiveShellInit = ''
        # worktrunk ships no vendor_functions.d, so the `wt` wrapper (cd + --execute
        # directives) can only come from the binary. Do NOT run `wt config shell install`
        # — it writes untracked files into ~/.config/fish/{functions,completions}/.
        if command -q wt
          wt config shell init fish | source
        end
      '';
      plugins = [
        {
          name = "done";
          inherit (pkgs.fishPlugins.done) src;
        }
        {
          name = "forgit";
          inherit (pkgs.fishPlugins.forgit) src;
        }
        {
          name = "fzf-fish";
          inherit (pkgs.fishPlugins.fzf-fish) src;
        }
        {
          name = "fish-ai";
          src = pkgs.fetchFromGitHub {
            owner = "Realiserad";
            repo = "fish-ai";
            rev = "v2.17.0";
            # Fetch this sha by changing it to be an empty string, running, you'll get an error with the real sha value, copy paste that in.
            sha256 = "mmuV8MyZbJjJHB6TWobT+TUDG3p6krMb/CyVckyijAY=";
          };
        }
      ];
      shellAliases = {
        wsc = "wt switch --create --execute=claude";
      };
      shellInit = ''
        set -g -x PIP_REQUIRE_VIRTUALENV true
      '';
    };
    fzf.enable = true;
    git = {
      enable = true;
      ignores = [
        ".worktrees/"
        "**/.claude/settings.local.json"
      ];
      settings = {
        diff = {
          colorMoved = "default";
        };
        init = {
          defaultBranch = "main";
        };
        user = {
          name = "William Weiskopf";
          email = "william@weiskopf.me";
        };
        pull = {
          rebase = false;
          ff = true;
        };
      };
    };
    home-manager.enable = true;
    jq.enable = true;
    less = {
      enable = true;
      options = {
        mouse = true;
        no-init = true;
        quit-if-one-screen = true;
        RAW-CONTROL-CHARS = true; # Doing this to support showing colors, safely handling other control characters
        wheel-lines = 2;
      };
    };
    man.generateCaches = false; # Because it's slow.  Can't search without it though
    mpv = {
      enable = true;
      # Audio CD support, for `mpv cdda://`
      package = pkgs.mpv.override {
        mpv-unwrapped = pkgs.mpv-unwrapped.override { cddaSupport = true; };
      };
    };
    mergiraf = {
      # Syntax-aware git merge driver
      enable = true;
      enableGitIntegration = true;
    };
    nh = {
      enable = true;
      clean = {
        enable = true;
        extraArgs = "--keep-since 90d --keep 3";
      };
    };
    ripgrep.enable = true;
    tmux = {
      enable = true;
      baseIndex = 1;
      escapeTime = 0;
      focusEvents = true;
      historyLimit = 100000;
      keyMode = "vi";
      mouse = true;
      shell = "${pkgs.fish}/bin/fish";
      shortcut = "a";
      plugins = with pkgs.tmuxPlugins; [
        better-mouse-mode # Scroll in one pane, while you type in the other
        pain-control
      ];
      extraConfig = ''
        # Color, and OSC 8 hyperlinks: tmux strips them unless the outer terminal is known
        # to take them, and Alacritty does. pi (and pier) then emit links as hyperlinks,
        # which Alacritty's default URL hint opens on Shift+click
        set -as terminal-features ",alacritty*:RGB:hyperlinks"

        # Pass modified keys (e.g. Shift+Enter) to apps that ask for them, like pi
        set -g extended-keys on
        set -g extended-keys-format csi-u

        # Mouse-drag copies also go to PRIMARY (middle-click). OSC 52 only reaches the
        # clipboard, since Alacritty treats tmux's empty selection param as "c"
        set -s copy-command 'wl-copy --primary'

        # Let apps set the clipboard with OSC 52, which tmux keeps as a buffer and passes on
        # to Alacritty. The default, external, ignores them, so copying in pi or pier over
        # SSH never reached the clipboard of the machine SSHed from
        set -s set-clipboard on

        # Active pane border in Solarized blue, inactive dimmed
        set -g pane-active-border-style 'fg=#268bd2,bold'
        set -g pane-border-style 'fg=#93a1a1'

        # Duration to show status bar messages
        set-option -g display-time 4000;

        # Set the Window titles based on what's open in tmux
        set-option -g set-titles on

        # pier's navigation (its README, "In tmux"). Name a window after the pier
        # conversation in it: pier sets its pane's title ("#24 Re-encode the Robin Hood
        # discs ◆") and the pane option @pier-conversation. Other windows keep tmux's
        # default name: the command, [tmux] in copy mode. A bell from pier, when a run
        # ends or blocks unseen, marks its window (!); focus events (focusEvents, above)
        # tell pier what's been seen. Both on by default in tmux; set so nothing relies on it
        set -g automatic-rename on
        set -g monitor-bell on
        set -g automatic-rename-format '#{?#{@pier-conversation},#{pane_title},#{?pane_in_mode,[tmux],#{pane_current_command}}#{?pane_dead,[dead],}}'

        ## improve_new_window_binding
        bind "c" new-window -c "#{pane_current_path}"

        ## Yazi image display support
        set -g allow-passthrough on
        set -ga update-environment TERM
        set -ga update-environment TERM_PROGRAM
      '';
    };
    yazi = {
      enable = true;
      keymap = {
        manager.prepend_keymap = [
          {
            run = "plugin mount";
            on = [ "M" ];
          }
        ];
      };
      plugins = {
        inherit (pkgs.yaziPlugins) mount;
      };
      shellWrapperName = "y";
    };
  };
}
