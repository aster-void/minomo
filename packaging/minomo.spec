%global moonbit 1.0.0-rc2%%2Bca74ebe6d
%global llama 1.2.0
%global mozc 83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb
%global meltype f644e72f1c8092fd87220b4c085fe30f5d539927
%global edict2 8fe8f7918baf513c3d7e243807dfcda2d5c30139
%global place_names e2383cdb232f5624db02be8f445f4f63f95ecc43
%global sudachidict 13129ddebe1cb8eabb63feccbe157adec4e1de01
%global neologd d8307abf02b830b185c9320822cffa0d0787c54e
%global jawiki 365cfde5ccc60a9fd980a15d83d30572f4839e4b
%global scowl 2020.12.07
%global e2k 0.2.0
%global simple_icons 665f320c106486c2de51f338983f16a11a50bc61
%global nixpkgs 08188e72276848880a783b2a36619fe3766f3173
%global zenz c67e03e07d215c869f591b274c1631170d3e11fe
# llama.cpp の ggml/src/ggml-vulkan/cmake/shaderc/sources.json と揃える
%global shaderc b64fd42c4a2a9d501c47aca5d3571f7673a5e9cc
%global glslang e1b562a8bed273a02f30b59b66a5d499793cede5
%global spirv_tools ef96ed763b43b59b33b31b362f09a02b729fa1c9
%global spirv_headers 04fd3caa1e8267e4d95c806cad901181728e1006

%global debug_package %{nil}
%global source_date_epoch_from_changelog 0
# ggml は CPU ごとのバックエンドで同名の型を別々に定義していて、LTO の前提を満たさない
%global _lto_cflags %{nil}
# 同梱のライブラリを、ほかのパッケージとの依存関係に出さない
%global bundled ^lib(llama|ggml).*$
%global __provides_exclude %{bundled}
%global __requires_exclude %{bundled}

Name: minomo
Version: 0.1.0
Release: 1%{?dist}
Summary: Minimal Japanese input method
# Minomo AND zenz のモデル AND llama.cpp・SPIRV-Headers AND Mozc の辞書 AND shaderc・SPIRV-Tools AND glslang AND Meltype の辞書 (GPL-3.0-or-later・CC-BY-SA-4.0 のほか) AND EDICT2・Wikipedia・e2k (CC-BY-SA-4.0) AND SudachiDict (Apache-2.0 AND BSD-3-Clause) AND NEologd (Apache-2.0) AND Julia・nixpkgs (MIT) AND simple-icons (CC0-1.0) AND 絵文字の表 (Unicode-3.0 AND BSD-3-Clause AND MIT) AND WHATWG (BSD-3-Clause) AND 記号の表 (BSD-3-Clause AND Unicode-3.0 AND CC-BY-SA-4.0) AND SCOWL
License: GPL-3.0-or-later AND CC-BY-SA-4.0 AND MIT AND BSD-3-Clause AND NAIST-2003 AND Apache-2.0 AND BSD-2-Clause AND GPL-3.0-or-later WITH Bison-exception-2.2 AND GPL-2.0-or-later AND CC-BY-4.0 AND CC0-1.0 AND Unicode-3.0 AND LicenseRef-SCOWL
URL: https://github.com/aster-void/minomo
ExclusiveArch: x86_64

