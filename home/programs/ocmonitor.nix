{ pkgs, archive, filename }:

pkgs.python3Packages.buildPythonApplication {
  pname = "opencode-monitor";
  version = pkgs.lib.removeSuffix ".tar.gz" (pkgs.lib.removePrefix "opencode_monitor-" filename);
  pyproject = true;

  src = archive.outPath;
  unpackPhase = ''
    tar -xzf "$src"
    sourceRoot=opencode_monitor-$version
  '';

  build-system = with pkgs.python3Packages; [
    setuptools
    wheel
  ];

  dependencies = with pkgs.python3Packages; [
    click
    rich
    pydantic
    toml
    pyyaml
    prometheus-client
  ];

  pythonImportsCheck = [
    "ocmonitor"
    "ocmonitor.cli"
  ];

  meta = {
    description = "CLI monitoring and analytics for OpenCode sessions";
    homepage = "https://github.com/Shlomob/ocmonitor-share";
    license = pkgs.lib.licenses.mit;
    mainProgram = "ocmonitor";
  };
}
