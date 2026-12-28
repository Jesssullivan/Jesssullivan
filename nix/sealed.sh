# shellcheck shell=bash
# Sourced first by every derivation here. Nix can be set to fall back to a build with no sandbox,
# and says nothing when it does. This stops such a build.
if [ "$NIX_BUILD_TOP" != /build ] || [ -e /usr ] || [ -e /home ]; then
  echo "error: this build has to run in the Nix sandbox" >&2
  exit 1
fi
if grep -vE '^ *lo:|\|' /proc/net/dev | grep -q .; then
  echo "error: this build has a network interface other than the loopback" >&2
  exit 1
fi
