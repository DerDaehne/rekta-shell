{
  lib,
  runCommand,
  font,
  licence,
}:

# The Plymouth themes rekta and rekta-light where NixOS finds them (boot.plymouth.themePackages), and the font for the text
# Plymouth draws itself (boot.plymouth.font): Rekta's Figtree Regular, with ss02 set in the file. Only data.
# The checked-in themes name Fedora's directory; here it is this package's own, which NixOS's initrd rewrites in turn.
runCommand "rekta-plymouth"
  {
    meta = {
      description = "Plymouth boot splash themes of rekta-shell: the firmware's logo, the word rekta and Rekta's busy line";
      license = [
        lib.licenses.mit
        lib.licenses.ofl
      ];
    };
  }
  ''
    themes=$out/share/plymouth/themes
    mkdir -p $themes
    for theme in rekta rekta-light; do
      cp -r ${../plymouth}/$theme $themes/$theme
      chmod -R u+w $themes/$theme
      sed -i "s|/usr/share/plymouth/themes|$themes|" $themes/$theme/$theme.plymouth
    done
    install -Dm644 ${font} $out/share/rekta-plymouth/figtree-400.ttf
    install -Dm644 ${licence} $out/share/licenses/rekta-plymouth/OFL.txt
  ''
