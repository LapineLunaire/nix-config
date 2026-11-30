# Shared by Carmilla and the t3 agent user. flake.lock pins the Superpowers source;
# programs.codex reads the plugin's name and version from its manifest.
{superpowers, ...}: {
  programs.claude-code = {
    enable = true;
    settings.includeCoAuthoredBy = false;
    plugins.superpowers = superpowers;
  };

  programs.codex = {
    enable = true;
    mutableSettings = true;
    plugins = [superpowers];
  };
}
