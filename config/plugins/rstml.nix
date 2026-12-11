{ config, pkgs, inputs, ... }:
let
  # rstml pins tree-sitter-rust ^0.21; newer versions break the generated parser.
  rustGrammar = pkgs.fetchFromGitHub {
    owner = "tree-sitter";
    repo = "tree-sitter-rust";
    rev = "v0.21.2";
    hash = "sha256-4CTh6fKSV8TuMHLAfEKWsAeCqeCM2uo6hVmF5KWhyPY=";
  };

  # The upstream grammar hardcodes `view!` as the only rstml macro, so patch in
  # `rsx!` (hypertext/dioxus-style) and regenerate the parser.
  patchedSrc =
    pkgs.runCommand "tree-sitter-rstml-rsx-src"
      {
        nativeBuildInputs = [
          pkgs.tree-sitter
          pkgs.nodejs
        ];
      }
      ''
        cp -r ${inputs.tree-sitter-rstml} $out
        chmod -R u+w $out
        cd $out/rust_with_rstml
        substituteInPlace grammar.js \
          --replace-fail "choice('view')" "choice('view', 'rsx')"
        export HOME=$TMPDIR
        # rust.grammar.js loads the stock rust grammar from node_modules
        mkdir -p $out/node_modules
        ln -s ${rustGrammar} $out/node_modules/tree-sitter-rust
        tree-sitter generate
        substituteInPlace $out/queries/rust_with_rstml/injections.scm \
          --replace-fail 'slint|view$' 'slint|view$|rsx$'
      '';

  grammar = pkgs.tree-sitter.buildGrammar {
    version = "1.2.0-rsx";
    src = patchedSrc;
    generate = false;
    location = "rust_with_rstml";
    language = "rust_with_rstml";
    postInstall = ''
      rm -r $out/queries
      mkdir $out/queries
      cp -r ../queries/rust_with_rstml/. $out/queries/
    '';
  };
in
{
  plugins.treesitter = {
    grammarPackages = config.plugins.treesitter.package.passthru.allGrammars ++ [ grammar ];
    languageRegister.rust_with_rstml = [ "rust" ];
  };
}
