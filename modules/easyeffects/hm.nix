{
  lib,
  pkgs,
  ...
}:
let
  preset = "Interview";

  kwriteconfig = "${pkgs.kdePackages.kconfig}/bin/kwriteconfig6";
in
{
  home = {
    # EasyEffects is launched by hand, not run as home-manager's
    # services.easyeffects daemon, so noise cancelling only costs CPU (and
    # battery, on the Deck) while it's open.
    packages = [ pkgs.easyeffects ];

    activation = {
      # Microphone noise cancelling with DeepFilterNet. EasyEffects rewrites a
      # preset when it's saved from the app, so the file is merged rather than
      # symlinked read-only.
      easyeffectsPreset = lib.hm.dag.entryAfter [ "writeBoundary" ] (
        import ../../lib/merge-json-into.nix { inherit pkgs; } "easyeffects-${preset}"
          ".local/share/easyeffects/input/${preset}.json"
          {
            input = {
              blocklist = [ ];
              plugins_order = [ "deepfilternet#0" ];
              "deepfilternet#0" = {
                attenuation-limit = 50.0;
                bypass = false;
                input-gain = 0.0;
                max-df-processing-threshold = 20.0;
                max-erb-processing-threshold = 30.0;
                min-processing-buffer = 0;
                min-processing-threshold = -10.0;
                model = "DeepFilterNet";
                mono-processing = false;
                output-gain = 0.0;
                post-filter-beta = 2.0e-2;
              };
            };
          }
      );

      # Clean up whichever mic is GNOME's (or wpctl's) default input, rather
      # than one pinned device. easyeffectsrc is KConfig that the app also
      # writes, so only this key is set.
      easyeffectsSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run mkdir -p "$HOME/.config/easyeffects/db"
        run ${kwriteconfig} --file "$HOME/.config/easyeffects/db/easyeffectsrc" \
          --group StreamInputs --key useDefaultInputDevice --type bool true
      '';
    };
  };

  # A fresh EasyEffects starts with an empty pipeline (lastLoadedInputPreset
  # doesn't reload it), so the menu launcher loads the preset each time. This
  # replaces the package's own entry, which has the same ID.
  xdg.desktopEntries."com.github.wwmm.easyeffects" = {
    name = "Easy Effects";
    genericName = "Equalizer, Compressor and Other Audio Effects";
    comment = "Simple audio effects, with the ${preset} noise-cancelling preset";
    exec = "easyeffects --load-preset ${preset}";
    icon = "com.github.wwmm.easyeffects";
    categories = [
      "AudioVideo"
      "Audio"
    ];
    startupNotify = true;
  };
}