# submodule を含む。packaging/build.sh が作る
Source0: minomo-%{version}.tar.gz
Source1: https://github.com/ggml-org/llama.cpp/archive/refs/tags/v%{llama}.tar.gz#/llama.cpp-%{llama}.tar.gz
Source2: https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf/resolve/%{zenz}/ggml-model-Q5_K_M.gguf#/zenz.gguf
Source3: https://cli.moonbitlang.com/binaries/%{moonbit}/moonbit-linux-x86_64.tar.gz
Source4: https://cli.moonbitlang.com/cores/core-%{moonbit}.tar.gz#/moonbit-core.tar.gz
Source5: https://github.com/google/mozc/archive/%{mozc}.tar.gz#/mozc.tar.gz
Source6: https://codeload.github.com/google/shaderc/tar.gz/%{shaderc}#/shaderc.tar.gz
Source7: https://codeload.github.com/KhronosGroup/glslang/tar.gz/%{glslang}#/glslang.tar.gz
Source8: https://codeload.github.com/KhronosGroup/SPIRV-Tools/tar.gz/%{spirv_tools}#/spirv-tools.tar.gz
Source9: https://codeload.github.com/KhronosGroup/SPIRV-Headers/tar.gz/%{spirv_headers}#/spirv-headers.tar.gz
Source10: https://github.com/meltype/Meltype/archive/%{meltype}.tar.gz#/meltype.tar.gz
Source11: https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-edict2/%{edict2}/mozcdic-ut-edict2.txt.bz2
Source12: https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-place-names/%{place_names}/mozcdic-ut-place-names.txt.bz2
Source13: https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-sudachidict/%{sudachidict}/mozcdic-ut-sudachidict.txt.bz2
Source14: https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-neologd/%{neologd}/mozcdic-ut-neologd.txt.bz2
Source15: https://raw.githubusercontent.com/utuhiro78/mozcdic-ut-jawiki/%{jawiki}/mozcdic-ut-jawiki.txt.bz2
Source16: https://downloads.sourceforge.net/wordlist/scowl-%{scowl}.tar.gz
Source17: https://github.com/Patchethium/e2k/releases/download/%{e2k}/katakana_dict.jsonl#/e2k.jsonl
Source18: https://raw.githubusercontent.com/simple-icons/simple-icons/%{simple_icons}/data/simple-icons.json
Source19: https://codeload.github.com/NixOS/nixpkgs/tar.gz/%{nixpkgs}#/nixpkgs.tar.gz

BuildRequires: bzip2
BuildRequires: cmake
BuildRequires: gcc
BuildRequires: gcc-c++
BuildRequires: ninja-build
BuildRequires: pkgconfig(Fcitx5Core)
BuildRequires: pkgconfig(libsystemd)
BuildRequires: pkgconfig(vulkan)
BuildRequires: python3

%global common_description %{expand:
Minomo is an input method that converts romaji to Japanese with the dictionary
of Mozc, the word lists of Meltype, Mozc-UT, SCOWL, simple-icons, and nixpkgs, and the zenz language model. It has
no learning or user dictionary.}

%description %{common_description}

%package core
Summary: Converter shared by ibus-minomo and fcitx5-minomo
Provides: bundled(llama-cpp) = %{llama}
Provides: bundled(shaderc)
Provides: bundled(glslang)
Provides: bundled(spirv-tools)

%description core %{common_description}

%package -n ibus-minomo
Summary: IBus engine for Minomo
License: GPL-3.0-or-later
Requires: %{name}-core%{?_isa} = %{version}-%{release}
Requires: ibus

%description -n ibus-minomo %{common_description}

%package -n fcitx5-minomo
Summary: Fcitx 5 addon for Minomo
License: GPL-3.0-or-later
Requires: %{name}-core%{?_isa} = %{version}-%{release}
Requires: fcitx5

%description -n fcitx5-minomo %{common_description}

