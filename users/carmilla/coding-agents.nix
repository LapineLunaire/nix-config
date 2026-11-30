# Shared by Carmilla and the t3 agent user.
{superpowers, ...}: let
  # flake.lock pins the source. programs.codex names the plugin after its store path, so give it the plugin's name.
  plugin = builtins.path {
    path = superpowers;
    name = "superpowers";
  };
in {
  programs.claude-code = {
    enable = true;
    settings.includeCoAuthoredBy = false;
    plugins.superpowers = plugin;
  };

  programs.codex = {
    enable = true;
    mutableSettings = true;
    plugins = [plugin];
  };
}
