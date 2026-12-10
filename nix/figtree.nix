{ lib, runCommand }:

# The typeface as Rekta pins it, one file for NixOS, Fedora, the tests and the greeter; nixpkgs' figtree is another version.
runCommand "rekta-figtree"
  {
    meta = {
      description = "Figtree, the typeface of Rekta Design, in the version Rekta pins";
      license = lib.licenses.ofl;
    };
  }
  ''
    install -Dm644 "${../fonts/figtree}/Figtree[wght].ttf" "$out/share/fonts/truetype/Figtree[wght].ttf"
    install -Dm644 ${../fonts/figtree/OFL.txt} $out/share/licenses/rekta-figtree/OFL.txt
  ''
