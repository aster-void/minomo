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
      fetch = url: sha256: pkgs.fetchurl { inherit url sha256; };
      # 辞書の材料。名前・URL・ハッシュを packaging/minomo.spec と揃える
      downloads = pkgs.linkFarm "downloads" {
        "mozc.tar.gz" = fetch "https://github.com/google/mozc/archive/83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb.tar.gz" "9b8ae105b52d4912c5ae5843478e4d8ecf5cafa577c6319a84a2b373e8d6136e";
        "meltype.tar.gz" = fetch "https://github.com/meltype/Meltype/archive/f644e72f1c8092fd87220b4c085fe30f5d539927.tar.gz" "167ad0266776c52f0300b8b1be6eb3f4731d9445101c0625b7e8414936295e1e";
        "mozcdic-ut-edict2.txt.bz2" = fetch "https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-edict2/8fe8f7918baf513c3d7e243807dfcda2d5c30139/mozcdic-ut-edict2.txt.bz2" "1e62cb480101cbcc5a84ba981b370909e9f43973c1b7c6063c04a12eccd72530";
        "mozcdic-ut-place-names.txt.bz2" = fetch "https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-place-names/e2383cdb232f5624db02be8f445f4f63f95ecc43/mozcdic-ut-place-names.txt.bz2" "229e21c29c9ce5ccffd61183f97700f2625ffc65685d1fc6cdc3bb86b313728e";
        "mozcdic-ut-sudachidict.txt.bz2" = fetch "https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-sudachidict/13129ddebe1cb8eabb63feccbe157adec4e1de01/mozcdic-ut-sudachidict.txt.bz2" "1b9555338cc36606a5f497a2f57a0f9b948fa02d8c13d18ee9cfb5c99fb9d86e";
        "mozcdic-ut-neologd.txt.bz2" = fetch "https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-neologd/d8307abf02b830b185c9320822cffa0d0787c54e/mozcdic-ut-neologd.txt.bz2" "231b9b5e4ad16baa3f79680f4e4615f7060511a41da4aac2149789eace3f2411";
        "scowl.tar.gz" = fetch "https://downloads.sourceforge.net/wordlist/scowl-2020.12.07.tar.gz" "5587667caa20c4891390c2d42dbb4d5c4c3f41bee77af1457ece3ba23fb859cc";
        "e2k.jsonl" = fetch "https://github.com/Patchethium/e2k/releases/download/0.2.0/katakana_dict.jsonl" "bce5c1740f256565efa3462664966b14eb52a87f4272129e293f81308118c914";
        "simple-icons.json" = fetch "https://raw.githubusercontent.com/simple-icons/simple-icons/665f320c106486c2de51f338983f16a11a50bc61/data/simple-icons.json" "a485c95c9c916dc957341041cb29e5eb1988d4f08c13c93d064be8087ba7381f";
        "nixpkgs.tar.gz" = fetch "https://codeload.github.com/NixOS/nixpkgs/tar.gz/08188e72276848880a783b2a36619fe3766f3173" "2a36f3003556345e499b6ba2b25b7f2918e3ae7f03d574bf9195b75b91ddada2";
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
        MINOMO_SOURCES = pkgs.runCommand "dictionary-sources" { } ''
          bash ${./dictionary/scripts}/sources.sh ${downloads} $out
        '';
      };
    };
}
