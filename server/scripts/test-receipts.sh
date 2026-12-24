#!/bin/sh
# Erzeugt test/receipts.json: Belege wie von Apple, aber mit eigenen Wegwerf-Zertifikaten. Die Schlüssel werden verworfen.
set -eu
out="$(cd "$(dirname "$0")/.." && pwd)/test/receipts.json"
dir=$(mktemp -d)
trap 'rm -r "$dir"' EXIT
cd "$dir"
key() { openssl ecparam -name prime256v1 -genkey -noout -out "$1.key"; }
cert() { # Name, Aussteller, Erweiterungen
  key "$1"
  printf '%b' "$3" > "$1.ext"
  openssl req -new -key "$1.key" -subj "/CN=Test $1" -out "$1.csr"
  openssl x509 -req -in "$1.csr" -CA "$2.pem" -CAkey "$2.key" -CAcreateserial -days 9000 -extfile "$1.ext" -out "$1.pem" 2>/dev/null
}
key root
openssl req -x509 -new -key root.key -subj "/CN=Test Root" -days 9000 -out root.pem
cert mid root 'basicConstraints=critical,CA:TRUE\n1.2.840.113635.100.6.2.1=DER:0500\n'
cert leaf mid '1.2.840.113635.100.6.11.1=DER:0500\n'
cert unmarked mid 'basicConstraints=CA:FALSE\n'
node --input-type=module - "$out" <<'JS'
import { X509Certificate, createPrivateKey, sign } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
const der = (name) => new X509Certificate(readFileSync(`${name}.pem`)).raw.toString("base64");
const b64 = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
const jws = (leaf, changes = {}) => {
  const payload = {
    bundleId: "de.quizkrake.app", productId: "de.quizkrake.app.vollversion", originalTransactionId: "1000", environment: "Sandbox", ...changes,
  };
  const text = `${b64({ alg: "ES256", x5c: [der(leaf), der("mid"), der("root")] })}.${b64(payload)}`;
  const key = createPrivateKey(readFileSync(`${leaf}.key`));
  return `${text}.${sign("sha256", Buffer.from(text), { key, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
};
writeFileSync(process.argv[2], JSON.stringify({
  root: new X509Certificate(readFileSync("root.pem")).fingerprint256,
  valid: jws("leaf"),
  revoked: jws("leaf", { revocationDate: 1 }),
  otherApp: jws("leaf", { bundleId: "com.fremd.app" }),
  unmarked: jws("unmarked"),
}, null, 2) + "\n");
JS