%prep
sha256sum -c - <<'EOF'
37b7738ab4410424bc0534720c39b9cfd0157f2ee99f971b2428f512c386f895  %{SOURCE1}
29c223d4c23327b80fd13ebb5ab2555057a46317997d5da391584ffbef0db673  %{SOURCE2}
bfc70b6806cc3f4bee8a15ef5ead4b74f152982801168cee663de4cc77d2d4ca  %{SOURCE3}
34512ac4ba2847b4c372424dd068baf82a862a7c103bedac259f5b977cff8b64  %{SOURCE4}
9b8ae105b52d4912c5ae5843478e4d8ecf5cafa577c6319a84a2b373e8d6136e  %{SOURCE5}
b0f73c2f50df5f24e78fae6d04f1e95131c65ea3ea13fd8998a317a5d632a51f  %{SOURCE6}
907174a24713c6202c146f164bf81783f1fbc79c8cb821a30f18f159eb980312  %{SOURCE7}
82c62146083fd558735a3171cf97cfc47903ca7d368482e87f94bd44883c0f00  %{SOURCE8}
392f4801409aad9c4f1b77745f179952fd6264e4c8bd0fc1bc45dfa6807bf6d0  %{SOURCE9}
167ad0266776c52f0300b8b1be6eb3f4731d9445101c0625b7e8414936295e1e  %{SOURCE10}
1e62cb480101cbcc5a84ba981b370909e9f43973c1b7c6063c04a12eccd72530  %{SOURCE11}
229e21c29c9ce5ccffd61183f97700f2625ffc65685d1fc6cdc3bb86b313728e  %{SOURCE12}
1b9555338cc36606a5f497a2f57a0f9b948fa02d8c13d18ee9cfb5c99fb9d86e  %{SOURCE13}
231b9b5e4ad16baa3f79680f4e4615f7060511a41da4aac2149789eace3f2411  %{SOURCE14}
5095969ed038d497347739f023dd16d93a25dfa0950ec9261a6284636c980396  %{SOURCE15}
5587667caa20c4891390c2d42dbb4d5c4c3f41bee77af1457ece3ba23fb859cc  %{SOURCE16}
bce5c1740f256565efa3462664966b14eb52a87f4272129e293f81308118c914  %{SOURCE17}
a485c95c9c916dc957341041cb29e5eb1988d4f08c13c93d064be8087ba7381f  %{SOURCE18}
2a36f3003556345e499b6ba2b25b7f2918e3ae7f03d574bf9195b75b91ddada2  %{SOURCE19}
EOF
%setup -q -a 1
grep -qx 'version = "%{version}"' moon.mod
mkdir moonbit mozc meltype
tar xf %{SOURCE5} -C mozc --strip-components=1 mozc-%{mozc}/LICENSE mozc-%{mozc}/src/data/dictionary_oss
tar xf %{SOURCE10} -C meltype --strip-components=1 Meltype-%{meltype}/THIRD-PARTY-NOTICES.md Meltype-%{meltype}/dictionaries/words
dictionary/scripts/mozc-ut.sh %{SOURCE11} %{SOURCE12} %{SOURCE13} %{SOURCE14} %{SOURCE15} > mozc-ut.txt
dictionary/scripts/scowl.sh %{SOURCE16} > scowl.txt
dictionary/scripts/names.sh %{SOURCE18} %{SOURCE19} > names.txt
tar xf %{SOURCE3} -C moonbit
tar xf %{SOURCE4} -C moonbit/lib
# アーカイブの中のファイルには実行権限が無い
chmod -R +x moonbit/bin
mkdir -p shaderc/third_party/{glslang,spirv-tools,spirv-headers}
tar xf %{SOURCE6} -C shaderc --strip-components=1
tar xf %{SOURCE7} -C shaderc/third_party/glslang --strip-components=1
tar xf %{SOURCE8} -C shaderc/third_party/spirv-tools --strip-components=1
tar xf %{SOURCE9} -C shaderc/third_party/spirv-headers --strip-components=1

%build
# CPU ごとのバックエンドと Vulkan のバックエンドを作る。libggml が、実行ファイルと同じディレクトリから CPU と GPU に合うものを読み込む
cmake -S llama.cpp-%{llama} -B llama -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
  -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_INSTALL_RPATH='$ORIGIN' \
  -DGGML_NATIVE=OFF -DGGML_BACKEND_DL=ON -DGGML_CPU_ALL_VARIANTS=ON -DGGML_OPENMP=OFF \
  -DGGML_VULKAN=ON -DGGML_VULKAN_SHADERC_SOURCE_DIR="$PWD/shaderc" \
  -DLLAMA_BUILD_COMMON=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_EXAMPLES=OFF \
  -DLLAMA_BUILD_SERVER=OFF -DLLAMA_BUILD_APP=OFF -DLLAMA_BUILD_TESTS=OFF
