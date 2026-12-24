{
  config,
  pkgs,
  lib,
  ...
}:
{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion = {
      enable = true;
      highlight = "fg=cyan";
    };
    autocd = true;
    syntaxHighlighting.enable = true;
    completionInit = ''
      autoload -Uz compinit
      compinit
      zmodload zsh/complist

      zstyle ':completion:*' list-colors ''${(s.:.)LS_COLORS}
      zstyle ':completion:*' menu select
    '';

    plugins = [
      {
        name = "zsh-powerlevel10k";
        src = "${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/";
        file = "powerlevel10k.zsh-theme";
      }
    ];

    oh-my-zsh = {
      enable = true;
      # theme = "powerlevel10k/powerlevel10k";
      plugins = [
        "archlinux"
        "docker"
        "fluxcd"
        "fzf"
        "get-clusters"
        "get-nodes"
        "git"
        "helm"
        "kubectl"
        "minikube"
        "pvc-usage"
        "sudo"
        "systemd"
        "tx"
        "terraform"
        "yy"
      ];
      custom = "${config.home.homeDirectory}/.zsh/custom";
    };

    shellAliases = {
      # utils
      ll = "eza -la --git";
      src = "source \"$HOME/.zshrc\"";
      mk = "minikube";
      y = "yay";
      yn = "yay --noconfirm";
      yc = "yay -Yc; yay -Sc";
      kc = "kubie ctx";
      watch = "watch -c";
      nv = "nvim";
      nv-dev = "NVIM_APPNAME=nvim-dev nvim";
      ld = "lazydocker";
      lg = "lazygit";
      kb = "kustomize build";
      oc = "opencode";

      # long commands
      pkgls = "pacman -Qq | fzf --preview 'pacman -Qil {}' --layout=reverse --bind 'enter:execute(pacman -Qil {} | less)'";
      kval = "kubeconform -summary -schema-location default -schema-location \"https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json\"";
      nix-desktop = "home-manager switch --flake .#desktop -b back";
      nix-desktop-test = "nix build -L --no-link --no-update-lock-file .#test-desktop";
      nix-laptop = "home-manager switch --flake .#laptop -b back";
      nix-laptop-test = "nix build -L --no-link --no-update-lock-file .#test-laptop";
      nix-mini1 = "nix run nixpkgs#nixos-rebuild -- switch --flake .#nixos-mini1 --target-host root@nixos-mini1 --build-host root@nixos-mini1";
      nix-mini2 = "nix run nixpkgs#nixos-rebuild -- switch --flake .#nixos-mini2 --target-host root@nixos-mini2 --build-host root@nixos-mini2";
      nix-mini3 = "nix run nixpkgs#nixos-rebuild -- switch --flake .#nixos-mini3 --target-host root@nixos-mini3 --build-host root@nixos-mini3";
      eas = "ssh -t coolify 'docker exec -it 524goqoqv0t4vaup2zelaa4f-20261224T013308 sh'";
    };

    initContent = lib.mkMerge [
      (lib.mkOrder 500 ''
        [[ -r "${config.home.homeDirectory}/.p10k.zsh" ]] && source "${config.home.homeDirectory}/.p10k.zsh"
        source ${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme

      '')
    ];
  };

  home.file.".p10k.zsh".source = ../dotfiles/p10k.zsh;
  home.file.".zsh/custom" = {
    source = ../config/omz-custom;
    recursive = true;
  };
}
