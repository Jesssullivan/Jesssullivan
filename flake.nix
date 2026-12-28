{
  description = "The profile page as a derivation, printed by a Rattle program";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/d2459b10f99a84d4807eb2be29a0bb2ff2330323";
    fenix.url = "github:nix-community/fenix/c29c9fd2322467c490bd254fbc8bd44c25051aa3";
    fenix.inputs.nixpkgs.follows = "nixpkgs";
    rattle.url = "github:anthropics/rattle/3237c1496bb7566637d2bacf51c67d8c984d4e56";
    rattle.flake = false;
  };

  outputs = { self, nixpkgs, fenix, rattle }:
    let
      # Rattle targets x86-64 Linux alone.
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # The toolchain that Rattle's antt/rust-toolchain.toml names.
      rust =
        let
          toolchains = fenix.packages.${system};
          pin = { channel = "nightly"; date = "2026-08-15"; sha256 = "sha256-Du6MVMrLsqbYhnqdyenK/pNt1Fu24vNsiqPiW03a/Dg="; };
          host = toolchains.toolchainOf pin;
          musl = toolchains.targets.x86_64-unknown-linux-musl.toolchainOf pin;
        in
        toolchains.combine [ host.rustc host.cargo host.rust-std musl.rust-std ];

      # A derivation that refuses to run with no sandbox or with a network.
      sealed = name: tools: script: pkgs.runCommand name { nativeBuildInputs = tools; } ''
        source ${./nix/sealed.sh}
        ${script}
      '';

      # Rattle's source. A sandbox has no /bin/bash, so its scripts name Nix's.
      tree = sealed "rattle-tree" [ ] ''
        cp -r ${rattle} $out
        chmod -R u+w $out
        find $out/rattle -name '*.sh' -print0 | while IFS= read -r -d "" script; do patchShebangs "$script"; done
      '';

      crates = pkgs.rustPlatform.importCargoLock { lockFile = rattle + "/antt/Cargo.lock"; };

      # AnTT, the proof assistant that also runs Rattle's reference compiler. This is stage 0 of Rattle's
      # bootstrap.sh by its own function, with less optimization across crates.
      antt = sealed "antt" [ rust ] ''
        cp -r ${tree} tree
        chmod -R u+w tree
        export HOME=$PWD CARGO_HOME=$PWD/cargo CARGO_BUILD_JOBS=$NIX_BUILD_CORES
        mkdir $CARGO_HOME
        cat > $CARGO_HOME/config.toml <<'CONFIG'
        [source.crates-io]
        replace-with = "locked"
        [source.locked]
        directory = "${crates}"
        [net]
        offline = true
        CONFIG
        cd tree/rattle
        source bootstrap/steps.sh
        build_antt --config profile.release.lto=false --config profile.release.codegen-units=16
        install -D build/cargo/release/antt $out/bin/antt
      '';

      compiler = ''
        source ${./nix/compile.sh}
        ANTT=${antt}/bin/antt tree=${tree} os=${./os/src}/lib.rt
      '';

      # The library's compiled steps. They take an hour or more, and change only with the pins and the os crate.
      library = sealed "rattle-library" [ ] ''
        ${compiler}
        source ${./nix/keep-library.sh}
        compile seed ${./nix/seed}/main.rt
        ./program
        keep_library seed $out
      '';

      # The page's program.
      program = sealed "profile-program" [ ] ''
        ${compiler}
        cp -r ${library}/work ${library}/cache .
        chmod -R u+w work cache
        compile profile ${./src}/main.rt page=${./page/src}/lib.rt kit=${./kit/src}/lib.rt
        install -D program $out/bin/profile
      '';

      # The repository as a build sees it: the data, the photo and the scripts, with nothing that was printed.
      # The checks find the proof assistant and its library through two variables. The program makes no folder,
      # so the two that it writes into are made here.
      layout = ''
        mkdir -p root/img/chips root/built
        cp -r ${./data} root/data
        cp -r ${./page} root/page
        cp -r ${./figure} root/figure
        cp -r ${./tools} root/tools
        cp -r ${./os} root/os
        cp -r ${./kit} root/kit
        cp -r ${./src} root/src
        cp ${./img/heron.png} root/img/heron.png
        cp ${./kit.lock.json} root/kit.lock.json
        chmod -R u+w root
        patchShebangs root/page root/figure root/tools > /dev/null
        export HOME=$PWD LC_ALL=C ANTT=${antt}/bin/antt ANTT_LIBRARY=${tree}/antt/lib
        cd root
      '';

      # The page: README.md, its segments, its figures and the day's certificate. AnTT has to accept the page
      # and the certificate before they are an output.
      page = sealed "profile-page" [ pkgs.jq ] ''
        ${layout}
        ${program}/bin/profile
        page/check.sh
        figure/check.sh
        mkdir -p $out/img/chips $out/built
        cp README.md segments.json $out
        cp img/*.svg $out/img
        cp img/chips/*.svg $out/img/chips
        cp built/Built.antt $out/built
      '';

      # A test of the built page. It runs in the layout, with the page's files in place.
      test = name: tools: script: sealed "check-${name}" tools ''
        ${layout}
        cp -r --no-preserve=mode ${page}/. .
        ${script}
        touch $out
      '';
    in
    {
      packages.${system} = {
        inherit antt library program page;
        default = page;
        import = pkgs.writeShellApplication {
          name = "import";
          runtimeInputs = [ pkgs.coreutils pkgs.curl pkgs.findutils pkgs.gnugrep pkgs.gnused pkgs.jq ];
          text = builtins.readFile ./tools/import.sh;
        };
        # The day's refresh, for a timer on a host of hers. It finds nix and gh on the host's own PATH.
        daily = pkgs.writeShellApplication {
          name = "daily";
          runtimeInputs = [ pkgs.coreutils pkgs.findutils pkgs.git pkgs.gnugrep pkgs.gnused pkgs.jq ];
          text = builtins.readFile ./tools/daily.sh;
        };
      };

      checks.${system} = {
        inherit page;

        # The committed page, segments, figures and certificate are the build's output, byte for byte, with none added or missing.
        committed = sealed "check-committed" [ ] ''
          diff -u ${./README.md} ${page}/README.md
          diff ${./segments.json} ${page}/segments.json
          diff -r --exclude=heron.png ${./img} ${page}/img
          diff -r ${./built} ${page}/built
          touch $out
        '';

        # AnTT refuses a page with an added link, a spec that writes a link and an address that the data lacks.
        # It refuses a certificate whose boxes meet, whose year does not add up or whose ink is faint.
        proof-refusals = test "proof-refusals" [ pkgs.jq ] ''
          page/refusals.sh
          figure/refusals.sh
        '';

        # The program stops with the rule's own status on each broken rule, and writes nothing.
        refusals = test "refusals" [ pkgs.jq ] "tools/refusals.sh ${program}/bin/profile";

        # The figures are closed and swap colours, the page loads nothing and no private address is printed.
        outputs = test "outputs" [ pkgs.jq pkgs.libxml2 ] ''
          tools/outputs.sh
          tools/outputs-refusals.sh
        '';

        # The same logic compiled by rustc, which checks borrows and overflow, writes the same bytes.
        twin = test "twin" [ pkgs.jq pkgs.stdenv.cc rust ] ''
          tools/twin.sh "$PWD/twin"
          tools/refusals.sh "$PWD/twin"
        '';

        # The day's recipe commits the snapshot and the built files alone, and refuses the rest. The read stops
        # on part of an answer and leaves the snapshot as it was.
        daily = test "daily" [ pkgs.git pkgs.jq ] ''
          tools/daily-refusals.sh
          tools/import-refusals.sh
        '';

        # The kit's lock is the lock of the kit's files.
        kit-lock = test "kit-lock" [ pkgs.jq ] "tools/kit-lock.sh";

        scripts = sealed "check-scripts" [ pkgs.actionlint pkgs.shellcheck ] ''
          cp -r ${./.github} .github
          cp -r ${./nix} ${./page} ${./figure} ${./tools} .
          actionlint .github/workflows/*.yml
          find . -name '*.sh' -print0 | xargs -0 shellcheck
          touch $out
        '';
      };
    };
}
