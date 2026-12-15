#!/bin/zsh
# OPTIONAL, run by you: creates a self-signed code-signing identity "agent-spotter dev" in your login
# keychain so macOS keeps the app's permission grants across rebuilds (ad-hoc signing changes identity
# on every build). It modifies your keychain; read it first. The key never leaves this machine.
set -e
NAME="agent-spotter dev"
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
cat > "$DIR/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$DIR/cert.cnf" -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
PASS=$(/usr/bin/openssl rand -hex 12)
/usr/bin/openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -name "$NAME" -out "$DIR/id.p12" -passout "pass:$PASS"
security import "$DIR/id.p12" -k ~/Library/Keychains/login.keychain-db -P "$PASS" -T /usr/bin/codesign
echo "Imported. Scripts/make-app.sh now signs with it automatically (no trust step is needed for TCC)."
echo "Permission grants then survive rebuilds because the app's designated requirement is the certificate, not the build hash."
