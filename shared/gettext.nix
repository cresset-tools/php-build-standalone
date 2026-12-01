# GNU gettext's libintl, Darwin only. Backs PHP's ext/gettext on macOS,
# where Apple's libc has no gettext family at all (glibc and musl both
# implement it in libc, so the Linux legs build ext/gettext against the
# sysroot and never pull this in). Only gettext-runtime's intl/ library
# is installed; see build-gettext.sh.
#
# libintl links our bundled GNU libiconv for charset conversion of the
# message catalogs, the same libiconv PHP itself uses on Darwin.
{ mkDep, libiconv }:
mkDep {
  name = "gettext";
  deps = [ libiconv ];
}
