# modtty
Modular terminal emulator that allows for configuration via Janet LISP backend.
Uses libvterm for virtual terminal emulation.
And uses SDL3 for rendering (which should really be replaced with OpenGL in sometime).
Also a goal of the project is to have shell intergration with status widgets.

# How to build
Just run `./build.sh` or `build.sh -d` for debug builds.
This will automatically download and link the static dependencies by fetching them with CMake.
The only external deps you need are whatever vendor libraries Odin uses.
 - SDL3
 - SDL3 TTF
Which Odin will find for you.

WARNING: Project is in early early development so it will only work properly for Linux and maybe MacOS as I have done zero port work besides for my development machine.

# Features
Currently most features are really barebones/not useable at all.
Because I am just working on getting the scaffolding to work.
Its best to check the actual bindings code in `src/scripting/cfun*.odin` or read the `init.janet` at project root for an example configuration.
The example configuration has some toy functions and if I say so myself a pretty cool `git porcelain` visualizer showing some info.
Stuff like how many modified files, if we are ahead or behind main/master by how many commits, how many additions and deleteions on the branch in relation to master and which branch we are on.

Here is a screenshot of how the terminal looks like with the example config:
![modtty terminal screenshot](assets/modtty-screenshot.png)

The default theme is Gruvbox Dark Soft.
But you can change the theme via janet configuration.
