# The first script a package's builder runs, with the package's own builder
# as its argument: the stdenv's setup first, then the builder, in this
# shell, so that the builder runs the functions setup defines.
if [ -e "$NIX_ATTRS_SH_FILE" ]; then . "$NIX_ATTRS_SH_FILE"; fi
source "$stdenv/setup"
source "$1"
