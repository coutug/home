{ ... }:
{
  programs.git = {
    enable = true;
    settings = {
      user.email = "coutug18@hotmail.com";
      user.name = "coutug";
      pull.rebase = true;
      rebase.autoStash = true;
      merge.tool = "ec";
      mergetool.ec = {
        cmd = ''ec "$BASE" "$LOCAL" "$REMOTE" "$MERGED"'';
        trustExitCode = false;
      };
    };
  };
}
