{
  # Rootless, so access to the Docker socket does not give root.
  virtualisation.docker.rootless = {
    enable = true;
    setSocketVariable = true;
  };

  # Containers request the GPU with `--device nvidia.com/gpu=all`.
  hardware.nvidia-container-toolkit.enable = true;
}
