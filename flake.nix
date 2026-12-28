{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      model = pkgs.fetchurl {
        name = "zenz-v3.2-small-Q5_K_M.gguf";
        url = "https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf/resolve/c67e03e07d215c869f591b274c1631170d3e11fe/ggml-model-Q5_K_M.gguf";
        sha256 = "29c223d4c23327b80fd13ebb5ab2555057a46317997d5da391584ffbef0db673";
      };
      mozc = pkgs.fetchFromGitHub {
        owner = "google";
        repo = "mozc";
        rev = "83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb";
        hash = "sha256-A8TSftQsE1YAROBDuE3WXpjgkeu4OJ1LlWRKIrfwUlI=";
      };
      meltype = pkgs.fetchFromGitHub {
        owner = "meltype";
        repo = "Meltype";
        rev = "f644e72f1c8092fd87220b4c085fe30f5d539927";
        hash = "sha256-KyFuk0QdtziguwnZUasXVbVfuSRPXwFw1GCdncnAYnI=";
      };
    in
    {
      # MoonBit は nixpkgs に無いので含まない
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = [ pkgs.llama-cpp ];
        # dev.sh が使う
        packages = with pkgs; [ dbus ibus fcitx5 cmake pkg-config systemdLibs ];
        MUSHIN_MODEL = model;
        MUSHIN_MOZC = "${mozc}/src/data/dictionary_oss";
        MUSHIN_MELTYPE = "${meltype}/dictionaries/words";
      };
    };
}
