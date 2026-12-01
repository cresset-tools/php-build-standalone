# libuuid bundled-dep derivation, from util-linux. Backs the `uuid` PECL
# extension (uuid_create / uuid_parse / …), whose config.m4 always links
# -luuid and probes for <uuid/uuid.h> under the prefix it is given.
#
# Bundled on Darwin too: macOS's libSystem has uuid_generate but not the
# rest of the util-linux API (uuid_type, uuid_variant, uuid_time,
# uuid_generate_md5/sha1) the extension feature-tests for, and it has no
# libuuid to link.
{ mkDep }:
mkDep {
  name = "libuuid";
}
