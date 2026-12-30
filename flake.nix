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
      scowl = pkgs.fetchurl {
        url = "https://downloads.sourceforge.net/wordlist/scowl-2020.12.07.tar.gz";
        sha256 = "5587667caa20c4891390c2d42dbb4d5c4c3f41bee77af1457ece3ba23fb859cc";
      };
      e2k = pkgs.fetchurl {
        url = "https://github.com/Patchethium/e2k/releases/download/0.2.0/katakana_dict.jsonl";
        sha256 = "bce5c1740f256565efa3462664966b14eb52a87f4272129e293f81308118c914";
      };
      simpleIcons = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/simple-icons/simple-icons/665f320c106486c2de51f338983f16a11a50bc61/data/simple-icons.json";
        sha256 = "a485c95c9c916dc957341041cb29e5eb1988d4f08c13c93d064be8087ba7381f";
      };
      # パッケージ名の一覧に使う。packaging/minomo.spec と揃えるので、inputs の nixpkgs は使わない
      packages = pkgs.fetchurl {
        name = "nixpkgs.tar.gz";
        url = "https://codeload.github.com/NixOS/nixpkgs/tar.gz/08188e72276848880a783b2a36619fe3766f3173";
        sha256 = "2a36f3003556345e499b6ba2b25b7f2918e3ae7f03d574bf9195b75b91ddada2";
      };
      # packaging/minomo.spec の Source11〜15
      mozcUt = name: rev: sha256: pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-${name}/${rev}/mozcdic-ut-${name}.txt.bz2";
        inherit sha256;
      };
    in
    {
      # MoonBit は nixpkgs に無いので含まない
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = [ pkgs.llama-cpp ];
        # dev.sh が使う
        packages = with pkgs; [ dbus ibus fcitx5 cmake pkg-config systemdLibs ];
        MINOMO_MODEL = model;
        # android/build.sh が使う
        MINOMO_LLAMA = pkgs.llama-cpp.src;
        MINOMO_SCOWL_ARCHIVE = scowl;
        MINOMO_MOZC = "${mozc}/src/data/dictionary_oss";
        MINOMO_MELTYPE = "${meltype}/dictionaries/words";
        MINOMO_MOZC_UT = pkgs.runCommand "mozc-ut.txt" { } ''
          bash ${./dictionary/scripts/mozc-ut.sh} \
            ${mozcUt "edict2" "8fe8f7918baf513c3d7e243807dfcda2d5c30139" "1e62cb480101cbcc5a84ba981b370909e9f43973c1b7c6063c04a12eccd72530"} \
            ${mozcUt "place-names" "e2383cdb232f5624db02be8f445f4f63f95ecc43" "229e21c29c9ce5ccffd61183f97700f2625ffc65685d1fc6cdc3bb86b313728e"} \
            ${mozcUt "sudachidict" "13129ddebe1cb8eabb63feccbe157adec4e1de01" "1b9555338cc36606a5f497a2f57a0f9b948fa02d8c13d18ee9cfb5c99fb9d86e"} \
            ${mozcUt "neologd" "d8307abf02b830b185c9320822cffa0d0787c54e" "231b9b5e4ad16baa3f79680f4e4615f7060511a41da4aac2149789eace3f2411"} \
            ${mozcUt "jawiki" "365cfde5ccc60a9fd980a15d83d30572f4839e4b" "5095969ed038d497347739f023dd16d93a25dfa0950ec9261a6284636c980396"} \
            > $out
        '';
        MINOMO_E2K = e2k;
        MINOMO_SCOWL = pkgs.runCommand "scowl.txt" { } ''
          bash ${./dictionary/scripts/scowl.sh} ${scowl} > $out
        '';
        MINOMO_NAMES = pkgs.runCommand "names.txt" { } ''
          bash ${./dictionary/scripts/names.sh} ${simpleIcons} ${packages} > $out
        '';
      };
    };
}
