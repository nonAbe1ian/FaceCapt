#!/bin/zsh
# Cross-build the Win32 host plus the shared offline character on Apple Silicon.
set -euo pipefail
cd "${0:A:h:h}"
w="$PWD/Build/Windows"
export ZIG_GLOBAL_CACHE_DIR="$w/zig-cache" ZIG_LOCAL_CACHE_DIR="$w/local-cache"
export PYTHONDONTWRITEBYTECODE=1
mkdir -p "$w" Build/SwiftCache
python3 Windows/deps.py
python3 Windows/icon.py
zig="$w/ziglang/zig"
"$zig" cc -target wasm32-wasi -std=c11 -O3 -mexec-model=reactor -Wl,--no-entry \
    -Wl,--export-memory -Wl,--strip-all Windows/rig.c -o "$w/rig.wasm"
swiftc -O -module-cache-path Build/SwiftCache Sources/*.swift Windows/Export.swift -o "$w/Export"
"$w/Export" > "$w/config.json"
cp Windows/host/FaceCapt.rc "$w/"
(
    cd "$w"
    # Some Apple SDKs omit the libSystem stub expected by Zig's own linker.
    # In this case finish linking its host-side resource compiler with clang.
    if [[ -x rc ]]; then
        ./rc -c65001 FaceCapt.rc FaceCapt.obj
    elif ! "$zig" rc -c65001 FaceCapt.rc FaceCapt.obj 2>rc.log; then
        objects=(zig-cache/o/*/resinator.o(Nom))
        (( $#objects )) || { cat rc.log; exit 1; }
        for lib in zig-cache/o/*/libcompiler_rt.a(Nom); do
            if [[ "$(lipo -archs "$lib" 2>/dev/null)" == arm64 ]]; then
                clang "$objects[1]" "$lib" -o rc
                break
            fi
        done
        ./rc -c65001 FaceCapt.rc FaceCapt.obj
    fi
)
"$zig" cc -target x86_64-windows-gnu -std=c11 -municode -Wl,--subsystem,windows -Os -s \
    -IWindows/host -I"$w/sdk/build/native/include" Windows/host/FaceCapt.c "$w/FaceCapt.obj" \
    -lole32 -luser32 -lshell32 -luuid -o "$w/FaceCapt.exe"
file "$w/FaceCapt.exe" | grep -F 'PE32+ executable (GUI) x86-64'
python3 Windows/package.py