cmake --build llama

cmake -S src/fcitx5 -B fcitx5-build -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_lib}
cmake --build fcitx5-build

moonbit/bin/moon -C moonbit/lib/core bundle --target native

%install
export PATH=$PWD/moonbit/bin:$PATH
export CPATH=$PWD/llama.cpp-%{llama}/include:$PWD/llama.cpp-%{llama}/ggml/include
export LIBRARY_PATH=$PWD/llama/bin
export LD_RUN_PATH=%{_libexecdir}/minomo
export MINOMO_MODEL=%{SOURCE2}
export MINOMO_MOZC=$PWD/mozc/src/data/dictionary_oss
export MINOMO_MELTYPE=$PWD/meltype/dictionaries/words
export MINOMO_MOZC_UT=$PWD/mozc-ut.txt
export MINOMO_SCOWL=$PWD/scowl.txt
export MINOMO_E2K=%{SOURCE17}
export MINOMO_NAMES=$PWD/names.txt
DESTDIR=%{buildroot} ./install.sh %{_prefix}
DESTDIR=%{buildroot} cmake --install fcitx5-build
cp -a llama/bin/lib*.so* %{buildroot}%{_libexecdir}/minomo/
cp llama.cpp-%{llama}/LICENSE LICENSE.llama.cpp
cp mozc/LICENSE LICENSE.mozc
cp third_party/toml/LICENSE LICENSE.toml
cp mozc/src/data/dictionary_oss/README.txt LICENSE.mozc-dictionary
cp meltype/THIRD-PARTY-NOTICES.md LICENSE.meltype-notices
# 出典とライセンスは、辞書のファイルごとに先頭のコメントにある
(cd meltype/dictionaries/words && awk 'FNR == 1 { header = 1; print "== " FILENAME } !/^#/ { header = 0 } header' *.txt) > LICENSE.meltype-dictionary
cp packaging/LICENSE.{e2k,edict2,emoji,jawiki,julia,memes,neologd,nixpkgs,sudachidict,symbols,unicode,whatwg} .
tar -xzOf %{SOURCE16} scowl-%{scowl}/Copyright > LICENSE.scowl
cp shaderc/LICENSE LICENSE.shaderc
cp shaderc/third_party/glslang/LICENSE.txt LICENSE.glslang
cp shaderc/third_party/spirv-tools/LICENSE LICENSE.spirv-tools
cp shaderc/third_party/spirv-headers/LICENSE LICENSE.spirv-headers

%files core
%license LICENSE LICENSE.llama.cpp LICENSE.mozc LICENSE.mozc-dictionary LICENSE.meltype-notices LICENSE.meltype-dictionary LICENSE.e2k LICENSE.edict2 LICENSE.emoji LICENSE.jawiki LICENSE.julia LICENSE.memes LICENSE.neologd LICENSE.nixpkgs LICENSE.scowl LICENSE.sudachidict LICENSE.symbols LICENSE.toml LICENSE.unicode LICENSE.whatwg LICENSE.shaderc LICENSE.glslang LICENSE.spirv-tools LICENSE.spirv-headers
%doc README.md
%{_libexecdir}/minomo
%exclude %{_libexecdir}/minomo/ibus-engine-minomo
%{_datadir}/minomo
%{_datadir}/dbus-1/services/io.github.aster_void.Minomo1.service

%files -n ibus-minomo
%license LICENSE
%{_libexecdir}/minomo/ibus-engine-minomo
%{_datadir}/ibus/component/minomo.xml

%files -n fcitx5-minomo
%license LICENSE
%{_libdir}/fcitx5/libminomo.so
%{_datadir}/fcitx5/addon/minomo.conf
%{_datadir}/fcitx5/inputmethod/minomo.conf
