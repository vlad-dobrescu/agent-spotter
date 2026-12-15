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
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$DIR/cert.cnf" -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
PASS=$(openssl rand -hex 12)
openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -name "$NAME" -out "$DIR/id.p12" -passout "pass:$PASS"
security import "$DIR/id.p12" -k ~/Library/Keychains/login.keychain-db -P "$PASS" -T /usr/bin/codesign
echo "Imported. If codesign says the identity is not trusted, trust it for code signing (asks for your password):"
echo "  security add-trusted-cert -r trustRoot -p codeSign -k ~/Library/Keychains/login.keychain-db <(cert exported from Keychain Access)"
echo "Then: SIGN_IDENTITY=\"$NAME\" Scripts/make-app.sh"
