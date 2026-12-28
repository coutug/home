{ pkgs }:

pkgs.python3Packages.buildPythonApplication rec {
  pname = "opencode-monitor";
  version = "1.0.6";
  pyproject = true;

  src = pkgs.fetchPypi {
    pname = "opencode_monitor";
    inherit version;
    hash = "sha256-TzQxQ0YtJczQ5cRowRxVoI/WbF6wY3nR0gvHN3uDtLw=";
  };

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
