#!/bin/sh
# Builds GTAmariMap.asi on a Mac or Linux PC with zig. sdk/ is ViceHook 0.30.0's plugin SDK (MIT, see NOTICE.md).
cd "$(dirname "$0")" && mkdir -p out && zig c++ -target x86_64-windows-gnu -std=c++17 -O2 -shared -s -fno-exceptions -Wall -o out/GTAmariMap.dll map.cpp sdk/ViceHook.lib && mv out/GTAmariMap.dll GTAmariMap.asi
