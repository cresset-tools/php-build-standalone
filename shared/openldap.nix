# openldap bundled-dep derivation: the client libraries only (libldap +
# liblber), behind PHP's ext/ldap. No slapd, no SASL (cyrus-sasl would be
# another bundled lib for a feature PHP gates behind --with-ldap-sasl,
# which we do not pass), TLS via the bundled openssl. See
# build-openldap.sh.
{ mkDep, openssl }:
mkDep {
  name = "openldap";
  deps = [ openssl ];
}
