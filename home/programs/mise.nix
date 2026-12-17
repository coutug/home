{ ... }:
{
  programs.mise = {
    enable = true;
    enableZshIntegration = true;
    globalConfig = {
      settings = {
        python.uv_venv_auto = "create|source";
      };
    };
  };
}
