%global moonbit 1.0.0-rc2%%2Bca74ebe6d
%global llama 1.2.0
%global mozc 83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb
%global zenz c67e03e07d215c869f591b274c1631170d3e11fe

%global debug_package %{nil}
%global source_date_epoch_from_changelog 0
# ggml は CPU ごとのバックエンドで同名の型を別々に定義していて、LTO の前提を満たさない
%global _lto_cflags %{nil}
# 同梱のライブラリを、ほかのパッケージとの依存関係に出さない
%global bundled ^lib(llama|ggml).*$
%global __provides_exclude %{bundled}
%global __requires_exclude %{bundled}

Name: mushin
Version: 0.1.0
Release: 1%{?dist}
Summary: Minimal Japanese input method
# mushin AND zenz のモデル AND llama.cpp AND Mozc の辞書
License: GPL-3.0-or-later AND CC-BY-SA-4.0 AND MIT AND BSD-3-Clause AND NAIST-2003
URL: https://github.com/aster-void/mushin
ExclusiveArch: x86_64

# submodule を含む。packaging/build.sh が作る
Source0: mushin-%{version}.tar.gz
Source1: https://github.com/ggml-org/llama.cpp/archive/refs/tags/v%{llama}.tar.gz#/llama.cpp-%{llama}.tar.gz
Source2: https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf/resolve/%{zenz}/ggml-model-Q5_K_M.gguf#/zenz.gguf
Source3: https://cli.moonbitlang.com/binaries/%{moonbit}/moonbit-linux-x86_64.tar.gz
Source4: https://cli.moonbitlang.com/cores/core-%{moonbit}.tar.gz#/moonbit-core.tar.gz
Source5: https://github.com/google/mozc/archive/%{mozc}.tar.gz#/mozc.tar.gz

BuildRequires: cmake
BuildRequires: gcc
BuildRequires: gcc-c++
BuildRequires: ninja-build
BuildRequires: pkgconfig(Fcitx5Core)
BuildRequires: pkgconfig(libsystemd)

%global common_description %{expand:
mushin is an input method that converts romaji to Japanese with the dictionary
of Mozc and the zenz language model. It has no learning, user dictionary, settings, or candidate
window.}

%description %{common_description}

%package core
Summary: Converter shared by ibus-mushin and fcitx5-mushin
Provides: bundled(llama-cpp) = %{llama}

%description core %{common_description}

%package -n ibus-mushin
Summary: IBus engine for mushin
License: GPL-3.0-or-later
Requires: %{name}-core%{?_isa} = %{version}-%{release}
Requires: ibus

%description -n ibus-mushin %{common_description}

%package -n fcitx5-mushin
Summary: Fcitx 5 addon for mushin
License: GPL-3.0-or-later
Requires: %{name}-core%{?_isa} = %{version}-%{release}
Requires: fcitx5

%description -n fcitx5-mushin %{common_description}

%prep
sha256sum -c - <<'EOF'
37b7738ab4410424bc0534720c39b9cfd0157f2ee99f971b2428f512c386f895  %{SOURCE1}
29c223d4c23327b80fd13ebb5ab2555057a46317997d5da391584ffbef0db673  %{SOURCE2}
bfc70b6806cc3f4bee8a15ef5ead4b74f152982801168cee663de4cc77d2d4ca  %{SOURCE3}
34512ac4ba2847b4c372424dd068baf82a862a7c103bedac259f5b977cff8b64  %{SOURCE4}
9b8ae105b52d4912c5ae5843478e4d8ecf5cafa577c6319a84a2b373e8d6136e  %{SOURCE5}
EOF
%setup -q -a 1
grep -qx 'version = "%{version}"' moon.mod
mkdir moonbit mozc
tar xf %{SOURCE5} -C mozc --strip-components=1 mozc-%{mozc}/LICENSE mozc-%{mozc}/src/data/dictionary_oss
tar xf %{SOURCE3} -C moonbit
tar xf %{SOURCE4} -C moonbit/lib
# アーカイブの中のファイルには実行権限が無い
chmod -R +x moonbit/bin

%build
# CPU ごとのバックエンドを作る。libggml が、実行ファイルと同じディレクトリから CPU に合うものを読み込む
cmake -S llama.cpp-%{llama} -B llama -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
  -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_INSTALL_RPATH='$ORIGIN' \
  -DGGML_NATIVE=OFF -DGGML_BACKEND_DL=ON -DGGML_CPU_ALL_VARIANTS=ON -DGGML_OPENMP=OFF \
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
export LD_RUN_PATH=%{_libexecdir}/mushin
export MUSHIN_MODEL=%{SOURCE2}
export MUSHIN_MOZC=$PWD/mozc/src/data/dictionary_oss
DESTDIR=%{buildroot} ./install.sh %{_prefix}
DESTDIR=%{buildroot} cmake --install fcitx5-build
cp -a llama/bin/lib*.so* %{buildroot}%{_libexecdir}/mushin/
cp llama.cpp-%{llama}/LICENSE LICENSE.llama.cpp
cp mozc/LICENSE LICENSE.mozc
cp mozc/src/data/dictionary_oss/README.txt LICENSE.mozc-dictionary

%files core
%license LICENSE LICENSE.llama.cpp LICENSE.mozc LICENSE.mozc-dictionary
%doc README.md
%{_libexecdir}/mushin
%exclude %{_libexecdir}/mushin/ibus-engine-mushin
%{_datadir}/mushin
%{_datadir}/dbus-1/services/io.github.aster_void.Mushin1.service

%files -n ibus-mushin
%license LICENSE
%{_libexecdir}/mushin/ibus-engine-mushin
%{_datadir}/ibus/component/mushin.xml

%files -n fcitx5-mushin
%license LICENSE
%{_libdir}/fcitx5/libmushin.so
%{_datadir}/fcitx5/addon/mushin.conf
%{_datadir}/fcitx5/inputmethod/mushin.conf
